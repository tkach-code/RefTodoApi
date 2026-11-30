// Package application holds the use cases. It depends on the domain and on the ports it defines;
// infrastructure implements those ports.
package application

import (
	"context"
	"errors"
	"fmt"
	"time"
	"uuid"

	"todoapi/internal/domain"
)

// MaxPageSize is the largest page a list may ask for.
const MaxPageSize = 100

// ErrNotFound is returned when no todo item has the requested id.
var ErrNotFound = errors.New("todo item not found")

// Repository stores todo items. Implemented by the infrastructure layer.
type Repository interface {
	// List returns items ordered newest first (created_at desc, then id desc) and the total count.
	List(ctx context.Context, offset int64, limit int) (items []*domain.TodoItem, total int64, err error)
	// Get returns ErrNotFound when there is no such item.
	Get(ctx context.Context, id uuid.UUID) (*domain.TodoItem, error)
	Add(ctx context.Context, item *domain.TodoItem) error
	Update(ctx context.Context, item *domain.TodoItem) error
	// Delete returns ErrNotFound when there is no such item.
	Delete(ctx context.Context, id uuid.UUID) error
}

// Optional is a value that may be left out. With a pointer T it has the three states JSON Merge
// Patch needs: left out (Set == false), present with a value, present as null (Value == nil).
// A pointer alone can't tell "left out" from "null".
type Optional[T any] struct {
	Set   bool
	Value T
}

// Some returns a set Optional holding v.
func Some[T any](v T) Optional[T] { return Optional[T]{Set: true, Value: v} }

func (o Optional[T]) or(fallback T) T {
	if o.Set {
		return o.Value
	}
	return fallback
}

// Patch is a partial update: only fields that are set change.
type Patch struct {
	Title       Optional[string]
	Description Optional[*string]
	Priority    Optional[domain.Priority]
	IsCompleted Optional[bool]
	DueDate     Optional[*domain.Date]
}

// ApplyTo returns current with the patch's set fields replaced.
func (p Patch) ApplyTo(current domain.Details) domain.Details {
	return domain.Details{
		Title:       p.Title.or(current.Title),
		Description: p.Description.or(current.Description),
		Priority:    p.Priority.or(current.Priority),
		IsCompleted: p.IsCompleted.or(current.IsCompleted),
		DueDate:     p.DueDate.or(current.DueDate),
	}
}

// Page is one page of results plus the totals needed to page through the rest.
type Page[T any] struct {
	Items      []T
	Page       int
	PageSize   int
	TotalItems int64
}

// TotalPages is ceil(TotalItems / PageSize); 0 when there are no items.
func (p Page[T]) TotalPages() int64 {
	return (p.TotalItems + int64(p.PageSize) - 1) / int64(p.PageSize)
}

// TodoItems implements the todo item use cases.
type TodoItems struct {
	repo  Repository
	now   func() time.Time
	newID func() uuid.UUID
}

// NewTodoItems wires the use cases. now and newID may be nil for the real clock and uuid.NewV7.
func NewTodoItems(repo Repository, now func() time.Time, newID func() uuid.UUID) *TodoItems {
	if now == nil {
		now = time.Now
	}
	if newID == nil {
		newID = uuid.NewV7
	}
	return &TodoItems{repo: repo, now: now, newID: newID}
}

// List returns one page, newest first. A page past the end is empty, not an error.
func (s *TodoItems) List(ctx context.Context, page, pageSize int) (Page[*domain.TodoItem], error) {
	if page < 1 || pageSize < 1 || pageSize > MaxPageSize {
		return Page[*domain.TodoItem]{}, fmt.Errorf("invalid paging: page=%d pageSize=%d", page, pageSize)
	}
	items, total, err := s.repo.List(ctx, int64(page-1)*int64(pageSize), pageSize)
	if err != nil {
		return Page[*domain.TodoItem]{}, err
	}
	return Page[*domain.TodoItem]{Items: items, Page: page, PageSize: pageSize, TotalItems: total}, nil
}

// Get returns ErrNotFound when there is no such item.
func (s *TodoItems) Get(ctx context.Context, id uuid.UUID) (*domain.TodoItem, error) {
	return s.repo.Get(ctx, id)
}

// Create generates the id (UUIDv7) and timestamps and stores the new item.
func (s *TodoItems) Create(ctx context.Context, details domain.Details) (*domain.TodoItem, error) {
	item, err := domain.New(s.newID(), details, s.now())
	if err != nil {
		return nil, err
	}
	if err := s.repo.Add(ctx, item); err != nil {
		return nil, err
	}
	return item, nil
}

// Replace overwrites every consumer-controlled field. It never creates: ErrNotFound for unknown ids.
func (s *TodoItems) Replace(ctx context.Context, id uuid.UUID, details domain.Details) (*domain.TodoItem, error) {
	return s.modify(ctx, id, func(domain.Details) domain.Details { return details })
}

// Patch changes only the fields the patch sets. An empty patch still bumps UpdatedAt.
func (s *TodoItems) Patch(ctx context.Context, id uuid.UUID, patch Patch) (*domain.TodoItem, error) {
	return s.modify(ctx, id, patch.ApplyTo)
}

// Delete returns ErrNotFound when there is no such item.
func (s *TodoItems) Delete(ctx context.Context, id uuid.UUID) error {
	return s.repo.Delete(ctx, id)
}

func (s *TodoItems) modify(ctx context.Context, id uuid.UUID, change func(domain.Details) domain.Details) (*domain.TodoItem, error) {
	item, err := s.repo.Get(ctx, id)
	if err != nil {
		return nil, err
	}
	if err := item.Update(change(item.Details()), s.now()); err != nil {
		return nil, err
	}
	if err := s.repo.Update(ctx, item); err != nil {
		return nil, err
	}
	return item, nil
}
