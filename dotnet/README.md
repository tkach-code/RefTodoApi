# Todo API: .NET backend

ASP.NET Core Minimal APIs on **.NET 11**, EF Core + Npgsql, FluentValidation, built-in OpenAPI, xUnit. Implements [`contract/openapi.yaml`](../contract/openapi.yaml); `X-Backend: dotnet`.

## Layers

| Project | Holds |
| --- | --- |
| `src/Todo.Domain` | `TodoItem` (trims the title, counts length in code points, truncates timestamps to ms), `Priority`, `TodoText` |
| `src/Todo.Application` | One class per use case (`ListTodoItems`, `CreateTodoItem`, …), the `ITodoItemRepository` / `IHealthProbe` ports, `TodoItemPatch` with `Maybe<T>` |
| `src/Todo.Infrastructure` | `TodoDbContext` mapping the existing `todo_items` table (no migrations), the `TodoItemRecord` row model, `EfTodoItemRepository`, translating `DATABASE_URL` into an Npgsql connection string |
| `src/Todo.Api` | Endpoints, request DTOs and their two-phase validation, Problem Details, `RequestContextMiddleware`, `Program.cs` (composition root) |
| `tests/Todo.UnitTests` | Domain and use-case tests with a fake repository, plus `CodePointComparer` |

Project references enforce which layer may depend on which: Api → Application + Infrastructure → Domain.

## Commands (from the repo root)

```sh
make dotnet-build                        # analyzers run as errors (Directory.Build.props)
make dotnet-test                         # or one test: make dotnet-test FILTER=Create_trims_the_title
make dotnet-lint / make dotnet-format    # dotnet format
make db-up && make dotnet-run            # on the host at :5001
make dotnet-up                           # the container at :5001
make test-contract TARGET=dotnet
docker compose -f dotnet/compose.yaml up -d --build --wait   # standalone, with its own Postgres
```

On startup the backend logs a local API request URL using its actual listening port. When running
in Docker, that URL refers to the container: use `http://localhost:5001/api/v1/todos` from the host
with the supplied Compose configuration. The gateway URL is `http://localhost:8000/api/v1/todos`
(and requires the API key).
