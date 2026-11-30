# Smoke tests

A quick check that the running Docker stack works: every operation, called once with a valid request, on each of the four backends directly and through the gateway. About 50 tests in one second. Plain JavaScript on Node's built-in test runner (`node:test`, `fetch`, `node:assert`), with no dependencies to install.

It answers "does it work?". The [contract suite](../contract-tests/README.md) (Hurl) answers "does it follow the contract exactly?": every error, validation message and format rule. The two suites don't repeat each other's work.

```sh
make up                       # the stack must be running: the suite never starts or rebuilds anything
make test-smoke               # all four backends, the gateway, and the cross-backend test
make test-smoke TARGET=go     # one target: gateway | dotnet | node | rust | go
make test-smoke TARGET=dotnet TARGET_URL=http://host.docker.internal:5001   # a backend run on the host
```

```sh
cd smoke-tests && node --test --test-concurrency=1                  # all targets
SMOKE_TARGET=go node --test --test-concurrency=1                    # one target
node --test --test-concurrency=1 --test-name-pattern="PATCH"        # one test
```
