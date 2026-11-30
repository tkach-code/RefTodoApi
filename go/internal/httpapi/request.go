package httpapi

import (
	"encoding/json"
	"errors"
	"io"
	"mime"
	"net/http"
	"reflect"
	"regexp"
	"strconv"
	"strings"
	"uuid"

	"github.com/go-playground/validator/v10"

	"todoapi/internal/application"
	"todoapi/internal/domain"
)

// Request checks in the contract's order: path id (400) → Content-Type (415) → JSON object (400)
// → body rules (422). Handlers check existence (404) last.

const maxBodyBytes = 1 << 20

var (
	// uuid.Parse also accepts braces, "urn:uuid:" and no hyphens; the contract allows only 8-4-4-4-12.
	canonicalUUID = regexp.MustCompile(`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`)
	asciiDigits   = regexp.MustCompile(`^[0-9]+$`)
)

// parseID returns the id or the problem to send. The id's String() form is canonical lowercase.
func parseID(r *http.Request) (uuid.UUID, *problem) {
	raw := r.PathValue("id")
	if canonicalUUID.MatchString(raw) {
		if id, err := uuid.Parse(raw); err == nil {
			return id, nil
		}
	}
	p := problemBadRequest(r, fieldErrors{"id": {msgInvalidUUID}})
	return uuid.UUID{}, &p
}

// parseBounded accepts ASCII digits only (no sign, spaces or decimal point) within [1, max].
func parseBounded(raw string, max int64) (int, bool) {
	if !asciiDigits.MatchString(raw) {
		return 0, false
	}
	n, err := strconv.ParseInt(raw, 10, 64)
	if err != nil || n < 1 || n > max {
		return 0, false
	}
	return int(n), true
}

func parsePaging(r *http.Request) (page, pageSize int, p *problem) {
	query := r.URL.Query()
	errs := fieldErrors{}
	page, pageSize = 1, 20
	if query.Has("page") {
		if v, ok := parseBounded(query.Get("page"), 2147483647); ok {
			page = v
		} else {
			errs.add("page", msgPageInvalid)
		}
	}
	if query.Has("pageSize") {
		if v, ok := parseBounded(query.Get("pageSize"), application.MaxPageSize); ok {
			pageSize = v
		} else {
			errs.add("pageSize", msgPageSizeInvalid)
		}
	}
	if len(errs) > 0 {
		prob := problemBadRequest(r, errs)
		return 0, 0, &prob
	}
	return page, pageSize, nil
}

// todoItemRequest is a request body after its JSON shape has been checked.
type todoItemRequest struct {
	Title       application.Optional[string]
	Description application.Optional[*string]
	Priority    application.Optional[string]
	IsCompleted application.Optional[bool]
	DueDate     application.Optional[*string]
}

// readBody checks the content type, parses a JSON object and runs both validation phases.
func readBody(w http.ResponseWriter, r *http.Request, titleRequired, allowMergePatch bool) (todoItemRequest, *problem) {
	if !supportedContentType(r.Header.Get("Content-Type"), allowMergePatch) {
		p := problemUnsupportedMediaType(r)
		return todoItemRequest{}, &p
	}

	data, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxBodyBytes))
	if err != nil {
		p := problemBadRequest(r, fieldErrors{})
		return todoItemRequest{}, &p
	}
	// Unmarshal into any first: a map target would silently accept `null`.
	var body any
	if err := json.Unmarshal(data, &body); err != nil {
		p := problemInvalidJSON(r)
		return todoItemRequest{}, &p
	}
	object, ok := body.(map[string]any)
	if !ok {
		p := problemNotAnObject(r)
		return todoItemRequest{}, &p
	}

	errs := fieldErrors{}
	req := readShape(object, titleRequired, errs)
	validateValues(req, errs)
	if len(errs) > 0 {
		p := problemValidation(r, errs)
		return todoItemRequest{}, &p
	}
	return req, nil
}

func supportedContentType(header string, allowMergePatch bool) bool {
	mediaType, _, err := mime.ParseMediaType(header)
	if err != nil {
		return false
	}
	return mediaType == "application/json" || (allowMergePatch && mediaType == "application/merge-patch+json")
}

var readOnlyFields = map[string]bool{"id": true, "createdAt": true, "updatedAt": true}

// readShape is phase 1: unknown and read-only fields, nulls, JSON types, the required title.
// A field that fails here stays unset, so phase 2 does not report it a second time.
func readShape(body map[string]any, titleRequired bool, errs fieldErrors) todoItemRequest {
	var req todoItemRequest
	for field, value := range body {
		switch field {
		case "title":
			switch v := value.(type) {
			case nil:
				errs.add(field, msgNotNull)
			case string:
				req.Title = application.Some(v)
			default:
				errs.add(field, msgMustBeString)
			}
		case "description":
			switch v := value.(type) {
			case nil:
				req.Description = application.Some[*string](nil)
			case string:
				req.Description = application.Some(&v)
			default:
				errs.add(field, msgMustBeString)
			}
		case "priority":
			switch v := value.(type) {
			case nil:
				errs.add(field, msgNotNull)
			case string:
				req.Priority = application.Some(v)
			default:
				errs.add(field, msgPriorityInvalid)
			}
		case "isCompleted":
			switch v := value.(type) {
			case nil:
				errs.add(field, msgNotNull)
			case bool:
				req.IsCompleted = application.Some(v)
			default:
				errs.add(field, msgMustBeBoolean)
			}
		case "dueDate":
			switch v := value.(type) {
			case nil:
				req.DueDate = application.Some[*string](nil)
			case string:
				req.DueDate = application.Some(&v)
			default:
				errs.add(field, msgDateInvalid)
			}
		default:
			if readOnlyFields[field] {
				errs.add(field, msgReadOnly)
			} else {
				errs.add(field, msgUnknownField)
			}
		}
	}
	if _, present := body["title"]; titleRequired && !present {
		errs.add("title", msgRequired)
	}
	return req
}

// valueRules is what phase 2 validates: only fields phase 1 accepted, as non-nil pointers.
type valueRules struct {
	Title       *string `json:"title" validate:"omitnil,trimmed_not_empty,trimmed_max=200"`
	Description *string `json:"description" validate:"omitnil,max=2000"` // max counts runes
	Priority    *string `json:"priority" validate:"omitnil,oneof=low medium high"`
	DueDate     *string `json:"dueDate" validate:"omitnil,iso_date"`
}

// tagMessages maps a failed validator tag to the contract's message.
var tagMessages = map[string]string{
	"trimmed_not_empty": msgNotEmpty,
	"trimmed_max":       msgTitleTooLong,
	"max":               msgDescriptionTooLong,
	"oneof":             msgPriorityInvalid,
	"iso_date":          msgDateInvalid,
}

var validate = newValidator()

func newValidator() *validator.Validate {
	v := validator.New(validator.WithRequiredStructEnabled())
	// Report fields by their JSON names.
	v.RegisterTagNameFunc(func(f reflect.StructField) string {
		return strings.SplitN(f.Tag.Get("json"), ",", 2)[0]
	})
	must := func(err error) {
		if err != nil {
			panic(err)
		}
	}
	must(v.RegisterValidation("trimmed_not_empty", func(fl validator.FieldLevel) bool {
		return domain.TrimText(fl.Field().String()) != ""
	}))
	must(v.RegisterValidation("trimmed_max", func(fl validator.FieldLevel) bool {
		limit, err := strconv.Atoi(fl.Param())
		return err == nil && domain.TextLength(domain.TrimText(fl.Field().String())) <= limit
	}))
	must(v.RegisterValidation("iso_date", func(fl validator.FieldLevel) bool {
		_, err := domain.ParseDate(fl.Field().String())
		return err == nil
	}))
	return v
}

// validateValues is phase 2: value rules. The validator stops at the first failing tag per field.
func validateValues(req todoItemRequest, errs fieldErrors) {
	rules := valueRules{}
	if req.Title.Set {
		rules.Title = &req.Title.Value
	}
	if req.Description.Set {
		rules.Description = req.Description.Value
	}
	if req.Priority.Set {
		rules.Priority = &req.Priority.Value
	}
	if req.DueDate.Set {
		rules.DueDate = req.DueDate.Value
	}

	var failures validator.ValidationErrors
	if err := validate.Struct(rules); errors.As(err, &failures) {
		for _, failure := range failures {
			errs.add(failure.Field(), tagMessages[failure.Tag()])
		}
	}
}
