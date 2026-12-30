# Agent workspace Telegram - Project Guidelines

Agent workspace Telegram is an Emacs Lisp package: an [Agent workspace](https://github.com/smyrgeorge/agent-workspace)
crew in a Telegram group, through a bot of the user's that Emacs runs. This file is for agents working **on** this
repository.

## Communication norms

PR and issue conversations are human relationships. The maintainer prefers talking directly to humans.

When contributing:

- Write your own PR descriptions and issue comments. Don't have AI generate them.
- If you used AI to research something, summarize the findings in your own words and give your level of endorsement
  rather than pasting AI output verbatim. Concise, human-written summaries save the maintainer from having to parse
  lengthy generated text.
- Review all code in your PR yourself and vouch for its quality.

## Contributing

This is an Emacs Lisp project. See [CONTRIBUTING.md](CONTRIBUTING.md) for style guidelines, code checks, documentation
and testing. Please adhere to these guidelines.

In short, before a change is done:

- `make deps` once, then `make compile` (each file in an Emacs of its own, warnings are errors, the tests' too),
  `make lint` (package-lint and checkdoc) and `make test` all pass. CI runs them on Emacs 29.1, 30.2, 31.1 and a
  snapshot, against Agent workspace's, Agent UI's and agent-shell's latest commits, so use nothing newer than Emacs
  29.1 without a fallback. `make AGENT_WORKSPACE=~/dev/agent-workspace AGENT_UI=~/dev/agent-ui test` runs them against
  working copies of them.
- The change comes with tests (`tests/agent-workspace-telegram-FILE-tests.el`). A fix comes with a test that fails
  without it. No test reaches Telegram: they talk to a stand-in of its Bot API.
- Tests run with `make test`, in `emacs -Q --batch`. Don't load the test files into a running Emacs: the test helper
  points `user-emacs-directory` at a temp folder and empties git's global config.
- On a Mac with Docker running, `make test` runs them in a Linux container. `TESTS_ON=local make test` runs them on the
  Mac, for a change to what differs there: CI doesn't ([CONTRIBUTING.md](CONTRIBUTING.md#on-a-mac-in-docker)).
- A change to what users do, see or set updates [docs/](docs/) with it.
- Records are plists (`plist-get`). JSON from Telegram is read as alists and turned into plists where it comes in.
- Agent workspace and Agent UI are used only through their public functions, never an `agent-workspace--` or
  `agent-ui--` one. What's missing there is proposed there first.
- The bot's token is a secret: never in a command line, a message, a log or a test's output.
- A new file starts with the header the others have, with `;; Assisted-by: TOOL:MODEL` under its Author line when an
  AI tool helped write it.
