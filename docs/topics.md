# The crew's topics

Besides its agents' topics ([a lead's, and the threads you open](groups.md#an-agents-thread)), a linked crew's group has
topics for the crew as a whole, each with its icon. Each one can be turned off
([Customization](customization.md#the-crews-topics)).

## The Agents topic

A linked crew's group has a topic named **Agents**, its icon 🤖, with one message per agent of the crew: the whole crew
at a glance on your phone. Each message is the agent's [card](groups.md#an-agents-card) under its name, with the card's buttons:

```text
🔵 ada · builder
⚙️ working · 12m
📋 shop-7 Fix the parser's last token
⑂ feat/shop-7-parser
📍 src/lexer.rs:120
🔁 loop on
🔐 mode: Auto

[💤 Sleep] [⏸ Loop off]
[↺ Reset] [⏹ Stop]
[🔐 Mode]
```

The buttons work as on a card, but the topic holds only the agents' messages: what a button did shows as a short popup
on your phone ("ken is asleep now."), and so does an error. A question asked first (**Reset** or **Sleep** while the
agent works) goes to the agent's topic, with its buttons, and the popup says so ("Asked in ada's topic."); with no
thread open, to General. **Mode** shows its buttons on the message itself
([an agent's mode](groups.md#an-agents-mode)). The crew's room still says what was done, as yours from Telegram. But
for a lead's, an agent's message has **💬 Chat** or **✕ Close chat** on top, to open or close
[its thread](groups.md#an-agents-thread).

A [worker](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#workers)'s message says its issue's role
(`bob · builder`), and `bob · worker` with no issue: it's edited as the role comes and goes, while you're at Emacs too.

A raised hand links to the agent's topic. The messages aren't pinned, and come without a notification. An agent that
joins the crew gets a message; one that leaves has its message deleted
([over 48 hours old](#a-message-too-old-to-delete), it says so instead).

While you're [away](the-bot.md#your-presence) (or quiet), each message is edited in place as its agent changes: its state, its
issue, where it is, its loop. Telegram never notifies for an edit. When you're back at Emacs, each message is edited
once more to end with "not updated since 14:32: you're at Emacs", and stays so. When you're away again, they're
brought up to date at once.

A message is edited at most once every 30 seconds (`agent-workspace-telegram-crew-agents-interval`), only when it changed, and not
at all while the bot has messages waiting to go (`agent-workspace-telegram-crew-backlog`). While nothing happens, it's looked at
every 5 minutes, for how long the agent has been in its state.

An agent without a [thread](groups.md#an-agents-thread) open has nowhere else to answer you, so its message
here ends with its last answer,
in short as in a topic: its first paragraph, cut at a sentence's end, and whether it was cancelled or stopped on an
error. The message is edited as soon as the turn ends, without a notification:

```text
🔵 ada · builder
🪑 at the desk · just now
📋 shop-7 Fix the parser's last token
loop off

💬 Fixed the parser test: the lexer dropped its last token.
```

It's the answer of the agent's last turn you didn't start from Telegram (an issue it was given, a report), even one
that ended while you were at Emacs: you see it once you're away. A turn you started from Telegram answers you where
you wrote, and leaves the message as it was. When the
agent's topic opens, the answer comes there in full, so nothing is lost, and the message no longer shows it. Emacs
keeps it until it restarts.

When the crew closes, each message says so, its buttons gone; the topic stays open. When the crew is back, the same
messages are brought up to date, after Emacs restarts too. A message you delete there is
posted again; a deleted topic is made again.

When an update of the package changes a message's buttons (new ones, or laid out in other rows), the messages already
in the topic get them too, their text as it is: as the bot starts or the package is loaded again, or, while you're at
Emacs, once you're away.

### The crew's own message

The first message of the Agents topic is the crew's: whether it's running, pausing or paused and since when, and how many
agents it has, in total and in each role.

```text
👥 Crew · ⏸ pausing since 14:32
3 agents: 1 lead, 1 builder, 1 reviewer
Still finishing: ken, ada

[▶️ Resume] [⏹ Pause now]
```

| Crew | Buttons |
|---|---|
| Running | **Pause**, **Pause now** |
| Pausing: agents still finish their work | **Resume**, **Pause now** |
| Paused | **Resume** |

They do what the app's keys do
([Pausing the crew](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/working-together.md#pausing-the-crew)):

- **Pause:** nothing new starts, and each agent at work finishes, then sleeps.
- **Pause now:** the agents at work are interrupted too. It asks first, on the message itself, naming them and those whose
  text typed in Emacs is lost. Press **Pause now** again, or **Cancel**. If another agent started working meanwhile, it
  asks again with the new names, and nobody is interrupted.
- **Resume:** the crew goes on as it was. If agents were interrupted, it first looks up where their issues stand, without
  holding Emacs, and stays paused until then.

What a button did shows as a popup. If a resume takes longer than a popup can wait (10 seconds), a message in the topic
says which agents were woken, or why the crew wasn't resumed. A pause or a resume made in the app or the shell edits the
message too, even while you're at Emacs. A running crew's message says since when once it was resumed from a pause.

The numbers follow the crew, while you're at Emacs too: an agent joining, leaving or changing role edits the message. A
[worker](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#workers) counts in its issue's role, and
as `worker` with no issue. Once the crew is closed, the message keeps the numbers it had.

The message stays first. In a topic older than it, or once you deleted it in Telegram and it was posted again, it takes
the place of the topic's oldest message, and the agents' move down by one, in the same order. The messages are edited for
that, none is deleted or posted, and you get no notification.

It needs an Agent workspace that can pause a crew: with an older one, there's no such message.

### Writing there

In the Agents topic, a reply to an agent's message goes to that agent, and `#ada`, `#builder` or `#all` work as in
General.

`(setq agent-workspace-telegram-crew-agents nil)` in your init file: no Agents topic.

## The Monitors topic

A linked crew that has [monitors](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/monitors.md) gets a topic
named **Monitors** in its group, its icon 👀, with one message per monitor, so you can see on your phone what they did
while you were away. A crew without monitors has no such topic. Each message has the monitor's name and whether it's on,
then when it fires and what it does, its last firing and its outcome, and when it fires next:

```text
⏲ stuck-on-issue · on
When: an agent stalled 20m · Do: message it (3 tries)
Last: 08:52 → linus, try 1 of 3: linus moved ✓
Next: 09:10

no change since 08:53

[⏸ Pause] [⚡ Run now]
[🕘 Firings]
```

A paused monitor shows ⏸. One that doesn't run says why: 🔕 off (a file of its name turned it off, and that file is
named), 🔒 not trusted yet, or ⛔ refused. A firing shows up once its outcome is known: whether the agent moved within
the monitor's cooldown, or what its action did. The messages aren't pinned, and come without a notification. A monitor
added to `.agent-workspace/monitors/` gets a message; one removed has its message deleted
([over 48 hours old](#a-message-too-old-to-delete), it says so instead).

A monitor that isn't the project's own file says where it comes from, as the Monitors pane's From column does: one of
Agent workspace's starters, or one a file of the project's or yours changed, replaced or turned off:

```text
🔕 idle-too-long · off
turned off by .agent-workspace/monitors/idle-too-long.el
When: idle 10m (#lead, #scribe) · Do: start it again, fresh
From: starter, turned off by project
```

A temporary monitor (one an agent or a script made with `agent-workspace monitor add`, which ends by itself) shows ⏳
on its first line, with how it ends and who made it ("the shell" when no agent did):

```text
⏲ wait-barbara · on · ⏳ once, until 18:30 · made by ada
When: barbara at rest · Do: message ada
```

When it ends (it fired once, its time is up, or someone removed it), its message says why at once, even while you're at
Emacs, and loses its buttons. It stays for half an hour (`agent-workspace-telegram-crew-monitors-ended-shown`, in seconds) so you
can see it ended, then it's deleted, even if Emacs restarted meanwhile:

```text
⌛ wait-barbara · ended: it fired once · made by ada
When: barbara at rest · Do: message ada
Last: 18:02 → ada: sent ada: barbara is at rest. ✓

this message is deleted at 18:32
```

A temporary monitor made again with the same name before then takes that message back.

| Button | What |
|---|---|
| **Pause** / **Resume** | Pause the monitor, or resume it (whichever applies), as `p` does in the app |
| **Run now** | Fire it once now, as `x` does in the app, after asking **Run** / **Cancel** |
| **Firings** / **Hide firings** | Show its recent firings in its message, or hide them |

The topic holds only the monitors' messages: what a button did shows as a short popup on your phone ("Monitor
stuck-on-issue paused."), and so does an error. Pausing and resuming show on the monitor's message at once, even while
you're at Emacs, and the monitor stays paused after Emacs restarts. **Run now** asks first, on the message itself: its
buttons become **Run** and **Cancel**, and come back once you press one. A monitor that's paused, off, not trusted yet
or refused says why instead. Once it ran, the popup says what it did:

```text
⚡ Ran stuck-on-issue now: 09:12 → linus, try 1 of 3: sent linus: You've shown no progress… · ⏳ waiting for linus to move
```

Its outcome shows in **Firings** once it's known, and on the monitor's message while you're away. **Firings** adds the
monitor's last 10 firings to its message, under its status, the newest first: when, to whom, what it did and its
outcome, or that it's still waiting for it. They stay until you press **Hide firings**, or until the message's first
update ten minutes later:

```text
⏲ stuck-on-issue · on
When: an agent stalled 20m · Do: message it (3 tries)
Last: 09:12 → linus, try 1 of 3: linus moved ✓

🕘 Its last 2 firings, the newest first:
09:12 → linus, try 1 of 3 (by you): sent linus: You've shown no progress… · linus moved ✓
08:52 → ada, try 1 of 3: sent ada: You've shown no progress… · ada moved ✓

[⏸ Pause] [⚡ Run now]
[🕘 Hide firings]
```

Each action is said in the crew's room, as yours from Telegram. The buttons work after Emacs restarts too. A monitor
removed meanwhile, or a crew closed in Emacs, says so. Trusting a monitor stays in Emacs, where you can read its file
first.

The messages follow the same rules as the [Agents topic](#the-agents-topic). While you're away (or quiet), each is
edited as its monitor changes and ends with "no change since 08:53": when its monitor's part of the message last
changed. A monitor that hasn't fired keeps that time, with its day if it wasn't today ("no change since 18 Dec 15:08").
Back at Emacs, each ends with "not updated since 14:32: you're at Emacs", until you're away again, and its time stays
as it was. A message is edited at most once every 30 seconds (`agent-workspace-telegram-crew-monitors-interval`), only when it
changed. When the crew closes, each message says so, its buttons gone; the topic stays open. When the crew is back,
the same messages are brought up to date, after Emacs restarts too. A monitor removed while Emacs wasn't running has its message deleted when its crew opens.

In the Monitors topic, `#ada`, `#builder` or `#all` work as in General.

`(setq agent-workspace-telegram-crew-monitors nil)` in your init file: no Monitors topic.

## The Activity topic

A linked crew's group has a topic named **Activity**, its icon 📰: the crew's feed, to scroll through on your phone.
General stays for talking to the crew. While you're [away](the-bot.md#your-presence), what the crew's room says goes there, a line
each:

```text
🔵 ada (builder): claimed shop-7 · Fix the parser's last token
🟣 ken (reviewer) → ada: What does the lexer return? · 📋 shop-7 Fix the parser's last token
🟢 eve (tester) joined · worktrees/tester-eve ⑂ agent/eve
🟣 ken (reviewer): ⚠ stuck: rate limited
⏲ Monitor stuck-on-issue: linus stalled 1h, after 3 tries
```

Agents joining, going home, started again, renamed, leaving or stuck; what they did to issues (claimed, handed on,
closed); their messages to each other; and what a crew's
[monitor](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/monitors.md) tells you (after its last try),
instead of a notification. Each line has the agent's colour, name and role (an agent's that left the crew too), what
happened, and the issue's id and title when there is one. Nothing there asks you anything: an agent's answers and raised hands come in its own topic (its raised
hands in [Requests](#the-requests-topic) when it has none).

The lines come without a notification. The first goes at once. Those of the next minute
(`agent-workspace-telegram-crew-room-batch`) come together, in one message, and so do all of them while the bot has many messages
waiting to go (`agent-workspace-telegram-crew-backlog`).

The topic is made as the group is linked (a group linked before gets it as the bot starts). It stays open when the
crew closes, after its last lines: the same topic when the crew is back, after Emacs restarts too. A deleted topic is made again with its next line. While the bot
can't make it (not an admin with **Manage Topics**), the lines go to General.

In the Activity topic, `#ada`, `#builder` or `#all` work as in General.

`(setq agent-workspace-telegram-crew-activity nil)` in your init file: no Activity topic, the feed in General.

## The Requests topic

A linked crew's group has a topic named **Requests**, its icon ❓. What an agent asks of you (a permission, a question,
a decision: its raised hand) comes there when the agent has no topic to ask in: you opened no
[thread](groups.md#an-agents-thread) of its, or Telegram refused to make one. An agent with its topic asks there, as above.

Each request says who asks, in the agent's colour, and its issue, then what it asks, with its options as buttons:

```text
🔵 ada · builder
📋 shop-7 Fix the parser's last token

✋ asks: Restore or rebuild?

Or reply to this with your own answer.

[Restore] [Rebuild]
```

A button answers it. A question that takes your own words is answered by a reply to its request, in your words. Several
questions come each as its own message under the request, answered as in an agent's topic, then **Submit**. What you
write there without replying gets told how; `#ada`, `#builder` or `#all` work as in General.

An agent that runs several commands at once may ask for several permissions. Each is a request of its own, and its
buttons answer that one, in any order: the others wait on. Rejecting one stops the agent's turn, so the others are
cancelled, and say so.

A request too long for one message shows its start, and comes with all of it in a
[file under it](groups.md).

While Telegram is out of reach, a request is tried again as long as it waits, and one Telegram refuses comes in short
([While Telegram is out of reach](the-bot.md#while-telegram-is-out-of-reach)).

Once a request is answered, its message says what was chosen and by whom, its buttons gone, so what still waits shows
at a glance:

| How | Its message ends |
|---|---|
| A button, from Telegram | ✓ Rebuild · you, from Telegram |
| Your words, a reply | ✓ answered: rebase it first · you, from Telegram |
| Several questions, Submit | ✓ Next: Rebuild; Branches: main, next · you, from Telegram |
| Several questions, Decline | ✓ declined · you, from Telegram |
| In Emacs | ✓ answered in Emacs |
| The agent went on without it | — no longer asked: ada is at the desk now |
| A button pressed after its hand changed | — not answered: ada no longer asks that |
| Another of its requests rejected from Telegram | — not answered: your other answer stopped ada's turn |
| The crew closed in Emacs | — no longer asked: its crew closed in Emacs |

A button's popup says what happened too: "Answered: Rebuild", or why not. When the answer fails while the agent still
asks, the request keeps its buttons: press again. A button that stayed on a closed request answers nothing: its popup
says it's closed, and the bot removes the buttons again.

Then it says when it's deleted, and stays for half an hour (`agent-workspace-telegram-crew-requests-answered-shown`, in
seconds) so you can see how it was answered:

```text
🔵 ada · builder
📋 shop-7 Fix the parser's last token

✋ asks: Restore or rebuild?

✓ Rebuild · you, from Telegram

this message is deleted at 18:32
```

Then it's deleted, with its questions' messages and its file, even if Emacs restarted meanwhile: once that time has come, as its
crew opens or the bot starts. A message you already deleted in Telegram is skipped, and one
[over 48 hours old](#a-message-too-old-to-delete) by then says "An answered request: removed". What still waits
stays until it's answered. `(setq agent-workspace-telegram-crew-requests-answered-shown nil)` in your init file keeps answered requests.

### The coordinator's questions

The crew itself may ask you something: its coordinator, when an agent ends its turn with its issue in progress and no
outcome reported, say. While you're [away](the-bot.md#your-presence), such a question comes to Requests too, whether or
not its agent has a topic. One already open when you go away comes then. While you're here, or quiet, it waits in the
Activity panel.

```text
🧭 The coordinator · about 🔵 ada
📋 shop-7 Fix the parser's last token

❓ ada (builder) holds shop-7 (Fix the parser's last token), at build, for 2h 5m, with no outcome reported: it was
reminded, and its turn ended so again. What now?

• done: on to review, for the r…: done: on to review, for the reviewers (shop-7, as if ada had reported done)
• Give it back: shop-7 in its step's queue again, open and nobody's
• Leave it: Nothing more said of it while ada holds it at this step

[done: on to review, for the r…]
[Give it back]
[Leave it]
```

Only its buttons answer it, once. An answer that takes a moment says "Being done" in its popup, and its message changes
once it's done. If it fails, a reply says why, and the buttons stay: press again. Closed, its message ends with how, and
is deleted later as any request's:

| How | Its message ends |
|---|---|
| A button, from Telegram | ✓ Give it back · you, from Telegram |
| In Emacs | ✓ Give it back · you, in Emacs |
| Its issue moved on without your answer | — no longer asked: shop-7 moved on |
| Its agent left the crew | — no longer asked: ada left the crew |
| The crew closed in Emacs | — no longer asked: its crew closed in Emacs |

A button pressed after that changes nothing: its popup says the question is closed.

### The topic itself

The topic is made as the group is linked, and stays open when the crew closes (what still waits saying so): the same
topic when it's back, after Emacs restarts too. Deleted in Telegram, it's made again with the next request, which goes
to General meanwhile.

`(setq agent-workspace-telegram-crew-requests nil)` in your init file: no Requests topic. An agent without a topic then asks in
General, its name on top, and so does the coordinator. Their messages there are kept once answered.

## The Issues topic

A linked crew whose project tracks its issues with [Beads](https://github.com/gastownhall/beads) has a topic named **Issues** in its
group, its icon 📝: what's being done and what comes next, to see on your phone while you're away. It has two messages:

```text
🛠 In progress · 2

• shop-7 Fix the parser's last token
🔵 ada (builder) · 25m
• shop-9 Review the lexer
🟣 ken (reviewer) · 1h 5m

[shop-7] [shop-9]
```

```text
⏭ Next up · 14

1. shop-12 · builder: Escapes in strings
2. shop-15 · reviewer: Review the docs
3. shop-11 · no role: A label to pick
...
… and 4 more

✅ 5 closed today · ⛔ 3 blocked

[shop-12] [shop-15] [shop-11]
...
```

**In progress**: each issue in progress, its id and title, the agent holding it (its colour, name and role;
someone not in the crew, their name) and for how long. **Next up**: the ready issues in the order they're given out,
the highest priority first, each with the role its labels go to; the first 10, then how many more. Under them, how
many issues were closed today and how many are blocked. The ids are as the crew's issue list shows them, without the
project's prefix.

Each issue listed has a button, its id as the message shows it: pressed, the issue comes in full as a reply to that
message: its title, type, priority, status and who has it, its labels, its epic, its description, design, acceptance
criteria and notes. The buttons go in the issues' order, as many in a row as a phone shows uncut: three when each id
is 7 characters at most (`shop-12`), two when 14 (`shop-12.10`), else one. `/show shop-12`, anywhere in the group,
does the same as a reply to your command, with the crew closed in Emacs too. Both work after Emacs restarts. An id
with no issue says so.

The messages follow the issues as the crew's app fetches them (as it opens, after an agent's `bd` command, at the end
of each turn, as `.beads` changes). As in the [Agents topic](#the-agents-topic), they're edited only while you're
[away](the-bot.md#your-presence) (or quiet): at most once every 30 seconds (`agent-workspace-telegram-crew-issues-interval`), only when they
changed, never while the bot has many messages waiting to go. Back at Emacs, each ends with "not updated since 14:32:
you're at Emacs"; away again, they're brought up to date at once. While nothing changes, they're looked at every 5
minutes, for how long each issue has been in progress. The messages aren't pinned, and come without a notification.

The topic is made as the group is linked; its messages come with the crew's first fetch. When the crew closes, each
message says so, and the topic stays open: the same messages when the crew is back, after Emacs restarts too. What you write
there without a command gets told how to see an issue; `#ada`, `#builder` or `#all` work as in General.

`(setq agent-workspace-telegram-crew-issues nil)` in your init file: no Issues topic.

## The Pulse topic

A linked crew has a topic named **Pulse** in its group, its icon 📈: how the crew is doing as a whole, as the crew's
pulse shows it in Emacs, to see on your phone while you're away. It has three messages:

```text
📈 Now

✅ 12 closed today · 64 in 7 days · busiest Tue 15: 18
⏱ Claimed → closed: 25m (p90 2h 10m)
📥 Filed → closed: 3h (p90 1d 2h)

▶️ 4 working · 💤 1 napping · ✋ 1 with a hand raised

⚠️ Bottleneck · reviewers: 5 waiting, oldest 2h, clears in ~1h 10m, ~35m with 2

🚧 Stalled · 1 agent
🔵 ada · shop-7 · 22m
↳ tests/run.sh all · usually 8m

✋ Waiting on you · 1 · longest 12m
🟣 ken · 12m: wants to run npm install
```

```text
🔀 Flow by role · 2 roles

builder · 🔵🟢 1/2 busy · 0 ready · 1 working · 10 done today · median 25m

reviewer ⚠️ · 🟣 1/1 busy · 5 ready · 1 working · 2 done today · median 18m · oldest waiting 2h 2m
· clears in ~1h 10m, ~35m with 2
```

```text
💰 Cost

Today: $12.40 · 3.2M tokens

By role · today · 7 days
builder 🔵🟢: $8.10 (2.1M) · $40.20 (11.0M)
reviewer 🟣: $4.30 (1.1M) · $19.80 (4.0M)
all: $12.40 (3.2M) · $60.00 (15.0M)

Costliest issues · 7 days
1. shop-7 · $5.20 · 1.2M · 🔵🟣 Fix the parser's last token
2. no issue · $1.10 · 300k · 🔵

14 days · Mon 7 → Sun 20
💵 ▁▁▂▃▂▁▁▃▄▃▂▃█▄ $120.00
✅ ▂▃▃▄▃▁▁▄▅▅▃▄█▅ 140 closed

Sent back · 7 days · 1
• Sat 14:20 · shop-9 reviewer → builder: Review the lexer
```

**Now**: the issues closed today and over the last 7 days, the busiest day, and how long issues take from claimed to
closed and from filed to closed (the median, and the p90 under which 9 in 10 fall). The agents working, napping and
with a hand raised. The worst bottleneck: the role whose ready issues wait longest with none of its agents free, and
when they clear at its pace (with one more agent too). Each agent stalled: its issue, for how long, what it's on and
how long that usually takes. The hands waiting on you, the longest first.

**Flow by role**: a line per role, its agents (their colours) and how many are busy, its issues ready, in progress and
closed today, its median from claimed to closed, its oldest issue waiting, and when its issues clear.

**Cost**: what the agents' turns cost today, by role today and over 7 days, the issues that cost the most over 7 days
(their titles whole, cut only if the message would be too long), the cost and the issues closed each day over 14 days
as a line of bars, and the issues sent back to a role that had them before over 7 days.

A part with nothing in it says so ("No stalls"). The ids are as the crew's issue list shows them, without the
project's prefix. The pulse's figures need the crew's app open in Emacs: until it is, the topic is empty. The cost and
what was sent back, which the pulse reads only while its pane is shown, are read for the topic too, in the background,
so they're there even if you never open the pulse in Emacs.

The messages follow the crew: its issues fetched, an agent changing its state, joining, leaving or renamed. As in the
[Issues topic](#the-issues-topic), they're edited only while you're [away](the-bot.md#your-presence) (or quiet): at most once every
30 seconds (`agent-workspace-telegram-crew-pulse-interval`), only when they changed, never while the bot has many messages waiting
to go. Back at Emacs, each ends with "not updated since 14:32: you're at Emacs"; away again, they're brought up to date
at once. While nothing changes, they're looked at every 5 minutes, for how long things have waited. The messages aren't
pinned, and come without a notification.

`/pulse`, anywhere in the group, sends the pulse as it is now as new messages, the first a reply to your command, even
while you're at Emacs. In the bot's chat, `/pulse` sends each linked crew's.

The topic is made as the group is linked (a group linked before gets it as the bot starts). When the crew closes,
each message says so, and the topic stays open: the same messages when the crew is back, after Emacs restarts too. A message
you delete is posted again, and a deleted topic is made again. What you write there without a command gets told how to
see the pulse; `#ada`, `#builder` or `#all` work as in General.

`(setq agent-workspace-telegram-crew-pulse nil)` in your init file: no Pulse topic.

## A message too old to delete

Telegram doesn't let a bot delete a message over 48 hours old, but lets it edit one. When an agent, a monitor or an
answered request goes and its message is too old, the bot edits it to one line instead, its buttons gone:

```text
standup: removed
```

Nothing is said in Emacs, and the bot no longer touches that message: delete it yourself in Telegram if you like. A
monitor or an agent that comes back under the same name gets a new message.
