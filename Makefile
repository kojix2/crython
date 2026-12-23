release ?= ## Compile in release mode
stats ?=   ## Enable statistics output
threads ?= ## Maximum number of threads to use
debug ?=   ## Add symbolic debug info
no-debug ?= ## No symbolic debug info
verbose ?= ## Run specs in verbose mode
link-flags ?= ## Additional flags to pass to the linker
CRYTHON_DEBUG ?= 0 ## Set 1 to enable Crython debug logs
export CRYTHON_DEBUG CRYTHON_PYTHON

O := bin
FLAGS := $(if $(release),--release) \
         $(if $(stats),--stats) \
         $(if $(threads),--threads $(threads)) \
         $(if $(debug),-d) \
         $(if $(no-debug),--no-debug)
VERBOSE := $(if $(verbose),-v )
EXTRA_LINK_FLAGS = $(if $(strip $(LDFLAGS) $(link-flags)),--link-flags "$(strip $(LDFLAGS) $(link-flags))")

EXAMPLES_SOURCES := $(shell find examples -type f -name '*.cr')
EXAMPLES_TARGETS := $(patsubst examples/%.cr, $(O)/%, $(EXAMPLES_SOURCES))

EXAMPLE := $(or $(example),$(word 2,$(MAKECMDGOALS)))

ifneq ($(filter run,$(MAKECMDGOALS)),)
EXTRA_GOALS := $(wordlist 2,$(words $(MAKECMDGOALS)),$(MAKECMDGOALS))
$(foreach goal,$(EXTRA_GOALS),$(eval $(goal):;@:))
endif

.PHONY: all deps test examples run doc clean help doctor $(EXAMPLES_TARGETS)

help:
	@echo "Available targets:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'

all: deps

doctor: ## Show the selected Python and embedded runtime
	@$(BUILD_PATH) crystal run tools/doctor.cr $(EXTRA_LINK_FLAGS)

deps: ## Build dependencies

$(EXAMPLES_TARGETS): $(O)/%: examples/%.cr
	@mkdir -p $(dir $@)
	$(BUILD_PATH) crystal build $(FLAGS) $< $(EXTRA_LINK_FLAGS) -o $@ --error-trace

test: deps ## Run tests
	$(BUILD_PATH) crystal spec $(VERBOSE) $(EXTRA_LINK_FLAGS)

examples: $(DEPS) $(EXAMPLES_TARGETS) ## Build all examples

run: ## Run an example (usage: make run hello args="...")
	@test -n "$(EXAMPLE)" || (echo "example is required (e.g. make run hello)" && exit 1)
	@$(MAKE) $(O)/$(EXAMPLE)
	./$(O)/$(EXAMPLE) $(args)

doc: deps ## Generate crython library documentation
	@echo "Building documentation..."
	$(BUILD_PATH) crystal doc src/crython.cr

clean: ## Clean up built directories and files
	@echo "Cleaning..."
	rm -rf $(O)
	rm -rf ./doc
	rm -rf $(EXAMPLES_TARGETS)
