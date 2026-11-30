package httpapi

import (
	"context"
	"log/slog"
	"net/http"
	"time"
	"uuid"
)

type requestIDKey struct{}

func requestIDFrom(ctx context.Context) string {
	id, _ := ctx.Value(requestIDKey{}).(string)
	return id
}

// statusRecorder remembers the status code for the access log.
type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (s *statusRecorder) WriteHeader(code int) {
	if s.status == 0 {
		s.status = code
	}
	s.ResponseWriter.WriteHeader(code)
}

func (s *statusRecorder) Write(b []byte) (int, error) {
	if s.status == 0 {
		s.status = http.StatusOK
	}
	return s.ResponseWriter.Write(b)
}

// Unwrap lets http.ResponseController reach the underlying writer.
func (s *statusRecorder) Unwrap() http.ResponseWriter { return s.ResponseWriter }

// requestContext is the outermost middleware. It sets X-Backend and X-Request-Id before anything
// else runs (so every response carries them, errors and panics included), turns panics into a 500
// Problem Details response, and writes one JSON access-log line per request.
func requestContext(log *slog.Logger, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requestID := r.Header.Get("X-Request-Id")
		if requestID == "" {
			requestID = uuid.NewV4().String()
		}
		w.Header().Set("X-Backend", BackendName)
		w.Header().Set("X-Request-Id", requestID)

		rec := &statusRecorder{ResponseWriter: w}
		r = r.WithContext(context.WithValue(r.Context(), requestIDKey{}, requestID))
		started := time.Now()

		defer func() {
			if v := recover(); v != nil {
				if v == http.ErrAbortHandler {
					panic(v)
				}
				log.ErrorContext(r.Context(), "panic", "requestId", requestID, "panic", v)
				if rec.status == 0 {
					writeProblem(rec, problemInternal(r))
				}
			}
			log.LogAttrs(r.Context(), slog.LevelInfo, "request completed",
				slog.String("requestId", requestID),
				slog.String("method", r.Method),
				slog.String("path", r.URL.EscapedPath()),
				slog.Int("statusCode", rec.status),
				slog.Float64("elapsedMs", float64(time.Since(started).Microseconds())/1000),
			)
		}()

		next.ServeHTTP(rec, r)
	})
}
