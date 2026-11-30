// Package domain holds the todo item entity and its rules. It has no dependencies on other layers.
package domain

import (
	"errors"
	"fmt"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"
	"uuid"
)

const (
	TitleMaxLength       = 200
	DescriptionMaxLength = 2000
)

// ErrInvalid is wrapped by every domain rule violation. The HTTP layer validates first, so seeing it
// at runtime means a bug.
var ErrInvalid = errors.New("invalid todo item")

// Priority is how urgent a todo item is.
type Priority string

const (
	PriorityLow    Priority = "low"
	PriorityMedium Priority = "medium"
	PriorityHigh   Priority = "high"
)

// DefaultPriority is used when a create or replace leaves priority out.
const DefaultPriority = PriorityMedium

// ParsePriority accepts exactly "low", "medium" or "high" (case-sensitive).
func ParsePriority(s string) (Priority, bool) {
	switch p := Priority(s); p {
	case PriorityLow, PriorityMedium, PriorityHigh:
		return p, true
	}
	return "", false
}

// Details are the fields of a todo item a consumer controls (everything except id and timestamps).
type Details struct {
	Title       string
	Description *string
	Priority    Priority
	IsCompleted bool
	DueDate     *Date
}

// TodoItem is a single task a consumer wants to track.
type TodoItem struct {
	id        uuid.UUID
	details   Details
	createdAt time.Time
	updatedAt time.Time
}

// New creates a todo item. Both timestamps are now, truncated to milliseconds, in UTC.
func New(id uuid.UUID, details Details, now time.Time) (*TodoItem, error) {
	normalized, err := normalize(details)
	if err != nil {
		return nil, err
	}
	ts := StoredTimestamp(now)
	return &TodoItem{id: id, details: normalized, createdAt: ts, updatedAt: ts}, nil
}

// Restore rebuilds a todo item that was already stored. No rules are re-applied.
func Restore(id uuid.UUID, details Details, createdAt, updatedAt time.Time) *TodoItem {
	return &TodoItem{id: id, details: details, createdAt: createdAt.UTC(), updatedAt: updatedAt.UTC()}
}

func (t *TodoItem) ID() uuid.UUID        { return t.id }
func (t *TodoItem) Details() Details     { return t.details }
func (t *TodoItem) CreatedAt() time.Time { return t.createdAt }
func (t *TodoItem) UpdatedAt() time.Time { return t.updatedAt }

// Update replaces every consumer-controlled field and bumps UpdatedAt. Nothing changes on error.
func (t *TodoItem) Update(details Details, now time.Time) error {
	normalized, err := normalize(details)
	if err != nil {
		return err
	}
	t.details = normalized
	t.updatedAt = StoredTimestamp(now)
	return nil
}

// StoredTimestamp truncates to milliseconds (the contract's precision) and converts to UTC, so a value
// read back from the database equals the one returned when it was written.
func StoredTimestamp(t time.Time) time.Time {
	return t.UTC().Truncate(time.Millisecond)
}

// TrimText removes leading and trailing Unicode White_Space.
func TrimText(s string) string {
	return strings.TrimFunc(s, func(r rune) bool { return unicode.Is(unicode.White_Space, r) })
}

// TextLength counts Unicode code points (runes), not bytes: len("😀") is 4.
func TextLength(s string) int {
	return utf8.RuneCountInString(s)
}

func normalize(d Details) (Details, error) {
	d.Title = TrimText(d.Title)
	switch {
	case d.Title == "":
		return d, fmt.Errorf("%w: title must not be empty", ErrInvalid)
	case TextLength(d.Title) > TitleMaxLength:
		return d, fmt.Errorf("%w: title must be at most %d characters", ErrInvalid, TitleMaxLength)
	case d.Description != nil && TextLength(*d.Description) > DescriptionMaxLength:
		return d, fmt.Errorf("%w: description must be at most %d characters", ErrInvalid, DescriptionMaxLength)
	}
	if _, ok := ParsePriority(string(d.Priority)); !ok {
		return d, fmt.Errorf("%w: unknown priority %q", ErrInvalid, d.Priority)
	}
	return d, nil
}
