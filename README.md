# Todo API: one contract, four backends

An educational reference project: the same small Todo REST API implemented **four times**, in **C#/.NET**, **Node.js + TypeScript**, **Go** and **Rust**. A **Kong** gateway spreads requests evenly across all four. All the backends behave so identically that a consumer can't tell which one answered, except through the `X-Backend` response header.

## Architecture

```mermaid
flowchart LR
    consumer([Consumer / browser]) -->|":8000  X-API-Key"| kong
    subgraph gateway [Kong 3.9 · DB-less]
        kong{{"key-auth · rate-limiting 60/min<br/>correlation-id · file-log<br/>Problem Details for its own errors"}}
    end
    kong -->|"/api/v1/* round-robin<br/>health checks /health"| dotnet["dotnet :5001"]
    kong --> node["node :5002"]
    kong --> rust["rust :5003"]
    kong --> go["go :5004"]
    kong -->|"/docs"| swagger["Swagger UI"]
    dotnet & node & rust & go --> pg[("Postgres 18<br/>schema + seed from db/init")]
```

## Quick start

```sh
make up
```

Then open **http://localhost:8000/docs**: Swagger UI, showing the contract. The demo API key `demo-api-key` is already filled in, so **Try it out** works straight away. The dropdown also shows each backend's own generated OpenAPI document.


## The API in one screen

| Method | Path | Success |
| --- | --- | --- |
| `GET` | `/api/v1/todos?page=1&pageSize=20` | 200 `{ items, page, pageSize, totalItems, totalPages }`, newest first |
| `GET` | `/api/v1/todos/{id}` | 200 todo item |
| `POST` | `/api/v1/todos` | 201 + `Location` |
| `PUT` | `/api/v1/todos/{id}` | 200 (full replace: left-out fields reset to defaults; never creates) |
| `PATCH` | `/api/v1/todos/{id}` | 200 (JSON Merge Patch: left out = unchanged, `null` clears) |
| `DELETE` | `/api/v1/todos/{id}` | 204 |


## Testing

```sh
make test-smoke
```


## Production images (Intel + Raspberry Pi)

Every image is built for `linux/amd64` and `linux/arm64` and pushed to the registry at `registry-server.micropigmentacion.cc` (no login needed). The production stack in `compose.prod.yaml` runs these images plus the official `postgres:18-alpine` from Docker Hub, so it works in Portainer on an Intel host or a Raspberry Pi with a 64-bit OS.

```sh
make images-push             # build and push all 6 images, tagged latest
make images-push TAG=1.0.0   # build and push all 6 images, tagged 1.0.0
make images-inspect          # check that every pushed image has both platforms
```

One image at a time:

| Command | Image | Built from |
| --- | --- | --- |
| `make push-dotnet` | `todo-api-dotnet` | `dotnet/` |
| `make push-node` | `todo-api-node` | `node/` |
| `make push-go` | `todo-api-go` | `go/` |
| `make push-rust` | `todo-api-rust` | `rust/` |
| `make push-kong` | `todo-api-kong` | `gateway/` (Kong + `kong.yml`) |
| `make push-swagger-ui` | `todo-api-swagger-ui` | `contract/` (Swagger UI + `openapi.yaml`) |

Each of these targets runs one plain command, for example:

```sh
docker buildx build --builder todo-api-builder --platform linux/amd64,linux/arm64 \
  --tag registry-server.micropigmentacion.cc/todo-api-kong:latest --push ./gateway
```

`REGISTRY`, `TAG` and `PLATFORMS` can be overridden on any command, for example `make push-rust TAG=1.0.0`.

### Deploy in Portainer

In Portainer, go to **Stacks → Add stack**, then either paste in `compose.prod.yaml` or point the stack at this repository with that compose path, and deploy. No environment variables are needed; these two are optional:

| Variable | Required | Default |
| --- | --- | --- |
| `TAG` | no | `latest` |
| `REGISTRY` | no | `registry-server.micropigmentacion.cc` |

Published ports:

| Port | Service |
| --- | --- |
| **3001** | Gateway, the main entry point: `/api/v1/todos` (with the `X-API-Key` header) and `/docs` |
| 6601 / 6602 / 6603 / 6604 | dotnet / node / rust / go backends |

To try the production stack on your own machine: `make prod-up`, then `make prod-down`.

The database is not pushed to the registry: Cloudflare in front of the registry rejects uploads over 100 MB, and the official Postgres image has a 110 MB layer. Instead, `compose.prod.yaml` pulls `postgres:18-alpine` from Docker Hub and creates the `todo_items` table from an inline copy of `db/init/01-schema.sql` (the `todo-schema` config). If you change the schema, update both.
