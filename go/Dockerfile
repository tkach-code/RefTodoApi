# syntax=docker/dockerfile:1

# --- build -------------------------------------------------------------------
# Runs on the build host's architecture and cross-compiles for the target (no emulation).
FROM --platform=$BUILDPLATFORM golang:1.27-alpine AS build
WORKDIR /src
# Download modules first, from go.mod/go.sum only, so the layer is cached across code changes.
COPY go.mod go.sum ./
RUN go mod download
COPY . .
# Static binary (no cgo) so it runs on distroless/static.
ARG TARGETOS TARGETARCH
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -ldflags="-s -w" -o /out/api ./cmd/api

# --- runtime -----------------------------------------------------------------
# Distroless: just the binary, CA certificates and a non-root user; no shell.
FROM gcr.io/distroless/static-debian12:nonroot AS runtime
COPY --from=build /out/api /api
ENV PORT=8080
EXPOSE 8080
USER nonroot:nonroot
HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=10 CMD ["/api", "healthcheck"]
ENTRYPOINT ["/api"]
