use axum::http::HeaderMap;
use serde_json::Value;
use url::Url;

use crate::{
    config::AppState,
    error::{EngineError, EngineResult},
};

#[derive(Clone)]
pub struct UserContext {
    pub user_id: String,
    pub access_token: String,
}

pub async fn authenticate(state: &AppState, headers: &HeaderMap) -> EngineResult<UserContext> {
    let token = headers
        .get(axum::http::header::AUTHORIZATION)
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.strip_prefix("Bearer "))
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .ok_or(EngineError::Unauthorized)?
        .to_owned();

    let response = state
        .http
        .get(format!("{}/auth/v1/user", state.config.supabase_url))
        .header("apikey", &state.config.supabase_publishable_key)
        .bearer_auth(&token)
        .send()
        .await
        .map_err(|error| {
            tracing::warn!(%error, "Supabase Auth validation request failed");
            EngineError::Upstream
        })?;

    if response.status().is_client_error() {
        return Err(EngineError::Unauthorized);
    }
    if !response.status().is_success() {
        tracing::warn!(status = %response.status(), "Supabase Auth validation failed");
        return Err(EngineError::Upstream);
    }

    let user: Value = response.json().await.map_err(|_| EngineError::Upstream)?;
    let user_id = user
        .get("id")
        .and_then(Value::as_str)
        .filter(|value| !value.is_empty())
        .ok_or(EngineError::Unauthorized)?
        .to_owned();

    Ok(UserContext {
        user_id,
        access_token: token,
    })
}

pub async fn get_rows(
    state: &AppState,
    user: &UserContext,
    table: &str,
    params: &[(String, String)],
) -> EngineResult<Vec<Value>> {
    let mut url = Url::parse(&format!("{}/rest/v1/{}", state.config.supabase_url, table))
        .map_err(|_| EngineError::Internal)?;
    url.query_pairs_mut().extend_pairs(
        params
            .iter()
            .map(|(key, value)| (key.as_str(), value.as_str())),
    );

    let response = state
        .http
        .get(url)
        .header("apikey", &state.config.supabase_publishable_key)
        .bearer_auth(&user.access_token)
        .send()
        .await
        .map_err(|error| {
            tracing::warn!(table, %error, "Supabase REST query failed");
            EngineError::Upstream
        })?;

    if !response.status().is_success() {
        tracing::warn!(table, status = %response.status(), "Supabase REST query returned an error");
        return Err(EngineError::Upstream);
    }

    response.json::<Vec<Value>>().await.map_err(|error| {
        tracing::warn!(table, %error, "Supabase REST response was not valid JSON");
        EngineError::Upstream
    })
}

pub async fn post_rows(
    state: &AppState,
    user: &UserContext,
    table: &str,
    params: &[(String, String)],
    body: &Value,
    prefer: &str,
) -> EngineResult<()> {
    let mut url = Url::parse(&format!("{}/rest/v1/{}", state.config.supabase_url, table))
        .map_err(|_| EngineError::Internal)?;
    url.query_pairs_mut().extend_pairs(
        params
            .iter()
            .map(|(key, value)| (key.as_str(), value.as_str())),
    );

    let response = state
        .http
        .post(url)
        .header("apikey", &state.config.supabase_publishable_key)
        .bearer_auth(&user.access_token)
        .header("Content-Type", "application/json")
        .header("Prefer", prefer)
        .json(body)
        .send()
        .await
        .map_err(|error| {
            tracing::warn!(table, %error, "Supabase REST write failed");
            EngineError::Upstream
        })?;

    if !response.status().is_success() {
        tracing::warn!(table, status = %response.status(), "Supabase REST write returned an error");
        return Err(EngineError::Upstream);
    }
    Ok(())
}

pub async fn sign_storage_object(
    state: &AppState,
    user: &UserContext,
    bucket: &str,
    storage_path: &str,
) -> EngineResult<String> {
    let clean_path = storage_path.trim().trim_start_matches('/');
    let bucket_prefix = format!("{bucket}/");
    let clean_path = clean_path
        .strip_prefix(&bucket_prefix)
        .unwrap_or(clean_path);
    if clean_path.is_empty()
        || clean_path
            .split('/')
            .any(|part| part.is_empty() || part == "." || part == "..")
    {
        return Err(EngineError::BadRequest(
            "A media item has an invalid storage path.".to_owned(),
        ));
    }

    let mut url = Url::parse(&state.config.supabase_url).map_err(|_| EngineError::Internal)?;
    {
        let mut segments = url.path_segments_mut().map_err(|_| EngineError::Internal)?;
        segments.pop_if_empty();
        segments
            .push("storage")
            .push("v1")
            .push("object")
            .push("sign")
            .push(bucket);
        for part in clean_path.split('/') {
            segments.push(part);
        }
    }

    let response = state
        .http
        .post(url)
        .header("apikey", &state.config.supabase_publishable_key)
        .bearer_auth(&user.access_token)
        .json(&serde_json::json!({"expiresIn": 3600}))
        .send()
        .await
        .map_err(|error| {
            tracing::warn!(%error, "Supabase Storage signing request failed");
            EngineError::Upstream
        })?;

    if !response.status().is_success() {
        tracing::warn!(status = %response.status(), "Supabase Storage could not sign a media object");
        return Err(EngineError::Upstream);
    }

    let payload: Value = response.json().await.map_err(|_| EngineError::Upstream)?;
    let signed = payload
        .get("signedURL")
        .and_then(Value::as_str)
        .ok_or(EngineError::Upstream)?;
    if signed.starts_with("https://") || signed.starts_with("http://") {
        return Ok(signed.to_owned());
    }
    let relative = signed.trim_start_matches('/');
    if relative.starts_with("storage/v1/") {
        Ok(format!("{}/{}", state.config.supabase_url, relative))
    } else {
        Ok(format!(
            "{}/storage/v1/{}",
            state.config.supabase_url, relative
        ))
    }
}

pub async fn insert_rows(
    state: &AppState,
    user: &UserContext,
    table: &str,
    params: &[(String, String)],
    body: &Value,
) -> EngineResult<Vec<Value>> {
    let mut url = Url::parse(&format!("{}/rest/v1/{}", state.config.supabase_url, table))
        .map_err(|_| EngineError::Internal)?;
    url.query_pairs_mut().extend_pairs(
        params
            .iter()
            .map(|(key, value)| (key.as_str(), value.as_str())),
    );

    let response = state
        .http
        .post(url)
        .header("apikey", &state.config.supabase_publishable_key)
        .bearer_auth(&user.access_token)
        .header("Content-Type", "application/json")
        .header("Prefer", "return=representation")
        .json(body)
        .send()
        .await
        .map_err(|error| {
            tracing::warn!(table, %error, "Supabase REST insert failed");
            EngineError::Upstream
        })?;

    if !response.status().is_success() {
        tracing::warn!(table, status = %response.status(), "Supabase REST insert returned an error");
        return Err(EngineError::Upstream);
    }
    response.json::<Vec<Value>>().await.map_err(|error| {
        tracing::warn!(table, %error, "Supabase REST insert response was not valid JSON");
        EngineError::Upstream
    })
}

pub async fn delete_rows(
    state: &AppState,
    user: &UserContext,
    table: &str,
    params: &[(String, String)],
) -> EngineResult<()> {
    let mut url = Url::parse(&format!("{}/rest/v1/{}", state.config.supabase_url, table))
        .map_err(|_| EngineError::Internal)?;
    url.query_pairs_mut().extend_pairs(
        params
            .iter()
            .map(|(key, value)| (key.as_str(), value.as_str())),
    );

    let response = state
        .http
        .delete(url)
        .header("apikey", &state.config.supabase_publishable_key)
        .bearer_auth(&user.access_token)
        .header("Prefer", "return=minimal")
        .send()
        .await
        .map_err(|error| {
            tracing::warn!(table, %error, "Supabase REST delete failed");
            EngineError::Upstream
        })?;

    if !response.status().is_success() {
        tracing::warn!(table, status = %response.status(), "Supabase REST delete returned an error");
        return Err(EngineError::Upstream);
    }
    Ok(())
}

pub async fn patch_rows(
    state: &AppState,
    user: &UserContext,
    table: &str,
    params: &[(String, String)],
    body: &Value,
) -> EngineResult<()> {
    let mut url = Url::parse(&format!("{}/rest/v1/{}", state.config.supabase_url, table))
        .map_err(|_| EngineError::Internal)?;
    url.query_pairs_mut().extend_pairs(
        params
            .iter()
            .map(|(key, value)| (key.as_str(), value.as_str())),
    );

    let response = state
        .http
        .patch(url)
        .header("apikey", &state.config.supabase_publishable_key)
        .bearer_auth(&user.access_token)
        .header("Content-Type", "application/json")
        .header("Prefer", "return=minimal")
        .json(body)
        .send()
        .await
        .map_err(|error| {
            tracing::warn!(table, %error, "Supabase REST update failed");
            EngineError::Upstream
        })?;

    if !response.status().is_success() {
        tracing::warn!(table, status = %response.status(), "Supabase REST update returned an error");
        return Err(EngineError::Upstream);
    }
    Ok(())
}
