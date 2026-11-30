package httpapi

import (
	"encoding/json"
	"maps"
	"slices"
	"strings"
	"testing"
)

func TestProblemErrorsAreInCodePointOrder(t *testing.T) {
	errs := fieldErrors{}
	for _, key := range []string{"title", "9", "😀", "Zeta", "10", "～"} {
		errs.add(key, "x")
	}
	body, err := json.Marshal(problem{Errors: errs})
	if err != nil {
		t.Fatal(err)
	}
	// encoding/json sorts map keys byte-wise; for UTF-8 that is code point order.
	want := `"errors":{"10":["x"],"9":["x"],"Zeta":["x"],"title":["x"],"～":["x"],"😀":["x"]}`
	if !strings.Contains(string(body), want) {
		t.Errorf("body = %s, want it to contain %s", body, want)
	}
}

func TestEmptyErrorsAreSentButNilErrorsAreLeftOut(t *testing.T) {
	withEmpty, _ := json.Marshal(problem{Errors: fieldErrors{}})
	withNil, _ := json.Marshal(problem{})
	if !strings.Contains(string(withEmpty), `"errors":{}`) || strings.Contains(string(withNil), "errors") {
		t.Errorf("empty: %s / nil: %s", withEmpty, withNil)
	}
}

func TestBodyValidation(t *testing.T) {
	tests := []struct {
		name          string
		body          string
		titleRequired bool
		want          map[string]string
	}{
		{"missing title", `{}`, true, map[string]string{"title": msgRequired}},
		{"title may be left out of a patch", `{}`, false, map[string]string{}},
		{"null title", `{"title": null}`, false, map[string]string{"title": msgNotNull}},
		{"numeric title", `{"title": 1}`, true, map[string]string{"title": msgMustBeString}},
		{"blank title", `{"title": " \t "}`, true, map[string]string{"title": msgNotEmpty}},
		{"201 emoji", `{"title": "` + strings.Repeat("😀", 201) + `"}`, true, map[string]string{"title": msgTitleTooLong}},
		{"200 emoji", `{"title": "` + strings.Repeat("😀", 200) + `"}`, true, map[string]string{}},
		{"long description", `{"title": "x", "description": "` + strings.Repeat("d", 2001) + `"}`, true, map[string]string{"description": msgDescriptionTooLong}},
		{"null description is fine", `{"title": "x", "description": null}`, true, map[string]string{}},
		{"bad priority", `{"title": "x", "priority": "HIGH"}`, true, map[string]string{"priority": msgPriorityInvalid}},
		{"numeric priority", `{"title": "x", "priority": 1}`, true, map[string]string{"priority": msgPriorityInvalid}},
		{"string flag", `{"title": "x", "isCompleted": "true"}`, true, map[string]string{"isCompleted": msgMustBeBoolean}},
		{"impossible date", `{"title": "x", "dueDate": "2026-02-30"}`, true, map[string]string{"dueDate": msgDateInvalid}},
		{"unknown and read-only", `{"title": "x", "done": 1, "id": "y"}`, true, map[string]string{"done": msgUnknownField, "id": msgReadOnly}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var object map[string]any
			if err := json.Unmarshal([]byte(tt.body), &object); err != nil {
				t.Fatal(err)
			}
			errs := fieldErrors{}
			validateValues(readShape(object, tt.titleRequired, errs), errs)

			got := map[string]string{}
			for field, messages := range errs {
				if len(messages) != 1 {
					t.Errorf("field %s has %d messages, want 1", field, len(messages))
				}
				got[field] = messages[0]
			}
			if !maps.Equal(got, tt.want) {
				t.Errorf("errors = %v, want %v (fields %v)", got, tt.want, slices.Sorted(maps.Keys(got)))
			}
		})
	}
}
