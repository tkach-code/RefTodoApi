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

Then open **http://localhost:8000/docs**: Swagger UI, showing the contract. Click **Authorize**, enter `demo-api-key`, and use **Try it out**. The dropdown also shows each backend's own generated OpenAPI document.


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

