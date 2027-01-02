# Contributing to Agent workspace Telegram

## Before contributing

When submitting a PR, please keep the checkboxes from the [PR template](.github/PULL_REQUEST_TEMPLATE.md) and check
them off as applicable.

Before implementing a new feature, please **file a [feature request](https://github.com/smyrgeorge/agent-workspace-telegram/issues/new/choose)
first** to discuss the proposal: the problem, the solution you have in mind, and whether it changes how a linked group
or its topics work today. This helps ensure alignment with the project's direction and prevents unnecessary work.

As the maintainer, I must be mindful of every feature I accept, since I inherit the code to maintain it. Some features
are better suited elsewhere: in [Agent workspace](https://github.com/smyrgeorge/agent-workspace) itself, when it's
about the crew rather than Telegram, or in a package of your own. I'll gladly link to it.

## Getting set up

You need Emacs 29.1 or later and `git`. `make melpazoid` also needs Docker and python3.

```sh
make deps      # clone the dependencies into .deps/ (Agent workspace, Agent UI, agent-shell, acp, shell-maker, vui, ...)
make compile   # byte-compile every file in an Emacs of its own, the tests too, warnings as errors
make lint      # package-lint and checkdoc
make test      # the unit tests, in emacs -Q --batch
make melpazoid # the checks MELPA's reviewers run (Docker; Agent UI and Agent workspace installed first)
```

To work against your own checkouts of Agent workspace and Agent UI, set `AGENT_WORKSPACE` and `AGENT_UI`:
`make AGENT_WORKSPACE=~/dev/agent-workspace AGENT_UI=~/dev/agent-ui test`. To use your own checkouts of the other
dependencies, override `DEPS`.

## Style (or personal preference TBH)

There are lots of ways to accomplish things in Emacs Lisp. Some of the following are merely preferences, but as the
maintainer, it really simplifies things for me when the code base does each thing one way.

### Records are plists

What the package keeps (a crew's group, a topic, a message it sent) is a plist. Please stick with plists and
`plist-get` for new records, rather than alists or new structs. JSON from Telegram's Bot API is read where it comes in
and turned into a plist there, its `message_thread_id` becoming `:message-thread-id`. Agent workspace's agents are its
structs: read them with its accessors (`agent-workspace-agent-name`).

### Use `:kebab-case` keywords

The package's own keys are `:kebab-case` keywords. Telegram's names (`chat_id`, `reply_markup`) stay as they are where
they're read or written, and nowhere else.

### cl-lib, seq.el and subr-x, and no new dependencies

The code base uses `cl-lib`, `seq.el` and `subr-x`.

Please don't add a dependency. `Package-Requires` is Emacs 29.1 and Agent workspace, and every user installs what's
listed there. What only some users have is used when it's there and never required: `(require 'FEATURE nil t)`,
`fboundp` checks, and `declare-function`. If you think a new dependency is worth it, say so in an issue first.

### Flatten `when`/`if`/`let` blocks

Overall, try to flatten things. Look out for unnecessarily nested blocks and flatten them if possible. LLMs are
especially generous with nesting. For example, prefer `when-let*` over nested `let` + `when` to reduce indentation and
improve readability.

```elisp
;; Avoid
(let ((topic (plist-get group :topic)))
  (when topic
    (agent-workspace-telegram--send topic text)))

;; Prefer (flatten let + when into when-let*)
(when-let* ((topic (plist-get group :topic)))
  (agent-workspace-telegram--send topic text))
```

Similarly, flatten `when-let*` + a nested `when` or `unless` by using boolean guard clauses as bindings in `when-let*`.

```elisp
;; Avoid
(when-let* ((text (plist-get message :text)))
  (unless (string-empty-p text)
    (insert text)))

;; Prefer (use a boolean binding as a guard clause)
(when-let* ((text (plist-get message :text))
            ((not (string-empty-p text))))
  (insert text))
```

### Prefer `let` over `let*`

Only use `let*` when bindings depend on each other. LLMs tend to default to `let*` even when there are no dependencies
between bindings.

For conditional bindings, use `when-let*` and `if-let*`. The non-star `when-let` and `if-let` are obsolete as of
Emacs 31.1, and CI byte-compiles on 31.1 with warnings as errors.

### Avoid unnecessary `let`/local variables

Prefer inlining single-use expressions rather than binding them in a `let`, unless the binding significantly improves
readability. LLMs tend to introduce local variables for something like a struct's accessor or `plist-get` (the
equivalent of saving `foo.someField` to a local variable in other languages).

### Prefer `when`/`unless` over single-branch `if`

Use `when` or `unless` instead of `if` when there's only one branch.

### Errors say what's wrong and what to do

Signal them with `user-error`, saying what's wrong and what would be right. Don't silence errors with
`ignore-errors`. Check for the failure first, catch only the error you expect with `condition-case`, or demote it with
a message saying what failed. A failure reaching Telegram (offline, a message refused) is said once, never retried in a
tight loop.

### The bot's token is a secret

The token never appears in a command line (a process's arguments), a message, a log, a backtrace or a test's output.
It's read from where the user keeps it when it's needed, and shown as `[redacted]` anywhere it could leak.

### Names

Public names start with `agent-workspace-telegram-`, internal ones with `agent-workspace-telegram--`. Hook functions
end in `-h` and advice in `-a`.

Public functions and hooks are documented in [docs/lisp.md](docs/lisp.md), and users' configurations call them. Treat
their names and arguments as an API: don't rename them or change their arguments in passing.

### Agent workspace's and Agent UI's public functions only

Agent workspace Telegram uses Agent workspace and Agent UI only through their public functions: none of their
`agent-workspace--` or `agent-ui--` ones. When they lack what you need, propose a public function there first. CI runs
against their latest commits, so it notices when they change.

### Avoid premature customization

Don't add a `defcustom` for a new feature right away. Start with opinionated defaults and let the feature settle before
opening it up for customization. Every `defcustom` becomes public API to maintain. When one is warranted, add it to
[docs/customization.md](docs/customization.md), which lists every option.

### Docstrings: checkdoc-clean, with examples

`make checkdoc` must pass on Emacs 29 and 30, whose checkdoc wants docstring lines within 80 columns and a first line
that's a complete sentence. They measure a line as it is in the file, an escaped quote (`\"`) counting 2. Emacs 31's
checkdoc doesn't measure lines, so `make checkdoc` measures them there as 29 and 30 do.

Include concrete examples in docstrings, so readers can understand a function without reading its implementation.

### Comments say why; no LLM-generated comments or emojis

A comment says why the code is the way it is, not what the next line does. Remove comments obviously written by an
LLM (such as ones referencing "previous code" or restating the obvious). Avoid emojis in code; what the bot sends may
use them where Telegram's own apps do.

### File headers

A new file of the package starts with the same header as the others: its name and summary with
`lexical-binding: t`, the copyright, `Author:`, `Assisted-by: TOOL:MODEL` when an AI tool helped write it, `URL:`, the
GPL notice, a `Commentary:` saying what the file is for, and the closing `provide` and `;;; FILE.el ends here`. A test
file has the shorter header the other tests have.

### Code/feature consistency

Please look for a similar feature in the code base and follow its pattern where possible.

### Keep PRs small and focused

Prefer smaller PRs whenever possible. They're easier to review and less likely to introduce issues. If a change can be
split into independent steps, submit them as separate PRs.

Don't include unrelated changes (whitespace, indentation, formatting) in your PR. If you'd like to do a cleanup, please
submit it as a separate PR.

Commit subjects name the area, then say what's true after the change, in one line, such as
`Topics: an agent renamed renames its topic`. Add the issue's number when there is one: `(#42)`.

## Code checks

Before submitting a PR, please run:

```sh
make compile   # byte-compile warnings are errors, for the package and its tests
make lint      # package-lint and checkdoc
make test
```

`make compile` runs `scripts/compile.sh`: each file in an Emacs of its own, `JOBS` at a time (default: the number of
CPUs; `JOBS=1`: one after the other). A file failing doesn't stop the others, and what it said is shown whole, under its
name. The old `.elc` are removed first and the new ones put in place at the end, so the result doesn't depend on the
order the files are compiled in.

CI runs the same on Emacs 29.1, 30.2, 31.1 and a snapshot, against Agent workspace's, Agent UI's and agent-shell's
latest commits, plus melpazoid. Code must work on Emacs 29.1, the oldest version supported: use nothing newer without a
fallback.

## Personally review your own code

If you're using LLM-assisted tools to write code, personally review the code yourself before submitting a PR. Make sure
you understand the code and are in a position to explain what it does and how it does it, and that you will personally
vouch for its quality.

## Tests

Every change comes with tests: a new feature, tests for it; a fix, a test that fails without it.

Tests live under the `tests` directory, one file for each source file (`tests/agent-workspace-telegram-FILE-tests.el`),
named `agent-workspace-telegram-FILE/what-it-checks`:

```sh
ls tests/*-tests.el
```

`tests/agent-workspace-telegram-test-helper.el` is loaded first. It gives each run a temp folder of its own, and loads
the package with Agent workspace under it. No test reaches Telegram.

## Running tests

```sh
make test          # every test, in emacs -Q --batch: a test file in an Emacs of its own, as many at once as CPUs
make test JOBS=1   # all in one Emacs, one file after the other
make test TEST_FILES="tests/agent-workspace-telegram-test-helper.el tests/agent-workspace-telegram-tests.el"   # one file's
```

`make test` runs `scripts/test.sh`: `JOBS` Emacs at a time (default: the number of CPUs), a test file each, with a
temp folder of its own, the slowest first (their times kept from the last run in `.test-times`, or in the file
`TEST_TIMES` names: give several checkouts the same one, and a new one starts with the others' times). It says each
file's result as it ends, then one summary of all: each unexpected result named with its file, after that file's log.

It keeps the tests out of reach of your Emacs server. Each test Emacs gets an `XDG_RUNTIME_DIR` and a `TMPDIR` of its
own (where Emacs puts its server's socket and `emacsclient` looks for it), and no `EMACS_SOCKET_NAME`. If your socket
was deleted or made anew during the run, the run fails and says so: `M-x server-start` makes it again.

Run the tests in batch, not in your own Emacs: the test helper points `user-emacs-directory` and
`temporary-file-directory` at a temp folder and sets git's global config to none, which you don't want in your
session.

### On a Mac, in Docker

On a Mac with Docker running, `make test` runs the tests in a Linux container (`scripts/test-docker.sh`), where programs
start faster. The output, the exit status and the variables are the same: `TEST_FILES`, `JOBS`, `TEST_TIMES`,
`AGENT_WORKSPACE`, `AGENT_UI` and `DEPS`.

- **Without Docker** (not installed, or not running), they run on the Mac, and a line says so. The same with an
  `EMACS` of your own.
- **On the Mac on purpose:** `TESTS_ON=local make test`. A change that touches what differs there (processes, files,
  sockets, the display) needs it: CI runs the tests on Ubuntu only, so nothing else runs them on macOS.
- **In Docker or not at all:** `TESTS_ON=docker make test`, on Linux too. Without Docker it fails and says why, and runs
  no test. It's refused with an `EMACS` of your own, as the container has its own.
- **A test that fails in Docker is a failure.** It isn't run again on the Mac.
- **Its image** has Emacs 31.1 (`scripts/test.Dockerfile`). It's built the first time, in two minutes or so, and again
  when that file changes. `TESTS_IMAGE` names another; one named `doom-config-tests`, the maintainer's, is used when
  it's there.
- **The tests get a copy of your checkout.** What they write there is gone with the container. A failed run's logs are
  on the Mac, at the path it prints.

On Linux, `make test` runs them directly. With `TESTS_ON=docker` it runs them in the same container, as your user, so
it needs only `make` and Docker there.

## Documentation

The user's documentation is in [docs/](docs/) and the [README](README.md). Keep it in step with the code:

- Setting it up, and what it does in Telegram: [docs/getting-started.md](docs/getting-started.md).
- Options: [docs/customization.md](docs/customization.md). Public functions and hooks: [docs/lisp.md](docs/lisp.md).
