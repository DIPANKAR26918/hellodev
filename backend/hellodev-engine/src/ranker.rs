use std::collections::{HashMap, HashSet};

use chrono::{DateTime, Utc};
use serde_json::Value;

pub fn rank_posts(
    posts: Vec<Value>,
    followed_topic_slugs: &HashSet<String>,
    now: DateTime<Utc>,
    limit: usize,
) -> (Vec<Value>, HashMap<String, f64>) {
    let mut unique = Vec::with_capacity(posts.len());
    let mut seen = HashSet::with_capacity(posts.len());
    for post in posts {
        let id = post.get("id").and_then(Value::as_str).unwrap_or_default();
        if !id.is_empty() && seen.insert(id.to_owned()) {
            unique.push(post);
        }
    }

    let mut scores = HashMap::with_capacity(unique.len());
    for post in &unique {
        let id = post.get("id").and_then(Value::as_str).unwrap_or_default();
        let created_at = post
            .get("created_at")
            .and_then(Value::as_str)
            .and_then(|value| DateTime::parse_from_rfc3339(value).ok())
            .map(|value| value.with_timezone(&Utc))
            .unwrap_or(now);
        let age_hours = (now - created_at).num_minutes().max(0) as f64 / 60.0;
        let freshness = (42.0 - (age_hours * 0.35)).max(0.0);

        let topic_matches = post
            .get("topic_slugs")
            .and_then(Value::as_array)
            .map(|slugs| {
                slugs
                    .iter()
                    .filter_map(Value::as_str)
                    .filter(|slug| followed_topic_slugs.contains(*slug))
                    .count()
            })
            .unwrap_or_default();
        let topic_affinity = ((topic_matches as f64) * 15.0).min(30.0);
        let followed_creator = if post
            .get("is_following")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        {
            10.0
        } else {
            0.0
        };
        let likes = number(post, "likes_count");
        let comments = number(post, "comments_count");
        let reposts = number(post, "reposts_count");
        let engagement = likes + (comments * 2) + (reposts * 2);
        let engagement_signal = ((1.0 + engagement as f64).ln() * 4.5).min(18.0);

        scores.insert(
            id.to_owned(),
            freshness + topic_affinity + followed_creator + engagement_signal,
        );
    }

    let mut author_counts: HashMap<String, usize> = HashMap::new();
    let mut selected = Vec::with_capacity(limit.min(unique.len()));
    let mut remaining = unique;

    while !remaining.is_empty() && selected.len() < limit {
        remaining.sort_by(|left, right| {
            let left_id = left.get("id").and_then(Value::as_str).unwrap_or_default();
            let right_id = right.get("id").and_then(Value::as_str).unwrap_or_default();
            let left_author = left
                .get("author_id")
                .and_then(Value::as_str)
                .unwrap_or_default();
            let right_author = right
                .get("author_id")
                .and_then(Value::as_str)
                .unwrap_or_default();
            let left_score = scores.get(left_id).copied().unwrap_or_default()
                - (*author_counts.get(left_author).unwrap_or(&0) as f64 * 14.0);
            let right_score = scores.get(right_id).copied().unwrap_or_default()
                - (*author_counts.get(right_author).unwrap_or(&0) as f64 * 14.0);
            right_score
                .total_cmp(&left_score)
                .then_with(|| created_at(right).cmp(&created_at(left)))
                .then_with(|| left_id.cmp(right_id))
        });

        let next = remaining.remove(0);
        let author = next
            .get("author_id")
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_owned();
        *author_counts.entry(author).or_default() += 1;
        selected.push(next);
    }

    (selected, scores)
}

fn number(value: &Value, key: &str) -> u64 {
    value.get(key).and_then(Value::as_u64).unwrap_or_default()
}

fn created_at(value: &Value) -> DateTime<Utc> {
    value
        .get("created_at")
        .and_then(Value::as_str)
        .and_then(|value| DateTime::parse_from_rfc3339(value).ok())
        .map(|value| value.with_timezone(&Utc))
        .unwrap_or(DateTime::<Utc>::MIN_UTC)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn post(id: &str, author: &str, created_at: &str, likes: u64, topics: &[&str]) -> Value {
        json!({
            "id": id,
            "author_id": author,
            "created_at": created_at,
            "likes_count": likes,
            "comments_count": 0,
            "reposts_count": 0,
            "is_following": false,
            "topic_slugs": topics
        })
    }

    #[test]
    fn fresh_posts_beat_old_high_engagement_posts() {
        let now = DateTime::parse_from_rfc3339("2026-12-18T12:00:00Z")
            .unwrap()
            .with_timezone(&Utc);
        let (ranked, _) = rank_posts(
            vec![
                post("old", "alice", "2026-12-10T12:00:00Z", 5000, &[]),
                post("fresh", "bob", "2026-12-18T11:55:00Z", 0, &[]),
            ],
            &HashSet::new(),
            now,
            30,
        );
        assert_eq!(
            ranked.first().and_then(|value| value["id"].as_str()),
            Some("fresh")
        );
    }

    #[test]
    fn followed_topics_raise_relevance() {
        let now = DateTime::parse_from_rfc3339("2026-12-18T12:00:00Z")
            .unwrap()
            .with_timezone(&Utc);
        let (ranked, scores) = rank_posts(
            vec![
                post("general", "alice", "2026-12-18T11:00:00Z", 0, &[]),
                post(
                    "flutter",
                    "bob",
                    "2026-12-18T11:00:00Z",
                    0,
                    &["flutter-dart"],
                ),
            ],
            &HashSet::from(["flutter-dart".to_owned()]),
            now,
            30,
        );
        assert_eq!(
            ranked.first().and_then(|value| value["id"].as_str()),
            Some("flutter")
        );
        assert!(scores["flutter"] > scores["general"]);
    }

    #[test]
    fn author_penalty_diversifies_the_feed_and_limit_is_respected() {
        let now = DateTime::parse_from_rfc3339("2026-12-18T12:00:00Z")
            .unwrap()
            .with_timezone(&Utc);
        let duplicate = post("same", "alice", "2026-12-18T12:00:00Z", 0, &[]);
        let (ranked, scores) = rank_posts(
            vec![
                duplicate.clone(),
                duplicate,
                post("alice-2", "alice", "2026-12-18T12:00:00Z", 0, &[]),
                post("bob-1", "bob", "2026-12-18T12:00:00Z", 0, &[]),
            ],
            &HashSet::new(),
            now,
            2,
        );
        assert_eq!(ranked.len(), 2);
        assert_ne!(ranked[0]["author_id"], ranked[1]["author_id"]);
        assert_eq!(scores.len(), 3);
    }
}
