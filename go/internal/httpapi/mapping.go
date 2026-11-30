package httpapi

import (
	"todoapi/internal/application"
	"todoapi/internal/domain"
)

// timestampLayout is the contract's format: UTC, exactly 3 decimal places, 'Z'. The default
// time.RFC3339Nano would drop trailing zeros (".74Z") or print up to 9 digits.
const timestampLayout = "2006-01-02T15:04:05.000Z"

// todoItemResponse is the wire shape of a todo item. Pointer fields without omitempty are sent as
// explicit nulls.
type todoItemResponse struct {
	ID          string  `json:"id"`
	Title       string  `json:"title"`
	Description *string `json:"description"`
	Priority    string  `json:"priority"`
	IsCompleted bool    `json:"isCompleted"`
	DueDate     *string `json:"dueDate"`
	CreatedAt   string  `json:"createdAt"`
	UpdatedAt   string  `json:"updatedAt"`
}

type todoItemPageResponse struct {
	Items      []todoItemResponse `json:"items"`
	Page       int                `json:"page"`
	PageSize   int                `json:"pageSize"`
	TotalItems int64              `json:"totalItems"`
	TotalPages int64              `json:"totalPages"`
}

func toResponse(item *domain.TodoItem) todoItemResponse {
	d := item.Details()
	var due *string
	if d.DueDate != nil {
		s := d.DueDate.String()
		due = &s
	}
	return todoItemResponse{
		ID:          item.ID().String(),
		Title:       d.Title,
		Description: d.Description,
		Priority:    string(d.Priority),
		IsCompleted: d.IsCompleted,
		DueDate:     due,
		CreatedAt:   item.CreatedAt().UTC().Format(timestampLayout),
		UpdatedAt:   item.UpdatedAt().UTC().Format(timestampLayout),
	}
}

func toPageResponse(page application.Page[*domain.TodoItem]) todoItemPageResponse {
	items := make([]todoItemResponse, len(page.Items)) // never nil: an empty page is [], not null
	for i, item := range page.Items {
		items[i] = toResponse(item)
	}
	return todoItemPageResponse{
		Items:      items,
		Page:       page.Page,
		PageSize:   page.PageSize,
		TotalItems: page.TotalItems,
		TotalPages: page.TotalPages(),
	}
}

// toDetails maps a validated create/replace body. Left-out fields take their defaults.
func toDetails(req todoItemRequest) domain.Details {
	d := domain.Details{
		Title:       req.Title.Value,
		Description: req.Description.Value,
		Priority:    domain.DefaultPriority,
		IsCompleted: req.IsCompleted.Value,
		DueDate:     parseValidDate(req.DueDate.Value),
	}
	if req.Priority.Set {
		d.Priority = domain.Priority(req.Priority.Value)
	}
	return d
}

// toPatch maps a validated merge-patch body. Left-out fields stay unset.
func toPatch(req todoItemRequest) application.Patch {
	p := application.Patch{
		Title:       req.Title,
		Description: req.Description,
		IsCompleted: req.IsCompleted,
	}
	if req.Priority.Set {
		p.Priority = application.Some(domain.Priority(req.Priority.Value))
	}
	if req.DueDate.Set {
		p.DueDate = application.Some(parseValidDate(req.DueDate.Value))
	}
	return p
}

// parseValidDate parses a date that phase 2 already validated.
func parseValidDate(s *string) *domain.Date {
	if s == nil {
		return nil
	}
	d, err := domain.ParseDate(*s)
	if err != nil {
		panic("unvalidated date reached mapping: " + err.Error())
	}
	return &d
}
