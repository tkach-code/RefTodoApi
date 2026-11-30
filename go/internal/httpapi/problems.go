// Package httpapi is the HTTP layer: routing, request checks, Problem Details, middleware.
package httpapi

import (
	"bytes"
	"encoding/json"
	"net/http"
)

const (
	problemContentType = "application/problem+json"
	jsonContentType    = "application/json; charset=utf-8"
	problemTypeBase    = "https://todo.example/problems/"
)

// Exact validation messages from the contract. Every backend uses these strings verbatim.
const (
	msgRequired           = "is required"
	msgNotNull            = "must not be null"
	msgMustBeString       = "must be a string"
	msgNotEmpty           = "must not be empty"
	msgTitleTooLong       = "must be at most 200 characters"
	msgDescriptionTooLong = "must be at most 2000 characters"
	msgPriorityInvalid    = "must be one of: low, medium, high"
	msgMustBeBoolean      = "must be a boolean"
	msgDateInvalid        = "must be a valid date in YYYY-MM-DD format"
	msgUnknownField       = "is not a recognized field"
	msgReadOnly           = "is read-only"
	msgInvalidUUID        = "must be a valid UUID"
	msgPageInvalid        = "must be an integer greater than or equal to 1"
	msgPageSizeInvalid    = "must be an integer between 1 and 100"
)

// fieldErrors maps a field to its messages; Add keeps only the first message per field.
// encoding/json writes map keys sorted byte-wise, which for UTF-8 is exactly code point order.
type fieldErrors map[string][]string

func (e fieldErrors) add(field, message string) {
	if _, exists := e[field]; !exists {
		e[field] = []string{message}
	}
}

// problem is an RFC 9457 Problem Details body. Field order matches the contract.
type problem struct {
	Type     string      `json:"type"`
	Title    string      `json:"title"`
	Status   int         `json:"status"`
	Detail   string      `json:"detail"`
	Instance string      `json:"instance"`
	Errors   fieldErrors `json:"errors,omitzero"` // nil: left out; empty but non-nil: {}
}

func newProblem(r *http.Request, status int, typ, title, detail string, errors fieldErrors) problem {
	return problem{
		Type:   problemTypeBase + typ,
		Title:  title,
		Status: status,
		Detail: detail,
		// EscapedPath keeps percent-encoding as sent; URL.Path would decode it.
		Instance: r.URL.EscapedPath(),
		Errors:   errors,
	}
}

func problemBadRequest(r *http.Request, errors fieldErrors) problem {
	return newProblem(r, http.StatusBadRequest, "bad-request", "Bad Request", "The request is malformed.", errors)
}

func problemInvalidJSON(r *http.Request) problem {
	return newProblem(r, http.StatusBadRequest, "bad-request", "Bad Request", "The request body is not valid JSON.", fieldErrors{})
}

func problemNotAnObject(r *http.Request) problem {
	return newProblem(r, http.StatusBadRequest, "bad-request", "Bad Request", "The request body must be a JSON object.", fieldErrors{})
}

func problemTodoItemNotFound(r *http.Request, id string) problem {
	return newProblem(r, http.StatusNotFound, "not-found", "Not Found", "Todo item '"+id+"' was not found.", nil)
}

func problemRouteNotFound(r *http.Request) problem {
	return newProblem(r, http.StatusNotFound, "not-found", "Not Found", "The requested resource was not found.", nil)
}

func problemMethodNotAllowed(r *http.Request) problem {
	return newProblem(r, http.StatusMethodNotAllowed, "method-not-allowed", "Method Not Allowed", "The method is not allowed for this resource.", nil)
}

func problemUnsupportedMediaType(r *http.Request) problem {
	return newProblem(r, http.StatusUnsupportedMediaType, "unsupported-media-type", "Unsupported Media Type", "The content type is not supported.", nil)
}

func problemValidation(r *http.Request, errors fieldErrors) problem {
	return newProblem(r, http.StatusUnprocessableEntity, "validation", "Validation Failed", "One or more fields are invalid.", errors)
}

func problemInternal(r *http.Request) problem {
	return newProblem(r, http.StatusInternalServerError, "internal", "Internal Server Error", "An unexpected error occurred.", nil)
}

func writeProblem(w http.ResponseWriter, p problem) {
	writeJSON(w, p.Status, problemContentType, p)
}

// writeJSON writes v with an exact Content-Type. HTML escaping (<, >, & as <...) is turned off:
// it is valid JSON either way, but needlessly unreadable.
func writeJSON(w http.ResponseWriter, status int, contentType string, v any) {
	var buf bytes.Buffer
	enc := json.NewEncoder(&buf)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(v); err != nil {
		http.Error(w, "internal error", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", contentType)
	w.WriteHeader(status)
	_, _ = w.Write(bytes.TrimSuffix(buf.Bytes(), []byte("\n")))
}
