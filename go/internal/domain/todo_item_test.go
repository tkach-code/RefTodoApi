package domain_test

import (
	"errors"
	"strings"
	"testing"
	"time"
	"uuid"

	"todoapi/internal/domain"
)

var now = time.Date(2026, 11, 30, 12, 0, 0, 123_456_789, time.UTC)

func details(title string) domain.Details {
	return domain.Details{Title: title, Priority: domain.PriorityMedium}
}

func TestNewTrimsTitleAndKeepsDescription(t *testing.T) {
	desc := "  spaced  "
	d := details("  Buy milk \t\n")
	d.Description = &desc

	item, err := domain.New(uuid.NewV7(), d, now)
	if err != nil {
		t.Fatal(err)
	}
	if got := item.Details().Title; got != "Buy milk" {
		t.Errorf("title = %q, want %q", got, "Buy milk")
	}
	if got := *item.Details().Description; got != desc {
		t.Errorf("description = %q, want %q", got, desc)
	}
}

func TestNewTruncatesTimestampsToMillisecondsInUTC(t *testing.T) {
	local := now.In(time.FixedZone("UTC+2", 2*60*60))

	item, err := domain.New(uuid.NewV7(), details("x"), local)
	if err != nil {
		t.Fatal(err)
	}
	want := time.Date(2026, 11, 30, 12, 0, 0, 123_000_000, time.UTC)
	if !item.CreatedAt().Equal(want) || item.CreatedAt().Location() != time.UTC {
		t.Errorf("createdAt = %v, want %v in UTC", item.CreatedAt(), want)
	}
	if !item.UpdatedAt().Equal(item.CreatedAt()) {
		t.Errorf("updatedAt = %v, want createdAt", item.UpdatedAt())
	}
}

func TestTitleRules(t *testing.T) {
	tests := []struct {
		name  string
		title string
		ok    bool
	}{
		{"empty", "", false},
		{"spaces only", "   ", false},
		{"unicode white space only", "  ", false},
		{"200 emoji (800 bytes)", strings.Repeat("😀", 200), true},
		{"201 emoji", strings.Repeat("😀", 201), false},
		{"200 chars plus surrounding spaces", "  " + strings.Repeat("a", 200) + "  ", true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, err := domain.New(uuid.NewV7(), details(tt.title), now)
			if tt.ok && err != nil {
				t.Errorf("unexpected error: %v", err)
			}
			if !tt.ok && !errors.Is(err, domain.ErrInvalid) {
				t.Errorf("err = %v, want ErrInvalid", err)
			}
		})
	}
}

func TestUpdateWithInvalidDetailsChangesNothing(t *testing.T) {
	item, _ := domain.New(uuid.NewV7(), details("Buy milk"), now)

	if err := item.Update(details(""), now.Add(time.Minute)); !errors.Is(err, domain.ErrInvalid) {
		t.Fatalf("err = %v, want ErrInvalid", err)
	}
	if item.Details().Title != "Buy milk" || !item.UpdatedAt().Equal(item.CreatedAt()) {
		t.Errorf("item changed after failed update: %+v", item.Details())
	}
}

func TestParseDate(t *testing.T) {
	valid := map[string]domain.Date{
		"2028-02-29": {Year: 2028, Month: time.February, Day: 29},
		"2026-12-31": {Year: 2026, Month: time.December, Day: 31},
	}
	for input, want := range valid {
		got, err := domain.ParseDate(input)
		if err != nil || got != want || got.String() != input {
			t.Errorf("ParseDate(%q) = %v, %v; want %v", input, got, err, want)
		}
	}
	for _, input := range []string{"2026-02-30", "2026-13-01", "31-12-2026", "2026-1-5", "2026-12-31T00:00:00Z", " 2026-12-31"} {
		if _, err := domain.ParseDate(input); err == nil {
			t.Errorf("ParseDate(%q) succeeded, want error", input)
		}
	}
}
