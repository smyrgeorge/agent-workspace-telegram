;;; agent-workspace-telegram.el --- A crew of coding agents in a Telegram group  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Yorgos S.

;; Author: Yorgos S.  <https://github.com/smyrgeorge>
;; Assisted-by: Claude:claude-opus-5-5
;; URL: https://github.com/smyrgeorge/agent-workspace-telegram
;; Version: 0.1.0
;; Package-Requires: ((emacs "29.1") (agent-workspace "0.1.0"))
;; Keywords: tools, convenience

;; This file is not part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; An Agent workspace crew in a Telegram group: a bot of yours, run by
;; Emacs, through which the crew's agents reach you on your phone, each in
;; a topic of its own, and you talk to them, answer their raised hands and
;; follow the crew's work.  Built on Agent workspace's public interface
;; (github.com/smyrgeorge/agent-workspace).
;;
;; This file holds its options, each section saying what it's about, and
;; `agent-workspace-telegram-mode', which ties the bot to Agent workspace: it
;; runs while a crew is open in this Emacs, in one Emacs at a time.  Its
;; parts, in agent-workspace-telegram-parts.el's order, are loaded as the
;; mode starts: loading this file alone changes nothing.
;;
;;   (agent-workspace-telegram-mode 1)
;;   M-x agent-workspace-telegram-bot-setup     ; once: your bot, paired
;;   M-x agent-workspace-telegram-crew-link     ; once a crew: its group
;;
;; Its documentation: docs/ (github.com/smyrgeorge/agent-workspace-telegram).

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace)

(defgroup agent-workspace-telegram nil
  "A crew of coding agents in a Telegram group, through a bot Emacs runs."
  :group 'agent-workspace
  :prefix "agent-workspace-telegram-")

;; ====== OPTIONS ======

;; THE BOT (agent-workspace-telegram-bot.el,
;; agent-workspace-telegram-bot-http.el)
;; Emacs's line to you on Telegram, for your agents: a bot you make, not
;; your account.  Telegram notifies your phone of a bot's messages (not of
;; your own, to Saved Messages), they can carry buttons, and your agents
;; stay apart from your account.  M-x agent-workspace-telegram-bot-setup:
;; make a bot in Telegram (@BotFather, /newbot), give its token (checked,
;; kept where `agent-workspace-telegram-bot-token-save-function' keeps it,
;; never in a file of the package's), then open the link shown (or scan its
;; QR code with your phone) and press Start in Telegram: you're paired, the
;; only one it talks to (anyone else ignored, never answered).  Its code:
;; 32 random characters, good for 10 minutes and
;; `agent-workspace-telegram-bot-pairing-tries' wrong ones (anyone may send
;; one: each said, with who; then dropped, M-x
;; agent-workspace-telegram-bot-setup again).  With
;; `agent-workspace-telegram-mode' on, it runs (polling Telegram: one call
;; waiting at a time) while a crew is open in this Emacs, and while it's being
;; paired or an agent's question waits; in one Emacs at a time, as a lock
;; beside `agent-workspace-telegram-bot-file' says.
;; M-x agent-workspace-telegram-bot-forget undoes the pairing (revoke the
;; token in Telegram too).  Its calls go through curl, the token on no
;; command line (its stdin) and in nothing said ([redacted]).
(defcustom agent-workspace-telegram-bot-file
  (locate-user-emacs-file "agent-workspace-telegram-bot.eld")
  "The file keeping who the bot talks to (you, paired), and its name.
No secret is in it: the token is kept apart
\(`agent-workspace-telegram-bot-token-save-function')."
  :type 'file
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-pairing-tries 5
  "Wrong pairing codes sent to the bot before its code is dropped."
  :type 'natnum
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-poll-timeout 50
  "Seconds a call for the bot's updates waits for one (long polling)."
  :type 'natnum
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-retries '(5 10 30 60)
  "Seconds before each new try while Telegram is out of reach.
The last one is waited again and again.  For the bot's updates, and for
what waits for you, not sent yet."
  :type '(repeat natnum)
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-rate 20
  "Messages the bot sends at most in a while; more wait their turn.
The while is `agent-workspace-telegram-bot-rate-window' seconds."
  :type 'natnum
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-rate-window 60
  "Seconds `agent-workspace-telegram-bot-rate' counts over."
  :type 'natnum
  :group 'agent-workspace-telegram)

(declare-function agent-workspace-telegram-bot-auth-source-get "agent-workspace-telegram-bot")
(declare-function agent-workspace-telegram-bot-auth-source-save "agent-workspace-telegram-bot")
(declare-function agent-workspace-telegram-bot-auth-source-delete "agent-workspace-telegram-bot")

;; ITS TOKEN, KEPT: by default in auth-source (host api.telegram.org, user
;; the bot's name), which can write only to a file (or the Secret
;; Service).  Your own keyring instead: set these four.
(defcustom agent-workspace-telegram-bot-token-get-function
  #'agent-workspace-telegram-bot-auth-source-get
  "Function returning the bot's token, or nil.
Called with (:host HOST :user USER): HOST api.telegram.org, USER the
bot's name.  Its default reads auth-source (`auth-sources')."
  :type 'function
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-token-save-function
  #'agent-workspace-telegram-bot-auth-source-save
  "Function keeping the bot's token, replacing one kept.
Called with (:host HOST :user USER :secret SECRET); an error if it
couldn't.  Its default, auth-source's first source that can write (a
file, the Secret Service), which can't replace one: said."
  :type 'function
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-token-delete-function
  #'agent-workspace-telegram-bot-auth-source-delete
  "Function deleting the bot's token, kept no longer.
Called with (:host HOST :user USER).  Its default, auth-source's (few of
its sources can delete: then said, to do by hand)."
  :type 'function
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-token-read-function #'read-passwd
  "Function asking you for the bot's token, unseen as it's typed.
Called with (PROMPT CONFIRM), `read-passwd''s arguments."
  :type 'function
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-curl-program "curl"
  "The curl run for the bot's calls to Telegram."
  :type 'string
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-bot-qrencode-program "qrencode"
  "The qrencode run to draw a link as a QR code, for your phone to scan.
Not there: the link alone."
  :type 'string
  :group 'agent-workspace-telegram)

;; A CREW'S GROUP (agent-workspace-telegram-groups.el,
;; agent-workspace-telegram-crew-link.el)
;; Your agents reach you through the bot in their crew's group: a crew of
;; agents (Agent workspace's) in a Telegram group of yours, each agent in a
;; topic of its own.  Once per crew: make a group in Telegram and turn its
;; topics on (its settings: Topics), then M-x
;; agent-workspace-telegram-crew-link (the crew of the project you're in):
;; a link, and its QR code (in your chat with the bot too, a button), that
;; has Telegram add the bot to the group you pick, as its admin (Manage
;; Topics already ticked); the crew is linked there at once.  Good for 10
;; minutes.  The group's name is yours: the bot never changes it.  By hand
;; instead: add the bot, make it an admin with Manage Topics, send /link
;; there: the crews open in Emacs come as buttons.  Kept across restarts;
;; renamed in Telegram, its new name kept.  /unlink there, or M-x
;; agent-workspace-telegram-crew-unlink, undoes it.  A crew has one group,
;; a group one crew.  The bot hears you there, and you alone; added to a
;; group by anyone else, it leaves (@BotFather must let it join groups:
;; /setjoingroups, Enable, its default).  Sessions outside a crew don't
;; reach Telegram.  One bot per Emacs: Telegram gives a bot's messages to
;; one program only, so each computer has a bot of its own.
(defcustom agent-workspace-telegram-groups-file
  (locate-user-emacs-file "agent-workspace-telegram-groups.eld")
  "The file keeping the crews' groups (no secret).
The bot's id, each crew's project, its group's id and title, its agents'
topics, its Agents and Monitors topics' messages, its Activity,
Requests, Issues and Pulse topics."
  :type 'file
  :group 'agent-workspace-telegram)

;; Each agent of the crew gets a topic there
;; (agent-workspace-telegram-crew-topics.el; on demand, once you open it:
;; below), "ada · builder", the colour nearest its own: made as the group
;; is linked and as an agent joins, renamed with it, closed when it leaves
;; or the crew closes, reopened when it's back (Telegram's line for each,
;; the bot's own, deleted); the same topics after Emacs restarts.  What you
;; write in an agent's topic goes to it
;; (agent-workspace-telegram-crew-talk.el), as the crew's room sends yours
;; (queued while it works; the room says it's from Telegram), whatever
;; your presence: linking the group was your consent.  The agent gets it
;; starting with [Telegram], so it writes its answer short, for a phone.
;; In General, the room's #name, #role and #all.  Commands for an agent
;; (agent-workspace-telegram-crew-commands.el), in its topic (or with its
;; name: /sleep ada): /status its card, /sleep, /wake, /loop on|off,
;; /reset (fresh, as the crew's r does), /stop (its turn, its context
;; kept); Sleep and Reset asked first while it works.

;; AN AGENT'S THREAD, PER AGENT OR ON DEMAND
;; (agent-workspace-telegram-crew-topics.el,
;; agent-workspace-telegram-crew-threads.el)
;; Per agent: each agent a topic of its own, always, as above.  On demand:
;; the group holds General, a topic per lead (Agent workspace's roles that
;; lead: always their own), Agents, Monitors, Requests, Issues, Pulse and
;; Activity, and nothing else until you press Chat on an agent's card in
;; Agents (or /chat NAME): its thread made, named and coloured as a topic
;; is, and what you write there, its answers, its questions and its live
;; message go there until you close it: Close chat (there, or on its
;; card), or /close there.  The topic is deleted (a closed one stays in
;; Telegram's list), the agent back to its card (its answers) and Requests
;; (its questions: one waiting in the thread asked again there); its
;; history stays in Emacs.  Meanwhile, a turn you start in General (#name)
;; answers you there, and what it sends with the agent command
;; (`agent-workspace-telegram-agent-command') goes there, labelled.  Each
;; crew says its own in its crew.json: "settings": {"telegram":
;; {"threads": "on-demand"}} (or "per-agent"); this for the crews that
;; don't.  Switched in a linked crew (crew.json edited, then read again):
;; on demand, each agent's topic deleted but a lead's and those where
;; something waits for you (a raised hand, a question, a turn of yours
;; from Telegram), its thread until you close it; per agent, each agent's
;; topic made.  Said in General.
(defcustom agent-workspace-telegram-crew-threads 'per-agent
  "How a linked crew's agents get a topic in its group.
For the crews whose crew.json doesn't say: `per-agent', each its own,
always; `on-demand', none until you press Chat on its card (a lead's
always)."
  :type '(choice (const :tag "Each agent its own topic" per-agent)
                 (const :tag "A thread when you open it" on-demand))
  :group 'agent-workspace-telegram)

;; WHILE YOU'RE AWAY (`agent-workspace-telegram-presence-function')
;; Each turn of an agent answers you in its topic, whoever started it:
;; what it said after its last tool call; its raised hands come there too,
;; with their buttons (agent-workspace-telegram-crews.el; several
;; questions, each with its own: agent-workspace-telegram-crew-questions.el),
;; one raised before you went away as you do, if it still waits; and what
;; it sends with the agent command.  A turn you started from
;; Telegram answers you there whatever your presence, a reply to your
;; message, in full.  While the bot's queue holds more than this many
;; messages, an agent's answers wait and go together, and its live message
;; isn't edited (see AN AGENT AT WORK).
(defcustom agent-workspace-telegram-crew-backlog 3
  "Messages in the bot's queue beyond which a crew agent's answers wait.
They then go together."
  :type 'natnum
  :group 'agent-workspace-telegram)

;; YOUR PRESENCE: kept by whoever sets these (your own presence, as you
;; keep it: here, away or quiet); the crew's side reads it, sets it (/away,
;; /quiet, /here from your phone) and is told when it changes (they call
;; `agent-workspace-telegram-presence-changed').  None: neither here nor
;; away.
(defcustom agent-workspace-telegram-presence-function nil
  "Function returning your presence, or nil when it isn't known.
Called with no argument, it returns a plist (:state STATE :since TIME
:note NOTE :until TIME): STATE `here', `away' or `quiet'; when it began,
away's note (\"back at 15:00\"), quiet's end.  nil, the option or its
value: taken as neither here nor away, no answer or hand forwarded by
itself, the topics' messages kept up to date."
  :type '(choice (const :tag "Not known" nil) function)
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-presence-set-function nil
  "Function setting your presence, or nil when it isn't kept.
Called with (STATE &key NOTE UNTIL BY): STATE `here', `away' or `quiet',
away's NOTE, quiet's UNTIL (a time), BY `telegram' (/away, /quiet, /here
from your phone).  nil: those commands say your presence isn't kept
here."
  :type '(choice (const :tag "Not kept" nil) function)
  :group 'agent-workspace-telegram)

;; A turn you didn't start from Telegram (an issue the agent was given, a
;; report) answers you in short: its first paragraph (up to its first blank
;; line), cut at a sentence's end when longer than this many characters, a
;; More button under it sending the rest, a reply to it.  One that short
;; goes as it is.  Emacs keeps the whole answer.  nil: each in full.
(defcustom agent-workspace-telegram-crew-forward-brief t
  "Non-nil: an answer forwarded while you're away goes in short.
Its turn not yours from Telegram: its first paragraph, a More button
for the rest."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-forward-brief-max 600
  "Characters of a forwarded answer's first paragraph beyond which it's cut.
Cut at its last sentence's end before them."
  :type 'natnum
  :group 'agent-workspace-telegram)

;; THE ACTIVITY TOPIC (agent-workspace-telegram-crew-room.el)
;; A linked crew's group has a topic named Activity: the crew's feed, to
;; scroll on your phone, General kept for talking to the crew.  Meanwhile
;; (you away) what the crew's room says of it goes there, a line each, no
;; notification: agents joining, leaving or stuck, what they did to
;; issues, their messages to each other, its monitors telling you
;; something; the agent's colour and name, what happened, the issue's id
;; and title.  Nothing there asks you anything.  The first at once, more
;; within this many seconds together, all of them later while the bot's
;; queue is long (`agent-workspace-telegram-crew-backlog').  Made as the
;; group is linked, left open when the crew closes; the same topic after
;; Emacs restarts (kept with the link).  There, #name to that agent, as
;; in General.
(defcustom agent-workspace-telegram-crew-activity t
  "Non-nil: a linked crew's group has an Activity topic, the crew's feed.
nil: the feed goes to its General."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-room-batch 60
  "Seconds during which more of the crew's feed waits, then goes together.
Counted from a line going to its Activity topic."
  :type 'natnum
  :group 'agent-workspace-telegram)

;; THE CREW'S BOARD (agent-workspace-telegram-crew-board.el,
;; agent-workspace-telegram-crew-cards.el)
;; /status in a linked crew's General: its board, a new message, saying
;; what each agent is doing now (its state and for how long, its issue,
;; where it is in its turn, its changed files, its loop; a raised hand,
;; stuck) and the ready issues for the crew's roles.  In an agent's topic:
;; its card, a new message: its state and for how long, its issue and
;; branch, where it is, its changed files, its loop, its mode, its events
;; waiting, what it asks; and its buttons: Sleep or Wake, Loop on or off,
;; Reset, Stop while it works, Mode (agent-workspace-telegram-crew-modes.el:
;; its session's modes, one chosen, confirmed on the card).  Neither pinned
;; nor edited after, but by Mode: /status again for the latest.

;; THE AGENTS TOPIC (agent-workspace-telegram-crew-agents.el)
;; A linked crew's group has a topic named Agents: a message per agent of
;; the crew, never pinned, no notification: its colour, name and role, its
;; card's text and buttons (see THE CREW'S BOARD), what a button did shown
;; in a popup on your phone, a question asked first going to the agent's
;; topic: nothing posted there but these messages.  An agent joining gets
;; one, one leaving has its message deleted.  While you're away (or quiet:
;; an edit never notifies), each is edited as its agent changes, at most
;; once in this many seconds, nothing changed no edit, none while the
;; bot's queue is long (`agent-workspace-telegram-crew-backlog').  Back at
;; Emacs, each edited once to end with "not updated since HH:MM: you're at
;; Emacs"; away again, brought up to date at once.  Each saying so when
;; the crew closes, the topic left open; the same messages after Emacs
;; restarts (kept with the link).  There, a reply to an agent's message
;; goes to it, #name to that agent, as in General.  An agent without a
;; topic of its own answers you on its message instead: after each turn
;; not started from Telegram, its message ends with that answer in short
;; (as in a topic), edited at once, whatever your presence; its topic
;; opened, the answer comes there in full, gone from its message.
;; The crew has a message there too (agent-workspace-telegram-crew-
;; pause.el): running, pausing or paused, and since when, edited as that
;; changes, at Emacs too.  Its buttons: Pause and Pause now while it runs,
;; Resume and Pause now while it's pausing, Resume once paused.  Pause now
;; asks first, on the message, naming the agents it interrupts.
(defcustom agent-workspace-telegram-crew-agents t
  "Non-nil: a linked crew's group has an Agents topic, a message per agent."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-agents-interval 30
  "Seconds between two edits of an agent's message in the Agents topic.
At least."
  :type 'natnum
  :group 'agent-workspace-telegram)

;; THE MONITORS TOPIC (agent-workspace-telegram-crew-monitors.el)
;; A linked crew with monitors (Agent workspace's, .agent-workspace/
;; monitors/) has a topic named Monitors in its group: a message per
;; monitor, never pinned, no notification: its name, on or paused (or not
;; trusted, refused, and why), when and what it does, its last firing with
;; its outcome, when it fires next.  A monitor added gets one, one removed
;; has its message deleted.  While you're away (or quiet), each is edited
;; as its monitor changes, at most once in this many seconds, ending with
;; when it was; nothing changed no edit, none while the bot's queue is
;; long.  Back at Emacs, as the Agents topic: each edited once to say so;
;; away again, brought up to date.  A temporary monitor (agent-workspace
;; monitor add) marked as such, with how it ends and who made it; ended,
;; its message edited to say why, deleted half an hour later.  Its
;; buttons: Pause (Resume, paused), Run now (Run or Cancel asked first, on
;; its message), Firings (its recent firings under its status, until
;; pressed again); what each did shown in a popup on your phone, nothing
;; posted there but these messages; each action in the crew's room, from
;; Telegram, its message edited at once (at Emacs too).  Trusting one
;; stays in the app.
(defcustom agent-workspace-telegram-crew-monitors t
  "Non-nil: a linked crew with monitors has a Monitors topic.
A message per monitor."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-monitors-interval 30
  "Seconds between two edits of a monitor's message in the Monitors topic.
At least."
  :type 'natnum
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-monitors-ended-shown (* 30 60)
  "Seconds an ended temporary monitor's message stays, then is deleted.
In the Monitors topic, saying why it ended."
  :type 'natnum
  :group 'agent-workspace-telegram)

;; THE REQUESTS TOPIC (agent-workspace-telegram-crew-requests.el)
;; A linked crew's group has a topic named Requests: what an agent asks of
;; you (a raised hand: a permission, a question, a decision) when it has
;; no thread open to ask in (Telegram refused it a topic), as a request:
;; its colour, name and role, its issue, what it asks, its options as
;; buttons; a reply to it, in your own words, answers it.  Answered
;; (there, in Emacs, or the agent gone on without it), its message says
;; what was chosen and by whom, its buttons gone, and when it's deleted:
;; half an hour later (the next option), its questions' messages with it,
;; after Emacs restarts too.  What still waits stays, at a glance.  An
;; agent whose thread is open asks there, as before.  Made as the group
;; is linked, left open when the crew closes (what still waits saying
;; so, deleted as an answered one); the same topic after Emacs restarts
;; (kept with the link).  There, #name to that agent, as
;; in General.  nil: no Requests topic, those requests in General.
;; While you're away, the coordinator's questions come there too
;; (agent-workspace-telegram-crew-coordinator.el): the crew's own, about
;; an issue or an agent, a button for each answer.
(defcustom agent-workspace-telegram-crew-requests t
  "Non-nil: a linked crew's group has a Requests topic.
What an agent without a thread asks of you, and the crew's coordinator."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-requests-answered-shown (* 30 60)
  "Seconds an answered request's message stays, then is deleted.
In the Requests topic, saying what was chosen and when it's deleted; one
its crew's closing left, the same.  nil: kept."
  :type '(choice (const :tag "Kept" nil) natnum)
  :group 'agent-workspace-telegram)

;; THE ISSUES TOPIC (agent-workspace-telegram-crew-issues.el)
;; A linked crew whose project tracks its issues with Beads has a topic
;; named Issues in its group: two messages, never pinned, no notification.
;; In progress: each issue in progress, its id and title, the agent
;; holding it (its colour and name) and for how long.  Next up: the ready
;; issues in the order they're given out (the highest priority
;; first), each with the role its labels go to, the first 10, how many
;; more said; then how many were closed today, how many are blocked.
;; Edited as the crew's app fetches its issues, as the Agents topic's
;; messages are: while you're away (or quiet), at most once in this many
;; seconds, nothing changed no edit, none while the bot's queue is long;
;; back at Emacs, each saying it's not updated since.  Each issue a
;; message lists has a Show button (its id, as many a row as a phone shows
;; uncut): the issue in full (its description, design, acceptance
;; criteria, notes), a reply to that message; /show ID anywhere in the
;; group, the same.  Made as the group is linked, each saying so when the
;; crew closes, the topic left open; the same messages after Emacs
;; restarts (kept with the link).
(defcustom agent-workspace-telegram-crew-issues t
  "Non-nil: a linked crew with Beads has an Issues topic.
The work in progress and next up."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-issues-interval 30
  "Seconds between two edits of a message in the Issues topic, at least."
  :type 'natnum
  :group 'agent-workspace-telegram)

;; THE PULSE TOPIC (agent-workspace-telegram-crew-pulse.el)
;; A linked crew has a topic named Pulse in its group: the crew's pulse as
;; its app's pulse shows it (Agent workspace's: its bar, its pane), laid
;; out for a phone in three messages, never pinned, no notification.  Now:
;; the issues closed today and over 7 days, the busiest day, claimed to
;; closed and filed to closed; the agents working, napping and with a hand
;; raised; the worst bottleneck; each agent stalled; the hands waiting on
;; you.  Flow by role: a line per role.  Cost: today's tokens and cost, by
;; role, the issues that cost the most over 7 days, the cost and the
;; issues closed a day over 14 days as bars, the work sent back.  Its
;; figures the pulse's own, those it has only for its pane (the crew's
;; log's, bd's histories) got in the background, its pane never opened
;; too.  Edited as the crew changes, as the Issues topic's messages are:
;; while you're away (or quiet), at most once in this many seconds,
;; nothing changed no edit, none while the bot's queue is long; back at
;; Emacs, each saying it's not updated since.  /pulse anywhere in the
;; group sends it now, new messages (in your chat with the bot, each
;; linked crew's).  Made as the group is linked, each saying so when the
;; crew closes, the topic left open; the same messages after Emacs
;; restarts (kept with the link).
(defcustom agent-workspace-telegram-crew-pulse t
  "Non-nil: a linked crew's group has a Pulse topic, the crew's pulse."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-pulse-interval 30
  "Seconds between two edits of a message in the Pulse topic, at least."
  :type 'natnum
  :group 'agent-workspace-telegram)

;; AN AGENT AT WORK (agent-workspace-telegram-crew-live.el)
;; A turn that answers you there (above) gets a live message in its
;; agent's topic as it starts, no notification: a reply to your message
;; when you started it, right under it.  Edited in place as the agent
;; works: its state and for how long, the tool it runs, its file and line;
;; at most once in this many seconds, nothing changed no edit.  Its Stop
;; button stops the turn, as /stop does.  The turn ends: it's deleted, the
;; answer sent as a new message (a reply to yours: your phone notifies, as
;; it never does for an edit).
(defcustom agent-workspace-telegram-crew-live t
  "Non-nil: a turn answering you in Telegram has a live message there."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-crew-live-interval 10
  "Seconds between two edits of an agent's live message, at least.
10: 6 a minute, well within Telegram's 20 a minute in a group."
  :type 'natnum
  :group 'agent-workspace-telegram)

;; YOUR VOICE NOTES THERE (agent-workspace-telegram-voice.el)
;; A voice note from you in a crew's group is transcribed on this machine
;; (`agent-workspace-telegram-voice-transcribe-function'), then heard back,
;; "Heard: ...", with what to do: Send (to the topic's agent), an agent
;; each in General, a raised hand's option it names.  Nothing goes before
;; you press.  nil: done at once.
(defcustom agent-workspace-telegram-voice-confirm t
  "Non-nil: a voice note's text is heard back first, sent once you press."
  :type 'boolean
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-voice-max-seconds 300
  "The longest voice note transcribed, in seconds: longer ones refused."
  :type 'natnum
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-voice-transcribe-function nil
  "Function transcribing a voice note, or nil when none is here.
Called with (FILE CALLBACK) in the agent's session's buffer (its project
naming the words): CALLBACK called with (TEXT nil) once done, or (nil
ERROR), ERROR a message; FILE left as it is.  nil: voice notes aren't
heard here, said."
  :type '(choice (const :tag "None" nil) function)
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-voice-missing-function nil
  "Function saying what transcription lacks here, or nil when nothing.
Called with no argument, it returns a sentence saying what's missing and
how to get it, or nil when transcription has all it needs."
  :type '(choice (const :tag "Nothing" nil) function)
  :group 'agent-workspace-telegram)

;; YOUR FILES THERE (agent-workspace-telegram-files.el)
;; An image or a PDF from you in a crew's group is downloaded to
;; .agent-shell/telegram/ in the crew's project, and its agent gets its
;; path with your caption: in its topic, or in reply to it; in General, you
;; pick which.  An album goes as one prompt.  What a file is, its content
;; says, not its name: one of another type, or too big, is refused, said.
(defcustom agent-workspace-telegram-files-types '(png jpeg webp pdf)
  "The types of file your agents may get from you.
Each png, jpeg, webp, pdf, gif, heic, tiff or bmp, or a type of your own,
\(LABEL EXTENSION REGEXP), REGEXP matching the first bytes of its files:
\(\"ZIP\" \"zip\" \"\\\\\\=`PK\\3\\4\")."
  :type '(repeat (choice (const png) (const jpeg) (const webp) (const pdf)
                         (const gif) (const heic) (const tiff) (const bmp)
                         (list :tag "Your own" (string :tag "Label") (string :tag "Extension") regexp)))
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-files-max-size 20
  "The biggest file taken, in MB: bigger ones refused.
At most 20, the biggest a bot may download."
  :type 'number
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-files-keep-days 7
  "Days a file of yours is kept, then deleted.  nil: kept."
  :type '(choice (const :tag "Kept" nil) number)
  :group 'agent-workspace-telegram)

;; THE BOT'S COMMANDS (agent-workspace-telegram-commands.el), from your
;; phone, in its chat's menu: /status (what waits for you, sent again with
;; its buttons; what your crews' agents are doing, a linked crew's board;
;; your presence), /pulse (each linked crew's pulse), /away [note], /quiet
;; [08:00 or 2h], /here, /help.  A linked group's menu (its own: Telegram
;; has none per topic): /status, /sleep, /wake, /loop, /reset, /stop,
;; /show (an issue in full), /pulse (the crew's pulse); the groups not
;; linked: /link (/link and /unlink still work typed).

;; FOR YOUR AGENTS (agent-workspace-telegram-agent.el)
;; The agent command, from a crew agent's shell, its crew linked to a
;; group: send a message (a file or a photo with it: of its project, of
;; the temp folder or of `agent-workspace-telegram-agent-folders') to its
;; topic, ask a question there and wait for your answer (while you're
;; away: at Emacs, asked the usual way instead), your presence.  Nothing
;; while quiet; at most this many messages a minute.  A crew's agent is
;; told about it, and how to answer a message from Telegram (it starts
;; with [Telegram]): short, for a phone.
(defcustom agent-workspace-telegram-agent-rate 5
  "Messages the agent command sends at most in a minute."
  :type 'natnum
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-agent-folders nil
  "More folders whose files the agent command may send.
Besides the agent's project's folder and the temp folder
\(the variable `temporary-file-directory', $TMPDIR): (\"~/Pictures/\")."
  :type '(repeat directory)
  :group 'agent-workspace-telegram)

(defcustom agent-workspace-telegram-agent-command nil
  "The agent command's path, as a crew's agent is told it, or nil.
The command a crew's agent runs to reach you
\(`agent-workspace-telegram-agent-request' says what it asks Emacs).
nil: it's told only how to answer a message from Telegram."
  :type '(choice (const :tag "None" nil) file)
  :group 'agent-workspace-telegram)

;; ====== THE MODE ======

(declare-function agent-workspace-telegram-bot-crews-look-soon "agent-workspace-telegram-bot")
(declare-function agent-workspace-telegram-bot--unneeded "agent-workspace-telegram-bot")
(declare-function agent-workspace-telegram-crew-talk--watch-sessions "agent-workspace-telegram-crew-talk")

(defconst agent-workspace-telegram--mode-hooks
  '((agent-workspace-state-change-functions agent-workspace-telegram--crew-state-h)
    (agent-workspace-change-functions agent-workspace-telegram--crew-change-h)
    (agent-workspace-hand-functions agent-workspace-telegram--crew-hand-h)
    (agent-workspace-change-functions agent-workspace-telegram-crew-topics--change-h)
    (agent-workspace-renamed-functions agent-workspace-telegram-crew-topics--renamed-h)
    (agent-workspace-state-change-functions agent-workspace-telegram-crew-talk--state-h)
    (agent-shell-mode-hook agent-workspace-telegram-crew-talk--watch-h)
    (agent-workspace-state-change-functions agent-workspace-telegram-crew-board--state-h)
    (agent-workspace-change-functions agent-workspace-telegram-crew-live--change-h)
    (agent-workspace-state-change-functions agent-workspace-telegram-crew-live--state-h)
    (kill-emacs-hook agent-workspace-telegram-crew-live--quit-h -90)
    (agent-workspace-change-functions agent-workspace-telegram-crew-agents--change-h)
    (agent-workspace-renamed-functions agent-workspace-telegram-crew-agents--renamed-h)
    (agent-workspace-monitor-functions agent-workspace-telegram-crew-monitors--changed-h)
    (agent-workspace-change-functions agent-workspace-telegram-crew-monitors--crew-h)
    (agent-workspace-closing-functions agent-workspace-telegram-crew-monitors--closing-h)
    (agent-workspace-room-post-functions agent-workspace-telegram-crew-room--post-h)
    (agent-workspace-room-post-functions agent-workspace-telegram-crew-pause--post-h)
    (agent-workspace-monitor-tell-functions agent-workspace-telegram-crew-room--monitor-tell -50)
    (agent-workspace-change-functions agent-workspace-telegram-crew-room--change-h)
    (agent-workspace-closing-functions agent-workspace-telegram-crew-room--closing-h)
    (agent-workspace-change-functions agent-workspace-telegram-crew-requests--change-h)
    (agent-workspace-closing-functions agent-workspace-telegram-crew-requests--closing-h)
    ;; An Agent workspace without questions of its own never calls it.
    (agent-workspace-question-functions agent-workspace-telegram-crew-coordinator--question-h)
    (agent-workspace-closing-functions agent-workspace-telegram-crew-coordinator--closing-h)
    (agent-workspace-issues-fetched-functions agent-workspace-telegram-crew-issues--fetched-h)
    (agent-workspace-change-functions agent-workspace-telegram-crew-issues--change-h)
    (agent-workspace-renamed-functions agent-workspace-telegram-crew-issues--renamed-h)
    (agent-workspace-closing-functions agent-workspace-telegram-crew-issues--closing-h)
    (agent-workspace-issues-fetched-functions agent-workspace-telegram-crew-pulse--fetched-h)
    (agent-workspace-state-change-functions agent-workspace-telegram-crew-pulse--state-h)
    (agent-workspace-change-functions agent-workspace-telegram-crew-pulse--change-h)
    (agent-workspace-renamed-functions agent-workspace-telegram-crew-pulse--renamed-h)
    (agent-workspace-closing-functions agent-workspace-telegram-crew-pulse--closing-h)
    (agent-workspace-crew-setting-functions agent-workspace-telegram-crew-threads--setting-h)
    (agent-workspace-closing-functions agent-workspace-telegram-crew-threads--forget)
    (agent-workspace-context-functions agent-workspace-telegram-agent-context)
    (agent-workspace-change-functions agent-workspace-telegram-bot--crews-h)
    ;; After Agent workspace's own, which closes the crews.
    (kill-emacs-hook agent-workspace-telegram-bot--quit-h 90)
    ;; Its own: what its parts tell each other.
    (agent-workspace-telegram-bot-group-functions agent-workspace-telegram-group-crew)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-groups--command-h -60)
    (agent-workspace-telegram-bot-unlinked-message-functions agent-workspace-telegram-groups--command-h)
    (agent-workspace-telegram-bot-started-functions agent-workspace-telegram-groups--register-commands)
    (agent-workspace-telegram-bot-paired-functions agent-workspace-telegram-groups--register-commands)
    (agent-workspace-telegram-group-linked-functions agent-workspace-telegram-groups--menu-linked-h)
    (agent-workspace-telegram-group-unlinked-functions agent-workspace-telegram-groups--menu-unlinked-h)
    (agent-workspace-telegram-bot-membership-functions agent-workspace-telegram-groups--membership-h)
    (agent-workspace-telegram-bot-chat-changed-functions agent-workspace-telegram-groups--changed-h)
    (agent-workspace-telegram-bot-started-functions agent-workspace-telegram-groups--old-pins-h)
    (agent-workspace-telegram-bot-paired-functions agent-workspace-telegram-groups--paired-h)
    (agent-workspace-telegram-bot-forgotten-functions agent-workspace-telegram-groups--forget-h)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-crew-link--start-h -65)
    (agent-workspace-telegram-bot-unlinked-message-functions agent-workspace-telegram-crew-link--start-h)
    (agent-workspace-telegram-bot-chat-changed-functions agent-workspace-telegram-crew-link--changed-h)
    (agent-workspace-telegram-bot-forgotten-functions agent-workspace-telegram-crew-link--forget-h)
    (agent-workspace-telegram-group-linked-functions agent-workspace-telegram-crew-topics--linked-h)
    (agent-workspace-telegram-bot-group-thread-failed-functions agent-workspace-telegram-crew-topics--failed-h)
    (agent-workspace-telegram-bot-own-message-functions agent-workspace-telegram-crew-topics--own-line-h)
    (agent-workspace-telegram-crew-topic-made-functions agent-workspace-telegram-crew-talk--intro-h)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-crew-talk--message-h -10)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-voice--message-h -20)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-files--message-h -20)
    (agent-workspace-telegram-bot-started-functions agent-workspace-telegram-files--started-h 90)
    (agent-workspace-telegram-presence-change-functions agent-workspace-telegram-crew-live--presence-h)
    (agent-workspace-telegram-presence-change-functions agent-workspace-telegram--crew-hands-presence-h)
    (agent-workspace-telegram-presence-change-functions agent-workspace-telegram-crew-coordinator--presence-h)
    (agent-workspace-telegram-group-unlinked-functions agent-workspace-telegram-crew-live--unlinked-h)
    (agent-workspace-telegram-bot-forgotten-functions agent-workspace-telegram-crew-live--forget)
    (agent-workspace-telegram-presence-change-functions agent-workspace-telegram-crew-listing--presence-h)
    (agent-workspace-telegram-group-linked-functions agent-workspace-telegram-crew-listing--linked-h)
    (agent-workspace-telegram-group-unlinked-functions agent-workspace-telegram-crew-listing--unlinked-h)
    (agent-workspace-telegram-crew-topic-made-functions agent-workspace-telegram-crew-listing--topic-made-h)
    (agent-workspace-telegram-bot-started-functions agent-workspace-telegram-crew-listing--started-h)
    (agent-workspace-telegram-bot-forgotten-functions agent-workspace-telegram-crew-listing--forget-all)
    (agent-workspace-telegram-crew-topic-opened-functions agent-workspace-telegram-crew-agents--opened-h)
    (agent-workspace-telegram-bot-button-functions agent-workspace-telegram-crew-pause--button-h)
    (agent-workspace-telegram-bot-button-functions agent-workspace-telegram-crew-monitors--button-h)
    (agent-workspace-telegram-group-linked-functions agent-workspace-telegram-crew-room--linked-h)
    (agent-workspace-telegram-bot-started-functions agent-workspace-telegram-crew-room--started-h 90)
    (agent-workspace-telegram-group-linked-functions agent-workspace-telegram-crew-requests--linked-h)
    (agent-workspace-telegram-bot-group-thread-failed-functions agent-workspace-telegram-crew-requests--failed-h)
    (agent-workspace-telegram-bot-started-functions agent-workspace-telegram-crew-requests--started-h 90)
    (agent-workspace-telegram-bot-forgotten-functions agent-workspace-telegram-crew-requests--forget)
    (agent-workspace-telegram-bot-forgotten-functions agent-workspace-telegram-crew-coordinator--forget)
    (agent-workspace-telegram-bot-button-functions agent-workspace-telegram-crew-issues--button-h)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-crew-issues--command-h -55)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-crew-pulse--command-h -55)
    (agent-workspace-telegram-bot-forgotten-functions agent-workspace-telegram-crew-pulse--forgotten-h)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-crew-commands--command-h -55)
    (agent-workspace-telegram-bot-button-functions agent-workspace-telegram-crew-commands--button-h)
    (agent-workspace-telegram-crew-topic-made-functions agent-workspace-telegram-crew-threads--made-h)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram-crew-threads--command-h -55)
    (agent-workspace-telegram-group-linked-functions agent-workspace-telegram-crew-threads--linked-h)
    (agent-workspace-telegram-group-unlinked-functions agent-workspace-telegram-crew-threads--forget)
    (agent-workspace-telegram-bot-started-functions agent-workspace-telegram-crew-threads--started-h 90)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram--command-h -50)
    (agent-workspace-telegram-bot-started-functions agent-workspace-telegram--register-commands)
    (agent-workspace-telegram-bot-paired-functions agent-workspace-telegram--register-commands)
    (agent-workspace-telegram-bot-message-functions agent-workspace-telegram--agent-reply-h))
  "The hooks the mode adds: ((HOOK FUNCTION DEPTH)...), in this order.
Agent workspace's, agent-shell's for its sessions, `kill-emacs-hook' for
its live messages and the bot's lock; then its own, what its parts tell
each other.")

(defun agent-workspace-telegram--mode-hooks-add ()
  "The mode's hooks added, those not there already."
  (pcase-dolist (`(,hook ,function ,depth) agent-workspace-telegram--mode-hooks)
    (add-hook hook function depth)))

(defun agent-workspace-telegram--mode-start ()
  "Its parts loaded, its hooks added, the bot started if a crew is open."
  (require 'agent-workspace-telegram-parts)
  (agent-workspace-telegram--mode-hooks-add)
  (agent-workspace-telegram-crew-talk--watch-sessions)
  (agent-workspace-telegram-bot-crews-look-soon))

(defun agent-workspace-telegram--mode-stop ()
  "What `agent-workspace-telegram--mode-start' did, undone: the bot stopped."
  (when (fboundp 'agent-workspace-telegram-bot--unneeded)
    (agent-workspace-telegram-bot--unneeded))
  (pcase-dolist (`(,hook ,function) agent-workspace-telegram--mode-hooks)
    (remove-hook hook function)))

;;;###autoload
(define-minor-mode agent-workspace-telegram-mode
  "Run the bot while a crew is open, its Telegram group tied to it.
Its parts are loaded as it starts.  The bot, once set up and paired
\(`agent-workspace-telegram-bot-setup'), polls Telegram from the first crew
opened in this Emacs until the last one is closed, unless another Emacs
runs it; the crews linked to a group
\(`agent-workspace-telegram-crew-link') reach you there.  Off: the bot
stopped, nothing of it tied to Agent workspace."
  :global t
  :group 'agent-workspace-telegram
  (if agent-workspace-telegram-mode
      (agent-workspace-telegram--mode-start)
    (agent-workspace-telegram--mode-stop)))

(defun agent-workspace-telegram-unload-function ()
  "Agent workspace Telegram unloaded (`unload-feature'): its mode off first."
  (when agent-workspace-telegram-mode
    (agent-workspace-telegram-mode -1))
  nil)

;; Loaded again into an Emacs whose mode is on: a hook new since is added now,
;; not as the mode next starts.
(when (and agent-workspace-telegram-mode (featurep 'agent-workspace-telegram-parts))
  (agent-workspace-telegram--mode-hooks-add))

(provide 'agent-workspace-telegram)

;;; agent-workspace-telegram.el ends here
