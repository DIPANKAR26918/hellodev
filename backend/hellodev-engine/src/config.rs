use std::env;

use reqwest::Client;

#[derive(Clone)]
pub struct AppConfig {
    pub supabase_url: String,
    pub supabase_publishable_key: String,
    pub port: u16,
    pub cors_allowed_origins: Vec<String>,
}

pub struct AppState {
    pub config: AppConfig,
    pub http: Client,
}

impl AppConfig {
    pub fn from_env() -> Result<Self, Box<dyn std::error::Error>> {
        let supabase_url = required("SUPABASE_URL")?;
        let supabase_publishable_key = required("SUPABASE_PUBLISHABLE_KEY")?;

        let parsed = url::Url::parse(&supabase_url)?;
        if parsed.scheme() != "https"
            && !(parsed.scheme() == "http"
                && matches!(parsed.host_str(), Some("localhost" | "127.0.0.1" | "::1")))
        {
            return Err("SUPABASE_URL must use HTTPS outside local development".into());
        }
        if supabase_publishable_key.starts_with("sb_secret_")
            || supabase_publishable_key.contains("service_role")
        {
            return Err("The Rust Engine must use a Supabase publishable/anon key, never a secret or service-role key".into());
        }

        let cors_allowed_origins = env::var("CORS_ALLOWED_ORIGINS")
            .unwrap_or_else(|_| "http://localhost:3000,http://localhost:5173,http://localhost:8080,https://unrivaled-cuchufli-614fde.netlify.app".to_owned())
            .split(',')
            .map(str::trim)
            .filter(|origin| !origin.is_empty())
            .map(|origin| origin.trim_end_matches('/').to_owned())
            .collect::<Vec<_>>();
        if cors_allowed_origins.is_empty() {
            return Err("Set at least one CORS_ALLOWED_ORIGINS entry".into());
        }

        let port = env::var("PORT")
            .ok()
            .and_then(|value| value.parse::<u16>().ok())
            .unwrap_or(8080);

        Ok(Self {
            supabase_url: supabase_url.trim_end_matches('/').to_owned(),
            supabase_publishable_key,
            port,
            cors_allowed_origins,
        })
    }
}

fn required(name: &str) -> Result<String, Box<dyn std::error::Error>> {
    let value =
        env::var(name).map_err(|_| format!("Missing required environment variable {name}"))?;
    if value.trim().is_empty() {
        return Err(format!("{name} cannot be empty").into());
    }
    Ok(value)
}
