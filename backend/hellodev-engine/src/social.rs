use std::collections::{HashMap, HashSet};

use axum::{
    Json,
    extract::{Path, Query, State},
    http::HeaderMap,
};
use chrono::Utc;
use futures_util::{StreamExt, TryStreamExt, stream};
use serde::Deserialize;
use serde_json::{Value, json};

use crate::{
    config::AppState,
    error::{EngineError, EngineResult},
    ranker::rank_posts,
    supabase::{
        UserContext, authenticate, delete_rows, get_rows, insert_rows, patch_rows, post_rows,
        sign_storage_object,
    },
};

const MEDIA_BUCKET: &str = "hellodev-media";
const POST_SELECT: &str = "id,author_id,post_type,post_format,visibility,title,body,repository_url,project_url,tech_stack,likes_count,comments_count,reposts_count,views_count,created_at,author:profiles!posts_author_id_fkey(id,username,display_name,avatar_url),media:post_media(id,storage_path,media_type,thumbnail_path,width,height,duration_seconds,sort_order,alt_text,transcript,caption_tracks),topics:post_topic_tags(topic:creator_topics(slug,label))";

#[derive(Debug, Deserialize)]
pub struct FeedRequest {
    #[serde(default = "default_mode")]
    pub mode: String,
    pub format: Option<String>,
    pub author_id: Option<String>,
    #[serde(default)]
    pub popular: bool,
    pub limit: Option<usize>,
}

fn default_mode() -> String {
    "latest".to_owned()
}

#[derive(Debug, Deserialize)]
pub struct CreatorSearchQuery {
    pub q: String,
}

pub async fn feed(
    State(state): State<std::sync::Arc<AppState>>,
    headers: HeaderMap,
    Json(request): Json<FeedRequest>,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    let response = fetch_feed(&state, &user, request).await?;
    Ok(Json(response))
}

pub async fn stories(
    State(state): State<std::sync::Arc<AppState>>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    let response = fetch_stories(&state, &user).await?;
    Ok(Json(json!({"items": response, "engine": "rust"})))
}

pub async fn search_creators(
    State(state): State<std::sync::Arc<AppState>>,
    headers: HeaderMap,
    Query(query): Query<CreatorSearchQuery>,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    let response = find_creators(&state, &user, &query.q).await?;
    Ok(Json(json!({"items": response, "engine": "rust"})))
}

async fn fetch_feed(
    state: &AppState,
    user: &UserContext,
    request: FeedRequest,
) -> EngineResult<Value> {
    let mode = request.mode.trim().to_lowercase();
    if !matches!(mode.as_str(), "latest" | "following" | "for_you" | "reels") {
        return Err(EngineError::BadRequest(
            "Feed mode must be latest, following, for_you or reels.".to_owned(),
        ));
    }
    if let Some(format) = request.format.as_deref() {
        if !matches!(format, "post" | "reel") {
            return Err(EngineError::BadRequest(
                "Content format must be post or reel.".to_owned(),
            ));
        }
    }

    let limit = request.limit.unwrap_or(30).clamp(1, 60);
    let query_limit = (limit * 3).min(100);
    let following_ids = fetch_following_ids(state, user).await?;
    let mut params = vec![
        ("select".to_owned(), POST_SELECT.to_owned()),
        ("limit".to_owned(), query_limit.to_string()),
    ];

    let requested_format = request
        .format
        .as_deref()
        .or_else(|| (mode == "reels").then_some("reel"));
    if let Some(format) = requested_format {
        params.push(("post_format".to_owned(), format!("eq.{format}")));
    }
    if let Some(author_id) = request.author_id.as_deref() {
        if !is_uuid_like(author_id) {
            return Err(EngineError::BadRequest("Invalid author id.".to_owned()));
        }
        params.push(("author_id".to_owned(), format!("eq.{author_id}")));
    }

    if mode == "following" {
        let mut visible_authors = following_ids.clone();
        visible_authors.push(user.user_id.clone());
        visible_authors.sort();
        visible_authors.dedup();
        let in_filter = format!("in.({})", visible_authors.join(","));
        params.push(("author_id".to_owned(), in_filter));
    }

    let order = if request.popular {
        "likes_count.desc,created_at.desc"
    } else {
        "created_at.desc"
    };
    params.push(("order".to_owned(), order.to_owned()));

    let mut rows = get_rows(state, user, "posts", &params).await?;
    if rows.is_empty() {
        return Ok(json!({
            "items": [],
            "mode": mode,
            "ranking_variant": if mode == "for_you" { "balanced_v1" } else { "chronological" },
            "engine": "rust"
        }));
    }

    let post_ids = rows
        .iter()
        .filter_map(|row| row.get("id").and_then(Value::as_str))
        .map(str::to_owned)
        .collect::<Vec<_>>();
    let post_filter = format!("in.({})", post_ids.join(","));

    let (hidden_ids, liked_ids, saved_ids, reposted_ids, followed_topic_slugs, preferences) = tokio::try_join!(
        fetch_user_post_ids(state, user, "user_post_feedback", "post_id", &post_filter),
        fetch_user_post_ids(state, user, "post_likes", "post_id", &post_filter),
        fetch_user_post_ids(state, user, "post_saves", "post_id", &post_filter),
        fetch_user_post_ids(state, user, "post_reposts", "post_id", &post_filter),
        fetch_followed_topic_slugs(state, user),
        fetch_feed_preferences(state, user)
    )?;

    rows.retain(|row| {
        row.get("id")
            .and_then(Value::as_str)
            .is_some_and(|id| !hidden_ids.contains(id))
    });
    for row in &mut rows {
        if let Some(author_id) = row.get("author_id").and_then(Value::as_str) {
            row["is_following"] = Value::Bool(
                author_id == user.user_id || following_ids.iter().any(|id| id == author_id),
            );
        }
        if let Some(topics) = row.get("topics").and_then(Value::as_array) {
            let slugs = topics
                .iter()
                .filter_map(|item| item.get("topic").and_then(|topic| topic.get("slug")))
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect::<Vec<_>>();
            row["topic_slugs"] = json!(slugs);
        }
    }

    let ranking_variant = match mode.as_str() {
        "for_you" if preferences == "chronological_control_v1" => "chronological_control_v1",
        "for_you" => "balanced_v1",
        "following" => "following_chronological_v1",
        "reels" if request.popular => "reels_popular_chronological_tiebreak_v1",
        "reels" => "reels_chronological_v1",
        _ => "latest_control_v1",
    };
    let mut scores = HashMap::new();

    if mode == "for_you" && preferences != "chronological_control_v1" {
        let ranked = rank_posts(rows, &followed_topic_slugs, Utc::now(), limit);
        rows = ranked.0;
        scores = ranked.1;
    } else {
        rows.truncate(limit);
    }

    // Signing private media is I/O-bound, so do it concurrently. Keep the
    // original ranked/database position because completion order is arbitrary.
    let state_ref = &state;
    let user_ref = &user;
    let following_ids_ref = &following_ids;
    let liked_ids_ref = &liked_ids;
    let saved_ids_ref = &saved_ids;
    let reposted_ids_ref = &reposted_ids;
    let mut mapped = stream::iter(rows.into_iter().enumerate().map(|(index, row)| {
        let state = state_ref;
        let user = user_ref;
        let following_ids = following_ids_ref;
        let liked_ids = liked_ids_ref;
        let saved_ids = saved_ids_ref;
        let reposted_ids = reposted_ids_ref;
        async move {
            let post = map_post(
                state,
                user,
                row,
                following_ids,
                liked_ids,
                saved_ids,
                reposted_ids,
            )
            .await?;
            Ok::<(usize, Value), EngineError>((index, post))
        }
    }))
    .buffer_unordered(8)
    .try_collect::<Vec<_>>()
    .await?;
    mapped.sort_by_key(|(index, _)| *index);
    let mapped = mapped.into_iter().map(|(_, post)| post).collect::<Vec<_>>();

    if requested_format != Some("reel") {
        record_feed_delivery(state, user, &mapped, &mode, ranking_variant, &scores).await;
    }

    Ok(json!({
        "items": mapped,
        "mode": mode,
        "ranking_variant": ranking_variant,
        "engine": "rust"
    }))
}

async fn map_post(
    state: &AppState,
    user: &UserContext,
    row: Value,
    following_ids: &[String],
    liked_ids: &HashSet<String>,
    saved_ids: &HashSet<String>,
    reposted_ids: &HashSet<String>,
) -> EngineResult<Value> {
    let id = string(&row, "id");
    let author_id = string(&row, "author_id");
    let author = row
        .get("author")
        .filter(|value| value.is_object())
        .cloned()
        .unwrap_or_else(|| json!({}));
    let mut media_rows = row
        .get("media")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    media_rows.sort_by_key(|item| {
        item.get("sort_order")
            .and_then(Value::as_i64)
            .unwrap_or_default()
    });

    let media = stream::iter(media_rows.into_iter().map(|mut item| async move {
        let storage_path = string(&item, "storage_path");
        let url = sign_storage_object(state, user, MEDIA_BUCKET, &storage_path).await?;
        let thumbnail_url = match item.get("thumbnail_path").and_then(Value::as_str) {
            Some(path) if !path.trim().is_empty() => {
                Some(sign_storage_object(state, user, MEDIA_BUCKET, path).await?)
            }
            _ => None,
        };
        item["url"] = json!(url);
        item["thumbnail_url"] = json!(thumbnail_url);
        Ok::<Value, EngineError>(item)
    }))
    .buffered(8)
    .try_collect::<Vec<_>>()
    .await?;

    let raw_topics = row
        .get("topics")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut topic_labels = Vec::new();
    let mut topic_slugs = Vec::new();
    for item in raw_topics {
        if let Some(topic) = item.get("topic") {
            if let Some(label) = topic.get("label").and_then(Value::as_str) {
                topic_labels.push(label.to_owned());
            }
            if let Some(slug) = topic.get("slug").and_then(Value::as_str) {
                topic_slugs.push(slug.to_owned());
            }
        }
    }

    let tech_stack = row
        .get("tech_stack")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();

    Ok(json!({
        "id": id,
        "author_id": author_id,
        "author_username": author.get("username").and_then(Value::as_str).unwrap_or("developer"),
        "author_display_name": author.get("display_name").and_then(Value::as_str).unwrap_or("Developer"),
        "author_avatar_url": author.get("avatar_url").and_then(Value::as_str),
        "format": row.get("post_format").and_then(Value::as_str).unwrap_or("post"),
        "post_type": row.get("post_type").and_then(Value::as_str).unwrap_or("project_showcase"),
        "title": row.get("title"),
        "caption": row.get("body").and_then(Value::as_str).unwrap_or(""),
        "media": media,
        "likes_count": number(&row, "likes_count"),
        "comments_count": number(&row, "comments_count"),
        "reposts_count": number(&row, "reposts_count"),
        "views_count": number(&row, "views_count"),
        "is_liked": liked_ids.contains(&id),
        "is_saved": saved_ids.contains(&id),
        "is_reposted": reposted_ids.contains(&id),
        "is_following": author_id == user.user_id || following_ids.iter().any(|value| value == &author_id),
        "created_at": row.get("created_at"),
        "repository_url": row.get("repository_url"),
        "project_url": row.get("project_url"),
        "tech_stack": tech_stack,
        "topics": topic_labels,
        "topic_slugs": topic_slugs
    }))
}

async fn fetch_stories(state: &AppState, user: &UserContext) -> EngineResult<Vec<Value>> {
    let params = vec![
        (
            "select".to_owned(),
            "id,author_id,storage_path,media_type,caption,created_at,expires_at,author:profiles!stories_author_id_fkey(id,username,display_name,avatar_url)".to_owned(),
        ),
        ("expires_at".to_owned(), format!("gt.{}", Utc::now().to_rfc3339())),
        ("order".to_owned(), "created_at.desc".to_owned()),
        ("limit".to_owned(), "100".to_owned()),
    ];
    let rows = get_rows(state, user, "stories", &params).await?;
    if rows.is_empty() {
        return Ok(Vec::new());
    }

    let ids = rows
        .iter()
        .filter_map(|row| row.get("id").and_then(Value::as_str))
        .map(str::to_owned)
        .collect::<Vec<_>>();
    let filter = format!("in.({})", ids.join(","));
    let viewed_rows = get_rows(
        state,
        user,
        "story_views",
        &[
            ("select".to_owned(), "story_id".to_owned()),
            ("viewer_id".to_owned(), format!("eq.{}", user.user_id)),
            ("story_id".to_owned(), filter),
        ],
    )
    .await?;
    let viewed_ids = viewed_rows
        .iter()
        .filter_map(|row| row.get("story_id").and_then(Value::as_str))
        .map(str::to_owned)
        .collect::<HashSet<_>>();
    let viewed_ids_ref = &viewed_ids;

    let mut items = stream::iter(rows.into_iter().map(|row| {
        let viewed_ids = viewed_ids_ref;
        async move {
        let author = row.get("author").filter(|value| value.is_object()).cloned().unwrap_or_else(|| json!({}));
        let media_url = sign_storage_object(
            state,
            user,
            MEDIA_BUCKET,
            &string(&row, "storage_path"),
        )
        .await?;
        Ok::<Value, EngineError>(json!({
            "id": string(&row, "id"),
            "author_id": string(&row, "author_id"),
            "author_username": author.get("username").and_then(Value::as_str).unwrap_or("developer"),
            "author_display_name": author.get("display_name").and_then(Value::as_str).unwrap_or("Developer"),
            "author_avatar_url": author.get("avatar_url").and_then(Value::as_str),
            "media_type": row.get("media_type").and_then(Value::as_str).unwrap_or("image"),
            "media_url": media_url,
            "caption": row.get("caption").and_then(Value::as_str).unwrap_or(""),
            "created_at": row.get("created_at"),
            "expires_at": row.get("expires_at"),
            "is_viewed": viewed_ids.contains(&string(&row, "id"))
        }))
        }
    }))
    .buffer_unordered(8)
    .try_collect::<Vec<_>>()
    .await?;
    items.sort_by(|left, right| created_at(left).cmp(&created_at(right)));
    Ok(items)
}

async fn find_creators(
    state: &AppState,
    user: &UserContext,
    query: &str,
) -> EngineResult<Vec<Value>> {
    let normalized = query
        .trim()
        .chars()
        .filter(|character| character.is_alphanumeric() || "_-. ".contains(*character))
        .take(64)
        .collect::<String>();
    if normalized.is_empty() {
        return Ok(Vec::new());
    }

    let pattern = format!("ilike.*{}*", normalized);
    let rows = get_rows(
        state,
        user,
        "profiles",
        &[
            (
                "select".to_owned(),
                "id,username,display_name,bio,avatar_url,is_private".to_owned(),
            ),
            ("username".to_owned(), pattern),
            ("id".to_owned(), format!("neq.{}", user.user_id)),
            ("order".to_owned(), "username.asc".to_owned()),
            ("limit".to_owned(), "30".to_owned()),
        ],
    )
    .await?;
    if rows.is_empty() {
        return Ok(Vec::new());
    }

    let ids = rows
        .iter()
        .filter_map(|row| row.get("id").and_then(Value::as_str))
        .map(str::to_owned)
        .collect::<Vec<_>>();
    let following = get_rows(
        state,
        user,
        "follows",
        &[
            ("select".to_owned(), "following_id".to_owned()),
            ("follower_id".to_owned(), format!("eq.{}", user.user_id)),
            ("status".to_owned(), "eq.accepted".to_owned()),
            ("following_id".to_owned(), format!("in.({})", ids.join(","))),
        ],
    )
    .await?;
    let following_ids = following
        .iter()
        .filter_map(|row| row.get("following_id").and_then(Value::as_str))
        .collect::<HashSet<_>>();

    Ok(rows
        .into_iter()
        .map(|row| {
            let id = string(&row, "id");
            json!({
                "id": id,
                "username": row.get("username").and_then(Value::as_str).unwrap_or("developer"),
                "display_name": row.get("display_name").and_then(Value::as_str).unwrap_or("Developer"),
                "bio": row.get("bio").and_then(Value::as_str).unwrap_or(""),
                "avatar_url": row.get("avatar_url"),
                "is_private": row.get("is_private").and_then(Value::as_bool).unwrap_or(false),
                "is_following": following_ids.contains(id.as_str())
            })
        })
        .collect())
}

async fn fetch_following_ids(state: &AppState, user: &UserContext) -> EngineResult<Vec<String>> {
    let rows = get_rows(
        state,
        user,
        "follows",
        &[
            ("select".to_owned(), "following_id".to_owned()),
            ("follower_id".to_owned(), format!("eq.{}", user.user_id)),
            ("status".to_owned(), "eq.accepted".to_owned()),
            ("limit".to_owned(), "500".to_owned()),
        ],
    )
    .await?;
    Ok(rows
        .iter()
        .filter_map(|row| row.get("following_id").and_then(Value::as_str))
        .map(str::to_owned)
        .collect())
}

async fn fetch_user_post_ids(
    state: &AppState,
    user: &UserContext,
    table: &str,
    column: &str,
    post_filter: &str,
) -> EngineResult<HashSet<String>> {
    let rows = get_rows(
        state,
        user,
        table,
        &[
            ("select".to_owned(), column.to_owned()),
            ("user_id".to_owned(), format!("eq.{}", user.user_id)),
            (column.to_owned(), post_filter.to_owned()),
        ],
    )
    .await?;
    Ok(rows
        .iter()
        .filter_map(|row| row.get(column).and_then(Value::as_str))
        .map(str::to_owned)
        .collect())
}

async fn fetch_followed_topic_slugs(
    state: &AppState,
    user: &UserContext,
) -> EngineResult<HashSet<String>> {
    let follows = get_rows(
        state,
        user,
        "user_topic_follows",
        &[
            ("select".to_owned(), "topic_id".to_owned()),
            ("user_id".to_owned(), format!("eq.{}", user.user_id)),
        ],
    )
    .await?;
    let topic_ids = follows
        .iter()
        .filter_map(|row| row.get("topic_id").and_then(Value::as_str))
        .map(str::to_owned)
        .collect::<Vec<_>>();
    if topic_ids.is_empty() {
        return Ok(HashSet::new());
    }

    let topics = get_rows(
        state,
        user,
        "creator_topics",
        &[
            ("select".to_owned(), "slug".to_owned()),
            ("id".to_owned(), format!("in.({})", topic_ids.join(","))),
        ],
    )
    .await?;
    Ok(topics
        .iter()
        .filter_map(|row| row.get("slug").and_then(Value::as_str))
        .map(str::to_owned)
        .collect())
}

async fn fetch_feed_preferences(state: &AppState, user: &UserContext) -> EngineResult<String> {
    let rows = get_rows(
        state,
        user,
        "feed_experiment_assignments",
        &[
            ("select".to_owned(), "variant".to_owned()),
            ("user_id".to_owned(), format!("eq.{}", user.user_id)),
            ("limit".to_owned(), "1".to_owned()),
        ],
    )
    .await?;
    Ok(rows
        .first()
        .and_then(|row| row.get("variant"))
        .and_then(Value::as_str)
        .unwrap_or("balanced_v1")
        .to_owned())
}

async fn record_feed_delivery(
    state: &AppState,
    user: &UserContext,
    posts: &[Value],
    mode: &str,
    ranking_variant: &str,
    scores: &HashMap<String, f64>,
) {
    if posts.is_empty() || mode == "reels" {
        return;
    }
    let rows = posts
        .iter()
        .take(100)
        .enumerate()
        .map(|(index, post)| {
            let id = string(post, "id");
            json!({
                "user_id": user.user_id.clone(),
                "post_id": id,
                "feed_mode": if mode == "for_you" { "recommended" } else { mode },
                "ranking_variant": ranking_variant,
                "position": index + 1,
                "ranking_score": scores.get(&id).copied().unwrap_or_default()
            })
        })
        .collect::<Vec<_>>();
    let params = vec![(
        "on_conflict".to_owned(),
        "user_id,post_id,feed_mode,ranking_variant,delivered_on".to_owned(),
    )];
    if let Err(error) = post_rows(
        state,
        user,
        "feed_delivery_events",
        &params,
        &json!(rows),
        "resolution=ignore-duplicates,return=minimal",
    )
    .await
    {
        tracing::warn!(%error, "Feed delivery telemetry write was skipped");
    }
}

fn string(value: &Value, key: &str) -> String {
    value
        .get(key)
        .and_then(Value::as_str)
        .unwrap_or_default()
        .to_owned()
}

fn number(value: &Value, key: &str) -> u64 {
    value.get(key).and_then(Value::as_u64).unwrap_or_default()
}

fn created_at(value: &Value) -> chrono::DateTime<Utc> {
    value
        .get("created_at")
        .and_then(Value::as_str)
        .and_then(|date| chrono::DateTime::parse_from_rfc3339(date).ok())
        .map(|date| date.with_timezone(&Utc))
        .unwrap_or(chrono::DateTime::<Utc>::MIN_UTC)
}

fn is_uuid_like(value: &str) -> bool {
    value.len() == 36
        && value.chars().enumerate().all(|(index, character)| {
            if [8, 13, 18, 23].contains(&index) {
                character == '-'
            } else {
                character.is_ascii_hexdigit()
            }
        })
}

#[derive(Debug, Deserialize)]
pub struct PublishPostRequest {
    pub post_type: String,
    pub format: String,
    pub caption: String,
    pub title: Option<String>,
    pub repository_url: Option<String>,
    pub project_url: Option<String>,
    #[serde(default)]
    pub tech_stack: Vec<String>,
    #[serde(default)]
    pub topic_slugs: Vec<String>,
    #[serde(default = "default_visibility")]
    pub visibility: String,
    #[serde(default)]
    pub media: Vec<PublishMediaInput>,
}

#[derive(Debug, Deserialize)]
pub struct PublishMediaInput {
    pub storage_path: String,
    pub media_type: String,
    pub thumbnail_path: Option<String>,
    pub width: Option<i64>,
    pub height: Option<i64>,
    pub duration_seconds: Option<f64>,
    pub alt_text: Option<String>,
    pub transcript: Option<String>,
    #[serde(default)]
    pub caption_tracks: Value,
    #[serde(default)]
    pub sort_order: i64,
}

fn default_visibility() -> String {
    "public".to_owned()
}

#[derive(Debug, Deserialize)]
pub struct PublishStoryRequest {
    pub storage_path: String,
    pub media_type: String,
    #[serde(default)]
    pub caption: String,
}

#[derive(Debug, Deserialize)]
pub struct CommentRequest {
    pub body: String,
}

pub async fn publish_post(
    State(state): State<std::sync::Arc<AppState>>,
    headers: HeaderMap,
    Json(request): Json<PublishPostRequest>,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    let post_id = create_post(&state, &user, request).await?;
    Ok(Json(json!({"id": post_id, "engine": "rust"})))
}

async fn create_post(
    state: &AppState,
    user: &UserContext,
    request: PublishPostRequest,
) -> EngineResult<String> {
    let caption = request.caption.trim();
    if caption.is_empty() || caption.chars().count() > 3000 {
        return Err(EngineError::BadRequest(
            "Posts must contain 1–3000 characters.".to_owned(),
        ));
    }
    if request.post_type.trim().is_empty() || request.post_type.len() > 64 {
        return Err(EngineError::BadRequest("Invalid post type.".to_owned()));
    }
    if !matches!(request.format.as_str(), "post" | "reel") {
        return Err(EngineError::BadRequest(
            "Format must be post or reel.".to_owned(),
        ));
    }
    if !matches!(request.visibility.as_str(), "public" | "followers") {
        return Err(EngineError::BadRequest(
            "Visibility must be public or followers.".to_owned(),
        ));
    }
    if request.media.len() > 10 {
        return Err(EngineError::BadRequest(
            "A post can contain at most 10 media items.".to_owned(),
        ));
    }
    if request.topic_slugs.len() > 5 {
        return Err(EngineError::BadRequest(
            "Choose up to five topics.".to_owned(),
        ));
    }
    if request.tech_stack.len() > 8
        || request
            .tech_stack
            .iter()
            .any(|item| item.trim().is_empty() || item.chars().count() > 32)
    {
        return Err(EngineError::BadRequest(
            "Choose up to eight valid technology tags.".to_owned(),
        ));
    }
    if request.topic_slugs.iter().any(|slug| {
        slug.is_empty()
            || !slug.chars().all(|character| {
                character.is_ascii_lowercase()
                    || character.is_ascii_digit()
                    || character == '-'
                    || character == '_'
            })
    }) {
        return Err(EngineError::BadRequest(
            "One or more topic identifiers are invalid.".to_owned(),
        ));
    }
    let unique_topics = request.topic_slugs.iter().collect::<HashSet<_>>();
    if unique_topics.len() != request.topic_slugs.len() {
        return Err(EngineError::BadRequest("Topics must be unique.".to_owned()));
    }
    if request.format == "reel"
        && (request.media.len() != 1 || request.media[0].media_type != "video")
    {
        return Err(EngineError::BadRequest(
            "A Reel must contain exactly one video.".to_owned(),
        ));
    }
    if request.format == "post"
        && request
            .media
            .iter()
            .any(|media| media.media_type == "video")
    {
        return Err(EngineError::BadRequest(
            "Video files must be published as Reels.".to_owned(),
        ));
    }

    let expected_folder = if request.format == "reel" {
        "reels"
    } else {
        "posts"
    };
    let mut media_rows = Vec::with_capacity(request.media.len());
    for media in &request.media {
        if !matches!(media.media_type.as_str(), "image" | "video") {
            return Err(EngineError::BadRequest("Invalid media type.".to_owned()));
        }
        if !valid_user_media_path(&user.user_id, &media.storage_path, expected_folder) {
            return Err(EngineError::BadRequest(
                "Media path does not belong to the authenticated account.".to_owned(),
            ));
        }
        if let Some(path) = media.thumbnail_path.as_deref() {
            if !valid_user_media_path(&user.user_id, path, "post-covers") {
                return Err(EngineError::BadRequest(
                    "Cover path does not belong to the authenticated account.".to_owned(),
                ));
            }
        }
        media_rows.push(json!({
            "storage_path": media.storage_path,
            "media_type": media.media_type,
            "thumbnail_path": media.thumbnail_path,
            "width": media.width,
            "height": media.height,
            "duration_seconds": media.duration_seconds,
            "alt_text": media.alt_text,
            "transcript": media.transcript,
            "caption_tracks": media.caption_tracks,
            "sort_order": media.sort_order
        }));
    }

    let inserted = insert_rows(
        state,
        user,
        "posts",
        &[],
        &json!({
            "author_id": user.user_id,
            "post_type": request.post_type.trim(),
            "post_format": request.format,
            "title": request.title.as_deref().map(str::trim).filter(|value| !value.is_empty()),
            "body": caption,
            "repository_url": request.repository_url,
            "project_url": request.project_url,
            "tech_stack": request.tech_stack,
            "visibility": request.visibility
        }),
    )
    .await?;
    let post_id = inserted
        .first()
        .and_then(|row| row.get("id"))
        .and_then(Value::as_str)
        .ok_or(EngineError::Upstream)?
        .to_owned();

    let result = async {
        if !media_rows.is_empty() {
            let media_rows = media_rows
                .into_iter()
                .map(|mut media| {
                    media["post_id"] = json!(post_id);
                    media
                })
                .collect::<Vec<_>>();
            post_rows(
                state,
                user,
                "post_media",
                &[],
                &Value::Array(media_rows),
                "return=minimal",
            )
            .await?;
        }

        if !request.topic_slugs.is_empty() {
            let topic_filter = format!(
                "in.({})",
                request
                    .topic_slugs
                    .iter()
                    .map(|slug| quote_filter_value(slug))
                    .collect::<Vec<_>>()
                    .join(",")
            );
            let topics = get_rows(
                state,
                user,
                "creator_topics",
                &[
                    ("select".to_owned(), "id,slug".to_owned()),
                    ("slug".to_owned(), topic_filter),
                    ("is_active".to_owned(), "eq.true".to_owned()),
                ],
            )
            .await?;
            if topics.len() != request.topic_slugs.len() {
                return Err(EngineError::BadRequest(
                    "One or more selected topics are unavailable.".to_owned(),
                ));
            }
            let topic_rows = topics
                .iter()
                .filter_map(|topic| topic.get("id").and_then(Value::as_str))
                .map(|topic_id| json!({"post_id": post_id, "topic_id": topic_id}))
                .collect::<Vec<_>>();
            post_rows(
                state,
                user,
                "post_topic_tags",
                &[],
                &Value::Array(topic_rows),
                "return=minimal",
            )
            .await?;
        }
        Ok::<(), EngineError>(())
    }
    .await;

    if let Err(error) = result {
        if let Err(cleanup_error) = delete_rows(
            state,
            user,
            "posts",
            &[("id".to_owned(), format!("eq.{post_id}"))],
        )
        .await
        {
            tracing::error!(%cleanup_error, post_id, "Could not roll back a partially published post");
        }
        return Err(error);
    }
    Ok(post_id)
}

pub async fn publish_story(
    State(state): State<std::sync::Arc<AppState>>,
    headers: HeaderMap,
    Json(request): Json<PublishStoryRequest>,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    if !valid_user_media_path(&user.user_id, &request.storage_path, "stories") {
        return Err(EngineError::BadRequest(
            "Story media path does not belong to the authenticated account.".to_owned(),
        ));
    }
    if !matches!(request.media_type.as_str(), "image" | "video") {
        return Err(EngineError::BadRequest(
            "Invalid story media type.".to_owned(),
        ));
    }
    if request.caption.chars().count() > 280 {
        return Err(EngineError::BadRequest(
            "Story captions can contain at most 280 characters.".to_owned(),
        ));
    }
    insert_rows(
        &state,
        &user,
        "stories",
        &[],
        &json!({
            "author_id": user.user_id,
            "storage_path": request.storage_path,
            "media_type": request.media_type,
            "caption": request.caption.trim()
        }),
    )
    .await?;
    Ok(Json(json!({"ok": true, "engine": "rust"})))
}

pub async fn mark_story_viewed(
    State(state): State<std::sync::Arc<AppState>>,
    Path(story_id): Path<String>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    if !is_uuid_like(&story_id) {
        return Err(EngineError::BadRequest("Invalid Story id.".to_owned()));
    }
    post_rows(
        &state,
        &user,
        "story_views",
        &[("on_conflict".to_owned(), "story_id,viewer_id".to_owned())],
        &json!({"story_id": story_id, "viewer_id": user.user_id}),
        "resolution=ignore-duplicates,return=minimal",
    )
    .await?;
    Ok(Json(json!({"ok": true, "engine": "rust"})))
}

pub async fn set_post_reaction(
    State(state): State<std::sync::Arc<AppState>>,
    Path((post_id, reaction)): Path<(String, String)>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    if !is_uuid_like(&post_id) {
        return Err(EngineError::BadRequest("Invalid post id.".to_owned()));
    }
    let table = match reaction.as_str() {
        "like" => "post_likes",
        "save" => "post_saves",
        "repost" => "post_reposts",
        _ => {
            return Err(EngineError::BadRequest(
                "Unsupported post action.".to_owned(),
            ));
        }
    };
    post_rows(
        &state,
        &user,
        table,
        &[("on_conflict".to_owned(), "post_id,user_id".to_owned())],
        &json!({"post_id": post_id, "user_id": user.user_id}),
        "resolution=ignore-duplicates,return=minimal",
    )
    .await?;
    Ok(Json(json!({"ok": true, "engine": "rust"})))
}

pub async fn unset_post_reaction(
    State(state): State<std::sync::Arc<AppState>>,
    Path((post_id, reaction)): Path<(String, String)>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    if !is_uuid_like(&post_id) {
        return Err(EngineError::BadRequest("Invalid post id.".to_owned()));
    }
    let (table, column) = match reaction.as_str() {
        "like" => ("post_likes", "user_id"),
        "save" => ("post_saves", "user_id"),
        "repost" => ("post_reposts", "user_id"),
        _ => {
            return Err(EngineError::BadRequest(
                "Unsupported post action.".to_owned(),
            ));
        }
    };
    delete_rows(
        &state,
        &user,
        table,
        &[
            ("post_id".to_owned(), format!("eq.{post_id}")),
            (column.to_owned(), format!("eq.{}", user.user_id)),
        ],
    )
    .await?;
    Ok(Json(json!({"ok": true, "engine": "rust"})))
}

pub async fn post_comments(
    State(state): State<std::sync::Arc<AppState>>,
    Path(post_id): Path<String>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    if !is_uuid_like(&post_id) {
        return Err(EngineError::BadRequest("Invalid post id.".to_owned()));
    }
    let rows = get_rows(
        &state,
        &user,
        "post_comments",
        &[
            ("select".to_owned(), "id,post_id,author_id,body,created_at,author:profiles!post_comments_author_id_fkey(id,username,display_name,avatar_url)".to_owned()),
            ("post_id".to_owned(), format!("eq.{post_id}")),
            ("order".to_owned(), "created_at.asc".to_owned()),
            ("limit".to_owned(), "100".to_owned()),
        ],
    )
    .await?;
    Ok(Json(json!({"items": rows, "engine": "rust"})))
}

pub async fn add_post_comment(
    State(state): State<std::sync::Arc<AppState>>,
    Path(post_id): Path<String>,
    headers: HeaderMap,
    Json(request): Json<CommentRequest>,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    let body = request.body.trim();
    if !is_uuid_like(&post_id) {
        return Err(EngineError::BadRequest("Invalid post id.".to_owned()));
    }
    if body.is_empty() || body.chars().count() > 1000 {
        return Err(EngineError::BadRequest(
            "Comments must contain 1–1000 characters.".to_owned(),
        ));
    }
    insert_rows(
        &state,
        &user,
        "post_comments",
        &[],
        &json!({"post_id": post_id, "author_id": user.user_id, "body": body}),
    )
    .await?;
    Ok(Json(json!({"ok": true, "engine": "rust"})))
}

fn valid_user_media_path(user_id: &str, path: &str, folder: &str) -> bool {
    let normalized = path.trim().trim_start_matches('/');
    let expected = format!("{user_id}/{folder}/");
    normalized.starts_with(&expected)
        && normalized.len() > expected.len()
        && !normalized
            .split('/')
            .any(|part| part.is_empty() || part == "." || part == "..")
}

fn quote_filter_value(value: &str) -> String {
    value.replace('\\', "\\\\").replace('"', "\\\"")
}

#[derive(Debug, Deserialize)]
pub struct FeedPreferenceRequest {
    pub default_feed_mode: String,
}

pub async fn feed_preferences(
    State(state): State<std::sync::Arc<AppState>>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    let rows = get_rows(
        &state,
        &user,
        "feed_experiment_assignments",
        &[
            ("select".to_owned(), "default_feed_mode,variant".to_owned()),
            ("user_id".to_owned(), format!("eq.{}", user.user_id)),
            ("limit".to_owned(), "1".to_owned()),
        ],
    )
    .await?;
    let row = rows.first();
    Ok(Json(json!({
        "default_feed_mode": row.and_then(|value| value.get("default_feed_mode")).and_then(Value::as_str).unwrap_or("recommended"),
        "experiment_variant": row.and_then(|value| value.get("variant")).and_then(Value::as_str).unwrap_or("balanced_v1"),
        "engine": "rust"
    })))
}

pub async fn update_feed_preferences(
    State(state): State<std::sync::Arc<AppState>>,
    headers: HeaderMap,
    Json(request): Json<FeedPreferenceRequest>,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    if !matches!(
        request.default_feed_mode.as_str(),
        "recommended" | "latest" | "following"
    ) {
        return Err(EngineError::BadRequest(
            "Feed mode must be recommended, latest or following.".to_owned(),
        ));
    }
    patch_rows(
        &state,
        &user,
        "feed_experiment_assignments",
        &[("user_id".to_owned(), format!("eq.{}", user.user_id))],
        &json!({"default_feed_mode": request.default_feed_mode}),
    )
    .await?;
    Ok(Json(json!({"ok": true, "engine": "rust"})))
}

pub async fn mark_not_interested(
    State(state): State<std::sync::Arc<AppState>>,
    Path(post_id): Path<String>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    if !is_uuid_like(&post_id) {
        return Err(EngineError::BadRequest("Invalid post id.".to_owned()));
    }
    post_rows(
        &state,
        &user,
        "user_post_feedback",
        &[("on_conflict".to_owned(), "user_id,post_id".to_owned())],
        &json!({
            "user_id": user.user_id,
            "post_id": post_id,
            "feedback": "not_interested"
        }),
        "resolution=merge-duplicates,return=minimal",
    )
    .await?;
    Ok(Json(json!({"ok": true, "engine": "rust"})))
}

pub async fn follow_topic(
    State(state): State<std::sync::Arc<AppState>>,
    Path(topic_id): Path<String>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    set_topic_follow(&state, &user, &topic_id, true).await
}

pub async fn unfollow_topic(
    State(state): State<std::sync::Arc<AppState>>,
    Path(topic_id): Path<String>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    set_topic_follow(&state, &user, &topic_id, false).await
}

async fn set_topic_follow(
    state: &AppState,
    user: &UserContext,
    topic_id: &str,
    active: bool,
) -> EngineResult<Json<Value>> {
    if !is_uuid_like(topic_id) {
        return Err(EngineError::BadRequest("Invalid topic id.".to_owned()));
    }
    if active {
        post_rows(
            state,
            user,
            "user_topic_follows",
            &[("on_conflict".to_owned(), "user_id,topic_id".to_owned())],
            &json!({"user_id": user.user_id, "topic_id": topic_id}),
            "resolution=ignore-duplicates,return=minimal",
        )
        .await?;
    } else {
        delete_rows(
            state,
            user,
            "user_topic_follows",
            &[
                ("user_id".to_owned(), format!("eq.{}", user.user_id)),
                ("topic_id".to_owned(), format!("eq.{topic_id}")),
            ],
        )
        .await?;
    }
    Ok(Json(json!({"ok": true, "engine": "rust"})))
}

pub async fn toggle_follow(
    State(state): State<std::sync::Arc<AppState>>,
    Path(profile_id): Path<String>,
    headers: HeaderMap,
) -> EngineResult<Json<Value>> {
    let user = authenticate(&state, &headers).await?;
    if !is_uuid_like(&profile_id) {
        return Err(EngineError::BadRequest("Invalid creator id.".to_owned()));
    }
    if profile_id == user.user_id {
        return Ok(Json(json!({"state": "self", "engine": "rust"})));
    }

    let existing = get_rows(
        &state,
        &user,
        "follows",
        &[
            ("select".to_owned(), "status".to_owned()),
            ("follower_id".to_owned(), format!("eq.{}", user.user_id)),
            ("following_id".to_owned(), format!("eq.{profile_id}")),
            ("limit".to_owned(), "1".to_owned()),
        ],
    )
    .await?;
    if !existing.is_empty() {
        delete_rows(
            &state,
            &user,
            "follows",
            &[
                ("follower_id".to_owned(), format!("eq.{}", user.user_id)),
                ("following_id".to_owned(), format!("eq.{profile_id}")),
            ],
        )
        .await?;
        return Ok(Json(json!({"state": "none", "engine": "rust"})));
    }

    let profile = get_rows(
        &state,
        &user,
        "profiles",
        &[
            ("select".to_owned(), "id,is_private".to_owned()),
            ("id".to_owned(), format!("eq.{profile_id}")),
            ("limit".to_owned(), "1".to_owned()),
        ],
    )
    .await?;
    let profile = profile
        .first()
        .ok_or_else(|| EngineError::BadRequest("Creator not found.".to_owned()))?;
    let status = if profile
        .get("is_private")
        .and_then(Value::as_bool)
        .unwrap_or(false)
    {
        "pending"
    } else {
        "accepted"
    };
    insert_rows(
        &state,
        &user,
        "follows",
        &[],
        &json!({
            "follower_id": user.user_id,
            "following_id": profile_id,
            "status": status
        }),
    )
    .await?;
    Ok(Json(json!({"state": status, "engine": "rust"})))
}
