//! API DTOs and their mapping to and from the domain / application models.

use serde::{Deserialize, Serialize};
use time::format_description::FormatItem;
use time::macros::format_description;
use time::{OffsetDateTime, UtcOffset};
use utoipa::{IntoParams, ToSchema};

use super::request::TodoItemRequest;
use crate::application::{Change, Page, Patch};
use crate::domain::{Details, Priority, TodoItem, format_date, parse_date};

/// The contract's timestamp format: UTC, exactly 3 decimal places, 'Z'.
const TIMESTAMP_FORMAT: &[FormatItem<'static>] =
    format_description!("[year]-[month]-[day]T[hour]:[minute]:[second].[subsecond digits:3]Z");

/// The wire shape of a todo item. `Option` fields serialize as explicit `null`.
#[derive(Debug, Serialize, ToSchema)]
#[serde(rename_all = "camelCase")]
pub struct TodoItemResponse {
    /// UUIDv7, canonical lowercase form.
    pub id: String,
    pub title: String,
    pub description: Option<String>,
    #[schema(example = "medium")]
    pub priority: &'static str,
    pub is_completed: bool,
    #[schema(format = Date)]
    pub due_date: Option<String>,
    #[schema(format = DateTime)]
    pub created_at: String,
    #[schema(format = DateTime)]
    pub updated_at: String,
}

#[derive(Debug, Serialize, ToSchema)]
#[serde(rename_all = "camelCase")]
pub struct TodoItemPageResponse {
    pub items: Vec<TodoItemResponse>,
    pub page: u32,
    pub page_size: u32,
    pub total_items: i64,
    pub total_pages: i64,
}

/// Documentation-only shape of a create/replace body. Bodies are parsed by hand (see request.rs) so
/// type errors, unknown fields and "left out vs null" can be reported exactly as the contract says.
#[allow(dead_code)]
#[derive(Deserialize, ToSchema)]
#[serde(rename_all = "camelCase")]
pub struct TodoItemWriteBody {
    title: String,
    description: Option<String>,
    priority: Option<String>,
    is_completed: Option<bool>,
    due_date: Option<String>,
}

/// Documentation-only shape of a JSON Merge Patch body: every field optional; null clears
/// description and dueDate.
#[allow(dead_code)]
#[derive(Deserialize, ToSchema)]
#[serde(rename_all = "camelCase")]
pub struct TodoItemPatchBody {
    title: Option<String>,
    description: Option<String>,
    priority: Option<String>,
    is_completed: Option<bool>,
    due_date: Option<String>,
}

/// Documentation-only query parameters of the list endpoint.
#[allow(dead_code)]
#[derive(Deserialize, IntoParams)]
#[into_params(parameter_in = Query)]
#[serde(rename_all = "camelCase")]
pub struct PagingQuery {
    /// 1-based page number (1..=2147483647).
    page: Option<u32>,
    /// Items per page (1..=100, default 20).
    page_size: Option<u32>,
}

fn format_timestamp(value: OffsetDateTime) -> String {
    value.to_offset(UtcOffset::UTC).format(TIMESTAMP_FORMAT).expect("a valid timestamp always formats")
}

pub fn to_response(item: &TodoItem) -> TodoItemResponse {
    let d = item.details();
    TodoItemResponse {
        id: item.id().hyphenated().to_string(), // lowercase canonical form
        title: d.title.clone(),
        description: d.description.clone(),
        priority: d.priority.as_str(),
        is_completed: d.is_completed,
        due_date: d.due_date.map(format_date),
        created_at: format_timestamp(item.created_at()),
        updated_at: format_timestamp(item.updated_at()),
    }
}

pub fn to_page_response(page: &Page<TodoItem>) -> TodoItemPageResponse {
    TodoItemPageResponse {
        items: page.items.iter().map(to_response).collect(),
        page: page.page,
        page_size: page.page_size,
        total_items: page.total_items,
        total_pages: page.total_pages(),
    }
}

/// A validated create/replace body. Left-out fields take their defaults.
pub fn to_details(request: TodoItemRequest) -> Details {
    Details {
        title: request.title.unwrap_or_default(),
        description: request.description.flatten(),
        priority: request.priority.as_deref().and_then(Priority::parse).unwrap_or_default(),
        is_completed: request.is_completed.unwrap_or(false),
        due_date: request.due_date.flatten().as_deref().and_then(parse_date),
    }
}

/// A validated merge-patch body. Left-out fields stay `Keep`.
pub fn to_patch(request: TodoItemRequest) -> Patch {
    fn change<T>(value: Option<T>) -> Change<T> {
        value.map_or(Change::Keep, Change::Set)
    }
    Patch {
        title: change(request.title),
        description: change(request.description),
        priority: change(request.priority.as_deref().and_then(Priority::parse)),
        is_completed: change(request.is_completed),
        due_date: change(request.due_date.map(|d| d.as_deref().and_then(parse_date))),
    }
}
