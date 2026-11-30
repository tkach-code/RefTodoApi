//! Postgres implementation of the application's ports, with sqlx.
//!
//! `query_as!` checks every query against the real schema at compile time: against the database in
//! DATABASE_URL, or offline against the committed `.sqlx/` metadata (`make rust-prepare` refreshes it).

use std::time::Duration;

use async_trait::async_trait;
use sqlx::PgPool;
use sqlx::postgres::PgPoolOptions;
use time::{Date, OffsetDateTime};
use uuid::Uuid;

use crate::application::{HealthProbe, Repository, StorageError};
use crate::domain::{Details, Priority, TodoItem};

/// Lazy pool: the API starts (and reports 503 on /health) even while the database is down, and
/// reconnects on its own after a restart. DATABASE_URL is a postgres:// URL. `acquire_timeout` is how
/// long a request waits for a free connection before failing with a storage error.
pub fn connect(database_url: &str, acquire_timeout: Duration) -> Result<PgPool, sqlx::Error> {
    PgPoolOptions::new().max_connections(10).acquire_timeout(acquire_timeout).connect_lazy(database_url)
}

/// Row model for the `todo_items` table (schema owned by db/init, see ADR-0003).
struct TodoItemRow {
    id: Uuid,
    title: String,
    description: Option<String>,
    priority: String,
    is_completed: bool,
    due_date: Option<Date>,
    created_at: OffsetDateTime,
    updated_at: OffsetDateTime,
}

impl TodoItemRow {
    fn into_domain(self) -> Result<TodoItem, StorageError> {
        let priority = Priority::parse(&self.priority)
            .ok_or_else(|| format!("unknown priority {:?} in the database", self.priority))?;
        let details = Details {
            title: self.title,
            description: self.description,
            priority,
            is_completed: self.is_completed,
            due_date: self.due_date,
        };
        Ok(TodoItem::restore(self.id, details, self.created_at, self.updated_at))
    }
}

pub struct PgRepository {
    pool: PgPool,
}

impl PgRepository {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }
}

#[async_trait]
impl Repository for PgRepository {
    async fn list(&self, offset: i64, limit: i64) -> Result<(Vec<TodoItem>, i64), StorageError> {
        let total = sqlx::query_scalar!(r#"SELECT count(*) AS "count!" FROM todo_items"#).fetch_one(&self.pool).await?;
        if offset >= total {
            return Ok((Vec::new(), total));
        }
        let rows = sqlx::query_as!(
            TodoItemRow,
            "SELECT * FROM todo_items ORDER BY created_at DESC, id DESC LIMIT $1 OFFSET $2",
            limit,
            offset
        )
        .fetch_all(&self.pool)
        .await?;
        let items = rows.into_iter().map(TodoItemRow::into_domain).collect::<Result<_, _>>()?;
        Ok((items, total))
    }

    async fn get(&self, id: Uuid) -> Result<Option<TodoItem>, StorageError> {
        let row = sqlx::query_as!(TodoItemRow, "SELECT * FROM todo_items WHERE id = $1", id)
            .fetch_optional(&self.pool)
            .await?;
        row.map(TodoItemRow::into_domain).transpose()
    }

    async fn add(&self, item: &TodoItem) -> Result<(), StorageError> {
        let d = item.details();
        sqlx::query!(
            "INSERT INTO todo_items (id, title, description, priority, is_completed, due_date, created_at, updated_at)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8)",
            item.id(),
            d.title,
            d.description,
            d.priority.as_str(),
            d.is_completed,
            d.due_date,
            item.created_at(),
            item.updated_at(),
        )
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    async fn update(&self, item: &TodoItem) -> Result<(), StorageError> {
        let d = item.details();
        sqlx::query!(
            "UPDATE todo_items
             SET title = $2, description = $3, priority = $4, is_completed = $5, due_date = $6, updated_at = $7
             WHERE id = $1",
            item.id(),
            d.title,
            d.description,
            d.priority.as_str(),
            d.is_completed,
            d.due_date,
            item.updated_at(),
        )
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    async fn delete(&self, id: Uuid) -> Result<bool, StorageError> {
        let result = sqlx::query!("DELETE FROM todo_items WHERE id = $1", id).execute(&self.pool).await?;
        Ok(result.rows_affected() > 0)
    }
}

pub struct PgHealthProbe {
    pool: PgPool,
}

impl PgHealthProbe {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }
}

#[async_trait]
impl HealthProbe for PgHealthProbe {
    async fn is_healthy(&self) -> bool {
        sqlx::query("SELECT 1").execute(&self.pool).await.is_ok()
    }
}
