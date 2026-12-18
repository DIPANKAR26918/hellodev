use axum::{
    http::StatusCode,
    response::{IntoResponse, Response},
    Json,
};
use serde_json::json;

#[derive(Debug, thiserror::Error)]
pub enum EngineError {
    #[error("Authentication is required.")]
    Unauthorized,
    #[error("{0}")]
    BadRequest(String),
    #[error("The upstream data service could not complete the request.")]
    Upstream,
    #[error("The engine could not complete the request.")]
    Internal,
}

pub type EngineResult<T> = Result<T, EngineError>;

impl IntoResponse for EngineError {
    fn into_response(self) -> Response {
        let (status, code, message) = match self {
            Self::Unauthorized => (
                StatusCode::UNAUTHORIZED,
                "unauthorized",
                "Your session is missing or expired.".to_owned(),
            ),
            Self::BadRequest(message) => (
                StatusCode::BAD_REQUEST,
                "invalid_request",
                message,
            ),
            Self::Upstream => (
                StatusCode::BAD_GATEWAY,
                "upstream_unavailable",
                "HelloDev could not load this content right now.".to_owned(),
            ),
            Self::Internal => (
                StatusCode::INTERNAL_SERVER_ERROR,
                "internal_error",
                "HelloDev could not complete this request.".to_owned(),
            ),
        };
        (status, Json(json!({"error": code, "message": message}))).into_response()
    }
}
