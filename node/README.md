# Todo API: Node.js + TypeScript backend

**Node 26** runs the TypeScript sources directly (type stripping), so there is no build step. The stack is Fastify, Kysely + `pg`, and TypeBox schemas (for OpenAPI and response serialization), with tests on `node:test`. Implements [`contract/openapi.yaml`](../contract/openapi.yaml); `X-Backend: node`.

## Layers

| Folder | Holds |
| --- | --- |
| `src/domain` | `TodoItem`, the `Priority` string union, `todo-text.ts` (Unicode `White_Space` trim, code-point length) |
| `src/application` | `createTodoItemUseCases` (a factory of use-case functions), ports (`TodoItemRepository`, `HealthProbe`, `Clock`), `TodoItemPatch` |
| `src/infrastructure` | Kysely database and table types (the row model), the repository, the health probe |
| `src/http` | `app.ts` (Fastify setup and hooks), routes, `guards.ts` (checks in the contract's order), two-phase body validation, Problem Details, DTO mapping, TypeBox schemas |
| `src/main.ts` | Composition root and graceful shutdown |
| `test/` | Domain, use-case (in-memory fake repository) and HTTP-helper tests |

## Commands (from the repo root)

```sh
make node-install                        # npm ci
make node-build                          # tsc --noEmit (type check only)
make node-test                           # or one test: make node-test FILTER="trims Unicode"
make node-lint                           # ESLint (type-aware) + tsc
make db-up && make node-run              # on the host at :5002, with --watch
make node-up                             # the container at :5002
make test-contract TARGET=node
docker compose -f node/compose.yaml up -d --build --wait     # standalone, with its own Postgres
```

TypeScript is pinned to 6.0.x because `typescript-eslint` doesn't support TS 7 (the Go-native compiler) yet. `erasableSyntaxOnly` keeps the code runnable by Node's type stripping: no enums.

