//! RFC 9457 Problem Details with the contract's exact wording, and JSON response helpers.

use std::collections::BTreeMap;

use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::Serialize;
use utoipa::ToSchema;

pub const PROBLEM_CONTENT_TYPE: &str = "application/problem+json";
pub const JSON_CONTENT_TYPE: &str = "application/json; charset=utf-8";
const TYPE_BASE: &str = "https://todo.example/problems/";

/// Exact validation messages from the contract. Every backend uses these strings verbatim.
pub mod messages {
    pub const REQUIRED: &str = "is required";
    pub const NOT_NULL: &str = "must not be null";
    pub const MUST_BE_STRING: &str = "must be a string";
    pub const NOT_EMPTY: &str = "must not be empty";
    pub const TITLE_TOO_LONG: &str = "must be at most 200 characters";
    pub const DESCRIPTION_TOO_LONG: &str = "must be at most 2000 characters";
    pub const PRIORITY_INVALID: &str = "must be one of: low, medium, high";
    pub const MUST_BE_BOOLEAN: &str = "must be a boolean";
    pub const DATE_INVALID: &str = "must be a valid date in YYYY-MM-DD format";
    pub const UNKNOWN_FIELD: &str = "is not a recognized field";
    pub const READ_ONLY: &str = "is read-only";
    pub const INVALID_UUID: &str = "must be a valid UUID";
    pub const PAGE_INVALID: &str = "must be an integer greater than or equal to 1";
    pub const PAGE_SIZE_INVALID: &str = "must be an integer between 1 and 100";
}

/// Field errors: one message per field (the first one added). A `BTreeMap<String, _>` orders keys
/// by `String`'s `Ord`, which compares UTF-8 bytes, which is exactly code point order.
#[derive(Debug, Default, Serialize, ToSchema)]
#[serde(transparent)]
pub struct FieldErrors(BTreeMap<String, Vec<String>>);

impl FieldErrors {
    pub fn add(&mut self, field: &str, message: &str) {
        self.0.entry(field.to_owned()).or_insert_with(|| vec![message.to_owned()]);
    }

    pub fn is_empty(&self) -> bool {
        self.0.is_empty()
    }

    pub fn of(field: &str, message: &str) -> Self {
        let mut errors = Self::default();
        errors.add(field, message);
        errors
    }
}

/// Problem Details body. Field order matches the contract.
///
/// `kind` holds only the type's last segment ("not-found"); the URI base is added when serializing.
/// That keeps `Problem` small enough to return by value in `Result::Err` (clippy::result_large_err).
#[derive(Debug, Serialize, ToSchema)]
pub struct Problem {
    #[serde(rename = "type", serialize_with = "serialize_type")]
    #[schema(value_type = String)]
    pub kind: &'static str,
    pub title: &'static str,
    pub status: u16,
    pub detail: String,
    pub instance: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub errors: Option<FieldErrors>,
}

fn serialize_type<S: serde::Serializer>(kind: &&'static str, serializer: S) -> Result<S::Ok, S::Error> {
    serializer.collect_str(&format_args!("{TYPE_BASE}{kind}"))
}

impl Problem {
    /// `instance` is the request path as sent: `Uri::path()` keeps percent-encoding.
    fn new(
        path: &str,
        status: StatusCode,
        kind: &'static str,
        title: &'static str,
        detail: impl Into<String>,
        errors: Option<FieldErrors>,
    ) -> Self {
        Self { kind, title, status: status.as_u16(), detail: detail.into(), instance: path.to_owned(), errors }
    }

    pub fn bad_request(path: &str, errors: FieldErrors) -> Self {
        Self::new(
            path,
            StatusCode::BAD_REQUEST,
            "bad-request",
            "Bad Request",
            "The request is malformed.",
            Some(errors),
        )
    }

    pub fn invalid_json(path: &str) -> Self {
        Self::new(
            path,
            StatusCode::BAD_REQUEST,
            "bad-request",
            "Bad Request",
            "The request body is not valid JSON.",
            Some(FieldErrors::default()),
        )
    }

    pub fn not_an_object(path: &str) -> Self {
        Self::new(
            path,
            StatusCode::BAD_REQUEST,
            "bad-request",
            "Bad Request",
            "The request body must be a JSON object.",
            Some(FieldErrors::default()),
        )
    }

    pub fn todo_item_not_found(path: &str, id: &str) -> Self {
        Self::new(
            path,
            StatusCode::NOT_FOUND,
            "not-found",
            "Not Found",
            format!("Todo item '{id}' was not found."),
            None,
        )
    }

    pub fn route_not_found(path: &str) -> Self {
        Self::new(path, StatusCode::NOT_FOUND, "not-found", "Not Found", "The requested resource was not found.", None)
    }

    pub fn method_not_allowed(path: &str) -> Self {
        Self::new(
            path,
            StatusCode::METHOD_NOT_ALLOWED,
            "method-not-allowed",
            "Method Not Allowed",
            "The method is not allowed for this resource.",
            None,
        )
    }

    pub fn unsupported_media_type(path: &str) -> Self {
        Self::new(
            path,
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            "unsupported-media-type",
            "Unsupported Media Type",
            "The content type is not supported.",
            None,
        )
    }

    pub fn validation(path: &str, errors: FieldErrors) -> Self {
        Self::new(
            path,
            StatusCode::UNPROCESSABLE_ENTITY,
            "validation",
            "Validation Failed",
            "One or more fields are invalid.",
            Some(errors),
        )
    }

    pub fn internal(path: &str) -> Self {
        Self::new(
            path,
            StatusCode::INTERNAL_SERVER_ERROR,
            "internal",
            "Internal Server Error",
            "An unexpected error occurred.",
            None,
        )
    }
}

impl IntoResponse for Problem {
    fn into_response(self) -> Response {
        let status = StatusCode::from_u16(self.status).unwrap_or(StatusCode::INTERNAL_SERVER_ERROR);
        json_with(status, PROBLEM_CONTENT_TYPE, &self)
    }
}

/// A JSON response with the contract's exact Content-Type (axum's `Json` sends it without charset).
pub fn json<T: Serialize>(status: StatusCode, body: &T) -> Response {
    json_with(status, JSON_CONTENT_TYPE, body)
}

fn json_with<T: Serialize>(status: StatusCode, content_type: &'static str, body: &T) -> Response {
    match serde_json::to_vec(body) {
        Ok(bytes) => (status, [(header::CONTENT_TYPE, HeaderValue::from_static(content_type))], bytes).into_response(),
        Err(_) => StatusCode::INTERNAL_SERVER_ERROR.into_response(),
    }
}
