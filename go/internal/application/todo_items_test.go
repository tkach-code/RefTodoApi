package application_test

import (
	"cmp"
	"context"
	"errors"
	"slices"
	"testing"
	"time"
	"uuid"

	"todoapi/internal/application"
	"todoapi/internal/domain"
)

// fakeRepo is an in-memory repository with the same ordering rules as the real one.
type fakeRepo struct {
	items map[uuid.UUID]*domain.TodoItem
}

func newFakeRepo() *fakeRepo { return &fakeRepo{items: map[uuid.UUID]*domain.TodoItem{}} }

func (f *fakeRepo) List(_ context.Context, offset int64, limit int) ([]*domain.TodoItem, int64, error) {
	all := make([]*domain.TodoItem, 0, len(f.items))
	for _, item := range f.items {
		all = append(all, item)
	}
	slices.SortFunc(all, func(a, b *domain.TodoItem) int {
		return cmp.Or(b.CreatedAt().Compare(a.CreatedAt()), b.ID().Compare(a.ID()))
	})
	total := int64(len(all))
	if offset >= total {
		return []*domain.TodoItem{}, total, nil
	}
	return all[offset:min(offset+int64(limit), total)], total, nil
}

func (f *fakeRepo) Get(_ context.Context, id uuid.UUID) (*domain.TodoItem, error) {
	if item, ok := f.items[id]; ok {
		return item, nil
	}
	return nil, application.ErrNotFound
}

func (f *fakeRepo) Add(_ context.Context, item *domain.TodoItem) error {
	f.items[item.ID()] = item
	return nil
}

func (f *fakeRepo) Update(_ context.Context, item *domain.TodoItem) error {
	f.items[item.ID()] = item
	return nil
}

func (f *fakeRepo) Delete(_ context.Context, id uuid.UUID) error {
	if _, ok := f.items[id]; !ok {
		return application.ErrNotFound
	}
	delete(f.items, id)
	return nil
}

var start = time.Date(2026, 11, 30, 12, 0, 0, 0, time.UTC)

// setup returns use cases over a fake repo and a clock the test can move.
func setup() (*application.TodoItems, *fakeRepo, *time.Time) {
	repo := newFakeRepo()
	clock := start
	return application.NewTodoItems(repo, func() time.Time { return clock }, nil), repo, &clock
}

func sampleDetails(title string) domain.Details {
	desc := "desc"
	due := domain.Date{Year: 2026, Month: time.December, Day: 24}
	return domain.Details{Title: title, Description: &desc, Priority: domain.PriorityHigh, DueDate: &due}
}

func TestCreateGeneratesUUIDv7(t *testing.T) {
	todos, repo, _ := setup()
	item, err := todos.Create(context.Background(), sampleDetails("Buy milk"))
	if err != nil {
		t.Fatal(err)
	}
	if v := item.ID()[6] >> 4; v != 7 {
		t.Errorf("uuid version = %d, want 7", v)
	}
	if !item.CreatedAt().Equal(start) || len(repo.items) != 1 {
		t.Errorf("createdAt = %v, stored = %d", item.CreatedAt(), len(repo.items))
	}
}

func TestListNewestFirstWithTotals(t *testing.T) {
	todos, _, clock := setup()
	for _, title := range []string{"Item 0", "Item 1", "Item 2", "Item 3", "Item 4"} {
		if _, err := todos.Create(context.Background(), sampleDetails(title)); err != nil {
			t.Fatal(err)
		}
		*clock = clock.Add(time.Second)
	}

	page, err := todos.List(context.Background(), 2, 2)
	if err != nil {
		t.Fatal(err)
	}
	var titles []string
	for _, item := range page.Items {
		titles = append(titles, item.Details().Title)
	}
	if !slices.Equal(titles, []string{"Item 2", "Item 1"}) || page.TotalItems != 5 || page.TotalPages() != 3 {
		t.Errorf("titles = %v, total = %d, pages = %d", titles, page.TotalItems, page.TotalPages())
	}
}

func TestListEdges(t *testing.T) {
	todos, _, _ := setup()
	empty, _ := todos.List(context.Background(), 1, 20)
	if empty.TotalPages() != 0 {
		t.Errorf("total pages without items = %d, want 0", empty.TotalPages())
	}
	for _, paging := range [][2]int{{0, 20}, {1, 0}, {1, 101}} {
		if _, err := todos.List(context.Background(), paging[0], paging[1]); err == nil {
			t.Errorf("List(%d, %d) succeeded, want error", paging[0], paging[1])
		}
	}
}

func TestReplaceOverwritesEverythingAndKeepsCreatedAt(t *testing.T) {
	todos, _, clock := setup()
	item, _ := todos.Create(context.Background(), sampleDetails("Buy milk"))
	*clock = clock.Add(time.Minute)

	replaced, err := todos.Replace(context.Background(), item.ID(), domain.Details{Title: "Replaced", Priority: domain.PriorityMedium})
	if err != nil {
		t.Fatal(err)
	}
	d := replaced.Details()
	if d.Title != "Replaced" || d.Description != nil || d.DueDate != nil {
		t.Errorf("details = %+v", d)
	}
	if !replaced.CreatedAt().Equal(start) || !replaced.UpdatedAt().Equal(start.Add(time.Minute)) {
		t.Errorf("createdAt = %v, updatedAt = %v", replaced.CreatedAt(), replaced.UpdatedAt())
	}
}

func TestReplaceUnknownIDIsNotFoundAndCreatesNothing(t *testing.T) {
	todos, repo, _ := setup()
	_, err := todos.Replace(context.Background(), uuid.NewV7(), sampleDetails("x"))
	if !errors.Is(err, application.ErrNotFound) || len(repo.items) != 0 {
		t.Errorf("err = %v, stored = %d", err, len(repo.items))
	}
}

func TestPatch(t *testing.T) {
	tests := []struct {
		name  string
		patch application.Patch
		check func(t *testing.T, d domain.Details)
	}{
		{
			name:  "only set fields change",
			patch: application.Patch{IsCompleted: application.Some(true)},
			check: func(t *testing.T, d domain.Details) {
				if !d.IsCompleted || d.Title != "Buy milk" || *d.Description != "desc" || d.DueDate == nil {
					t.Errorf("details = %+v", d)
				}
			},
		},
		{
			name: "explicit null clears optional fields",
			patch: application.Patch{
				Description: application.Some[*string](nil),
				DueDate:     application.Some[*domain.Date](nil),
			},
			check: func(t *testing.T, d domain.Details) {
				if d.Description != nil || d.DueDate != nil || d.Title != "Buy milk" {
					t.Errorf("details = %+v", d)
				}
			},
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			todos, _, _ := setup()
			item, _ := todos.Create(context.Background(), sampleDetails("Buy milk"))
			patched, err := todos.Patch(context.Background(), item.ID(), tt.patch)
			if err != nil {
				t.Fatal(err)
			}
			tt.check(t, patched.Details())
		})
	}
}

func TestEmptyPatchStillBumpsUpdatedAt(t *testing.T) {
	todos, _, clock := setup()
	item, _ := todos.Create(context.Background(), sampleDetails("Buy milk"))
	*clock = clock.Add(3 * time.Second)

	patched, err := todos.Patch(context.Background(), item.ID(), application.Patch{})
	if err != nil {
		t.Fatal(err)
	}
	if !patched.UpdatedAt().Equal(start.Add(3*time.Second)) || !patched.CreatedAt().Equal(start) {
		t.Errorf("createdAt = %v, updatedAt = %v", patched.CreatedAt(), patched.UpdatedAt())
	}
}

func TestDeleteReportsWhetherTheItemExisted(t *testing.T) {
	todos, _, _ := setup()
	item, _ := todos.Create(context.Background(), sampleDetails("Buy milk"))

	if err := todos.Delete(context.Background(), item.ID()); err != nil {
		t.Fatal(err)
	}
	if err := todos.Delete(context.Background(), item.ID()); !errors.Is(err, application.ErrNotFound) {
		t.Errorf("second delete err = %v, want ErrNotFound", err)
	}
}
