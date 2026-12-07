ifeq ($(OS),Windows_NT)
GIT_USR_BIN := $(firstword $(wildcard C:/PROGRA~1/Git/usr/bin))
ifneq ($(GIT_USR_BIN),)
SHELL := $(GIT_USR_BIN)/sh.exe
export PATH := $(GIT_USR_BIN);$(PATH)
endif
endif

.DEFAULT_GOAL := help
COMPOSE := docker compose
PROJECT := todo-api

.PHONY: help up down ps logs db-up db-down db-reset db-psql contract-lint test-contract test-smoke test \
	dotnet-build dotnet-test dotnet-lint dotnet-format dotnet-run dotnet-up \
	node-install node-build node-test node-lint node-run node-up \
	go-generate go-build go-test go-lint go-format go-run go-up \
	rust-build rust-test rust-lint rust-format rust-prepare rust-run rust-up \
	gateway-up gateway-validate gateway-reload test-distribution test-failover \
	images-builder images-push images-inspect prod-up prod-down \
	push-dotnet push-node push-go push-rust push-kong push-swagger-ui

HOST_DATABASE_URL := postgres://todo:todo@localhost:5432/todo
DOTNET_SLN := dotnet/Todo.slnx

TARGET ?= gateway
API_KEY ?= demo-api-key
URL_gateway := http://kong:8000
URL_dotnet  := http://dotnet:8080
URL_node    := http://node:8080
URL_rust    := http://rust:8080
URL_go      := http://go:8080
TARGET_URL  ?= $(URL_$(TARGET))
HURL_DELAY  := $(if $(filter gateway,$(TARGET)),--delay 1100,)
HURL        := $(COMPOSE) run --rm hurl --test --jobs 1 --color --variable base_url=$(TARGET_URL)
CORE_TESTS    := $(patsubst contract-tests/%,%,$(sort $(wildcard contract-tests/core/*.hurl)))
GATEWAY_TESTS := $(patsubst contract-tests/%,%,$(sort $(wildcard contract-tests/gateway/*.hurl)))
SMOKE_TARGET   := $(if $(filter file,$(origin TARGET)),all,$(TARGET))
SMOKE_BASE_URL := $(if $(filter file,$(origin TARGET_URL)),,$(TARGET_URL))

##@ General

help: ## List all targets
	@awk 'BEGIN {FS = ":.*## "} \
		/^##@/ { printf "\n%s\n", substr($$0, 5); next } \
		/^[a-zA-Z0-9_%-]+:.*## / { printf "  %-18s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

##@ Whole system (Docker Compose)

up: ## Start every service in the background and wait until healthy
	$(COMPOSE) up -d --build --wait

down: ## Stop and remove all containers (keeps the database volume)
	$(COMPOSE) down

ps: ## Show service status
	$(COMPOSE) ps

logs: ## Follow logs of all services
	$(COMPOSE) logs -f

logs-%: ## Follow logs of one service, e.g. make logs-postgres
	$(COMPOSE) logs -f $*

##@ Database

db-up: ## Start only Postgres and wait until it is healthy
	$(COMPOSE) up -d --wait postgres

db-down: ## Stop Postgres (keeps its data)
	$(COMPOSE) stop postgres

db-reset: ## Wipe the database volume and start Postgres again, re-running schema + seed
	$(COMPOSE) rm -sfv postgres
	-docker volume rm $(PROJECT)_pgdata
	$(COMPOSE) up -d --wait postgres

db-psql: ## Open psql in the Postgres container; run one query with SQL="select 1"
ifdef SQL
	$(COMPOSE) exec -T postgres psql -U todo -d todo -c "$(SQL)"
else
	$(COMPOSE) exec postgres psql -U todo -d todo
endif

##@ All backends

test: dotnet-test node-test go-test rust-test ## Run every backend's unit tests

##@ dotnet backend

dotnet-build: ## Build the .NET solution
	dotnet build $(DOTNET_SLN)

dotnet-test: ## Run .NET unit tests; one test: make dotnet-test FILTER=Create_trims_the_title
	dotnet test $(DOTNET_SLN) $(if $(FILTER),--filter "$(FILTER)",)

dotnet-lint: ## Check .NET formatting (analyzers run as errors on every build)
	dotnet format $(DOTNET_SLN) --verify-no-changes

dotnet-format: ## Apply .NET formatting fixes
	dotnet format $(DOTNET_SLN)

dotnet-run: ## Run the .NET API on the host at :5001 (needs make db-up)
	DATABASE_URL=$(HOST_DATABASE_URL) PORT=5001 dotnet run --project dotnet/src/Todo.Api

dotnet-up: ## Build and start the .NET backend container (and Postgres)
	$(COMPOSE) up -d --build --wait dotnet

##@ node backend

node-install: ## Install Node dependencies from the lockfile
	cd node && npm ci

node-build: ## Type-check the Node backend (no emit: Node runs the .ts sources directly)
	cd node && npm run -s typecheck

node-test: ## Run Node unit tests; one test: make node-test FILTER="trims Unicode"
	cd node && node --test $(if $(FILTER),--test-name-pattern="$(FILTER)",)

node-lint: ## Lint (ESLint, type-aware) and type-check the Node backend
	cd node && npm run -s lint

node-run: ## Run the Node API on the host at :5002 with reload (needs make db-up)
	cd node && DATABASE_URL=$(HOST_DATABASE_URL) PORT=5002 node --watch src/main.ts

node-up: ## Build and start the Node backend container (and Postgres)
	$(COMPOSE) up -d --build --wait node

##@ go backend

go-generate: ## Regenerate the sqlc query code after changing queries.sql or the schema
	$(COMPOSE) run --rm -q sqlc generate

go-build: ## Build the Go backend
	cd go && go build ./...

go-test: ## Run Go unit tests; one test: make go-test FILTER=TestPatch
	cd go && go test ./... $(if $(FILTER),-run "$(FILTER)",)

go-lint: ## Vet the Go backend and check gofmt formatting
	cd go && go vet ./... && { test -z "$$(gofmt -l .)" || { echo "gofmt needed:"; gofmt -l .; exit 1; }; }

go-format: ## Apply gofmt
	cd go && gofmt -w .

go-run: ## Run the Go API on the host at :5004 (needs make db-up)
	cd go && DATABASE_URL=$(HOST_DATABASE_URL) PORT=5004 go run ./cmd/api

go-up: ## Build and start the Go backend container (and Postgres)
	$(COMPOSE) up -d --build --wait go

##@ rust backend (cargo runs in the rust-dev container, not on the host)

RUST_DEV := $(COMPOSE) run --rm -q rust-dev

rust-build: ## Build the Rust backend
	$(RUST_DEV) cargo build

rust-test: ## Run Rust unit tests; one test: make rust-test FILTER=patch_changes
	$(RUST_DEV) cargo test $(FILTER)

rust-lint: ## Clippy (warnings are errors) and rustfmt check
	$(RUST_DEV) sh -c "cargo clippy --all-targets -- -D warnings && cargo fmt --check"

rust-format: ## Apply rustfmt
	$(RUST_DEV) cargo fmt

rust-prepare: db-up ## Refresh the committed .sqlx/ query metadata from the live schema
	$(COMPOSE) run --rm -q -e SQLX_OFFLINE=false rust-dev cargo sqlx prepare

rust-run: db-up ## Run the Rust API at :5003 from the dev container (cargo run)
	$(COMPOSE) run --rm -p 5003:8080 -e PORT=8080 rust-dev cargo run

rust-up: ## Build and start the Rust backend container (and Postgres)
	$(COMPOSE) up -d --build --wait rust

##@ Gateway (Kong, http://localhost:8000, API key: demo-api-key)

gateway-up: ## Start Kong (and the four backends and Postgres it depends on)
	$(COMPOSE) up -d --build --wait kong

gateway-validate: ## Check gateway/kong.yml with `kong config parse`
	MSYS_NO_PATHCONV=1 $(COMPOSE) run --rm -q --no-deps kong kong config parse /kong/kong.yml

gateway-reload: gateway-validate ## Apply changes to gateway/kong.yml (validate, then restart Kong)
	$(COMPOSE) restart kong
	$(COMPOSE) up -d --wait kong

test-distribution: ## Check that Kong spreads requests across all four backends (40 requests)
	sh gateway/tests/distribution.sh

test-failover: ## Stop one backend (BACKEND=rust by default), expect no errors, then restart it
	BACKEND=$(or $(BACKEND),rust) sh gateway/tests/failover.sh

##@ Contract

contract-lint: ## Lint contract/openapi.yaml (Redocly CLI in a container)
	$(COMPOSE) run --rm contract-lint

test-contract: ## Run the contract suite: TARGET=gateway|dotnet|node|rust|go (default gateway), or TARGET_URL=...
	@case "$(TARGET)" in gateway|dotnet|node|rust|go) ;; \
		*) echo "TARGET must be one of: gateway dotnet node rust go"; exit 2 ;; esac
	@echo "Contract tests against $(TARGET) at $(TARGET_URL)"
	$(HURL) $(HURL_DELAY) --header "X-API-Key: $(API_KEY)" \
		--report-html reports/$(TARGET) $(CORE_TESTS)
ifeq ($(TARGET),gateway)
	$(HURL) --variable api_key=$(API_KEY) --report-html reports/gateway-only $(GATEWAY_TESTS)
endif

test-smoke: ## Smoke suite on the running stack: every operation on all four backends and the gateway, or TARGET=gateway|dotnet|node|rust|go
	@case "$(SMOKE_TARGET)" in all|gateway|dotnet|node|rust|go) ;; \
		*) echo "TARGET must be one of: gateway dotnet node rust go (or leave it out for all)"; exit 2 ;; esac
	$(COMPOSE) run --rm -e SMOKE_TARGET=$(SMOKE_TARGET) -e SMOKE_BASE_URL=$(SMOKE_BASE_URL) -e API_KEY=$(API_KEY) smoke

##@ Release images (linux/amd64 + linux/arm64) and the production stack (compose.prod.yaml)

# Override on the command line, e.g. make images-push TAG=1.0.0
REGISTRY  ?= registry-server.micropigmentacion.cc
TAG       ?= latest
PLATFORMS ?= linux/amd64,linux/arm64
BUILDER   := todo-api-builder

images-builder: ## Create the buildx builder that can build for several platforms (once)
	@docker buildx inspect $(BUILDER) >/dev/null 2>&1 || \
		docker buildx create --name $(BUILDER) --driver docker-container --bootstrap

# The database is not built here: compose.prod.yaml uses the official postgres image from Docker Hub.
images-push: push-dotnet push-node push-go push-rust push-kong push-swagger-ui ## Build and push all images for Intel and ARM

push-dotnet: images-builder ## Build and push the .NET backend image
	docker buildx build --builder $(BUILDER) --platform $(PLATFORMS) \
		--tag $(REGISTRY)/todo-api-dotnet:$(TAG) --push ./dotnet

push-node: images-builder ## Build and push the Node backend image
	docker buildx build --builder $(BUILDER) --platform $(PLATFORMS) \
		--tag $(REGISTRY)/todo-api-node:$(TAG) --push ./node

push-go: images-builder ## Build and push the Go backend image
	docker buildx build --builder $(BUILDER) --platform $(PLATFORMS) \
		--tag $(REGISTRY)/todo-api-go:$(TAG) --push ./go

push-rust: images-builder ## Build and push the Rust backend image
	docker buildx build --builder $(BUILDER) --platform $(PLATFORMS) \
		--tag $(REGISTRY)/todo-api-rust:$(TAG) --push ./rust

push-kong: images-builder ## Build and push the gateway image (kong.yml inside)
	docker buildx build --builder $(BUILDER) --platform $(PLATFORMS) \
		--tag $(REGISTRY)/todo-api-kong:$(TAG) --push ./gateway

push-swagger-ui: images-builder ## Build and push the Swagger UI image (openapi.yaml inside)
	docker buildx build --builder $(BUILDER) --platform $(PLATFORMS) \
		--tag $(REGISTRY)/todo-api-swagger-ui:$(TAG) --push ./contract

images-inspect: ## Show which platforms each pushed image has
	docker buildx imagetools inspect $(REGISTRY)/todo-api-dotnet:$(TAG)
	docker buildx imagetools inspect $(REGISTRY)/todo-api-node:$(TAG)
	docker buildx imagetools inspect $(REGISTRY)/todo-api-go:$(TAG)
	docker buildx imagetools inspect $(REGISTRY)/todo-api-rust:$(TAG)
	docker buildx imagetools inspect $(REGISTRY)/todo-api-kong:$(TAG)
	docker buildx imagetools inspect $(REGISTRY)/todo-api-swagger-ui:$(TAG)

prod-up: ## Run compose.prod.yaml locally from the registry images
	REGISTRY=$(REGISTRY) TAG=$(TAG) docker compose -f compose.prod.yaml up -d --wait

prod-down: ## Stop the local production stack (keeps its database volume)
	REGISTRY=$(REGISTRY) TAG=$(TAG) docker compose -f compose.prod.yaml down
