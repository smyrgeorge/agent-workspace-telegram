# Emacs Lisp interface

`(require 'agent-workspace-telegram)` loads the package's options and its mode; the mode loads its parts. The functions and hooks
here are its interface, their names and arguments kept: your own code may call them.

## The mode and its commands

| Command | What it does |
|---|---|
| `agent-workspace-telegram-mode` | A global minor mode: its parts loaded and tied to Agent workspace, the bot run while a crew is open ([When it runs](the-bot.md#when-it-runs)). Off: the bot stopped, untied |
| `agent-workspace-telegram-bot-setup` | Set the bot up, or again: its token checked and kept, then paired with you |
| `agent-workspace-telegram-bot-forget` | Forget the bot: its token deleted where it's kept, its pairing gone |
| `agent-workspace-telegram-bot-start`, `agent-workspace-telegram-bot-stop` | Start or stop polling Telegram by hand. Not started while another Emacs runs it. Started so, it runs until you stop it, or the last crew closes |
| `agent-workspace-telegram-crew-link` | Link a crew to a Telegram group in one tap: a QR code and a link |
| `agent-workspace-telegram-crew-unlink` | Unlink a crew from its group |

## Functions

| Function | What it does |
|---|---|
| `(agent-workspace-telegram-presence-changed OLD NEW)` | Tell the package your presence changed (`here`, `away`, `quiet`): each of `agent-workspace-telegram-presence-change-functions` called |
| `(agent-workspace-telegram-bot-send TEXT &key ...)` | Send TEXT to you (or to a linked group's topic): its buttons, a file or a photo, a callback for its buttons. Returns a handle |
| `(agent-workspace-telegram-bot-paired-p)` | Non-nil once the bot is set up and paired |
| `(agent-workspace-telegram-bot-id)` | The bot's Telegram user id, or nil |
| `(agent-workspace-telegram-agent-request DIR)` | The agent command's request in DIR, answered there ([The agent command](the-bot.md#the-agent-command)) |
| `(agent-workspace-telegram-agent-context AGENT)` | What AGENT's session is told of Telegram, for `agent-workspace-context-functions` |

## Hooks

| Hook | Called with | When |
|---|---|---|
| `agent-workspace-telegram-presence-change-functions` | `OLD NEW` | Your presence changed, once told |
| `agent-workspace-telegram-bot-started-functions` | nothing | The bot starts polling, set up and paired |
| `agent-workspace-telegram-bot-paired-functions` | nothing | You're paired |
| `agent-workspace-telegram-bot-forgotten-functions` | nothing | The bot is forgotten |
| `agent-workspace-telegram-bot-message-functions` | `MESSAGE ABOUT` | A message of yours to the bot: the first returning non-nil took it |
| `agent-workspace-telegram-bot-button-functions` | `DATA CHAT MESSAGE-ID` | A button pressed whose data isn't a sent message's: the first returning non-nil took it. A string: the press's popup. What `agent-workspace-telegram-bot-popup-later` returns: a popup whose text comes later |
| `agent-workspace-telegram-group-linked-functions` | `PROJECT CHAT` | PROJECT's crew linked to group CHAT |
| `agent-workspace-telegram-group-unlinked-functions` | `PROJECT CHAT` | PROJECT's crew no longer linked to group CHAT |
| `agent-workspace-telegram-crew-topic-made-functions` | `AGENT CHAT THREAD` | An agent's topic made in its crew's group |
| `agent-workspace-telegram-crew-topic-opened-functions` | `AGENT CHAT THREAD` | An agent's topic open to talk in: made, or reopened |
| `agent-workspace-telegram-crew-sent-functions` | `AGENT TEXT` | Your words from Telegram went to an agent (sent, queued while it works, or kept while it wakes up) |
