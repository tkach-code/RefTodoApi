package httpapi

import (
	"context"
	_ "embed"
	"errors"
	"log/slog"
	"net/http"
	"time"

	"todoapi/internal/application"
	"todoapi/internal/domain"
)

// BackendName is sent in the X-Backend header of every response.
const BackendName = "go"

// HealthProbe reports whether the storage is reachable.
type HealthProbe interface {
	Healthy(ctx context.Context) bool
}

// openAPIDocument is this backend's own description of its API, embedded in the binary.
//
//go:embed openapi.json
var openAPIDocument []byte

type handlers struct {
	todos  *application.TodoItems
	health HealthProbe
	log    *slog.Logger
}

// NewHandler builds the whole HTTP handler: routes wrapped in the request-context middleware.
func NewHandler(todos *application.TodoItems, health HealthProbe, log *slog.Logger) http.Handler {
	h := &handlers{todos: todos, health: health, log: log}
	mux := http.NewServeMux()

	// Go 1.22+ patterns. A method-less pattern on the same path catches every other method: the mux's
	// own 405 would list HEAD in Allow and send a plain-text body.
	mux.HandleFunc("GET /api/v1/todos", h.list)
	mux.HandleFunc("POST /api/v1/todos", h.create)
	mux.HandleFunc("/api/v1/todos", methodNotAllowed("GET, POST"))
	mux.HandleFunc("GET /api/v1/todos/{id}", h.get)
	mux.HandleFunc("PUT /api/v1/todos/{id}", h.replace)
	mux.HandleFunc("PATCH /api/v1/todos/{id}", h.patch)
	mux.HandleFunc("DELETE /api/v1/todos/{id}", h.delete)
	mux.HandleFunc("/api/v1/todos/{id}", methodNotAllowed("DELETE, GET, PATCH, PUT"))
	mux.HandleFunc("GET /health", h.healthCheck)
	mux.HandleFunc("GET /openapi.json", serveOpenAPI)
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) { writeProblem(w, problemRouteNotFound(r)) })

	return requestContext(log, mux)
}

func methodNotAllowed(allow string) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Allow", allow)
		writeProblem(w, problemMethodNotAllowed(r))
	}
}

func (h *handlers) list(w http.ResponseWriter, r *http.Request) {
	page, pageSize, prob := parsePaging(r)
	if prob != nil {
		writeProblem(w, *prob)
		return
	}
	result, err := h.todos.List(r.Context(), page, pageSize)
	if err != nil {
		h.fail(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, jsonContentType, toPageResponse(result))
}

func (h *handlers) get(w http.ResponseWriter, r *http.Request) {
	id, prob := parseID(r)
	if prob != nil {
		writeProblem(w, *prob)
		return
	}
	item, err := h.todos.Get(r.Context(), id)
	h.respond(w, r, http.StatusOK, id.String(), item, err)
}

func (h *handlers) create(w http.ResponseWriter, r *http.Request) {
	req, prob := readBody(w, r, true, false)
	if prob != nil {
		writeProblem(w, *prob)
		return
	}
	item, err := h.todos.Create(r.Context(), toDetails(req))
	if err == nil {
		w.Header().Set("Location", "/api/v1/todos/"+item.ID().String())
	}
	h.respond(w, r, http.StatusCreated, "", item, err)
}

func (h *handlers) replace(w http.ResponseWriter, r *http.Request) {
	id, prob := parseID(r)
	if prob != nil {
		writeProblem(w, *prob)
		return
	}
	req, prob := readBody(w, r, true, false)
	if prob != nil {
		writeProblem(w, *prob)
		return
	}
	item, err := h.todos.Replace(r.Context(), id, toDetails(req))
	h.respond(w, r, http.StatusOK, id.String(), item, err)
}

func (h *handlers) patch(w http.ResponseWriter, r *http.Request) {
	id, prob := parseID(r)
	if prob != nil {
		writeProblem(w, *prob)
		return
	}
	req, prob := readBody(w, r, false, true)
	if prob != nil {
		writeProblem(w, *prob)
		return
	}
	item, err := h.todos.Patch(r.Context(), id, toPatch(req))
	h.respond(w, r, http.StatusOK, id.String(), item, err)
}

func (h *handlers) delete(w http.ResponseWriter, r *http.Request) {
	id, prob := parseID(r)
	if prob != nil {
		writeProblem(w, *prob)
		return
	}
	switch err := h.todos.Delete(r.Context(), id); {
	case errors.Is(err, application.ErrNotFound):
		writeProblem(w, problemTodoItemNotFound(r, id.String()))
	case err != nil:
		h.fail(w, r, err)
	default:
		w.WriteHeader(http.StatusNoContent)
	}
}

// respond writes the item, a 404 for ErrNotFound, or a 500 for anything else.
func (h *handlers) respond(w http.ResponseWriter, r *http.Request, status int, id string, item *domain.TodoItem, err error) {
	switch {
	case errors.Is(err, application.ErrNotFound):
		writeProblem(w, problemTodoItemNotFound(r, id))
	case err != nil:
		h.fail(w, r, err)
	default:
		writeJSON(w, status, jsonContentType, toResponse(item))
	}
}

func (h *handlers) fail(w http.ResponseWriter, r *http.Request, err error) {
	h.log.ErrorContext(r.Context(), "request failed", "requestId", requestIDFrom(r.Context()), "error", err)
	writeProblem(w, problemInternal(r))
}

func (h *handlers) healthCheck(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if h.health.Healthy(ctx) {
		writeJSON(w, http.StatusOK, jsonContentType, map[string]string{"status": "ok"})
		return
	}
	writeJSON(w, http.StatusServiceUnavailable, jsonContentType, map[string]string{"status": "unavailable"})
}

func serveOpenAPI(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", jsonContentType)
	_, _ = w.Write(openAPIDocument)
}
