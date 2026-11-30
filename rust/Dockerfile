# syntax=docker/dockerfile:1

# --- build -------------------------------------------------------------------
# Alpine's Rust targets musl, so the result is a fully static binary for distroless/static.
FROM rust:1.99-alpine AS build
RUN apk add --no-cache musl-dev
WORKDIR /src

# Dependency layer: build once against a stub main.rs, cached until Cargo.toml/Cargo.lock change.
COPY Cargo.toml Cargo.lock ./
RUN mkdir src && echo 'fn main() {}' > src/main.rs \
    && cargo build --release --locked \
    && rm -rf src

# Queries are checked against the committed .sqlx/ metadata: no database needed at build time.
ENV SQLX_OFFLINE=true
COPY .sqlx ./.sqlx
COPY src ./src
RUN touch src/main.rs && cargo build --release --locked

# --- runtime -----------------------------------------------------------------
# Distroless: just the binary and a non-root user; no shell.
FROM gcr.io/distroless/static-debian12:nonroot AS runtime
COPY --from=build /src/target/release/todo-api /todo-api
ENV PORT=8080
EXPOSE 8080
USER nonroot:nonroot
HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=10 CMD ["/todo-api", "healthcheck"]
ENTRYPOINT ["/todo-api"]
