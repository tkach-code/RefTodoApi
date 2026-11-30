//! Outermost middleware: X-Backend / X-Request-Id on every response, panics as 500 Problem Details,
//! and one JSON access-log line per request.

use std::panic::AssertUnwindSafe;
use std::time::Instant;

use axum::extract::Request;
use axum::http::HeaderValue;
use axum::middleware::Next;
use axum::response::{IntoResponse, Response};
use futures_util::FutureExt;
use tracing::Instrument;
use uuid::Uuid;

use super::problems::Problem;

pub const BACKEND_NAME: &str = "rust";

pub async fn request_context(request: Request, next: Next) -> Response {
    let request_id = request
        .headers()
        .get("x-request-id")
        .and_then(|v| v.to_str().ok())
        .filter(|v| !v.is_empty())
        .map_or_else(|| Uuid::new_v4().to_string(), str::to_owned);
    let method = request.method().clone();
    let path = request.uri().path().to_owned();
    let started = Instant::now();

    // Every event inside this span (handler errors included) carries the request id.
    let span = tracing::info_span!("request", requestId = %request_id);
    let mut response = match AssertUnwindSafe(next.run(request).instrument(span.clone())).catch_unwind().await {
        Ok(response) => response,
        Err(_) => {
            span.in_scope(|| tracing::error!("handler panicked"));
            Problem::internal(&path).into_response()
        }
    };

    let headers = response.headers_mut();
    headers.insert("x-backend", HeaderValue::from_static(BACKEND_NAME));
    if let Ok(value) = HeaderValue::from_str(&request_id) {
        headers.insert("x-request-id", value);
    }

    span.in_scope(|| {
        tracing::info!(
            method = %method,
            path = %path,
            statusCode = response.status().as_u16(),
            elapsedMs = started.elapsed().as_secs_f64() * 1000.0,
            "request completed"
        );
    });
    response
}
