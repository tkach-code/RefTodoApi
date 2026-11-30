# Todo API: Rust backend

**axum 0.8** and **sqlx 0.9** with compile-time checked queries, `validator` for value rules, `utoipa` generating `/openapi.json`, tracing (JSON logs), `time` and `uuid` v7. Implements [`contract/openapi.yaml`](../contract/openapi.yaml); `X-Backend: rust`.

## Layers

| Module | Holds |
| --- | --- |
| `src/domain.rs` | `TodoItem`, `Priority`, `Details`, text and date rules |
| `src/application.rs` | `TodoItems` use cases, `Repository` / `HealthProbe` ports (`async-trait`, used as `Arc<dyn …>`), `AppError`, `Change<T>` and `Patch` |
| `src/infrastructure.rs` | The lazy `PgPool`, `TodoItemRow` (the row model), `PgRepository` with `query!` / `query_as!`, `PgHealthProbe` |
| `src/http/` | `mod.rs` (router, handlers, utoipa `ApiDoc`), `request.rs` (checks in the contract's order, two-phase validation), `problems.rs`, `mapping.rs` (DTOs), `middleware.rs` |
| `src/main.rs` | Composition root, graceful shutdown, the `healthcheck` subcommand |

Unit tests live next to the code (`#[cfg(test)]`).

## Commands (from the repo root)

**`cargo` runs in the `rust-dev` container (`Dockerfile.dev`), not on the host.** The image has clippy, rustfmt and sqlx-cli; the cargo registry and `target/` are cached in volumes.

```sh
make rust-build
make rust-test                           # or one test: make rust-test FILTER=patch_changes
make rust-lint / make rust-format        # clippy -D warnings + rustfmt
make rust-prepare                        # refresh the committed .sqlx/ after changing a query or the schema
make rust-run                            # cargo run in the dev container, at :5003
make rust-up                             # the container at :5003 (static musl binary on distroless, 12 MB)
make test-contract TARGET=rust
docker compose -f rust/compose.yaml up -d --build --wait     # standalone, with its own Postgres
```

## Configuration

| Variable | Default | Meaning |
| --- | --- | --- |
| `DATABASE_URL` | (required) | `postgres://` URL |
| `PORT` | `8080` | listen port |
| `DB_ACQUIRE_TIMEOUT_SECS` | `3` | seconds a request waits for a pooled connection; a positive whole number, otherwise the API exits at startup |
