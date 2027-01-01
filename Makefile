.DEFAULT_GOAL := help

TEMP_DIR := ./.tmp

# Tool versions #################################
BENCHSTAT_VERSION := v0.0.0-20261209194708-331cfee220ce
GOLICENSES_VERSION := v5.0.1
GOLICENSES_INSTALLER_REVISION := f3d1abdad6455115783470b622a52d66323680bb
GOLANGCILINT_VERSION := v2.16.0
GOIMPORTS_VERSION := v0.54.0

# Formatting variables #################################
BOLD := $(shell tput -T linux bold)
PURPLE := $(shell tput -T linux setaf 5)
GREEN := $(shell tput -T linux setaf 2)
CYAN := $(shell tput -T linux setaf 6)
RED := $(shell tput -T linux setaf 1)
RESET := $(shell tput -T linux sgr0)
TITLE := $(BOLD)$(PURPLE)
SUCCESS := $(BOLD)$(GREEN)

define title
	@printf "$(TITLE)%s$(RESET)\n" "$(1)"
endef

# Test variables #################################
COVERAGE_THRESHOLD := 95  # the quality gate lower threshold for unit test total % coverage (by function statements)

# Tool commands #################################
LINT_CMD := $(TEMP_DIR)/golangci-lint run --timeout 5m
GOIMPORTS_CMD := $(TEMP_DIR)/goimports


## Bootstrapping targets #################################

.PHONY: bootstrap
bootstrap: $(TEMP_DIR) bootstrap-go bootstrap-tools ## Download and install all tooling dependencies (+ prep tooling in the ./tmp dir)
	$(call title,Bootstrapping dependencies)

.PHONY: bootstrap-go
bootstrap-go:
	go mod download

$(TEMP_DIR):
	mkdir -p $@

.PHONY: bootstrap-tools
bootstrap-tools: $(TEMP_DIR)
	GOBIN=$(realpath $(TEMP_DIR)) go install golang.org/x/perf/cmd/benchstat@$(BENCHSTAT_VERSION)
	curl -sSfL https://raw.githubusercontent.com/khulnasoft/go-licenses/$(GOLICENSES_INSTALLER_REVISION)/golicenses.sh -o $(TEMP_DIR)/golicenses-installer.sh
	sh $(TEMP_DIR)/golicenses-installer.sh -b $(TEMP_DIR)/ $(GOLICENSES_VERSION)
	GOBIN=$(realpath $(TEMP_DIR)) go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@$(GOLANGCILINT_VERSION)
	GOBIN=$(realpath $(TEMP_DIR)) go install golang.org/x/tools/cmd/goimports@$(GOIMPORTS_VERSION)

## Static analysis targets #################################

.PHONY: static-analysis
static-analysis: check-go-mod-tidy check-licenses vet  ## Run all static analysis checks

.PHONY: lint
lint: $(TEMP_DIR) ## Run gofmt + golangci lint checks
	$(call title,Running linters)
	# ensure there are no go fmt differences
	@printf "files with gofmt issues: [$(shell gofmt -l -s .)]\n"
	@test -z "$(shell gofmt -l -s .)"

	# run all golangci-lint rules
	$(LINT_CMD)
	@[ -z "$(shell $(GOIMPORTS_CMD) -d .)" ] || (echo "goimports needs to be fixed" && false)

	# go tooling does not play well with certain filename characters, ensure the common cases don't result in future "go get" failures
	$(eval MALFORMED_FILENAMES := $(shell find . | grep -e ':'))
	@bash -c "[[ '$(MALFORMED_FILENAMES)' == '' ]] || (printf '\nfound unsupported filename characters:\n$(MALFORMED_FILENAMES)\n\n' && false)"

.PHONY: format
format: $(TEMP_DIR) ## Auto-format all source code
	$(call title,Running formatting)
	gofmt -w -s .
	$(GOIMPORTS_CMD) -w .
	go mod tidy

.PHONY: lint-fix
lint-fix: format ## Auto-format all source code + run golangci lint fixers
	$(call title,Running lint fixers)
	$(LINT_CMD) --fix


.PHONY: check-licenses
check-licenses:  ## Ensure transitive dependencies are compliant with the current license policy
	$(call title,Checking for license compliance)
	$(TEMP_DIR)/golicenses check ./...

.PHONY: vet
vet:  ## Run Go's static checks
	go vet ./...


## Testing targets #################################

.PHONY: build
build:  ## Compile all Go packages for the current platform
	go build ./...

.PHONY: unit
unit: $(TEMP_DIR)  ## Run unit tests (with coverage)
	$(call title,Running unit tests)
	go test -coverprofile $(TEMP_DIR)/unit-coverage-details.txt ./...
	@.github/scripts/coverage.py $(COVERAGE_THRESHOLD) $(TEMP_DIR)/unit-coverage-details.txt

.PHONY: check-go-mod-tidy
check-go-mod-tidy:
	@ .github/scripts/go-mod-tidy-check.sh && echo "go.mod and go.sum are tidy!"


## Go package targets #################################

.PHONY: test
test:  ## Run root module tests
	@go test -v ./...

.PHONY: bench
bench: ## Run benchmarks. See https://pkg.go.dev/cmd/go#hdr-Testing_flags
	go test ./... -bench . -benchtime 5s -timeout 0 -run=XXX -cpu 1 -benchmem


## Halp! #################################

.PHONY: help
help:  ## Display this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "$(BOLD)$(CYAN)%-25s$(RESET)%s\n", $$1, $$2}'