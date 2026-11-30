//! HTTP layer: routes, handlers, request checks, Problem Details, middleware, OpenAPI document.

mod mapping;
mod middleware;
mod problems;
mod request;

use std::sync::Arc;

use axum::body::Bytes;
use axum::extract::rejection::PathRejection;
use axum::extract::{Path, State};
use axum::http::{HeaderMap, HeaderValue, StatusCode, Uri, header};
use axum::response::{IntoResponse, Response};
use axum::routing::get;
use axum::{Router, middleware as axum_middleware};
use utoipa::OpenApi;

use crate::application::{AppError, HealthProbe, TodoItems};
use mapping::{
    TodoItemPageResponse, TodoItemPatchBody, TodoItemResponse, TodoItemWriteBody, to_details, to_page_response,
    to_patch, to_response,
};
use problems::{Problem, json};
use request::{parse_id, parse_paging, read_body};

#[derive(Clone)]
pub struct AppState {
    pub todos: TodoItems,
    pub health: Arc<dyn HealthProbe>,
}

pub fn router(state: AppState) -> Router {
    Router::new()
        // A per-route fallback answers other methods. It sets its own Allow header, so axum keeps it
        // (axum's default Allow would list HEAD and use no spaces).
        .route("/api/v1/todos", get(list).post(create).fallback(|uri: Uri| method_not_allowed(uri, "GET, POST")))
        .route(
            "/api/v1/todos/{id}",
            get(get_item)
                .put(replace)
                .patch(patch)
                .delete(delete)
                .fallback(|uri: Uri| method_not_allowed(uri, "DELETE, GET, PATCH, PUT")),
        )
        .route("/health", get(health))
        .route("/openapi.json", get(openapi))
        .fallback(|uri: Uri| async move { Problem::route_not_found(uri.path()) })
        .layer(axum_middleware::from_fn(middleware::request_context))
        .with_state(state)
}

async fn method_not_allowed(uri: Uri, allow: &'static str) -> Response {
    let mut response = Problem::method_not_allowed(uri.path()).into_response();
    response.headers_mut().insert(header::ALLOW, HeaderValue::from_static(allow));
    response
}

/// The path id, or a 400 when it is not a canonical UUID (or not even decodable).
fn id_from(uri: &Uri, path: Result<Path<String>, PathRejection>) -> Result<uuid::Uuid, Problem> {
    let raw = path.map(|Path(raw)| raw).unwrap_or_default();
    parse_id(uri.path(), &raw)
}

/// Maps a use-case error to its response; storage errors are logged and become a 500.
fn error_response(uri: &Uri, id: &str, error: AppError) -> Response {
    match error {
        AppError::NotFound => Problem::todo_item_not_found(uri.path(), id).into_response(),
        error => {
            tracing::error!(error = %error, "request failed");
            Problem::internal(uri.path()).into_response()
        }
    }
}

#[utoipa::path(get, path = "/api/v1/todos", tag = "Todo items", operation_id = "listTodoItems",
    summary = "List todo items, one page at a time", params(mapping::PagingQuery),
    responses((status = 200, body = TodoItemPageResponse), (status = 400, body = Problem, content_type = "application/problem+json")))]
async fn list(State(state): State<AppState>, uri: Uri) -> Response {
    let (page, page_size) = match parse_paging(&uri) {
        Ok(paging) => paging,
        Err(problem) => return problem.into_response(),
    };
    match state.todos.list(page, page_size).await {
        Ok(page) => json(StatusCode::OK, &to_page_response(&page)),
        Err(error) => error_response(&uri, "", error),
    }
}

#[utoipa::path(post, path = "/api/v1/todos", tag = "Todo items", operation_id = "createTodoItem",
    summary = "Create a todo item", request_body = TodoItemWriteBody,
    responses((status = 201, body = TodoItemResponse), (status = 400, body = Problem, content_type = "application/problem+json"),
        (status = 415, body = Problem, content_type = "application/problem+json"), (status = 422, body = Problem, content_type = "application/problem+json")))]
async fn create(State(state): State<AppState>, uri: Uri, headers: HeaderMap, body: Bytes) -> Response {
    let request = match read_body(uri.path(), &headers, &body, true, false) {
        Ok(request) => request,
        Err(problem) => return problem.into_response(),
    };
    match state.todos.create(to_details(request)).await {
        Ok(item) => {
            let body = to_response(&item);
            let mut response = json(StatusCode::CREATED, &body);
            if let Ok(location) = HeaderValue::from_str(&format!("/api/v1/todos/{}", body.id)) {
                response.headers_mut().insert(header::LOCATION, location);
            }
            response
        }
        Err(error) => error_response(&uri, "", error),
    }
}

#[utoipa::path(get, path = "/api/v1/todos/{id}", tag = "Todo items", operation_id = "getTodoItem",
    summary = "Get one todo item", params(("id" = String, Path, description = "UUID")),
    responses((status = 200, body = TodoItemResponse), (status = 400, body = Problem, content_type = "application/problem+json"),
        (status = 404, body = Problem, content_type = "application/problem+json")))]
async fn get_item(State(state): State<AppState>, uri: Uri, path: Result<Path<String>, PathRejection>) -> Response {
    let id = match id_from(&uri, path) {
        Ok(id) => id,
        Err(problem) => return problem.into_response(),
    };
    match state.todos.get(id).await {
        Ok(item) => json(StatusCode::OK, &to_response(&item)),
        Err(error) => error_response(&uri, &id.to_string(), error),
    }
}

#[utoipa::path(put, path = "/api/v1/todos/{id}", tag = "Todo items", operation_id = "replaceTodoItem",
    summary = "Replace a todo item", params(("id" = String, Path, description = "UUID")), request_body = TodoItemWriteBody,
    responses((status = 200, body = TodoItemResponse), (status = 400, body = Problem, content_type = "application/problem+json"),
        (status = 404, body = Problem, content_type = "application/problem+json"), (status = 415, body = Problem, content_type = "application/problem+json"),
        (status = 422, body = Problem, content_type = "application/problem+json")))]
async fn replace(
    State(state): State<AppState>,
    uri: Uri,
    path: Result<Path<String>, PathRejection>,
    headers: HeaderMap,
    body: Bytes,
) -> Response {
    let id = match id_from(&uri, path) {
        Ok(id) => id,
        Err(problem) => return problem.into_response(),
    };
    let request = match read_body(uri.path(), &headers, &body, true, false) {
        Ok(request) => request,
        Err(problem) => return problem.into_response(),
    };
    match state.todos.replace(id, to_details(request)).await {
        Ok(item) => json(StatusCode::OK, &to_response(&item)),
        Err(error) => error_response(&uri, &id.to_string(), error),
    }
}

#[utoipa::path(patch, path = "/api/v1/todos/{id}", tag = "Todo items", operation_id = "patchTodoItem",
    summary = "Partially update a todo item (JSON Merge Patch)", params(("id" = String, Path, description = "UUID")),
    request_body(content = TodoItemPatchBody, content_type = "application/merge-patch+json"),
    responses((status = 200, body = TodoItemResponse), (status = 400, body = Problem, content_type = "application/problem+json"),
        (status = 404, body = Problem, content_type = "application/problem+json"), (status = 415, body = Problem, content_type = "application/problem+json"),
        (status = 422, body = Problem, content_type = "application/problem+json")))]
async fn patch(
    State(state): State<AppState>,
    uri: Uri,
    path: Result<Path<String>, PathRejection>,
    headers: HeaderMap,
    body: Bytes,
) -> Response {
    let id = match id_from(&uri, path) {
        Ok(id) => id,
        Err(problem) => return problem.into_response(),
    };
    let request = match read_body(uri.path(), &headers, &body, false, true) {
        Ok(request) => request,
        Err(problem) => return problem.into_response(),
    };
    match state.todos.patch(id, to_patch(request)).await {
        Ok(item) => json(StatusCode::OK, &to_response(&item)),
        Err(error) => error_response(&uri, &id.to_string(), error),
    }
}

#[utoipa::path(delete, path = "/api/v1/todos/{id}", tag = "Todo items", operation_id = "deleteTodoItem",
    summary = "Delete a todo item", params(("id" = String, Path, description = "UUID")),
    responses((status = 204, description = "Deleted"), (status = 400, body = Problem, content_type = "application/problem+json"),
        (status = 404, body = Problem, content_type = "application/problem+json")))]
async fn delete(State(state): State<AppState>, uri: Uri, path: Result<Path<String>, PathRejection>) -> Response {
    let id = match id_from(&uri, path) {
        Ok(id) => id,
        Err(problem) => return problem.into_response(),
    };
    match state.todos.delete(id).await {
        Ok(()) => StatusCode::NO_CONTENT.into_response(),
        Err(error) => error_response(&uri, &id.to_string(), error),
    }
}

async fn health(State(state): State<AppState>) -> Response {
    let healthy =
        tokio::time::timeout(std::time::Duration::from_secs(2), state.health.is_healthy()).await.unwrap_or(false);
    let (status, text) =
        if healthy { (StatusCode::OK, "ok") } else { (StatusCode::SERVICE_UNAVAILABLE, "unavailable") };
    json(status, &serde_json::json!({ "status": text }))
}

#[derive(OpenApi)]
#[openapi(
    info(
        title = "Todo API (rust backend)",
        version = "1.0.0",
        description = "Generated by utoipa from the handlers. Errors are RFC 9457 Problem Details."
    ),
    paths(list, create, get_item, replace, patch, delete),
    components(schemas(TodoItemResponse, TodoItemPageResponse, TodoItemWriteBody, TodoItemPatchBody, Problem))
)]
struct ApiDoc;

async fn openapi() -> Response {
    json(StatusCode::OK, &ApiDoc::openapi())
}
