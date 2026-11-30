//! The todo item entity and its rules. No dependencies on other layers.

use time::{Date, OffsetDateTime, UtcOffset, format_description::FormatItem, macros::format_description};
use uuid::Uuid;

pub const TITLE_MAX_LENGTH: usize = 200;
pub const DESCRIPTION_MAX_LENGTH: usize = 2000;

/// How urgent a todo item is.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Priority {
    Low,
    #[default]
    Medium,
    High,
}

impl Priority {
    /// Accepts exactly "low", "medium" or "high" (case-sensitive).
    pub fn parse(value: &str) -> Option<Self> {
        match value {
            "low" => Some(Self::Low),
            "medium" => Some(Self::Medium),
            "high" => Some(Self::High),
            _ => None,
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            Self::Low => "low",
            Self::Medium => "medium",
            Self::High => "high",
        }
    }
}

/// A domain rule was broken. The HTTP layer validates first, so this means a bug.
#[derive(Debug, thiserror::Error)]
#[error("invalid todo item: {0}")]
pub struct InvalidTodoItem(pub &'static str);

/// The fields of a todo item a consumer controls (everything except id and timestamps).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Details {
    pub title: String,
    pub description: Option<String>,
    pub priority: Priority,
    pub is_completed: bool,
    pub due_date: Option<Date>,
}

/// A single task a consumer wants to track.
#[derive(Debug, Clone)]
pub struct TodoItem {
    id: Uuid,
    details: Details,
    created_at: OffsetDateTime,
    updated_at: OffsetDateTime,
}

impl TodoItem {
    /// Creates a todo item. Both timestamps are `now`, truncated to milliseconds, in UTC.
    pub fn new(id: Uuid, details: Details, now: OffsetDateTime) -> Result<Self, InvalidTodoItem> {
        let now = stored_timestamp(now);
        Ok(Self { id, details: normalize(details)?, created_at: now, updated_at: now })
    }

    /// Rebuilds a todo item that was already stored. No rules are re-applied.
    pub fn restore(id: Uuid, details: Details, created_at: OffsetDateTime, updated_at: OffsetDateTime) -> Self {
        Self { id, details, created_at, updated_at }
    }

    pub fn id(&self) -> Uuid {
        self.id
    }

    pub fn details(&self) -> &Details {
        &self.details
    }

    pub fn created_at(&self) -> OffsetDateTime {
        self.created_at
    }

    pub fn updated_at(&self) -> OffsetDateTime {
        self.updated_at
    }

    /// Replaces every consumer-controlled field and bumps `updated_at`. Nothing changes on error.
    pub fn update(&mut self, details: Details, now: OffsetDateTime) -> Result<(), InvalidTodoItem> {
        self.details = normalize(details)?;
        self.updated_at = stored_timestamp(now);
        Ok(())
    }
}

/// Truncates to milliseconds (the contract's precision) and converts to UTC, so a value read back
/// from the database equals the one returned when it was written.
pub fn stored_timestamp(value: OffsetDateTime) -> OffsetDateTime {
    let utc = value.to_offset(UtcOffset::UTC);
    utc.replace_nanosecond(u32::from(utc.millisecond()) * 1_000_000)
        .expect("a whole number of milliseconds is a valid nanosecond value")
}

/// Removes leading and trailing Unicode White_Space (`str::trim` uses exactly that property).
pub fn trim_text(value: &str) -> &str {
    value.trim()
}

/// Length in Unicode code points; `str::len` counts UTF-8 bytes.
pub fn text_length(value: &str) -> usize {
    value.chars().count()
}

const DATE_FORMAT: &[FormatItem<'static>] = format_description!("[year]-[month]-[day]");

/// Strictly `YYYY-MM-DD`: zero-padded, no sign or time part, a real calendar date.
pub fn parse_date(value: &str) -> Option<Date> {
    let bytes = value.as_bytes();
    let shape_ok = bytes.len() == 10
        && bytes.iter().enumerate().all(|(i, b)| if i == 4 || i == 7 { *b == b'-' } else { b.is_ascii_digit() });
    if !shape_ok {
        return None;
    }
    // Date::parse rejects impossible days such as 2026-02-30.
    Date::parse(value, DATE_FORMAT).ok()
}

/// Formats a date as `YYYY-MM-DD`.
pub fn format_date(date: Date) -> String {
    date.format(DATE_FORMAT).expect("a valid date always formats")
}

fn normalize(mut details: Details) -> Result<Details, InvalidTodoItem> {
    let title = trim_text(&details.title);
    if title.is_empty() {
        return Err(InvalidTodoItem("title must not be empty"));
    }
    if text_length(title) > TITLE_MAX_LENGTH {
        return Err(InvalidTodoItem("title is too long"));
    }
    if details.description.as_deref().is_some_and(|d| text_length(d) > DESCRIPTION_MAX_LENGTH) {
        return Err(InvalidTodoItem("description is too long"));
    }
    details.title = title.to_owned();
    Ok(details)
}

#[cfg(test)]
mod tests {
    use super::*;
    use time::macros::datetime;

    fn details(title: &str) -> Details {
        Details {
            title: title.into(),
            description: None,
            priority: Priority::Medium,
            is_completed: false,
            due_date: None,
        }
    }

    const NOW: OffsetDateTime = datetime!(2026-11-30 12:00:00.123_456_789 UTC);

    #[test]
    fn new_trims_the_title_and_keeps_the_description() {
        let mut d = details("\u{a0} Buy milk \t\n");
        d.description = Some("  spaced  ".into());
        let item = TodoItem::new(Uuid::now_v7(), d, NOW).unwrap();
        assert_eq!(item.details().title, "Buy milk");
        assert_eq!(item.details().description.as_deref(), Some("  spaced  "));
    }

    #[test]
    fn new_truncates_timestamps_to_milliseconds_in_utc() {
        let local = NOW.to_offset(time::macros::offset!(+2));
        let item = TodoItem::new(Uuid::now_v7(), details("x"), local).unwrap();
        assert_eq!(item.created_at(), datetime!(2026-11-30 12:00:00.123 UTC));
        assert_eq!(item.created_at().offset(), UtcOffset::UTC);
        assert_eq!(item.updated_at(), item.created_at());
    }

    #[test]
    fn title_rules_count_code_points_after_trimming() {
        for (title, ok) in [
            ("", false),
            ("   ", false),
            ("\u{a0}\u{2003}", false),
            (&"😀".repeat(200), true),
            (&"😀".repeat(201), false),
            (&format!("  {}  ", "a".repeat(200)), true),
        ] {
            assert_eq!(TodoItem::new(Uuid::now_v7(), details(title), NOW).is_ok(), ok, "title {title:?}");
        }
    }

    #[test]
    fn update_with_invalid_details_changes_nothing() {
        let mut item = TodoItem::new(Uuid::now_v7(), details("Buy milk"), NOW).unwrap();
        assert!(item.update(details(""), NOW + time::Duration::MINUTE).is_err());
        assert_eq!(item.details().title, "Buy milk");
        assert_eq!(item.updated_at(), item.created_at());
    }

    #[test]
    fn parse_date_is_strict() {
        assert_eq!(parse_date("2028-02-29").map(format_date).as_deref(), Some("2028-02-29"));
        for bad in
            ["2026-02-30", "2026-13-01", "31-12-2026", "2026-1-5", "2026-12-31T00:00:00Z", " 2026-12-31", "+026-12-31"]
        {
            assert!(parse_date(bad).is_none(), "{bad:?} should be rejected");
        }
    }
}
