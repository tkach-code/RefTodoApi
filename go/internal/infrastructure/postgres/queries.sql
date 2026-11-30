-- Queries for sqlc (see sqlc.yaml). Regenerate with `make go-generate`.

-- name: CountTodoItems :one
SELECT count(*) FROM todo_items;

-- name: ListTodoItems :many
SELECT * FROM todo_items
ORDER BY created_at DESC, id DESC
LIMIT sqlc.arg(limit_count) OFFSET sqlc.arg(offset_count);

-- name: GetTodoItem :one
SELECT * FROM todo_items WHERE id = $1;

-- name: InsertTodoItem :exec
INSERT INTO todo_items (id, title, description, priority, is_completed, due_date, created_at, updated_at)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8);

-- name: UpdateTodoItem :exec
UPDATE todo_items
SET title = $2, description = $3, priority = $4, is_completed = $5, due_date = $6, updated_at = $7
WHERE id = $1;

-- name: DeleteTodoItem :execrows
DELETE FROM todo_items WHERE id = $1;
