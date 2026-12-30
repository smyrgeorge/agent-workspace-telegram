# Agent workspace Telegram

**A crew of coding agents in a Telegram group.**

Agent workspace Telegram brings an [Agent workspace](https://github.com/smyrgeorge/agent-workspace) crew to your
phone. A bot of yours, run by Emacs, links a crew to a Telegram group of its own: each agent gets a topic there, where
you talk to it, see its answers and answer its raised hands, and the crew as a whole has topics for its agents, its
activity, its requests, its issues and its pulse. Your agents never use your account: they reach you through the bot,
which talks to you alone.

It's an [extension of Agent workspace](https://github.com/smyrgeorge/agent-workspace#extensions): a package of its own,
built on Agent workspace's public functions and hooks alone
([its Emacs Lisp interface](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/lisp.md)). Agent workspace
works the same without it.

## Requirements

- Emacs 29.1 or later.
- [Agent workspace](https://github.com/smyrgeorge/agent-workspace) and [Agent UI](https://github.com/smyrgeorge/agent-ui),
  not on MELPA yet: install them from GitHub first.
- A Telegram account, and a bot you make with [@BotFather](https://t.me/BotFather).
- `curl`; `qrencode` to draw a link's QR code (optional).

## Install

Agent workspace Telegram, Agent workspace and Agent UI aren't on MELPA yet. Install them from GitHub.

With `package-vc` (Emacs 29+):

```elisp
(package-vc-install "https://github.com/smyrgeorge/agent-ui")
(package-vc-install "https://github.com/smyrgeorge/agent-workspace")
(package-vc-install "https://github.com/smyrgeorge/agent-workspace-telegram")
```

With `use-package` (Emacs 30+):

```elisp
(use-package agent-workspace-telegram
  :vc (:url "https://github.com/smyrgeorge/agent-workspace-telegram" :rev :newest))
```

With [straight.el](https://github.com/radian-software/straight.el):

```elisp
(straight-use-package
 '(agent-workspace-telegram :host github :repo "smyrgeorge/agent-workspace-telegram"))
```

With Doom Emacs, in `packages.el`:

```elisp
(package! agent-workspace-telegram
  :recipe (:host github :repo "smyrgeorge/agent-workspace-telegram"))
```

Agent workspace and Agent UI need recipes of their own: see [Agent workspace's install](https://github.com/smyrgeorge/agent-workspace#install).

## Setup

```elisp
(require 'agent-workspace-telegram)
(agent-workspace-telegram-mode 1)
```

Then `M-x agent-workspace-telegram-bot-setup` once (your bot, paired with you), and `M-x agent-workspace-telegram-crew-link` once per crew
(its group). [Getting started](docs/getting-started.md) says more.

## Documentation

- [Getting started](docs/getting-started.md)
- [The bot](docs/the-bot.md), [a crew in a group](docs/groups.md), [the crew's topics](docs/topics.md)
- [Customization](docs/customization.md), [the Emacs Lisp interface](docs/lisp.md)

## Development

```sh
make deps        # clone the dependencies into .deps/
make compile     # byte-compile, warnings as errors, several files at once (JOBS=1: one by one)
make lint        # package-lint and checkdoc
make test        # the unit tests, in emacs -Q, a file per Emacs (JOBS=1: in one); on a Mac, in Docker
make AGENT_WORKSPACE=~/dev/agent-workspace AGENT_UI=~/dev/agent-ui test   # against working copies of them
make melpazoid   # the checks MELPA's reviewers run (scripts/melpazoid.sh: Docker; Agent UI and Agent workspace installed first)
scripts/release.sh   # a release: agent-workspace-telegram.el's version tagged (vX.Y.Z) and pushed, checked first
```

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
