-- Schema for the Todo API. Owned by the database, not by any backend (see ADR-0003).
-- Runs only when the Postgres data volume is empty. Apply changes with: make db-reset

CREATE TABLE todo_items (
    id           uuid        PRIMARY KEY,
    title        text        NOT NULL,
    description  text        NULL,
    priority     text        NOT NULL CHECK (priority IN ('low', 'medium', 'high')),
    is_completed boolean     NOT NULL,
    due_date     date        NULL,
    created_at   timestamptz NOT NULL,
    updated_at   timestamptz NOT NULL
);

-- Serves the list endpoint's fixed order: created_at DESC, then id DESC.
CREATE INDEX ix_todo_items_created_at_id ON todo_items (created_at DESC, id DESC);
