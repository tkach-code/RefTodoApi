// Package postgres implements the application's storage port with pgx and sqlc-generated queries.
package postgres

import (
	"context"
	"errors"
	"fmt"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"todoapi/internal/application"
	"todoapi/internal/domain"
	"todoapi/internal/infrastructure/postgres/sqlcdb"
)

// Connect opens a connection pool. DATABASE_URL is a postgres:// URL, which pgx accepts as-is.
// The pool reconnects on its own after a database restart.
func Connect(ctx context.Context, databaseURL string) (*pgxpool.Pool, error) {
	pool, err := pgxpool.New(ctx, databaseURL)
	if err != nil {
		return nil, fmt.Errorf("connect to database: %w", err)
	}
	return pool, nil
}

// Repository implements application.Repository.
type Repository struct {
	q *sqlcdb.Queries
}

var _ application.Repository = (*Repository)(nil)

// NewRepository returns a repository over the pool.
func NewRepository(pool *pgxpool.Pool) *Repository {
	return &Repository{q: sqlcdb.New(pool)}
}

func (r *Repository) List(ctx context.Context, offset int64, limit int) ([]*domain.TodoItem, int64, error) {
	total, err := r.q.CountTodoItems(ctx)
	if err != nil {
		return nil, 0, fmt.Errorf("count todo items: %w", err)
	}
	if offset >= total {
		return []*domain.TodoItem{}, total, nil
	}
	// offset < total here, so it fits the int32 sqlc generated for OFFSET.
	rows, err := r.q.ListTodoItems(ctx, sqlcdb.ListTodoItemsParams{OffsetCount: int32(offset), LimitCount: int32(limit)})
	if err != nil {
		return nil, 0, fmt.Errorf("list todo items: %w", err)
	}
	items := make([]*domain.TodoItem, len(rows))
	for i, row := range rows {
		items[i] = toDomain(row)
	}
	return items, total, nil
}

func (r *Repository) Get(ctx context.Context, id uuid.UUID) (*domain.TodoItem, error) {
	row, err := r.q.GetTodoItem(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, application.ErrNotFound
	}
	if err != nil {
		return nil, fmt.Errorf("get todo item: %w", err)
	}
	return toDomain(row), nil
}

func (r *Repository) Add(ctx context.Context, item *domain.TodoItem) error {
	d := item.Details()
	err := r.q.InsertTodoItem(ctx, sqlcdb.InsertTodoItemParams{
		ID:          item.ID(),
		Title:       d.Title,
		Description: d.Description,
		Priority:    string(d.Priority),
		IsCompleted: d.IsCompleted,
		DueDate:     dateToDB(d.DueDate),
		CreatedAt:   item.CreatedAt(),
		UpdatedAt:   item.UpdatedAt(),
	})
	if err != nil {
		return fmt.Errorf("insert todo item: %w", err)
	}
	return nil
}

func (r *Repository) Update(ctx context.Context, item *domain.TodoItem) error {
	d := item.Details()
	err := r.q.UpdateTodoItem(ctx, sqlcdb.UpdateTodoItemParams{
		ID:          item.ID(),
		Title:       d.Title,
		Description: d.Description,
		Priority:    string(d.Priority),
		IsCompleted: d.IsCompleted,
		DueDate:     dateToDB(d.DueDate),
		UpdatedAt:   item.UpdatedAt(),
	})
	if err != nil {
		return fmt.Errorf("update todo item: %w", err)
	}
	return nil
}

func (r *Repository) Delete(ctx context.Context, id uuid.UUID) error {
	deleted, err := r.q.DeleteTodoItem(ctx, id)
	if err != nil {
		return fmt.Errorf("delete todo item: %w", err)
	}
	if deleted == 0 {
		return application.ErrNotFound
	}
	return nil
}

// toDomain maps the sqlc row model to the domain entity.
func toDomain(row sqlcdb.TodoItem) *domain.TodoItem {
	var due *domain.Date
	if row.DueDate != nil {
		// pgx decodes a `date` as midnight UTC, so the calendar date is read in UTC.
		d := domain.DateOf(row.DueDate.UTC())
		due = &d
	}
	return domain.Restore(row.ID, domain.Details{
		Title:       row.Title,
		Description: row.Description,
		Priority:    domain.Priority(row.Priority),
		IsCompleted: row.IsCompleted,
		DueDate:     due,
	}, row.CreatedAt, row.UpdatedAt)
}

func dateToDB(d *domain.Date) *time.Time {
	if d == nil {
		return nil
	}
	t := d.Time()
	return &t
}

// HealthProbe reports whether the database answers.
type HealthProbe struct {
	pool *pgxpool.Pool
}

// NewHealthProbe returns a probe over the pool.
func NewHealthProbe(pool *pgxpool.Pool) *HealthProbe { return &HealthProbe{pool: pool} }

// Healthy pings the database.
func (h *HealthProbe) Healthy(ctx context.Context) bool {
	return h.pool.Ping(ctx) == nil
}
