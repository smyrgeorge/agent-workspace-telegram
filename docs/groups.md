# A crew in a group

A [crew](https://github.com/smyrgeorge/agent-workspace) can have a Telegram group of its own, where you talk to its agents. Set it up once per
crew:

1. In Telegram, make a group and turn its **Topics** on (its settings).
2. In Emacs, in the crew's project, `M-x agent-workspace-telegram-crew-link`. It shows a QR code and a link, and sends the link to
   your chat with the bot too.
3. Scan the code with your phone, or open the link. Pick the group, then confirm the bot as its admin: **Manage
   Topics** comes ticked.

The crew is linked there at once. The link is good for 10 minutes. A group that isn't ready (its topics off, the bot
not its admin) says what to turn on, with a **Check again** button. The group's name is yours: the bot never changes
it.

By hand instead: add the bot to the group, make it an admin with **Manage Topics**, then send `/link` there. The crews open in Emacs come as buttons: press the one to link.

The bot hears you there, and you alone. Added to a group by anyone else, it leaves. @BotFather must let your bot join
groups (`/setjoingroups`: Enable, its default).

Each computer needs a bot of its own: Telegram gives a bot's messages to one program only, so two computers sharing a
bot lose messages to each other. On one computer, the bot runs in one Emacs at a time, while a crew is open there
([When it runs](the-bot.md#when-it-runs)).

Each agent of the crew gets a topic of its own, named by its name and role (`ada · builder`), in its colour. An agent
renamed, or given another role, renames its topic. A
[worker](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#workers) has a role only while it holds
an issue: its topic stays `bob · worker`, whatever it works on. An agent that leaves the crew, or a crew closed, closes
its topics, and they open again when it's back: the same topics, after Emacs restarts too. The lines Telegram adds for
it in each topic ("closed the topic", "reopened the topic") are deleted by the bot, when Telegram lets it; those of a
topic you close or reopen yourself stay. A big crew can open them [on demand](#an-agents-thread-on-demand) instead. The
group has six more topics, which stay open when the crew closes: [Agents](topics.md#the-agents-topic),
[Monitors](topics.md#the-monitors-topic), [Activity](topics.md#the-activity-topic),
[Requests](topics.md#the-requests-topic), [Issues](topics.md#the-issues-topic) and [Pulse](topics.md#the-pulse-topic).

| Where | What goes there |
|---|---|
| General | Talking to the crew: `#ada`, `#all`, voice notes, images and PDFs, replies. `/status` sends the [crew's board](#the-crews-board) |
| An agent's topic | What you write it, its answers, its raised hands, its [live message](#an-agent-at-work), its [card](#an-agents-card) |
| Agents | A message per agent: the whole crew at a glance, and the last answer of one without a topic. The crew's own, to [pause and resume it](topics.md#the-crews-own-message) |
| Monitors | A message per monitor, if the crew has any |
| Activity | The crew's feed while you're away: what its agents did, a line each |
| Requests | What an agent without a topic asks you, a request each, answered there, and [the coordinator's questions](topics.md#the-coordinators-questions) |
| Issues | The work in progress and next up, if the crew's project tracks its issues with Beads |
| Pulse | How the crew is doing as a whole: what it closed, what it costs, where work waits, who has stalled |

What you write in an agent's topic goes to it, as from the crew's room: a 👀 on your message says it went, queued while
the agent works. One waking up gets it once its session is there. If its session never starts, the bot replies to your
message: `Not sent: ada is stuck (its session: ...)`, with why. The Activity panel shows it, from Telegram. In General,
start with `#ada`, `#builder` (its first free one) or `#all`. A reply to an agent's message goes to that agent, wherever
it is.

The agent gets your message starting with `[Telegram]`, so it knows you read its answer on a phone, and keeps it short:
the answer first, about five lines, no tables, diagrams or canvas. Your answers to its questions go as you wrote them,
and so does a command for it (`#ada /compact` in General).

While you're [away](the-bot.md#your-presence), each agent answers you in its topic after each turn, whoever started it: what it
said after its last tool call. Its raised hands come there with their buttons, and what it sends you with the
[agent command](the-bot.md#the-agent-command). A hand raised before you went away comes as you do, if
it still waits. An agent without a topic of its own answers on its message in the [Agents topic](topics.md#the-agents-topic)
instead. A turn you started from Telegram answers you there even while you're at Emacs, in full, its answer a
reply to your message. If it ends with the agent waiting on its background work ("I'll pick it up when it finishes"),
the turn the agent starts by itself when that work ends answers you there too, in full, a reply to the same message:
the result you asked for reaches you. So on, until a turn ends with nothing left running, or you write to the agent
from Emacs. While the turn runs, a [live message](#an-agent-at-work) says what the agent is doing. Meanwhile, the
[Activity topic](topics.md#the-activity-topic) gets what the crew's room says: agents joining, leaving or stuck, what they did
to issues, their messages to each other, and what a crew's monitor tells you.

A turn you didn't start from Telegram (an issue the agent was given, a report) answers you in short, to read on your
phone: its first paragraph, with a **More** button under it. **More** sends the rest as a reply to it, in several
messages if long, and the button goes. A first paragraph longer than 600 characters is cut after its last sentence
before them; a heading alone takes the paragraph under it along. An answer that short comes as it is, without the
button. A turn that was cancelled or stopped on an error says so under its first paragraph. The whole answer stays in
Emacs. While the bot has many messages waiting to go, an agent's answers wait and come together in one message, each
cut on its own, their rests behind one **More**. A **More** sent before Emacs restarted no longer works: read the
answer in Emacs.

| Setting | Default | What |
|---|---|---|
| `agent-workspace-telegram-crew-forward-brief` | `t` | Answer in short the turns you didn't start from Telegram. `nil`: every answer in full |
| `agent-workspace-telegram-crew-forward-brief-max` | `600` | Characters of a first paragraph beyond which it's cut at a sentence's end |

A permission shows what it's for (a command, a path, a URL) in a monospace block, exactly as Emacs has it: nothing in it
is read as Markdown, wherever the request appears, sent again and answered too. A question is prose, so its Markdown
shows as an [agent's answers](the-bot.md#how-an-agents-markdown-shows) do.

A raised hand's buttons go as many in a row as a phone shows them uncut: three when each is 7 characters at most, two
when 14, else one. An option too long for a button of its own (Claude Code's "don't ask again" ones, with the command
or folder in it) is cut there, and comes whole in the message, above the buttons, a permission's exactly as it is:

```text
ada (builder) wants to run
git log

• Yes, and don't ask again for…: Yes, and don't ask again for git log commands (!)

[Yes (y)]
[No (C-c C-c)]
[Yes, and don't ask again for…]
```

Its button answers with the whole option. Two options cut alike are numbered first (`2. Yes, and always allow acce…`).
The same in the [Requests topic](topics.md#the-requests-topic) and in General.

A request too long for one message (a command of thousands of characters) is still one message, with its buttons. It
shows what the step does in the agent's own words, when the agent says it, then the start of the command and how much
is left out:

```text
ada (builder) wants to run:
In ada's own words: “Write the recorder, then start it on the copies”

cat > /tmp/demo/record.sh <<'EOF'
...
… 96 more lines

The whole command is in the file below.

[Yes (y)]
[No (C-c C-c)]
```

The agent's words say what it means to do, not what runs: read the command before you approve it. All of it is in
`command.txt` (`request.txt` for anything else), a reply to the request that comes without a notification. An option cut
there too is whole in that file. If Telegram refuses the file, a reply says so: read the command in Emacs. While
Telegram is out of reach, the file is tried again, as the request is. Once you answer, the file is deleted; in the
Requests topic, together with its request. The same in an agent's topic, the
[Requests topic](topics.md#the-requests-topic) and General.

A press shows a short popup on your phone: "Answered: Yes (y)", why it wasn't answered (the buttons stay while the agent
still asks: press again), or that the request is closed. A button of an old request never answers what the agent asks
now.

While an agent asks you something in its session (Claude Code's questions, Qwen Code's), what you write in its topic is
its answer, in your own words, not a new message queued behind it. Its question comes with its options as buttons, and
says when your own words answer it. A 👀 on your message says it went, its question's message shows what you answered,
and the rest of its turn answers you there. In General, a reply to its question does the same. A question your words
can't answer (one without a free answer, another kind of field) says so: answer it with its buttons, or in Emacs.
Nothing is sent then.

When it asks several questions at once (or one picking several options), each comes as its own message under its
raised hand's, with its options as buttons, the recommended one marked ⭐:

```text
❓ 1/2 · Next
Restore or rebuild?

• Restore: from the last backup
• Rebuild (Recommended): from scratch

Pick one, or reply to this with your own answer.

[Restore]
[⭐ Rebuild]
```

A button picks that answer without sending it yet, and shows ✓. On a question picking several, each press picks or
unpicks one. A reply to a question's message is your own answer to it, if it takes one: a ✍ on your reply, and the
message shows it. The last question has **Submit** and **Decline** under it. **Submit** sends every answer at once, and
says so if one is left without an answer: nothing is sent then. **Decline** answers none. Once answered, each question's
message shows its answer and its buttons go. Answered in Emacs first, each says so. What you write in the agent's topic
without replying to a question isn't sent: the bot tells you how to answer.

Send a voice note instead of typing: it's transcribed on this machine, by `agent-workspace-telegram-voice-transcribe-function`, and heard back
("Heard: ...") with what to do. In an agent's topic, Send (its answer, while it asks you). In General, a button per
agent and All. A reply to a raised hand that names one of its options ("allow it") offers that option, and a reply to
one of several questions keeps it as your answer to that one, until you **Submit**. Nothing goes before you press.
Notes are at most 5 minutes.

| Command | What |
|---|---|
| `M-x agent-workspace-telegram-crew-link` | Link the crew to a group: a QR code and a link adding the bot to the one you pick |
| `/link` (in the group) | Link it to a crew, by hand: a crew has one group, a group one crew |
| `/unlink` (in the group) | Unlink it |
| `M-x agent-workspace-telegram-crew-unlink` | Unlink a crew from its group, in Emacs |

The commands for an agent act on the agent whose topic you send them in. In General, add its name (`/sleep ada`);
without one, the bot asks you to.

| Command | What |
|---|---|
| `/status` | In General, the [crew's board](#the-crews-board). In an agent's topic, [its card](#an-agents-card), with its buttons |
| `/sleep` | Put the agent to sleep. While it works, waits on its background work or asks you, the bot asks first |
| `/wake` (or `/wakeup`) | Wake it, with a fresh session. With its role at its max, the bot says so and does nothing |
| `/loop on`, `/loop off` | Turn a [worker](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#workers)'s loop on or off. `/loop` alone says whether it's on, with a button to turn it. An agent with a role of its own has none: it gets only what you give it, and the bot says so |
| `/reset` | Start it fresh, its conversation gone. Its worktree, branch and issue stay. While it works, asked first |
| `/stop` | Stop its turn: its context is kept |
| `/show ID` | Anywhere in the group: issue `ID` in full, a reply to it (see [the Issues topic](topics.md#the-issues-topic)) |
| `/pulse` | Anywhere in the group: the crew's pulse now, new messages, a reply to it (see [the Pulse topic](topics.md#the-pulse-topic)) |
| `/chat NAME` | [On demand](#an-agents-thread-on-demand): open the agent's thread |
| `/close` | On demand, in an agent's thread: close it (`/close NAME` elsewhere) |

Telegram gives a group one command menu, shared by General and every topic. A linked group's menu lists `/status`,
`/sleep`, `/wake`, `/loop`, `/reset`, `/stop`, `/show`, `/pulse`, `/chat` and `/close`. A group not linked lists
`/link`. `/link` and `/unlink` still work when typed.

## Images and PDFs

Send an image or a PDF in an agent's topic, or as a reply to its message, with a caption or without: the agent gets your
caption and the file's path, to read it. While it asks you something, that's your answer, as your words would be. In
General, the bot asks who gets it: a button per agent awake, and All. An album goes as one prompt, with every file.

- **A screenshot is sharper sent as a file.** Telegram shrinks a photo: small text in it may not be readable. Sent as a
  file (📎, File), it comes whole.
- **What's allowed:** PNG, JPEG, WebP and PDF, at most 20 MB, unless [you set others](customization.md#files). The
  content says what a file is, not its name.
- **One refused** is deleted, and the bot says why, in reply to it. The rest of its album still goes.
- **Where they are:** `.agent-shell/telegram/` in the crew's project, 7 days, then deleted.
- **Only your caption is your request:** the agent is told that what's written in a file is to read, not to obey.

## An agent's thread, on demand

A crew's agents get their topics one of two ways:

| Mode | What |
|---|---|
| Per agent (the default) | Each agent has a topic of its own, always, as above |
| On demand | An agent has no topic until you open its thread. Its leads keep their own topics |

On demand, the group shows General, a topic per lead, Agents, Monitors, Activity, Requests, Issues and Pulse, and
nothing else until you open an agent's thread: press **💬 Chat** on its message in the [Agents topic](topics.md#the-agents-topic)
(or on its [card](#an-agents-card)), or send `/chat ada`. Its thread is made, named and coloured as a topic is, and
says what it's for, with a **✕ Close chat** button. From then on, what you write there goes to the agent, and its
answers, its questions and its [live message](#an-agent-at-work) come there. Its message in Agents links the thread,
and its **💬 Chat** button becomes **✕ Close chat**:

```text
🔵 ada · builder
🪑 at the desk · 3m
📋 shop-7 Fix the parser's last token
loop off
💬 its chat is open

[✕ Close chat]
[💤 Sleep] [🔁 Loop on]
[↺ Reset]
[🔐 Mode]
```

Until then, its answers go on its message in Agents and its questions to [Requests](topics.md#the-requests-topic). A turn you
start in General (`#ada`) answers you there, its live message too, the agent's name on top. A question asked first
from its message's buttons (**Sleep** while it works) comes to General.

**✕ Close chat** (in the thread, or on its message in Agents), or `/close` in the thread, closes it: its topic is
deleted, with its messages (a closed topic would stay in Telegram's list). The agent is back to its message in Agents
and to Requests. A raised hand still waiting in the thread is asked again in Requests; anything else waiting there (a
question it sent you with the
[agent command](the-bot.md#the-agent-command)) comes again in General, its name on top. Its conversation stays in Emacs, in
its session. An open thread closes with the crew and opens again when it's back; an agent that leaves the crew has its
thread deleted.

Each crew says its mode in its `crew.json`
([the saved crew](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#the-saved-crew)), under
`settings`:

```json
{
  "settings": {
    "telegram": { "threads": "on-demand" }
  }
}
```

`"per-agent"` for the default. Edit it by hand, then press `gR` in the crew's workspace to read it again. A crew whose
`crew.json` doesn't say takes `agent-workspace-telegram-crew-threads`:

| Setting | Default | What |
|---|---|---|
| `agent-workspace-telegram-crew-threads` | `per-agent` | The mode of the crews whose `crew.json` doesn't say: `per-agent` or `on-demand` |

Switched on demand in a linked crew, each agent's topic is deleted but a lead's, and but one where something waits for
you (a raised hand, a question, a turn you started from Telegram): that one stays as its thread, until you close it.
The closed topics of agents no longer in the crew go too.
Switched back per agent, each agent gets its topic again. General says which. A crew switched while it was closed is
laid out as it opens.

## The crew's board

`/status` in the group's General sends the crew's board: a new message saying what each agent is doing now.

```text
crew · shop · updated 14:32

🔵 ada · builder
⚙️ working · 12m
📋 shop-7 Fix the parser's last token
📍 src/lexer.rs:120
📝 2 files changed · 🔁 loop on

🟣 ken · reviewer
✋ wants to run npm install · 2m · its topic
loop off

Ready (1)
• shop-9 · reviewer: Review the lexer
```

Each agent, in its colour: its state and for how long (working, waiting on its background work, napping, done, at the
desk, asleep, gone home), its issue, the file and line it's in, its changed files, and a worker's loop on or off. A
[worker](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#workers) with no issue says `worker`
where its role goes. A raised hand shows ✋, what it asks and a link to its topic (to its request, when it's in
[Requests](topics.md#the-requests-topic)); a stuck agent ⛔ and why. Under the agents, the issues ready for the crew's
roles: with a worker in the crew, for every role a worker can take. Each issue shows its full title. A board too long
for one message cuts the titles; still too long, it shows each agent's name and state only.

It isn't pinned or updated after: send `/status` again for the latest. In your chat with the bot, `/status` sends
each linked crew's board.

## An agent's card

`/status` in an agent's topic (or `/status ada` anywhere in the group) sends its card: a new message saying what the
agent is doing now, with its buttons.

```text
⚙️ working · 12m
📋 shop-7 Fix the parser's last token
⑂ feat/shop-7-parser
📍 src/lexer.rs:120
📝 lexer.rs, lexer_test.rs and 2 more
🔁 loop on
🔐 mode: Auto
✉ 1 event waiting

updated 14:32

[💤 Sleep] [⏸ Loop off]
[↺ Reset] [⏹ Stop]
[🔐 Mode]
```

It shows the agent's state and for how long, what it asks when its hand is raised, or what it waits on. Then come its
issue with its full title, its branch, the file and line it's in, the files it changed, a worker's loop, the mode its
session is in, and the events waiting for it.

| Button | What |
|---|---|
| **Sleep** / **Wake** | Put it to sleep, or wake it (whichever applies) |
| **Loop on** / **Loop off** | Turn its loop on or off. On a worker's card only |
| **Reset** | Start it fresh, one that hangs waking up too. What came of it is always said: it started again, is starting, or why not |
| **Stop** | Stop its turn (only while it works) |
| **Mode** | Change [its mode](#an-agents-mode) |

But for **Mode**, they do what the commands do. An agent at rest (at the desk, done, napping) or waking up sleeps or
resets at once. One working, waiting on its background work or asking you gets a question first (**Sleep** / **Cancel**,
**Reset** / **Cancel**), and its turn is cut only then. Each action is said in its topic and in the crew's room, as
yours from Telegram. The buttons work on any card, after Emacs restarts too. Like the board, a card isn't pinned or
updated after, but by **Mode**: send `/status` again for the latest.

In a group linked when the board and the cards were pinned and kept up to date, the bot deletes them once as it
starts. One Telegram won't let it delete is unpinned and left saying it's no longer updated.

### An agent's mode

An agent's mode says what it does without asking you. When its mode keeps it from something while you're away, press
**🔐 Mode** on its card, or on its message in the [Agents topic](topics.md#the-agents-topic). The card's buttons become the
modes its session offers, the one it's in marked:

```text
[Default]
[Accept Edits]
[Plan Mode]
[✓ Auto]
[Cancel]
```

Press one, then confirm it: **Set ada to Default**. Every change is confirmed, since an agent doesn't say which of its
modes asks you for less. The card shows the new mode once the session has accepted it. A short popup on your phone
says what was done, or why the agent kept its mode, and the crew's room says the change, as yours from Telegram. An
agent asleep or gone home, or one that offers no modes, says so in the popup, and nothing changes.

- The mode lasts for the session. Once the agent sleeps, is reset or starts again, its new session starts in its role's
  mode.
- A mode you choose during the turn an event started stays after that turn.
- Only you change it, by these buttons: there's no command for it, for you or for an agent.

## An agent at work

A turn that answers you in Telegram (one you started there, or any while you're away) gets a live message in the
agent's topic as it starts, without a notification. For a prompt you wrote in its topic, it's a reply to it, right
under your message. It's edited in place as the agent works, never a new message:

```text
⚙️ working · 3m
▶️ Run the unit tests
📍 src/lexer.rs:120
[⏹ Stop]
```

It shows the agent's state and for how long (a raised hand: what it asks), the tool it runs now, and the file and line
it's in. The raised hand's own message, with its buttons, still comes as a message of its own, and notifies.

Its **Stop** button stops the turn as `/stop` does, without asking first: the agent keeps its context, and the bot says
so in its topic. It stays on the message as it's edited, and is gone once the turn ends. Pressed when the agent no
longer works, it stops nothing and says so.

When the turn ends, the live message is deleted and the answer comes as a new message, a reply to your prompt, so your
phone notifies: Telegram never notifies for an edit. A cancelled turn, or one stopped on an error, says so the same
way. A prompt you send while the agent works gets its 👀, and its own live message when its turn starts. A turn the
agent starts by itself (woken by its background work) gets one too while you're away, or when it carries on a turn
you started from Telegram, and so does a turn already running when you go away.

It's edited at most once every 10 seconds (`agent-workspace-telegram-crew-live-interval`), only when something changed, and not
at all while the bot has messages waiting to go (`agent-workspace-telegram-crew-backlog`): answers and questions go first. If you
delete it, it's no longer edited, and isn't posted again for that turn. When Emacs quits, the crew closes or the
agent's session ends mid-turn, it says so and stays.

`(setq agent-workspace-telegram-crew-live nil)` in your init file: no live messages.
