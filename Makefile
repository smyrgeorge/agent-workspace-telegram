EMACS ?= emacs
DEPS_DIR ?= .deps
# Agent workspace and Agent UI: their clones in .deps/, or your working copies
# (make AGENT_WORKSPACE=~/dev/agent-workspace AGENT_UI=~/dev/agent-ui test).
AGENT_WORKSPACE ?= $(DEPS_DIR)/agent-workspace
AGENT_UI ?= $(DEPS_DIR)/agent-ui
DEPS ?= $(AGENT_WORKSPACE) $(AGENT_UI) $(DEPS_DIR)/agent-shell $(DEPS_DIR)/acp \
        $(DEPS_DIR)/shell-maker $(DEPS_DIR)/vui
LOAD_PATH = -L . $(addprefix -L ,$(DEPS))

ELS = $(filter-out agent-workspace-telegram-autoloads.el,$(sort $(wildcard agent-workspace-telegram*.el)))
TEST_FILES = tests/agent-workspace-telegram-test-helper.el $(sort $(wildcard tests/*-tests.el))

BATCH = $(EMACS) -Q --batch --eval '(setq load-prefer-newer t)' $(LOAD_PATH)

.PHONY: all deps compile lint package-lint checkdoc melpazoid test clean

all: compile lint test

# The dependencies, cloned once into .deps/ (or point DEPS at your own).
deps:
	@mkdir -p $(DEPS_DIR)
	@test -d $(AGENT_WORKSPACE) || git clone --depth 1 https://github.com/smyrgeorge/agent-workspace $(AGENT_WORKSPACE)
	@test -d $(AGENT_UI) || git clone --depth 1 https://github.com/smyrgeorge/agent-ui $(AGENT_UI)
	@test -d $(DEPS_DIR)/agent-shell || git clone --depth 1 https://github.com/xenodium/agent-shell $(DEPS_DIR)/agent-shell
	@test -d $(DEPS_DIR)/acp || git clone --depth 1 https://github.com/xenodium/acp.el $(DEPS_DIR)/acp
	@test -d $(DEPS_DIR)/shell-maker || git clone --depth 1 https://github.com/xenodium/shell-maker $(DEPS_DIR)/shell-maker
	@test -d $(DEPS_DIR)/vui || git clone --depth 1 https://github.com/d12frosted/vui.el $(DEPS_DIR)/vui
	@test -d $(DEPS_DIR)/package-lint || git clone --depth 1 https://github.com/purcell/package-lint $(DEPS_DIR)/package-lint

# Every file byte-compiled, a warning an error, each in an Emacs of its own
# (as a package manager may build them: a macro or a struct of another part
# known only through its require), JOBS at a time (scripts/compile.sh;
# JOBS=1, one after the other): the package's, then its tests' (not in the
# package, nor checked by MELPA: kept as clean).
compile:
	@status=0; \
	scripts/compile.sh $(BATCH) -- $(ELS) || status=1; \
	scripts/compile.sh $(BATCH) -L tests -- $(wildcard tests/*.el) || status=1; \
	exit $$status

lint: package-lint checkdoc

# Agent workspace and Agent UI aren't on MELPA yet: their dependency taken
# as installable, the rest checked against MELPA's index
# (scripts/package-lint-batch.el).
package-lint:
	$(BATCH) -L $(DEPS_DIR)/package-lint \
	  --eval "(require 'package)" \
	  --eval "(add-to-list 'package-archives '(\"melpa\" . \"https://melpa.org/packages/\") t)" \
	  --eval "(package-initialize)" \
	  --eval "(unless package-archive-contents (package-refresh-contents))" \
	  --eval "(require 'package-lint)" \
	  --eval "(setq package-lint-main-file \"agent-workspace-telegram.el\")" \
	  -l scripts/package-lint-batch.el \
	  -f package-lint-batch-and-exit $(ELS)

# The checks MELPA's reviewers run on its recipe (needs Docker), as CI does
# (scripts/melpazoid.sh: Agent UI and Agent workspace, not on MELPA yet,
# installed from AGENT_UI and AGENT_WORKSPACE first): a warning fails it.
melpazoid:
	DEPS_DIR=$(DEPS_DIR) AGENT_UI=$(AGENT_UI) AGENT_WORKSPACE=$(AGENT_WORKSPACE) scripts/melpazoid.sh

checkdoc:
	$(BATCH) -l scripts/checkdoc-batch.el $(ELS)

# Each test file in an Emacs of its own, out of reach of the user's Emacs
# server, JOBS at a time (scripts/test.sh); JOBS=1, all in one Emacs.
# On a Mac with Docker running, in a container (scripts/test-docker.sh);
# TESTS_ON=local: on the Mac; TESTS_ON=docker: in a container, on Linux too,
# or not at all.
test:
	@scripts/test-docker.sh scripts/test.sh $(BATCH) -L tests -- $(TEST_FILES)

clean:
	rm -f *.elc tests/*.elc test-results*.xml
