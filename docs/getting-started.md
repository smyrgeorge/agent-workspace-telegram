# Getting started

Agent workspace Telegram is at its very start: it installs and loads, and does nothing yet. This page grows with it:
making the bot, linking a crew to a group, and what each topic shows.

## Requirements

- Emacs 29.1 or later.
- [Agent workspace](https://github.com/smyrgeorge/agent-workspace), and [Agent UI](https://github.com/smyrgeorge/agent-ui)
  under it. Neither is on MELPA yet: install them from GitHub first ([Agent workspace's
  install](https://github.com/smyrgeorge/agent-workspace#install)).
- A Telegram account, and a bot you make with [@BotFather](https://t.me/BotFather).

## Installing

With `package-vc` (Emacs 29+), once Agent workspace and Agent UI are installed:

```elisp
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

## Setting it up

```elisp
(require 'agent-workspace-telegram)
```
