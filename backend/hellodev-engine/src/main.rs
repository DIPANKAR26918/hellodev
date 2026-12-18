mod config;
mod error;
mod ranker;
mod social;
mod supabase;

use std::{net::SocketAddr, sync::Arc, time::Duration};

use axum::{
    Json, Router,
    extract::DefaultBodyLimit,
    http::{HeaderValue, Method, header},
    routing::{get, post},
};
use serde_json::json;
use tower_http::{cors::CorsLayer, trace::TraceLayer};

use config::{AppConfig, AppState};
use social::{feed, search_creators, stories};

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let _ = dotenvy::dotenv();

    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "hellodev_engine=info,tower_http=warn".into()),
        )
        .init();

    let config = AppConfig::from_env()?;
    let http = reqwest::Client::builder()
        .connect_timeout(Duration::from_secs(5))
        .timeout(Duration::from_secs(20))
        .pool_idle_timeout(Duration::from_secs(90))
        .build()?;

    let allowed_origins = config
        .cors_allowed_origins
        .iter()
        .map(|origin| HeaderValue::from_str(origin))
        .collect::<Result<Vec<_>, _>>()?;

    let cors = CorsLayer::new()
        .allow_origin(allowed_origins)
        .allow_methods([
            Method::GET,
            Method::POST,
            Method::PATCH,
            Method::DELETE,
            Method::OPTIONS,
        ])
        .allow_headers([header::AUTHORIZATION, header::CONTENT_TYPE, header::ACCEPT])
        .max_age(Duration::from_secs(600));

    let state = Arc::new(AppState { config, http });
    let app = Router::new()
        .route(
            "/health",
            get(|| async { Json(json!({"ok": true, "service": "hellodev-engine"})) }),
        )
        .route("/v1/feed", post(feed))
        .route(
            "/v1/feed/preferences",
            get(social::feed_preferences).patch(social::update_feed_preferences),
        )
        .route(
            "/v1/feed/feedback/{post_id}",
            post(social::mark_not_interested),
        )
        .route(
            "/v1/topics/{topic_id}/follow",
            post(social::follow_topic).delete(social::unfollow_topic),
        )
        .route(
            "/v1/profiles/{profile_id}/follow",
            post(social::toggle_follow),
        )
        .route("/v1/posts", post(social::publish_post))
        .route(
            "/v1/posts/{post_id}/comments",
            get(social::post_comments).post(social::add_post_comment),
        )
        .route(
            "/v1/posts/{post_id}/{reaction}",
            post(social::set_post_reaction).delete(social::unset_post_reaction),
        )
        .route("/v1/stories", get(stories).post(social::publish_story))
        .route(
            "/v1/stories/{story_id}/view",
            post(social::mark_story_viewed),
        )
        .route("/v1/search/creators", get(search_creators))
        .layer(DefaultBodyLimit::max(1024 * 1024))
        .layer(TraceLayer::new_for_http())
        .layer(cors)
        .with_state(state.clone());

    let address: SocketAddr = format!("0.0.0.0:{}", state.config.port).parse()?;
    let listener = tokio::net::TcpListener::bind(address).await?;
    tracing::info!(%address, "HelloDev Rust Engine listening");

    axum::serve(listener, app)
        .with_graceful_shutdown(async {
            let _ = tokio::signal::ctrl_c().await;
        })
        .await?;

    Ok(())
}
