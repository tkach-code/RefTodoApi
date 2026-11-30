//! Use cases. Depends on the domain and on the ports defined here; infrastructure implements them.

use std::sync::Arc;

use async_trait::async_trait;
use time::{Date, OffsetDateTime};
use uuid::Uuid;

use crate::domain::{Details, InvalidTodoItem, Priority, TodoItem};

pub const MAX_PAGE_SIZE: u32 = 100;

/// An error from the storage behind a port.
pub type StorageError = Box<dyn std::error::Error + Send + Sync>;

/// Storage for todo items. Implemented by the infrastructure layer.
///
/// `async_trait` boxes the futures so the port can be used as `Arc<dyn Repository>`.
#[async_trait]
pub trait Repository: Send + Sync {
    /// Items ordered newest first (created_at desc, then id desc) and the total count.
    async fn list(&self, offset: i64, limit: i64) -> Result<(Vec<TodoItem>, i64), StorageError>;
    async fn get(&self, id: Uuid) -> Result<Option<TodoItem>, StorageError>;
    async fn add(&self, item: &TodoItem) -> Result<(), StorageError>;
    async fn update(&self, item: &TodoItem) -> Result<(), StorageError>;
    /// `false` when no item had that id.
    async fn delete(&self, id: Uuid) -> Result<bool, StorageError>;
}

/// Whether the storage is reachable.
#[async_trait]
pub trait HealthProbe: Send + Sync {
    async fn is_healthy(&self) -> bool;
}

#[derive(Debug, thiserror::Error)]
pub enum AppError {
    #[error("todo item not found")]
    NotFound,
    #[error(transparent)]
    Invalid(#[from] InvalidTodoItem),
    #[error("invalid paging: page={page} page_size={page_size}")]
    InvalidPaging { page: u32, page_size: u32 },
    #[error("storage error: {0}")]
    Storage(StorageError),
}

/// A field of a partial update. With `T = Option<_>` this gives the three states JSON Merge Patch
/// needs: `Keep` (left out), `Set(Some(v))`, and `Set(None)` (null, clears the field).
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub enum Change<T> {
    #[default]
    Keep,
    Set(T),
}

impl<T> Change<T> {
    fn or(self, current: T) -> T {
        match self {
            Self::Keep => current,
            Self::Set(value) => value,
        }
    }
}

/// A partial update: only fields that are `Set` change.
#[derive(Debug, Clone, Default)]
pub struct Patch {
    pub title: Change<String>,
    pub description: Change<Option<String>>,
    pub priority: Change<Priority>,
    pub is_completed: Change<bool>,
    pub due_date: Change<Option<Date>>,
}

impl Patch {
    pub fn apply_to(self, current: &Details) -> Details {
        Details {
            title: self.title.or(current.title.clone()),
            description: self.description.or(current.description.clone()),
            priority: self.priority.or(current.priority),
            is_completed: self.is_completed.or(current.is_completed),
            due_date: self.due_date.or(current.due_date),
        }
    }
}

/// One page of results plus the totals needed to page through the rest.
#[derive(Debug)]
pub struct Page<T> {
    pub items: Vec<T>,
    pub page: u32,
    pub page_size: u32,
    pub total_items: i64,
}

impl<T> Page<T> {
    /// ceil(total_items / page_size); 0 when there are no items.
    pub fn total_pages(&self) -> i64 {
        (self.total_items + i64::from(self.page_size) - 1) / i64::from(self.page_size)
    }
}

type Clock = Arc<dyn Fn() -> OffsetDateTime + Send + Sync>;
type IdGenerator = Arc<dyn Fn() -> Uuid + Send + Sync>;

/// The todo item use cases.
#[derive(Clone)]
pub struct TodoItems {
    repository: Arc<dyn Repository>,
    clock: Clock,
    new_id: IdGenerator,
}

impl TodoItems {
    /// Real clock and UUIDv7 ids.
    pub fn new(repository: Arc<dyn Repository>) -> Self {
        Self::with(repository, Arc::new(OffsetDateTime::now_utc), Arc::new(Uuid::now_v7))
    }

    pub fn with(repository: Arc<dyn Repository>, clock: Clock, new_id: IdGenerator) -> Self {
        Self { repository, clock, new_id }
    }

    /// One page, newest first. A page past the end is empty, not an error.
    pub async fn list(&self, page: u32, page_size: u32) -> Result<Page<TodoItem>, AppError> {
        if page < 1 || !(1..=MAX_PAGE_SIZE).contains(&page_size) {
            return Err(AppError::InvalidPaging { page, page_size });
        }
        let offset = i64::from(page - 1) * i64::from(page_size);
        let (items, total_items) =
            self.repository.list(offset, i64::from(page_size)).await.map_err(AppError::Storage)?;
        Ok(Page { items, page, page_size, total_items })
    }

    pub async fn get(&self, id: Uuid) -> Result<TodoItem, AppError> {
        self.repository.get(id).await.map_err(AppError::Storage)?.ok_or(AppError::NotFound)
    }

    /// Generates the id (UUIDv7) and timestamps and stores the new item.
    pub async fn create(&self, details: Details) -> Result<TodoItem, AppError> {
        let item = TodoItem::new((self.new_id)(), details, (self.clock)())?;
        self.repository.add(&item).await.map_err(AppError::Storage)?;
        Ok(item)
    }

    /// Overwrites every consumer-controlled field. Never creates: `NotFound` for unknown ids.
    pub async fn replace(&self, id: Uuid, details: Details) -> Result<TodoItem, AppError> {
        self.modify(id, |_| details).await
    }

    /// Changes only the fields the patch sets. An empty patch still bumps `updated_at`.
    pub async fn patch(&self, id: Uuid, patch: Patch) -> Result<TodoItem, AppError> {
        self.modify(id, |current| patch.apply_to(current)).await
    }

    pub async fn delete(&self, id: Uuid) -> Result<(), AppError> {
        match self.repository.delete(id).await.map_err(AppError::Storage)? {
            true => Ok(()),
            false => Err(AppError::NotFound),
        }
    }

    async fn modify(&self, id: Uuid, change: impl FnOnce(&Details) -> Details) -> Result<TodoItem, AppError> {
        let mut item = self.get(id).await?;
        let details = change(item.details());
        item.update(details, (self.clock)())?;
        self.repository.update(&item).await.map_err(AppError::Storage)?;
        Ok(item)
    }
}

#[cfg(test)]
mod tests {
    use std::collections::HashMap;
    use std::sync::Mutex;

    use time::macros::{date, datetime};

    use super::*;

    /// In-memory repository with the same ordering rules as the real one.
    #[derive(Default)]
    struct FakeRepository {
        items: Mutex<HashMap<Uuid, TodoItem>>,
    }

    #[async_trait]
    impl Repository for FakeRepository {
        async fn list(&self, offset: i64, limit: i64) -> Result<(Vec<TodoItem>, i64), StorageError> {
            let mut all: Vec<_> = self.items.lock().unwrap().values().cloned().collect();
            all.sort_by(|a, b| b.created_at().cmp(&a.created_at()).then(b.id().cmp(&a.id())));
            let total = all.len() as i64;
            let page = all.into_iter().skip(offset as usize).take(limit as usize).collect();
            Ok((page, total))
        }
        async fn get(&self, id: Uuid) -> Result<Option<TodoItem>, StorageError> {
            Ok(self.items.lock().unwrap().get(&id).cloned())
        }
        async fn add(&self, item: &TodoItem) -> Result<(), StorageError> {
            self.items.lock().unwrap().insert(item.id(), item.clone());
            Ok(())
        }
        async fn update(&self, item: &TodoItem) -> Result<(), StorageError> {
            self.items.lock().unwrap().insert(item.id(), item.clone());
            Ok(())
        }
        async fn delete(&self, id: Uuid) -> Result<bool, StorageError> {
            Ok(self.items.lock().unwrap().remove(&id).is_some())
        }
    }

    const START: OffsetDateTime = datetime!(2026-11-30 12:00:00 UTC);

    /// Use cases over a fake repository, with a clock the test moves via the returned handle.
    fn setup() -> (TodoItems, Arc<FakeRepository>, Arc<Mutex<OffsetDateTime>>) {
        let repository = Arc::new(FakeRepository::default());
        let now = Arc::new(Mutex::new(START));
        let clock_now = Arc::clone(&now);
        let todos =
            TodoItems::with(repository.clone(), Arc::new(move || *clock_now.lock().unwrap()), Arc::new(Uuid::now_v7));
        (todos, repository, now)
    }

    fn sample(title: &str) -> Details {
        Details {
            title: title.into(),
            description: Some("desc".into()),
            priority: Priority::High,
            is_completed: false,
            due_date: Some(date!(2026 - 12 - 24)),
        }
    }

    #[tokio::test]
    async fn create_generates_a_uuid_v7() {
        let (todos, repository, _) = setup();
        let item = todos.create(sample("Buy milk")).await.unwrap();
        assert_eq!(item.id().get_version_num(), 7);
        assert_eq!(item.created_at(), START);
        assert_eq!(repository.items.lock().unwrap().len(), 1);
    }

    #[tokio::test]
    async fn list_is_newest_first_with_totals() {
        let (todos, _, now) = setup();
        for i in 0..5 {
            todos.create(sample(&format!("Item {i}"))).await.unwrap();
            *now.lock().unwrap() += time::Duration::SECOND;
        }
        let page = todos.list(2, 2).await.unwrap();
        let titles: Vec<_> = page.items.iter().map(|i| i.details().title.as_str()).collect();
        assert_eq!(titles, ["Item 2", "Item 1"]);
        assert_eq!((page.total_items, page.total_pages()), (5, 3));
    }

    #[tokio::test]
    async fn list_edges() {
        let (todos, _, _) = setup();
        assert_eq!(todos.list(1, 20).await.unwrap().total_pages(), 0);
        for (page, size) in [(0, 20), (1, 0), (1, 101)] {
            assert!(matches!(todos.list(page, size).await, Err(AppError::InvalidPaging { .. })));
        }
    }

    #[tokio::test]
    async fn replace_overwrites_everything_and_keeps_created_at() {
        let (todos, _, now) = setup();
        let item = todos.create(sample("Buy milk")).await.unwrap();
        *now.lock().unwrap() += time::Duration::MINUTE;
        let replaced = todos
            .replace(
                item.id(),
                Details {
                    title: "Replaced".into(),
                    description: None,
                    priority: Priority::Medium,
                    is_completed: false,
                    due_date: None,
                },
            )
            .await
            .unwrap();
        assert_eq!(replaced.details().title, "Replaced");
        assert_eq!((replaced.details().description.clone(), replaced.details().due_date), (None, None));
        assert_eq!((replaced.created_at(), replaced.updated_at()), (START, START + time::Duration::MINUTE));
    }

    #[tokio::test]
    async fn replace_of_an_unknown_id_is_not_found_and_creates_nothing() {
        let (todos, repository, _) = setup();
        assert!(matches!(todos.replace(Uuid::now_v7(), sample("x")).await, Err(AppError::NotFound)));
        assert!(repository.items.lock().unwrap().is_empty());
    }

    #[tokio::test]
    async fn patch_changes_only_set_fields_and_null_clears() {
        let (todos, _, _) = setup();
        let item = todos.create(sample("Buy milk")).await.unwrap();

        let patched =
            todos.patch(item.id(), Patch { is_completed: Change::Set(true), ..Patch::default() }).await.unwrap();
        assert!(patched.details().is_completed);
        assert_eq!(patched.details().description.as_deref(), Some("desc"));

        let cleared = todos
            .patch(item.id(), Patch { description: Change::Set(None), due_date: Change::Set(None), ..Patch::default() })
            .await
            .unwrap();
        assert_eq!((cleared.details().description.clone(), cleared.details().due_date), (None, None));
        assert_eq!(cleared.details().title, "Buy milk");
    }

    #[tokio::test]
    async fn empty_patch_still_bumps_updated_at() {
        let (todos, _, now) = setup();
        let item = todos.create(sample("Buy milk")).await.unwrap();
        *now.lock().unwrap() += time::Duration::seconds(3);
        let patched = todos.patch(item.id(), Patch::default()).await.unwrap();
        assert_eq!((patched.created_at(), patched.updated_at()), (START, START + time::Duration::seconds(3)));
    }

    #[tokio::test]
    async fn delete_reports_whether_the_item_existed() {
        let (todos, _, _) = setup();
        let item = todos.create(sample("Buy milk")).await.unwrap();
        assert!(todos.delete(item.id()).await.is_ok());
        assert!(matches!(todos.delete(item.id()).await, Err(AppError::NotFound)));
    }
}
