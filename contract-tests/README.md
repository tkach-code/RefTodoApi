# Contract tests

A black-box [Hurl](https://hurl.dev) suite that checks a backend, or the gateway, against `contract/openapi.yaml` and `.scratch/todo-api/spec.md`. It defines what "behaves identically" means: every backend must pass the same files unchanged.

```sh
make test-contract                 # through Kong (default TARGET=gateway), core + gateway-only
make test-contract TARGET=dotnet   # one backend directly: dotnet | node | rust | go
make test-contract TARGET_URL=http://host.docker.internal:5001   # a backend running on the host
```

HTML reports go to `contract-tests/reports/<target>/index.html` (git-ignored).

## Layout

- `core/`: runs against every target. Files run one at a time, in name order.
  - `01-list.hurl` must see the **untouched seed** (45 items). After a failed run that left items behind, run `make db-reset`.
  - Every other file creates its own todo items and deletes them at the end.
- `gateway/`: runs only for `TARGET=gateway`, without the global `X-API-Key` header, so missing and wrong keys can be tested. `02-rate-limit.hurl` runs last because it uses up the current minute's allowance.

## Variables

- `base_url`: set by the Makefile from `TARGET` / `TARGET_URL`.
- `api_key`: used by `gateway/` files. The core files get the key as a global `--header` instead.

## Writing tests

- Assert exact strings from the spec. Never loosen an assertion to make one backend pass: fix the backend, or change the contract and every backend.
- `jsonpath "$.x" == null` fails on a missing field, so it also checks that empty fields are sent as explicit nulls.
- `08-validation.hurl` holds long literal strings (200/201 code points, 2000/2001 characters). The emoji titles check that length counts code points, not UTF-16 units.
