# syntax=docker/dockerfile:1

# --- build -------------------------------------------------------------------
# Runs on the build host's architecture and cross-compiles for the target with xx (no emulation).
# Alpine's Rust targets musl, so the result is a fully static binary for distroless/static.
FROM --platform=$BUILDPLATFORM tonistiigi/xx:1.6.1 AS xx
FROM --platform=$BUILDPLATFORM rust:1.99-alpine AS build
COPY --from=xx / /
RUN apk add --no-cache clang lld musl-dev
ARG TARGETPLATFORM
RUN xx-apk add --no-cache musl-dev gcc
WORKDIR /src

# Dependency layer: build once against a stub main.rs, cached until Cargo.toml/Cargo.lock change.
COPY Cargo.toml Cargo.lock ./
RUN mkdir src && echo 'fn main() {}' > src/main.rs \
    && xx-cargo build --release --locked \
    && rm -rf src

# Queries are checked against the committed .sqlx/ metadata: no database needed at build time.
ENV SQLX_OFFLINE=true
COPY .sqlx ./.sqlx
COPY src ./src
RUN touch src/main.rs && xx-cargo build --release --locked \
    && cp "target/$(xx-cargo --print-target-triple)/release/todo-api" /todo-api \
    && xx-verify --static /todo-api

# --- runtime -----------------------------------------------------------------
# Distroless: just the binary and a non-root user; no shell.
FROM gcr.io/distroless/static-debian12:nonroot AS runtime
COPY --from=build /todo-api /todo-api
ENV PORT=8080
EXPOSE 8080
USER nonroot:nonroot
HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=10 CMD ["/todo-api", "healthcheck"]
ENTRYPOINT ["/todo-api"]
