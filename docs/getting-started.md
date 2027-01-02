# Getting started

Agent workspace Telegram brings an [Agent workspace](https://github.com/smyrgeorge/agent-workspace) crew to a Telegram
group: a bot of yours, run by Emacs, through which the crew's agents reach you on your phone, each in a topic you
open. This page installs it, makes your bot and links a crew to a group.

## Requirements

- Emacs 29.1 or later.
- [Agent workspace](https://github.com/smyrgeorge/agent-workspace), and [Agent UI](https://github.com/smyrgeorge/agent-ui)
  under it. Neither is on MELPA yet: install them from GitHub first ([Agent workspace's
  install](https://github.com/smyrgeorge/agent-workspace#install)).
- A Telegram account, and a bot you make with [@BotFather](https://t.me/BotFather).
- `curl`, for the bot's calls to Telegram. `qrencode` draws a link's QR code to scan with your phone (optional: the link
  alone without it).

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

Turn its mode on in your init file. It loads the package's parts and ties them to Agent workspace; loading the package
alone changes nothing.

```elisp
(require 'agent-workspace-telegram)
(agent-workspace-telegram-mode 1)
```

Then, once:

1. **Your bot.** In Telegram, open [@BotFather](https://t.me/BotFather), send `/newbot` and follow its steps: it gives
   you a token. In Emacs, `M-x agent-workspace-telegram-bot-setup` and paste it. Scan the QR code it shows with your phone (or
   open its link), then press **Start** in Telegram: you're paired, the only one the bot talks to
   ([The bot](the-bot.md)).
2. **A crew's group**, once per crew. In Telegram, make a group and turn its **Topics** on (its settings). In Emacs, in
   the crew's project, `M-x agent-workspace-telegram-crew-link`, then scan its QR code (or open its link), pick the group
   and confirm the bot as its admin. Its lead gets a topic there; press **💬 Chat** on another agent's
   message in **Agents** to open its own ([A crew in a group](groups.md)).

With the mode on, the bot runs while a crew is open in this Emacs, and in one Emacs at a time ([When it
runs](the-bot.md#when-it-runs)). Your presence (at Emacs or away) decides what reaches you by itself: tell the package where you keep it ([Your
presence](the-bot.md#your-presence)).

What the group holds:

- [A crew in a group](groups.md): talking to an agent, its raised hands, its thread, its card and live message.
- [The crew's topics](topics.md): Agents, Monitors, Activity, Requests, Issues and Pulse.
- [The bot](the-bot.md): its setup, how an agent's Markdown shows, your presence, its commands, the agent command.
