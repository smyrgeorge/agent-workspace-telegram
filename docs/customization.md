# Customization

Agent workspace Telegram's user options are in the `agent-workspace-telegram` customization group
(`M-x customize-group RET agent-workspace-telegram`), or can be set with `setq` in your init file:

```elisp
(setq agent-workspace-telegram-crew-threads 'on-demand
      agent-workspace-telegram-crew-pulse nil)
```

## The bot

| Option | Default | What it does |
|---|---|---|
| `agent-workspace-telegram-bot-file` | `"agent-workspace-telegram-bot.eld"` in `user-emacs-directory` | Who the bot talks to (you, paired) and its name. No secret |
| `agent-workspace-telegram-bot-pairing-tries` | `5` | Wrong pairing codes before the code is dropped |
| `agent-workspace-telegram-bot-poll-timeout` | `50` | Seconds a call for the bot's updates waits for one (long polling) |
| `agent-workspace-telegram-bot-retries` | `(5 10 30 60)` | Seconds before each new try while [Telegram is out of reach](the-bot.md#while-telegram-is-out-of-reach), the last again and again |
| `agent-workspace-telegram-bot-rate` | `20` | Messages the bot sends at most in its window; more wait their turn |
| `agent-workspace-telegram-bot-rate-window` | `60` | Seconds `agent-workspace-telegram-bot-rate` counts over |
| `agent-workspace-telegram-bot-curl-program` | `"curl"` | The curl run for the bot's calls |
| `agent-workspace-telegram-bot-qrencode-program` | `"qrencode"` | The qrencode drawing a link's QR code |

## Its token

Where the bot's token is kept: auth-source by default (host `api.telegram.org`, user the bot's name), in the first of
`auth-sources` that can write (a file, the Secret Service). Your own keyring instead: set all four.

| Option | Default | What it does |
|---|---|---|
| `agent-workspace-telegram-bot-token-get-function` | `agent-workspace-telegram-bot-auth-source-get` | Called with `(:host HOST :user USER)`: the token, or nil |
| `agent-workspace-telegram-bot-token-save-function` | `agent-workspace-telegram-bot-auth-source-save` | Called with `(:host HOST :user USER :secret SECRET)`: kept, replacing one kept |
| `agent-workspace-telegram-bot-token-delete-function` | `agent-workspace-telegram-bot-auth-source-delete` | Called with `(:host HOST :user USER)`: deleted |
| `agent-workspace-telegram-bot-token-read-function` | `read-passwd` | Called with `(PROMPT CONFIRM)`: asks you for it, unseen |

## A crew's group

| Option | Default | What it does |
|---|---|---|
| `agent-workspace-telegram-groups-file` | `"agent-workspace-telegram-groups.eld"` in `user-emacs-directory` | The crews' groups, their topics and messages. No secret |
| `agent-workspace-telegram-crew-threads` | `per-agent` | How an agent gets a topic, for the crews whose `crew.json` doesn't say: `per-agent` or `on-demand` ([An agent's thread, on demand](groups.md#an-agents-thread-on-demand)) |
| `agent-workspace-telegram-crew-backlog` | `3` | Messages in the bot's queue beyond which an agent's answers wait, then go together |
| `agent-workspace-telegram-crew-forward-brief` | `t` | Answer in short the turns you didn't start from Telegram: its first paragraph, a **More** button. `nil`: every answer in full |
| `agent-workspace-telegram-crew-forward-brief-max` | `600` | Characters of a first paragraph beyond which it's cut at a sentence's end |
| `agent-workspace-telegram-crew-live` | `t` | A turn answering you in Telegram has a [live message](groups.md#an-agent-at-work) there |
| `agent-workspace-telegram-crew-live-interval` | `10` | Seconds between two edits of a live message, at least |

## Your presence

| Option | Default | What it does |
|---|---|---|
| `agent-workspace-telegram-presence-function` | `nil` | Called with no argument: your presence, `(:state here\|away\|quiet :since TIME :note NOTE :until TIME)`. `nil`: not known |
| `agent-workspace-telegram-presence-set-function` | `nil` | Called with `(STATE &key NOTE UNTIL BY)` by `/away`, `/quiet` and `/here`. `nil`: they say it isn't kept |

Each change is told with `agent-workspace-telegram-presence-changed` ([Your presence](the-bot.md#your-presence)).

## The crew's topics

| Option | Default | What it does |
|---|---|---|
| `agent-workspace-telegram-crew-agents` | `t` | The [Agents topic](topics.md#the-agents-topic): a message per agent |
| `agent-workspace-telegram-crew-agents-interval` | `30` | Seconds between two edits of an agent's message there, at least |
| `agent-workspace-telegram-crew-monitors` | `t` | The [Monitors topic](topics.md#the-monitors-topic), for a crew with monitors |
| `agent-workspace-telegram-crew-monitors-interval` | `30` | Seconds between two edits of a monitor's message there, at least |
| `agent-workspace-telegram-crew-monitors-ended-shown` | `1800` | Seconds an ended temporary monitor's message stays, then goes |
| `agent-workspace-telegram-crew-activity` | `t` | The [Activity topic](topics.md#the-activity-topic), the crew's feed. `nil`: the feed in General |
| `agent-workspace-telegram-crew-room-batch` | `60` | Seconds during which more of the feed waits, then goes together |
| `agent-workspace-telegram-crew-requests` | `t` | The [Requests topic](topics.md#the-requests-topic). `nil`: those requests in General |
| `agent-workspace-telegram-crew-requests-answered-shown` | `1800` | Seconds an answered request's message stays there, then goes. `nil`: kept |
| `agent-workspace-telegram-crew-issues` | `t` | The [Issues topic](topics.md#the-issues-topic), for a crew whose project uses Beads |
| `agent-workspace-telegram-crew-issues-interval` | `30` | Seconds between two edits of a message there, at least |
| `agent-workspace-telegram-crew-pulse` | `t` | The [Pulse topic](topics.md#the-pulse-topic) |
| `agent-workspace-telegram-crew-pulse-interval` | `30` | Seconds between two edits of a message there, at least |

## Voice notes

| Option | Default | What it does |
|---|---|---|
| `agent-workspace-telegram-voice-confirm` | `t` | A voice note's text is heard back first, sent once you press. `nil`: at once |
| `agent-workspace-telegram-voice-max-seconds` | `300` | The longest voice note transcribed |
| `agent-workspace-telegram-voice-transcribe-function` | `nil` | Called with `(FILE CALLBACK)` in the agent's session's buffer; `CALLBACK` with `(TEXT nil)` or `(nil ERROR)`. `nil`: voice notes aren't heard |
| `agent-workspace-telegram-voice-missing-function` | `nil` | Called with no argument: what transcription lacks here (a sentence), or nil |

## Files

[Images and PDFs](groups.md#images-and-pdfs) you send an agent.

| Option | Default | What it does |
|---|---|---|
| `agent-workspace-telegram-files-types` | `(png jpeg webp pdf)` | The types let through, told by a file's content. Also known: `gif`, `heic`, `tiff`, `bmp` |
| `agent-workspace-telegram-files-max-size` | `20` | The biggest file taken, in MB. At most 20, Telegram's limit for bots |
| `agent-workspace-telegram-files-keep-days` | `7` | Days a file is kept, then deleted. `nil`: kept |

A type of your own is `(LABEL EXTENSION REGEXP)`, `REGEXP` matching the first bytes of its files:

```elisp
(setq agent-workspace-telegram-files-types '(png jpeg webp pdf heic ("ZIP" "zip" "\\`PK\3\4")))
```

## The agent command

| Option | Default | What it does |
|---|---|---|
| `agent-workspace-telegram-agent-command` | `nil` | The [agent command](the-bot.md#the-agent-command)'s path, as agents are told it. `nil`: they're told only how to answer |
| `agent-workspace-telegram-agent-rate` | `5` | Messages the agent command sends at most in a minute |
| `agent-workspace-telegram-agent-folders` | `nil` | More folders whose files the agent command may send, besides the agent's project's and the temp folder |
