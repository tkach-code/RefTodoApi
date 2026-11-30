//! Request checks in the contract's order: path id (400) → Content-Type (415) → JSON object (400)
//! → body rules (422). Handlers check existence (404) last.

use axum::http::{HeaderMap, Uri, header};
use serde_json::{Map, Value};
use uuid::Uuid;
use validator::{Validate, ValidationError};

use super::problems::{FieldErrors, Problem, messages};
use crate::application::MAX_PAGE_SIZE;
use crate::domain::{Priority, TITLE_MAX_LENGTH, parse_date, text_length, trim_text};

/// Canonical 8-4-4-4-12 form only. `Uuid::try_parse` also accepts braces, "urn:uuid:" and no hyphens.
pub fn parse_id(path: &str, raw: &str) -> Result<Uuid, Problem> {
    let canonical = raw.len() == 36
        && raw
            .bytes()
            .enumerate()
            .all(|(i, b)| if matches!(i, 8 | 13 | 18 | 23) { b == b'-' } else { b.is_ascii_hexdigit() });
    canonical
        .then(|| Uuid::try_parse(raw).ok())
        .flatten()
        .ok_or_else(|| Problem::bad_request(path, FieldErrors::of("id", messages::INVALID_UUID)))
}

/// ASCII digits only (no sign, spaces or decimal point), within `1..=max`.
fn parse_bounded(raw: &str, max: u32) -> Option<u32> {
    if raw.is_empty() || !raw.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    raw.parse::<u32>().ok().filter(|n| (1..=max).contains(n))
}

/// `page` and `pageSize` from the query string. A repeated parameter: the first value counts.
pub fn parse_paging(uri: &Uri) -> Result<(u32, u32), Problem> {
    let mut page = None;
    let mut page_size = None;
    for (key, value) in form_urlencoded::parse(uri.query().unwrap_or("").as_bytes()) {
        match key.as_ref() {
            "page" if page.is_none() => page = Some(value.into_owned()),
            "pageSize" if page_size.is_none() => page_size = Some(value.into_owned()),
            _ => {}
        }
    }

    let mut errors = FieldErrors::default();
    let page = match page {
        None => 1,
        Some(raw) => parse_bounded(&raw, i32::MAX as u32).unwrap_or_else(|| {
            errors.add("page", messages::PAGE_INVALID);
            0
        }),
    };
    let page_size = match page_size {
        None => 20,
        Some(raw) => parse_bounded(&raw, MAX_PAGE_SIZE).unwrap_or_else(|| {
            errors.add("pageSize", messages::PAGE_SIZE_INVALID);
            0
        }),
    };
    if errors.is_empty() { Ok((page, page_size)) } else { Err(Problem::bad_request(uri.path(), errors)) }
}

/// A request body after its JSON shape has been checked. `None` = left out; for nullable fields
/// `Some(None)` = explicit null.
#[derive(Debug, Default)]
pub struct TodoItemRequest {
    pub title: Option<String>,
    pub description: Option<Option<String>>,
    pub priority: Option<String>,
    pub is_completed: Option<bool>,
    pub due_date: Option<Option<String>>,
}

/// Content type, then JSON object, then both validation phases. The body is raw bytes: parsing
/// happens here, so axum's `Json` extractor (with its own 415/400/422 rejections) is not used.
pub fn read_body(
    path: &str,
    headers: &HeaderMap,
    body: &[u8],
    title_required: bool,
    allow_merge_patch: bool,
) -> Result<TodoItemRequest, Problem> {
    if !supported_content_type(headers, allow_merge_patch) {
        return Err(Problem::unsupported_media_type(path));
    }
    let value: Value = serde_json::from_slice(body).map_err(|_| Problem::invalid_json(path))?;
    let Value::Object(object) = value else {
        return Err(Problem::not_an_object(path));
    };

    let mut errors = FieldErrors::default();
    let request = read_shape(&object, title_required, &mut errors);
    validate_values(&request, &mut errors);
    if errors.is_empty() { Ok(request) } else { Err(Problem::validation(path, errors)) }
}

fn supported_content_type(headers: &HeaderMap, allow_merge_patch: bool) -> bool {
    let Some(value) = headers.get(header::CONTENT_TYPE).and_then(|v| v.to_str().ok()) else {
        return false;
    };
    let media_type = value.split(';').next().unwrap_or("").trim().to_ascii_lowercase();
    media_type == "application/json" || (allow_merge_patch && media_type == "application/merge-patch+json")
}

/// Phase 1: unknown and read-only fields, nulls, JSON types, the required title. A field that
/// fails here stays `None`, so phase 2 does not report it a second time.
fn read_shape(body: &Map<String, Value>, title_required: bool, errors: &mut FieldErrors) -> TodoItemRequest {
    let mut request = TodoItemRequest::default();
    for (field, value) in body {
        match (field.as_str(), value) {
            ("title", Value::Null) => errors.add(field, messages::NOT_NULL),
            ("title", Value::String(s)) => request.title = Some(s.clone()),
            ("title", _) => errors.add(field, messages::MUST_BE_STRING),

            ("description", Value::Null) => request.description = Some(None),
            ("description", Value::String(s)) => request.description = Some(Some(s.clone())),
            ("description", _) => errors.add(field, messages::MUST_BE_STRING),

            ("priority", Value::Null) => errors.add(field, messages::NOT_NULL),
            ("priority", Value::String(s)) => request.priority = Some(s.clone()),
            ("priority", _) => errors.add(field, messages::PRIORITY_INVALID),

            ("isCompleted", Value::Null) => errors.add(field, messages::NOT_NULL),
            ("isCompleted", Value::Bool(b)) => request.is_completed = Some(*b),
            ("isCompleted", _) => errors.add(field, messages::MUST_BE_BOOLEAN),

            ("dueDate", Value::Null) => request.due_date = Some(None),
            ("dueDate", Value::String(s)) => request.due_date = Some(Some(s.clone())),
            ("dueDate", _) => errors.add(field, messages::DATE_INVALID),

            ("id" | "createdAt" | "updatedAt", _) => errors.add(field, messages::READ_ONLY),
            _ => errors.add(field, messages::UNKNOWN_FIELD),
        }
    }
    if title_required && !body.contains_key("title") {
        errors.add("title", messages::REQUIRED);
    }
    request
}

/// What phase 2 validates: only fields phase 1 accepted (null and left-out fields are `None`).
#[derive(Validate)]
struct ValueRules {
    #[validate(custom(function = "title_rules"))]
    title: Option<String>,
    // validator's `length` counts chars (code points). It takes a u64 literal, so this is
    // DESCRIPTION_MAX_LENGTH spelled out; the body_validation_messages test pins the boundary.
    #[validate(length(max = 2000, code = "description_too_long"))]
    description: Option<String>,
    #[validate(custom(function = "priority_rule"))]
    priority: Option<String>,
    #[validate(custom(function = "date_rule"))]
    due_date: Option<String>,
}

fn title_rules(title: &str) -> Result<(), ValidationError> {
    let title = trim_text(title);
    if title.is_empty() {
        Err(ValidationError::new("not_empty"))
    } else if text_length(title) > TITLE_MAX_LENGTH {
        Err(ValidationError::new("title_too_long"))
    } else {
        Ok(())
    }
}

fn priority_rule(priority: &str) -> Result<(), ValidationError> {
    Priority::parse(priority).map(|_| ()).ok_or_else(|| ValidationError::new("priority_invalid"))
}

fn date_rule(date: &str) -> Result<(), ValidationError> {
    parse_date(date).map(|_| ()).ok_or_else(|| ValidationError::new("date_invalid"))
}

/// Phase 2: value rules. Each field's rule reports one code; it maps to the contract's message.
fn validate_values(request: &TodoItemRequest, errors: &mut FieldErrors) {
    let rules = ValueRules {
        title: request.title.clone(),
        description: request.description.clone().flatten(),
        priority: request.priority.clone(),
        due_date: request.due_date.clone().flatten(),
    };
    let Err(failures) = rules.validate() else { return };
    for (field, field_failures) in failures.field_errors() {
        let json_field = if field == "due_date" { "dueDate" } else { field.as_ref() };
        if let Some(failure) = field_failures.first() {
            let message = match failure.code.as_ref() {
                "not_empty" => messages::NOT_EMPTY,
                "title_too_long" => messages::TITLE_TOO_LONG,
                "description_too_long" => messages::DESCRIPTION_TOO_LONG,
                "priority_invalid" => messages::PRIORITY_INVALID,
                _ => messages::DATE_INVALID,
            };
            errors.add(json_field, message);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn errors_for(body: &str, title_required: bool) -> Vec<(String, String)> {
        let Value::Object(object) = serde_json::from_str(body).unwrap() else { panic!("not an object") };
        let mut errors = FieldErrors::default();
        let request = read_shape(&object, title_required, &mut errors);
        validate_values(&request, &mut errors);
        let json = serde_json::to_value(&errors).unwrap();
        json.as_object().unwrap().iter().map(|(k, v)| (k.clone(), v[0].as_str().unwrap().to_owned())).collect()
    }

    fn pairs(expected: &[(&str, &str)]) -> Vec<(String, String)> {
        expected.iter().map(|(k, v)| ((*k).to_owned(), (*v).to_owned())).collect()
    }

    /// (body, title required, expected field errors)
    type Case = (String, bool, Vec<(String, String)>);

    #[test]
    fn body_validation_messages() {
        let long_emoji = "😀".repeat(201);
        let long_description = "d".repeat(2001);
        let max_description = "d".repeat(2000);
        let cases: Vec<Case> = vec![
            (format!(r#"{{"title": "x", "description": "{max_description}"}}"#), true, pairs(&[])),
            ("{}".into(), true, pairs(&[("title", messages::REQUIRED)])),
            ("{}".into(), false, pairs(&[])),
            (r#"{"title": null}"#.into(), false, pairs(&[("title", messages::NOT_NULL)])),
            (r#"{"title": 1}"#.into(), true, pairs(&[("title", messages::MUST_BE_STRING)])),
            (r#"{"title": " \t "}"#.into(), true, pairs(&[("title", messages::NOT_EMPTY)])),
            (format!(r#"{{"title": "{long_emoji}"}}"#), true, pairs(&[("title", messages::TITLE_TOO_LONG)])),
            (
                format!(r#"{{"title": "x", "description": "{long_description}"}}"#),
                true,
                pairs(&[("description", messages::DESCRIPTION_TOO_LONG)]),
            ),
            (r#"{"title": "x", "description": null, "dueDate": null}"#.into(), true, pairs(&[])),
            (r#"{"title": "x", "priority": "HIGH"}"#.into(), true, pairs(&[("priority", messages::PRIORITY_INVALID)])),
            (
                r#"{"title": "x", "isCompleted": "true"}"#.into(),
                true,
                pairs(&[("isCompleted", messages::MUST_BE_BOOLEAN)]),
            ),
            (r#"{"title": "x", "dueDate": "2026-02-30"}"#.into(), true, pairs(&[("dueDate", messages::DATE_INVALID)])),
            (
                r#"{"title": "x", "done": 1, "id": "y"}"#.into(),
                true,
                pairs(&[("done", messages::UNKNOWN_FIELD), ("id", messages::READ_ONLY)]),
            ),
        ];
        for (body, title_required, expected) in cases {
            assert_eq!(errors_for(&body, title_required), expected, "body {body}");
        }
    }

    #[test]
    fn error_keys_are_in_code_point_order() {
        let mut errors = FieldErrors::default();
        for key in ["title", "9", "😀", "Zeta", "10", "～"] {
            errors.add(key, "x");
        }
        assert_eq!(
            serde_json::to_string(&errors).unwrap(),
            r#"{"10":["x"],"9":["x"],"Zeta":["x"],"title":["x"],"～":["x"],"😀":["x"]}"#
        );
    }

    #[test]
    fn ids_must_be_canonical() {
        assert!(parse_id("/", "01A0F67A-3800-7287-B4BE-8DC448864FA5").is_ok());
        for bad in ["01a0f67a38007287b4be8dc448864fa5", "{01a0f67a-3800-7287-b4be-8dc448864fa5}", "not-a-uuid", ""] {
            assert!(parse_id("/", bad).is_err(), "{bad:?} should be rejected");
        }
    }
}
