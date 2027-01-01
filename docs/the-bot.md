# The bot

The bot is Emacs's line to you on Telegram: your crews' agents reach you through it, and you answer them there.

Your crews' agents don't use your account. They reach you through a bot you make, which Emacs runs:

- Telegram notifies your phone of a bot's messages (not of your own, sent to Saved Messages).
- A bot's message can carry buttons: Allow / Reject, a question's options.
- Your agents never touch your account, and a bot's token is revoked in a minute.
- It works without a Telegram client in Emacs: Emacs talks to Telegram's Bot API itself, through curl.

To set it up:

1. In Telegram, open [@BotFather](https://t.me/BotFather), send `/newbot`, and follow its steps. It gives you a token.
2. `M-x agent-workspace-telegram-bot-setup` and paste the token. It's checked with Telegram, then kept where
   `agent-workspace-telegram-bot-token-save-function` keeps it: auth-source by default
   ([Customization](customization.md#the-bot)).
3. Emacs shows a QR code and a link. Scan the code with your phone, or open the link, then press **Start** in
   Telegram. Its code is good for 10 minutes, and for 5 wrong tries: Emacs says who sent them.

You're paired: the bot talks to you alone, and ignores anyone else. This works with no crew open: the bot runs until
you're paired, or its code is no longer good.

| Command | What |
|---|---|
| `M-x agent-workspace-telegram-bot-setup` | Set the bot up, or again (a new token) |
| `M-x agent-workspace-telegram-bot-forget` | Forget it: its token deleted where it's kept. Revoke it in Telegram too (@BotFather: `/revoke`) |

Its token is on no command line and in nothing Emacs says (`[redacted]`). It sends at most 20 messages a minute; more
wait their turn.

## When it runs

With `agent-workspace-telegram-mode` on, the bot polls Telegram while a crew is open in this Emacs:

- It starts with the first crew you open, and stops once the last one is closed, or its last agent is gone. What the
  closing sends (topics closed, messages brought up to date) is sent first.
- A crew asleep or paused is open.
- With no crew open, it runs while you pair it, and while a question of the [agent command](#the-agent-command) waits.

**In one Emacs at a time.** Telegram gives your messages to one caller only. The Emacs that runs the bot has a lock, a
file beside `agent-workspace-telegram-bot-file` with its process id. In another Emacs, a crew you open works, but its
bot doesn't start: Emacs says so once, with the process id of the one that runs it, and looks again every minute. It
starts there once the first one has stopped the bot, or is gone. Until then, answer that crew in its Emacs.

**What you wrote while it didn't run** isn't passed to an agent, and a command isn't run: Telegram keeps it for up to a
day, and it may no longer hold. Once the bot starts, it says in that chat or topic what wasn't delivered. Send it again
if you still want it. What you write while Emacs is only [out of reach](#while-telegram-is-out-of-reach) is delivered.

## How an agent's Markdown shows

Agents write Markdown. The bot shows it in Telegram's own formatting, in everything it sends: an agent's answer, a
raised hand's question, the [agent command](#the-agent-command)'s `send` and `ask`. What an agent asks permission for (a
command, say) isn't converted: it shows [exactly as it is](groups.md).

| Markdown | In Telegram |
|---|---|
| `**bold**` | Bold |
| `` `code` `` | Code |
| A code block, between ```` ``` ```` | A monospace block, exactly as typed: nothing in it is converted |
| `# Heading` to `###### Heading` | Its text in bold, on its own line. A `#hashtag` (no space) stays as typed |
| A table | Aligned columns in a monospace block, a line under its header. A `---:` column is right-aligned, a `:---:` one centred. Its cells' `code` and **bold** show as plain text |

Anything else shows as typed. A message too long for one comes in several, cut between lines. A table or a code block
cut in two shows the same in each: the table keeps its columns. The parts come in order, the buttons under the last.
Answered, only the parts that change are edited.

## Your presence

Whether you're at Emacs or away decides what reaches you: while you're away, each agent's answers and raised hands come
to Telegram by themselves; while you're here, or quiet, only answers to what you wrote from Telegram do. A hand raised
meanwhile that still waits when you go away, or when quiet ends in away, comes then, once.
[The coordinator's questions](topics.md#the-coordinators-questions) follow the same rule. The package doesn't keep your
presence itself: you tell it how, with two functions, and it's told of each change.

```elisp
;; Your presence: a plist (:state here|away|quiet :since TIME :note NOTE :until TIME).
(setq agent-workspace-telegram-presence-function #'my-presence-info
      ;; /away, /quiet and /here from your phone set it.
      agent-workspace-telegram-presence-set-function #'my-presence-set)
;; Each change, told (OLD NEW).
(add-hook 'my-presence-change-functions #'agent-workspace-telegram-presence-changed)
```

Without them your presence isn't known: nothing is forwarded by itself, and `/away`, `/quiet` and `/here` say it isn't
kept. What you write from Telegram is answered there all the same.

## While Telegram is out of reach

Emacs offline, or Telegram answering with a server error:

- What waits for you (a raised hand, a question) is tried again after 5, 10, 30, then every 60 seconds
  (`agent-workspace-telegram-bot-retries`), and Emacs says so once. It comes once Telegram answers, its buttons
  working.
- Answered in Emacs meanwhile, or its agent gone on without it: it isn't sent. If some of its parts are there already,
  the rest aren't sent, and the last one there says how it was answered.
- Anything else (an agent's answer, a message's update) is sent once and not tried again: read it in Emacs. An agent's
  own `send` is told that it failed.
- What you write meanwhile stays with Telegram, and comes to Emacs once it's back in reach.
- If the connection breaks after Telegram took a request but before it said so, Emacs can't tell, and the request may
  come twice. Answer the last one: the other's buttons don't work.

A request Telegram refuses for good comes in short instead: "ada (builder) asks something Telegram didn't take: answer
in Emacs." Its parts sent before the refusal are deleted. If that's refused too, Emacs shows a warning. Forgetting the
bot stops the tries.

## The bot's commands

From your phone, in the bot's chat (its menu lists them):

| Command | What |
|---|---|
| `/status` | What waits for you (each sent again, with its buttons), your crews and whether you're away, then each linked crew's board |
| `/pulse` | Each linked crew's [pulse](topics.md#the-pulse-topic), as new messages |
| `/away [note]` | You're away: your crews' agents answer you in their topics |
| `/quiet [08:00 or 2h]` | Nothing reaches you until then (08:00 by default) |
| `/here` | You're back: nothing comes, but answers to what you wrote from Telegram |
| `/help` | The commands |

Sessions outside a crew, and workflows' runs, don't reach Telegram: answer them in Emacs.

## The agent command

A crew's agent can reach you on purpose, with a message, a file or a photo, or ask you something and wait for your
answer, through a command of yours that asks Emacs: `agent-workspace-telegram-agent-command`, its path, as each agent of a linked crew is
told it. The command writes a folder (`request`: the operation, its folder, `--file`, `--photo`, `--multiple`,
`--timeout`, the agent's session; `text`; `options`, one a line) and asks Emacs:

```sh
emacsclient --eval "(agent-workspace-telegram-agent-request \"$dir\")"
```

Emacs answers in that folder: `out` (what the command prints), `err` (why not), then `status` (0 done, 1 not done),
once Telegram has the message (`send`), at once (`presence`), or once you answered (`ask`). Only a crew's agent, its
crew linked to a group, sends or asks; anyone else is refused, and `presence` answers anyone. Nothing goes while you're
quiet, at most `agent-workspace-telegram-agent-rate` messages a minute. `send` doesn't need the bot to run. `ask` runs it
until you answer, its time is over, or the command is stopped; while another Emacs runs the bot, `ask` is refused. Without a command (its default), agents are told only how to answer
a message from Telegram.
