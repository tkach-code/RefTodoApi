# One API, Four Backends: A Beginner's Tour of Backend Engineering

Teaching material for an introductory backend-development class, built on this repository. One small Todo API, built four times (C#, TypeScript, Go and Rust), so alike that a client cannot tell which one answered. Comparing the four shows students what backend engineering decisions are, and why the same decision looks different on each platform.

**Contents:**
- [The 10-minute tour](#the-10-minute-tour)
- [Architecture at a glance](#architecture-at-a-glance)
- [Life of one request](#life-of-one-request)
- [Inside one backend](#inside-one-backend)
- [Engineering decisions](#engineering-decisions-component-by-component)
- [The four backends side by side](#the-four-backends-side-by-side)
- [Good and bad parts](#good-and-bad-parts-of-each-backend)
- [Why "identical" was hard](#why-identical-was-hard)
- [Discussion questions and exercises](#discussion-questions-and-exercises)

## The 10-minute tour

The big idea: an API is a promise, not a program. Write the promise down once, then any number of programs can keep it, and a test suite can prove they do.

**What the system does.** It stores todo items. A client can do the classic CRUD set, the core of most business backends:
- list them page by page
- read one
- create one
- replace one (PUT)
- change part of one (PATCH)
- delete one

**What makes it a teaching project.** The same API is written four times, by the rules of four different ecosystems:

| Backend | Language | Web framework | Database access |
| --- | --- | --- | --- |
| dotnet | C# (.NET 11) | ASP.NET Core Minimal APIs | Entity Framework Core (an ORM) |
| node | TypeScript (Node 26) | Fastify | Kysely (a typed query builder) |
| go | Go 1.27 | standard library `net/http` | sqlc (SQL compiled into Go code) |
| rust | Rust | axum | sqlx (SQL checked at compile time) |

A gateway (Kong) sits in front and sends each request to the next backend in turn. Every response carries an `X-Backend` header naming who answered. Apart from that header, the four answers have exactly the same shape.

**A suggested 10 minutes in class**

1. **Minute 0–2:** show the architecture diagram below and state the big idea.
2. **Minute 2–4:** run the same `GET /api/v1/todos` five times through the gateway. Watch `X-Backend` change while the body stays the same.
3. **Minute 4–6:** walk through one request (the sequence diagram) and the layers inside a backend.
4. **Minute 6–9:** pick two backends from the comparison table and ask the class which they would choose, and why.
5. **Minute 9–10:** hand out one discussion question for next time.

**Running it.** With Docker and Make installed:
- `make up` starts everything.
- `http://localhost:8000/docs` opens Swagger UI. The demo API key is `demo-api-key`.
- `make test-contract` runs the shared test suite through the gateway.
- `http/*.http` holds ready-made requests for VS Code's REST Client extension.

## Architecture at a glance

Read it top down. The client talks only to Kong, Kong picks a backend, and every backend reads and writes the same Postgres table. Kong is the one piece the client ever sees.

```mermaid
flowchart LR
    client([Client / browser]) -->|"HTTP :8000 + X-API-Key"| kong
    subgraph gw [Kong gateway]
        kong{{"key check · rate limit 60/min · request id · JSON log"}}
    end
    kong -->|"round-robin /api/v1/*"| dotnet["dotnet :5001<br/>C# · ASP.NET Core · EF Core"]
    kong --> node["node :5002<br/>TypeScript · Fastify · Kysely"]
    kong --> rust["rust :5003<br/>Rust · axum · sqlx"]
    kong --> go["go :5004<br/>Go · net/http · sqlc"]
    kong -->|"/docs"| swagger["Swagger UI"]
    dotnet --> pg[("Postgres 18<br/>todo_items")]
    node --> pg
    rust --> pg
    go --> pg
```

## Life of one request

Each layer rejects what it is responsible for, as early as possible:
- Kong rejects a missing key (401) without waking a backend.
- The HTTP layer rejects bad data (422) before the database is touched.
- Only a fully valid request reaches `INSERT`.

```mermaid
sequenceDiagram
    actor C as Client
    participant K as Kong gateway
    participant B as One backend (any of 4)
    participant DB as Postgres
    C->>K: POST /api/v1/todos + X-API-Key + JSON body
    K->>K: check key, count rate limit, add X-Request-Id
    alt no key or wrong key
        K-->>C: 401 Problem Details (no backend called)
    else allowed
        K->>B: forward request (key removed)
        B->>B: HTTP layer: check content type, parse JSON, validate
        alt invalid body
            B-->>K: 422 Problem Details
        else valid
            B->>B: application layer: new UUIDv7 id + timestamps
            B->>DB: INSERT INTO todo_items ...
            DB-->>B: row written
            B-->>K: 201 Created + Location + X-Backend
        end
        K-->>C: same response
    end
```

## Inside one backend

Dependencies point inward: the business rules know nothing about HTTP or SQL. Nothing points out of the domain, so its rules can be unit-tested with no web server and no database. At startup, a composition root (`Program.cs`, `main.ts`, `main.go`, `main.rs`) wires the layers together.

```mermaid
flowchart TB
    http["HTTP layer<br/>routes, two-phase validation, Problem Details<br/><i>model: request/response DTOs</i>"]
    app["Application layer<br/>use cases: list, get, create, replace, patch, delete<br/>defines the ports (interfaces)"]
    domain["Domain layer: depends on nothing<br/>TodoItem and its rules<br/><i>model: domain entity</i>"]
    infra["Infrastructure layer<br/>Postgres repository<br/><i>model: database row</i>"]
    http --> app
    app --> domain
    infra -. implements port .-> app
    infra --> domain
    infra --> db[("Postgres")]
```

Each backend names the same four layers its own way:

| Backend | How the layers are split |
| --- | --- |
| .NET | Separate projects: `Todo.Api`, `Todo.Application`, `Todo.Domain`, `Todo.Infrastructure` |
| Node | Folders: `src/http`, `src/application`, … |
| Go | Packages: `internal/httpapi`, `internal/application`, … |
| Rust | Modules: `http`, `application`, `domain`, `infrastructure` |

Only .NET's compiler stops a layer from using the wrong neighbour. In the other three it is a team habit.

## Engineering decisions, component by component

Every decision below had a real alternative. Each row says what was chosen, why, and what it costs: the cost column is where the class discussion is. The formal records are in [`docs/adr/`](../adr).

### 1. The contract ([`contract/openapi.yaml`](../../contract/openapi.yaml))

| Decision | Why | What it costs |
| --- | --- | --- |
| Write the API description by hand, first, in OpenAPI | One source of truth that no single backend "owns" | Every change touches six places: contract, tests, four backends |
| Pin formats exactly: timestamps with 3 decimals and `Z`, explicit `null`s, exact error messages | Framework defaults differ; without the pin a client could tell backends apart | More rules to learn and keep in sync |
| Errors follow RFC 9457 Problem Details (`type`, `title`, `status`, `detail`, `instance`, `errors`) | A published standard beats an invented format | Each backend has to build this shape itself |
| 400 for a request that can't be parsed, 422 for values that break the rules, 415 for a wrong content type | Tells the client whether to fix the syntax or the data | Students often find the 400/422 line subtle |
| PATCH is JSON Merge Patch: left out = unchanged, `null` = clear | Simple for clients | Every backend must tell "missing" apart from "null", which most languages blur |

### 2. The contract tests ([`contract-tests/`](../../contract-tests), Hurl)

| Decision | Why | What it costs |
| --- | --- | --- |
| Black-box tests: plain HTTP files, no backend code | The same 126 requests run against any backend or the gateway | They can't see inside a backend, so unit tests are still needed |
| Test exact strings and status codes, never "looks about right" | "Identical" only means something if it is checked | Brittle on purpose: a reworded message fails the suite |
| Write the tests before the first backend | The tests define the target; the first backend proves the tests | The first backend also found bugs in the tests |
| A second, small **smoke suite** in JavaScript ([`smoke-tests/`](../../smoke-tests)) next to the Hurl contract suite | One command, one second: "does every operation work on every target right now?" It needs no seed and is gentle on the rate limit | Two suites to keep in step. The smoke suite only checks happy paths, so it can never replace the contract suite |

The same check in both suites shows the trade-off. In Hurl, a test is data: a request and its asserts.

```hurl
PATCH {{base_url}}/api/v1/todos/{{id}}
Content-Type: application/merge-patch+json
{"isCompleted": true}
HTTP 200
[Asserts]
jsonpath "$.isCompleted" == true
```

In JavaScript, a test is code. It is more verbose, but loops, helpers and cleanup come for free. That lets one file run against five targets and pass a single todo item from backend to backend.

```js
const completed = await call(target, 'PATCH', path, {
  json: { isCompleted: true },
  contentType: 'application/merge-patch+json',
});
assertResponse(target, completed, 200);
assertTodoItem(completed.body, { ...body, isCompleted: true });
```

### 3. The database (Postgres, [`db/init`](../../db/init))

| Decision | Why | What it costs |
| --- | --- | --- |
| The database owns its schema: plain SQL scripts run once, at creation | Four backends can't all own one table | A schema change means wiping and reseeding (`make db-reset`); real systems need versioned migrations |
| Fixed seed data: 45 items with fixed ids | Tests can assert exact pages and values | Tests that create data must clean up after themselves |
| Ids are UUIDv7, made by the backend | Unguessable like random UUIDs, but sorted by creation time | Needs a newer library or language version |

### 4. Each backend

| Decision | Why | What it costs |
| --- | --- | --- |
| Clean Architecture: domain, application, infrastructure, HTTP layers | Business rules don't depend on the web framework or the database | More files and mapping code than a single-file app |
| Three separate models: request/response DTO, domain entity, database row | The API, the rules and the table can each change on their own | Mapping code between them |
| Validate in two phases: JSON shape first, value rules second | Gives the contract's exact message for every mistake | Can't just rely on the framework's automatic validation |
| No shared code between backends | Each one can be taken away and run alone | The same logic is written four times |

### 5. The gateway (Kong, [`gateway/kong.yml`](../../gateway/kong.yml))

| Decision | Why | What it costs |
| --- | --- | --- |
| A dedicated gateway, not built in C#, Go, Rust or Node | Neutral: it favours no backend | One more component to learn and run |
| Configuration in one file, no database, admin API off | The whole gateway is visible in code review and reproducible | Changes need a restart instead of a live API call |
| The API key is checked only at the gateway | Backends stay simple and unaware of auth | Calling a backend directly bypasses the key: the network must be trusted |
| Round-robin load balancing with health checks and retries | A stopped backend never shows the client an error | Retries can repeat a request that already reached a backend |
| Rate limit of 60 requests per minute per consumer | Protects the backends | Counters live in one Kong instance; several gateways would need shared storage |

### 6. Tooling

| Decision | Why | What it costs |
| --- | --- | --- |
| Everything runs in Docker; every command goes through `make` | Same commands on every machine | Docker on Windows adds path and line-ending quirks |
| Tools run as throwaway containers (Hurl, linter, code generators, the Rust compiler) | Nothing extra to install on the host | Slower first run while images download |
| Decisions are recorded as short ADRs ([`docs/adr/`](../adr)) | The "why" survives after the people who decided move on | Someone has to write them |

## The four backends side by side

All four pass the same 126-request contract suite, yet they reach it in very different ways. Sizes are this project's own numbers, measured on 2026-11-30.

| | dotnet | node | go | rust |
| --- | --- | --- | --- | --- |
| Language and runtime | C#, .NET 11 | TypeScript, Node 26 | Go 1.27 | Rust 1.99 |
| Type checking | Compiler, strict nullability | `tsc` only checks; Node runs the `.ts` files directly | Compiler | Compiler, plus the borrow checker |
| Web framework | ASP.NET Core Minimal APIs | Fastify | Standard library `net/http` | axum |
| Database access | EF Core (an ORM) | Kysely (a typed query builder) | sqlc (SQL turned into Go code) | sqlx (SQL checked against the real schema at compile time) |
| Value validation | FluentValidation | hand-written checks | go-playground/validator | validator crate |
| OpenAPI document | Generated by the framework | Generated from TypeBox schemas | Written by hand, embedded in the binary | Generated by utoipa from annotations |
| "Left out" vs "null" in PATCH | Custom `Maybe<T>` type | Free: an absent key vs a `null` value | Custom `Optional[T]` type | `Option<Option<T>>`, then a `Change<T>` enum |
| Unit test framework | xUnit | built-in `node:test` | built-in `go test` | built-in `cargo test` |
| Lines of code, source / tests (non-blank) | 1,219 / 272 | 967 / 247 | 1,164 / 360 (+181 generated) | about 1,205 / 272 |
| Direct dependencies | 3 packages | 5 packages | 2 modules | 15 crates |
| Container image | 194 MB | 284 MB | 26 MB | 12 MB |
| Ships as | .NET runtime + app DLLs | Node runtime + `node_modules` + source | One static binary | One static binary |
| Build on a developer laptop | Fast | No build step at all | Fast | Slow first build; this project builds it in a container |

Two patterns to point out:
- **Go and Rust compile to a single file**, so their images are 10 to 20 times smaller.
- **Node needs no build step at all**, but pays for it in image size, and its types are checked only before it runs, never while it runs.

## Good and bad parts of each backend

No backend won outright. Each is strongest exactly where another is weakest, which is the point to discuss. Every item below happened while building this project; each backend's README lists more detail.

### dotnet (C#, ASP.NET Core): [`dotnet/README.md`](../../dotnet/README.md)

**Good**

- **The most "batteries included":** routing, OpenAPI generation, a validation library, logging and dependency injection all come from one well-documented platform.
- **Early error checking:** the compiler plus code analyzers (turned into errors) catch many mistakes before the code runs.
- **Enforced layers:** Clean Architecture maps naturally onto separate projects, and the compiler then enforces which layer may use which.

**Bad**

- **Defaults to switch off:** meeting an exact contract meant overriding 7-digit timestamps, `\u`-escaped emoji, ignored trailing slashes, and bodyless 404/405 responses.
- **UTF-16 lengths:** `string.Length` counts UTF-16 units, so a 200-emoji title counts as 400 characters.
- **More ceremony:** more code than the others for the same small API.

### node (TypeScript, Fastify): [`node/README.md`](../../node/README.md)

**Good**

- **Fastest to start, shortest code** (967 lines). Node 26 runs TypeScript directly, so there is no build step.
- **PATCH for free:** JavaScript's `undefined` vs `null` gives "left out" vs "cleared" without extra types.
- **Modern built-ins** (`crypto.randomUUIDv7()`, `Temporal` dates) replaced whole libraries.

**Bad**

- **Types are checked before running, not while running**, so wrong data from outside still needs runtime checks.
- **Surprises in the language itself:**
  - plain objects reorder number-like keys
  - `trim()` removes a character the Unicode standard says it shouldn't
  - the database driver shifted dates by the time zone
- **A crash on database restart:** one unhandled `'error'` event took down the whole process. It was found only by stopping Postgres on purpose.
- **The largest image** (284 MB): the runtime, the dependencies and the source all ship.

### go (standard library, sqlc): [`go/README.md`](../../go/README.md)

**Good**

- **Very little magic:** plain functions, a standard-library router, two dependencies. Easy to read top to bottom.
- **Typed SQL you write yourself:** sqlc turns hand-written SQL into typed Go code, so you keep full control of the SQL and still get type safety.
- **Small and robust:** a 26 MB image holding one static binary, quick builds, and it recovered from a database restart with no extra code.

**Bad**

- **Verbose:** every error is checked by hand (`if err != nil`), and there is no built-in "optional" type, so PATCH needed a custom one.
- **A hand-written OpenAPI document:** there is no standard way to generate one from code, so this backend's document can drift.
- **Small traps:**
  - `uuid.Parse` accepts several id formats
  - the router's own 405 includes HEAD
  - `gofmt -l` reports a problem but still exits 0

### rust (axum, sqlx): [`rust/README.md`](../../rust/README.md)

**Good**

- **The strongest compile-time guarantees:** sqlx checks every SQL query against the real table while compiling, and the type system makes "left out" vs "null" explicit.
- **The smallest and fastest artifact:** a 12 MB image, one static binary.
- **Rules met by default:** the standard library already gave the contract's key order, Unicode trimming and code-point length.

**Bad**

- **The steepest learning curve, and the most dependencies** (15 crates), even though the code is about as long as the others.
- **Slow first builds and a fragile toolchain setup:** on the Windows machine used here it couldn't build native crates, so all Rust builds run in a Linux container.
- **Saved query metadata:** compile-time query checking needs a live database, or saved query metadata (`.sqlx/`) that must be refreshed after every query change.

## Why "identical" was hard

Twelve small rules each caught at least one backend. Most were found only because the shared test suite checked exact output. Framework defaults are reasonable, but they differ, and a client can see every difference.

| Contract rule | The default that breaks it | Backends caught |
| --- | --- | --- |
| Timestamps have exactly 3 decimal places (`.740Z`) | .NET writes 7 digits; Go's standard format drops trailing zeros (`.74Z`) | dotnet, go |
| Length is counted in Unicode code points | C# and JavaScript count UTF-16 units (an emoji = 2); Go and Rust `len` counts bytes (an emoji = 4) | all four, avoided by explicit counting |
| Error keys are sorted by code point | .NET's ordinal compare and JavaScript's `sort()` use UTF-16 order; JS objects put number-like keys first | dotnet, node |
| "Left out" and `null` are different in PATCH | A nullable field or pointer can't hold both states | dotnet, go, rust needed a custom type |
| A wrong JSON type (`"title": 123`) is a 422 | Typed body binding rejects it earlier, as a 400 | all four: each reads raw JSON first |
| A malformed id is a 400, not a 404 | A typed route constraint turns it into "route not found"; UUID parsers also accept `{braces}` and no hyphens | dotnet, go, rust |
| A trailing slash is an unknown route (404) | ASP.NET and Fastify match `/todos/` as `/todos` | dotnet, node |
| 405 has `Allow: GET, POST` exactly | Go and axum add `HEAD`; Fastify answers 404 instead of 405 | node, go, rust |
| `Content-Type` exactly `application/problem+json` | Fastify appends `; charset=utf-8`; axum's JSON helper omits it on success | node, rust |
| `page` up to 2,147,483,647 | JavaScript happily accepts larger numbers; C# `int` does not | node |
| A due date stays the same calendar day | Node's Postgres driver reads `date` as local midnight, shifting the day west of UTC | node |
| The API survives a database restart | An unhandled `'error'` event on Node's connection pool kills the process | node |

Lesson for the class: "it works on my machine" and "it passes my tests" are not the same as "it keeps the contract". Only a shared, exact, black-box test suite made these differences visible.

## Discussion questions and exercises

The questions have no single right answer; good answers name a trade-off. The exercises run on the real project.

### Discussion: warm-up

1. The client sees the same JSON from four different programs. Why might a company run more than one implementation of the same API? Why would most never do it?
2. What is the difference between a 400 and a 422? Give an example request for each.
3. Why does the API return `null` for an empty description instead of leaving the field out? Who benefits?

### Discussion: design trade-offs

1. The API key is checked only at the gateway. What could go wrong if someone reached a backend directly? How would you prevent it?
2. The database owns its schema, and a change means wiping the data. When is that acceptable, and what would you use instead in production?
3. Each backend keeps three models (DTO, domain, database row). Is that worth the extra mapping code for an app this small? Where is the line?
4. Go's OpenAPI document is written by hand; the others are generated. Which is more likely to be wrong after six months, and why?
5. Retries make a stopped backend invisible to the client. When could a retry cause harm? (Hint: think about POST.)

### Discussion: comparing the backends

1. You are starting a company with two junior developers. Which of the four stacks would you choose, and what would you give up?
2. Rust caught SQL mistakes at compile time; Node caught nothing until runtime. What is the cost of each kind of safety?
3. Node crashed when the database restarted, and only a deliberate test found it. What other "failure on purpose" tests would you add?

### Exercises

1. **Watch the load balancer.** Run `make up`, then call `GET /api/v1/todos` through `http://localhost:8000` ten times with the key `demo-api-key`, or use `http/gateway.http`. Record the `X-Backend` header each time. What pattern do you see?
2. **Break the contract.** In one backend, change an error message by one word, rebuild it, and run `make test-contract TARGET=<backend>`. Read the failure report. How fast did the tests catch it?
3. **Find a difference.** Try to make two backends answer differently: unusual ids, odd query strings, huge numbers. Anything you find is a real contract bug: write it up as a new test.
4. **Survive a failure.** Run `make test-failover BACKEND=node`. Then stop Postgres with `docker compose stop postgres` and call the API. What does the client see? What does `/health` say?
5. **Add a feature in four languages.** Add a `tags` field (a list of strings) to the contract, the tests, the database and one backend of your choice. Estimate how long the other three would take, then compare with a classmate who picked a different one.
