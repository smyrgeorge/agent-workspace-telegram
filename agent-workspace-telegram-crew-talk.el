;;; agent-workspace-telegram-crew-talk.el --- Talking to a crew in its Telegram group  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Yorgos S.

;; Author: Yorgos S.  <https://github.com/smyrgeorge>
;; Assisted-by: Claude:claude-opus-5-5
;; URL: https://github.com/smyrgeorge/agent-workspace-telegram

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

;; Talking to a crew in its group (agent-workspace-telegram.el, A CREW'S GROUP).
;; Loaded by agent-workspace-telegram-parts.el.
;;
;; YOU TO AN AGENT: what you write in an agent's topic goes to it, the way the
;; crew's room sends yours (agent-workspace-send: its prompt, queued while it
;; works), starting with [Telegram] (its answer read on a phone: written short,
;; agent-workspace-telegram-agent.el; a command for it, /compact, as it is), the
;; room saying it's from Telegram, unmarked; a 👀 on your message says it went,
;; else the bot says why not (the agent asleep, gone from the crew, the crew not
;; open in Emacs).  In General (and the Agents and Monitors topics,
;; agent-workspace-telegram-crew-listing.el), the room's own rules: #ada,
;; #builder (the first free one), #all (those awake).  A reply to an agent's
;; message anywhere in the group (its message in the Agents topic too): to that
;; agent.  In the Requests topic (agent-workspace-telegram-crew-requests.el), a
;; reply to a request answers it; anything else there says so; in the Issues
;; topic (agent-workspace-telegram-crew-issues.el), how to see an issue; in the
;; Pulse topic (agent-workspace-telegram-crew-pulse.el), how to see the pulse.
;; Heard whatever your presence: linking the group was your consent.  Only text
;; and files (an image, a PDF: agent-workspace-telegram-files.el; a voice note:
;; agent-workspace-telegram-voice.el): anything else said so.
;; `agent-workspace-telegram-crew-sent-functions' told
;; of each message that went.
;;
;; YOUR ANSWER: while an agent's hand is raised for a question in its session
;; (Claude Code's AskUserQuestion), what you write in its topic, or a reply to
;; its message (its hand's: that hand alone), is its answer, in your own words
;; (agent-workspace-telegram-crews.el), never a prompt queued behind the turn
;; waiting on it: a 👀 on it, its hand's message settled, the rest of its turn
;; answering you there.  Several questions
;; (agent-workspace-telegram-crew-questions.el): a reply to one of them is your
;; words for it, kept until you Submit them all, a ✍ on it; written in its topic
;; without replying, said how.  One your words can't answer (a select with no
;; free answer, another kind of field): said, to answer it with its buttons or
;; in Emacs; nothing sent.  #name in General keeps the room's rules: a prompt.
;;
;; AN AGENT TO YOU: while you're away, each turn of a linked crew's agent,
;; whoever started it (you, an issue it was given, another agent), answers
;; you in its topic: what it said after its last tool call, in short
;; (`agent-workspace-telegram-crew-forward-brief'): its first paragraph, cut at
;; a sentence's end if long, a More button under it sending the rest as a reply
;; to it (in several messages if long), then gone; stopped (cancelled, an
;; error), said under it.  A turn you started from Telegram answers you there
;; whatever your presence, in full, its raised hands too
;; (agent-workspace-telegram-crews.el), its answer a reply to your message (when
;; you wrote in its topic), so your phone notifies.  One that ends with its
;; agent waiting on its background work (agent-workspace's waiting: "I'll pick
;; it up when it finishes"): the turn it starts by itself when that work ends is
;; yours from Telegram too, its answer a reply to the same message, and so on,
;; until a turn ends at rest or a prompt not from Telegram (yours from Emacs)
;; starts one.  While the turn runs, a live message there says what it's doing,
;; deleted as its answer comes (agent-workspace-telegram-crew-live.el).  An
;; agent without a thread of its own
;; (`agent-workspace-telegram-crew-thread-open-p'): a turn not yours from
;; Telegram has no live message, its answer kept on its message in the Agents
;; topic instead, whatever your presence
;; (agent-workspace-telegram-crew-agents.el).  While the bot's queue is long
;; (`agent-workspace-telegram-crew-backlog'), an agent's answers wait and go
;; together (those to one message of yours), each in short on its own, their
;; rests behind one More.  A reply to one goes to its agent.
;;
;; Commands for an agent (/sleep, /reset...):
;; agent-workspace-telegram-crew-commands.el.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'map)
(require 'agent-workspace-telegram-crew-topics)

;; Defined by later parts, loaded after this one.
(declare-function agent-workspace-hand-ask "agent-workspace-core")
(declare-function agent-workspace-telegram-crew-live-end "agent-workspace-telegram-crew-live")
(declare-function agent-workspace-telegram-crew-live-start "agent-workspace-telegram-crew-live")
(declare-function agent-workspace-telegram-crew-live-tool "agent-workspace-telegram-crew-live")
(declare-function agent-workspace-telegram-crew-listing-topic-p "agent-workspace-telegram-crew-listing")
(declare-function agent-workspace-telegram-crew-agents-about "agent-workspace-telegram-crew-agents")
(declare-function agent-workspace-telegram-crew-agents-answer "agent-workspace-telegram-crew-agents")

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-role-text "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-state "agent-workspace-core" (agent) t)
(declare-function agent-workspace-recipients "agent-workspace-room")
(declare-function agent-workspace-send "agent-workspace-session")
(declare-function agent-workspace-room-post "agent-workspace-room")
(declare-function agent-workspace-buffer-agent "agent-workspace-core")
(declare-function agent-workspace-agent-buffer "agent-workspace-core" (agent) t)
(declare-function agent-workspace-telegram-crew-listing-topic-p "agent-workspace-telegram-crew-listing")
(declare-function agent-workspace-telegram-crew-agents-about "agent-workspace-telegram-crew-agents")
(declare-function agent-workspace-telegram-crew-agents-answer "agent-workspace-telegram-crew-agents")
(declare-function agent-shell-subscribe-to "agent-shell")

(defvar agent-workspace-telegram-bot--reply-chat)
(defvar agent-workspace-telegram-bot--reply-thread)

(defvar agent-workspace-telegram-crew-sent-functions nil
  "Functions called with (AGENT TEXT)
for each message of yours from Telegram that went to AGENT (sent, or queued
while it works).")

;; A NEW TOPIC
(defun agent-workspace-telegram-crew-talk--intro-h (agent chat thread)
  "AGENT's topic THREAD just made in CHAT: what it's for, its first line.
A thread opened on demand: its own (agent-workspace-telegram-crew-threads.el)."
  (when (agent-workspace-telegram-crew-own-topic-p agent)
    (agent-workspace-telegram-bot-send (format "Write here to talk to %s (%s)." (agent-workspace-agent-name agent)
                                   (agent-workspace-role-text agent))
                           :chat chat :thread thread)))

;; YOU TO AN AGENT
(defun agent-workspace-telegram-crew-talk--about (chat thread)
  "What your message in topic THREAD of linked group CHAT is about.
See `agent-workspace-telegram-bot-group-thread-about-function': a
message there waiting for a text, what it's about; else its agent, (:agent
AGENT), or \(:gone NAME) for one no longer in the crew; nil for a topic that's
no agent's."
  (if-let* ((waiting (agent-workspace-telegram-bot-waiting-text thread chat)))
      (plist-get (gethash waiting agent-workspace-telegram-bot--handles) :about)
    (let ((agent (agent-workspace-telegram-crew-topic-agent chat thread)))
      (cond ((stringp agent) (list :gone agent))
            (agent (list :agent agent))))))

(defconst agent-workspace-telegram-crew-talk-mark "[Telegram] "
  "What starts your text from Telegram as an agent gets it:
the agent knows you read its answer on a phone
\(`agent-workspace-telegram-agent-context').  A command for the agent (#ada
/compact in General) goes as it is.")

(defun agent-workspace-telegram-crew-talk--send (project agents text &optional message)
  "TEXT from you to AGENTS of PROJECT's crew, as the room sends yours.
Marked (`agent-workspace-telegram-crew-talk-mark'); the room told, from
Telegram, unmarked.  MESSAGE: yours it's in (Telegram's), its turn's live
message and answer replies to it.  ((AGENT . HOW)...): HOW `sent', `queued', or
why not \(a string).  One whose session isn't there yet (it's waking up) gets
it once it is; if it never is, that's said
\(`agent-workspace-telegram-crew-talk--late')."
  (let* ((marked (if (string-prefix-p "/" text) text (concat agent-workspace-telegram-crew-talk-mark text)))
         (how (mapcar (lambda (agent)
                        ;; Expected before it's sent: agent-shell submits it
                        ;; within the call, its turn starting there.
                        (let ((asked (agent-workspace-telegram-crew-talk--expect agent marked message)))
                          (cons agent (condition-case err
                                          (agent-workspace-send
                                           agent marked :submit t
                                           :late (agent-workspace-telegram-crew-talk--late agent marked text message))
                                        (user-error
                                         (agent-workspace-telegram-crew-talk--forget agent asked)
                                         (error-message-string err))))))
                      agents)))
    (let ((queued (seq-filter (lambda (entry) (eq (cdr entry) 'queued)) how))
          (failed (seq-filter (lambda (entry) (stringp (cdr entry))) how)))
      (agent-workspace-room-post
       project :kind 'you
       :to (if (cdr agents) "all" (agent-workspace-agent-name (car agents)))
       :text (concat text "  (from Telegram"
                     (if queued (format "; queued for %s: busy"
                                        (mapconcat (lambda (entry) (agent-workspace-agent-name (car entry))) queued ", "))
                       "")
                     (if failed (format "; not sent: %s" (mapconcat #'cdr failed "; ")) "")
                     ")")))
    (dolist (entry how)
      (unless (stringp (cdr entry))
        (run-hook-with-args 'agent-workspace-telegram-crew-sent-functions (car entry) text)))
    how))

(defun agent-workspace-telegram-crew-talk--late (agent marked text message)
  "What `agent-workspace-send' calls about TEXT, kept until AGENT's session is up.
Sent it now: the turn it starts answers you.  Not sent: said where you wrote
it, as a reply to your MESSAGE.  MARKED: TEXT as AGENT gets it."
  (let ((chat agent-workspace-telegram-bot--reply-chat)
        (thread agent-workspace-telegram-bot--reply-thread))
    (lambda (why)
      (if (not why)
          (agent-workspace-telegram-crew-talk--expect agent marked message)
        (agent-workspace-telegram-bot-send
         (format "Not sent: %s. Your message was \"%s\"." why
                 (truncate-string-to-width (car (split-string text "\n")) 60 nil nil "…"))
         :chat chat :thread thread :reply-to (plist-get message :message_id))))))

(defun agent-workspace-telegram-crew-talk--to (message project agents text)
  "Your MESSAGE's TEXT to AGENTS of PROJECT's crew: a 👀 on it once one got it;
those it didn't reach, said."
  (let* ((how (agent-workspace-telegram-crew-talk--send project agents text message))
         (failed (seq-filter (lambda (entry) (stringp (cdr entry))) how)))
    (when (seq-some (lambda (entry) (not (stringp (cdr entry)))) how)
      (agent-workspace-telegram-bot-react message "👀"))
    (when failed
      (agent-workspace-telegram-bot-say (format "Not sent: %s." (mapconcat #'cdr failed "; "))))))

(defun agent-workspace-telegram-crew-talk--answer (message agent text &optional key)
  "Your MESSAGE's TEXT to AGENT, its hand raised for a question in its session:
its answer, never a prompt (`agent-workspace-telegram--hand-answer-text', only
its hand KEY's if given); a 👀 on it, the rest of its turn answering you in its
topic.  Nil if answered, else why not: nothing sent."
  (let* ((name (agent-workspace-agent-name agent))
         (asked (or (agent-workspace-telegram--hand-question-key agent key) key)))
    (cond
     ((agent-workspace-telegram--questions-not-sent agent asked))
     ;; A reply to a question no longer asked: not another's answer.
     ((and asked (not (agent-workspace-hand-ask agent asked)))
      (format "Not sent: %s no longer asks that: nothing answered." name))
     ((not (agent-workspace-telegram--hand-takes-text-p agent asked))
      (format "Not sent: %s asks something your words can't answer from here. Answer it %s."
              name (if (agent-workspace-telegram--hand-buttons-p agent asked) "with its buttons, or in Emacs" "in Emacs")))
     (t
      (condition-case err
          (progn
            (agent-workspace-telegram--hand-answer-text agent text asked)
            (agent-workspace-telegram-bot-react message "👀")
            (agent-workspace-telegram-crew-talk--yours agent message)
            nil)
        (user-error (concat "Not sent: " (error-message-string err) ".")))))))

(defun agent-workspace-telegram-crew-talk--message-h (message about)
  "Your MESSAGE in a linked group, ABOUT what: to that agent.
ABOUT an agent, from its topic or the message it replies to; in General,
the room's rules (#name, #role, #all).  Non-nil if taken
\(`agent-workspace-telegram-bot-message-functions'); a reply to the agent
command's question or the like left to theirs."
  (when-let* ((chat (plist-get (plist-get message :chat) :id))
              (project (agent-workspace-telegram-group-crew chat)))
    (let* ((thread (plist-get message :message_thread_id))
           (about (or about
                      (and thread (agent-workspace-telegram-crew-talk--about chat thread))
                      ;; A reply to an agent's message in the Agents topic.
                      (agent-workspace-telegram-crew-agents-about chat (agent-workspace-telegram-bot--replied message))))
           (text (string-trim (or (plist-get message :text) "")))
           (crew (agent-workspace-telegram-crew-name project)))
      (unless (or (plist-member about :agent-ask) (plist-member about :question)
                  ;; A command no one took: the bot says it doesn't know it.
                  (string-prefix-p "/" text))
        (cond
         ((not (member project (and (featurep 'agent-workspace-core) (agent-workspace-crews))))
          (agent-workspace-telegram-bot-say (format "%s isn't open in Emacs: open it (M-x agent-workspace-open in its project), then write again." crew)))
         ((string-empty-p text)
          (agent-workspace-telegram-bot-say "Only text, voice notes and files (images, PDFs) reach your agents here."))
         ((plist-member about :gone)
          (agent-workspace-telegram-bot-say (format "%s is no longer in %s." (plist-get about :gone) crew)))
         ;; A reply to one of a hand's several questions: your words for it.
         ((and (plist-get about :agent) (plist-get about :hand-question))
          (if-let* ((why (agent-workspace-telegram--question-words (plist-get about :agent) about text)))
              (agent-workspace-telegram-bot-say why)
            (agent-workspace-telegram-bot-react message "✍")))
         ((and (plist-get about :agent) (or (agent-workspace-telegram--hand-question-key (plist-get about :agent) (plist-get about :hand))
                                            (agent-workspace-telegram--hand-questions-sent (plist-get about :agent) (plist-get about :hand))))
          (when-let* ((why (agent-workspace-telegram-crew-talk--answer message (plist-get about :agent) text (plist-get about :hand))))
            (agent-workspace-telegram-bot-say why)))
         ((plist-get about :agent)
          (agent-workspace-telegram-crew-talk--to message project (list (plist-get about :agent)) text))
         ((and (or (not thread) (agent-workspace-telegram-crew-listing-topic-p chat thread)) (string-prefix-p "#" text))
          (pcase-let ((`(,agents . ,rest) (agent-workspace-recipients project text)))
            (cond ((not agents) (agent-workspace-telegram-bot-say (format "%s." rest)))
                  ((string-empty-p (string-trim rest)) (agent-workspace-telegram-bot-say "Say what, after the name."))
                  (t (agent-workspace-telegram-crew-talk--to message project agents rest)))))
         ;; A reply to the coordinator's question.
         ((plist-get about :coordinator)
          (agent-workspace-telegram-bot-say "Not sent: the coordinator's question is answered with its buttons."))
         ((agent-workspace-telegram-crew-listing-topic-p chat thread 'requests)
          (agent-workspace-telegram-bot-say "To answer a request, reply to it. To reach an agent, start with #name, #role or #all."))
         ((agent-workspace-telegram-crew-listing-topic-p chat thread 'issues)
          (agent-workspace-telegram-bot-say "To see an issue in full, press its button, or send /show ID. To reach an agent, start with #name, #role or #all."))
         ((agent-workspace-telegram-crew-listing-topic-p chat thread 'pulse)
          (agent-workspace-telegram-bot-say "This topic is the crew's pulse: /pulse sends it now, as new messages. To reach an agent, start with #name, #role or #all."))
         (t (agent-workspace-telegram-bot-say "To reach an agent, write in its topic, or here start with #name, #role or #all.")))
        t))))

;; AN AGENT TO YOU
(defvar-local agent-workspace-telegram-crew--asked nil
  "Your Telegram messages to this crew agent's session not submitted yet.
Oldest first: (:text TEXT :chat ID :thread ID :message ID), the last
three your message's (nil: none, a voice note's text...).")
(defvar-local agent-workspace-telegram-crew--from-telegram nil
  "Non-nil while this session's turn is one you started from Telegram.")
(defvar-local agent-workspace-telegram-crew--prompt nil
  "While this session's turn is one you started from Telegram:
the message of yours that started it, as `agent-workspace-telegram-crew--asked'
keeps it.")
(defvar-local agent-workspace-telegram-crew--carried nil
  "After a turn you started from Telegram, until the next one starts:
\(:prompt PROMPT :waiting WAITING), PROMPT its
`agent-workspace-telegram-crew--prompt', WAITING non-nil once its agent waits on
its background work: the turn it starts by itself then is yours from Telegram
too.")
(defvar-local agent-workspace-telegram-crew--turn nil
  "While this session's turn runs:
what it said, a part per tool call, the latest first.")

(defvar agent-workspace-telegram-crew-talk--outbox nil
  "Answers waiting to go:
\((AGENT PROMPT . TEXTS)...), the oldest first, PROMPT your message they reply
to \(`agent-workspace-telegram-crew--asked''s), or nil.")
(defvar agent-workspace-telegram-crew-talk--outbox-timer nil "The outbox's next look.")

(defun agent-workspace-telegram-crew--agent-of (buffer)
  "The crew agent whose session BUFFER is, its crew linked; else nil."
  (when-let* (((featurep 'agent-workspace-core))
              ((buffer-live-p buffer))
              (agent (agent-workspace-buffer-agent buffer))
              ((eq (agent-workspace-agent-buffer agent) buffer))
              ((agent-workspace-telegram-group (agent-workspace-agent-project agent))))
    agent))

(defun agent-workspace-telegram-crew-from-telegram-p (agent)
  "Non-nil if AGENT's turn now is one you started from Telegram."
  (let ((buffer (agent-workspace-agent-buffer agent)))
    (and (buffer-live-p buffer) (buffer-local-value 'agent-workspace-telegram-crew--from-telegram buffer))))

(defun agent-workspace-telegram-crew-talk--yours (agent message)
  "AGENT's turn now yours from Telegram: it answers you there.
Its question answered there, in your MESSAGE: a reply to MESSAGE; its
live message now, if it had none."
  (let ((buffer (agent-workspace-agent-buffer agent)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq agent-workspace-telegram-crew--from-telegram t
              agent-workspace-telegram-crew--prompt (list :chat (plist-get (plist-get message :chat) :id)
                                              :thread (plist-get message :message_thread_id)
                                              :message (plist-get message :message_id))))
      (agent-workspace-telegram-crew-live-start buffer))))

(defun agent-workspace-telegram-crew-talk--expect (agent text &optional message)
  "TEXT about to go to AGENT from Telegram, in your MESSAGE (Telegram's, if any):
the turn it starts answers you there (kept before it's sent: `agent-shell'
submits it, and the turn starts, within the send).  What's kept, for
`agent-workspace-telegram-crew-talk--forget'."
  (let ((buffer (agent-workspace-agent-buffer agent))
        (asked (list :text (string-trim text)
                     :chat (plist-get (plist-get message :chat) :id)
                     :thread (plist-get message :message_thread_id)
                     :message (plist-get message :message_id))))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq agent-workspace-telegram-crew--asked (append agent-workspace-telegram-crew--asked (list asked)))))
    asked))

(defun agent-workspace-telegram-crew-talk--forget (agent asked)
  "ASKED (`agent-workspace-telegram-crew-talk--expect''s) didn't go to AGENT:
no longer expected."
  (let ((buffer (agent-workspace-agent-buffer agent)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq agent-workspace-telegram-crew--asked (delq asked agent-workspace-telegram-crew--asked))))))

(defun agent-workspace-telegram-crew-talk-answers-p (buffer)
  "Non-nil if BUFFER's turn answers you in Telegram:
a crew agent's, its crew linked, the bot paired; yours from Telegram, or you
away and its agent with a thread of its own
\(`agent-workspace-telegram-crew-thread-open-p')."
  (when-let* ((agent (agent-workspace-telegram-crew--agent-of buffer)))
    (and (agent-workspace-telegram-bot-paired-p)
         (or (buffer-local-value 'agent-workspace-telegram-crew--from-telegram buffer)
             (and (eq (agent-workspace-telegram-presence) 'away)
                  (agent-workspace-telegram-crew-thread-open-p agent))))))

(defun agent-workspace-telegram-crew-talk--reply-to (prompt chat thread)
  "The id of your message PROMPT if it's in topic THREAD of CHAT, else nil.
PROMPT: `agent-workspace-telegram-crew--asked''s.  In topic THREAD of CHAT,
where a reply goes; else nil (a reply is right under it, in its topic)."
  (and prompt (equal (plist-get prompt :chat) chat) (eql (plist-get prompt :thread) thread)
       (plist-get prompt :message)))

(defun agent-workspace-telegram-crew-talk-reply-to (buffer chat thread)
  "The id of your message that started BUFFER's turn, else nil.
If it's in topic THREAD of CHAT."
  (agent-workspace-telegram-crew-talk--reply-to (buffer-local-value 'agent-workspace-telegram-crew--prompt buffer) chat thread))

(defun agent-workspace-telegram-crew-talk--submitted (buffer event)
  "BUFFER's session got a prompt (EVENT):
a new turn, yours from Telegram if it's one of those asked; its live message, if
it answers you there."
  (with-current-buffer buffer
    (let* ((prompt (string-trim (or (map-nested-elt event '(:data :prompt)) "")))
           (asked (seq-find (lambda (entry) (string-search (plist-get entry :text) prompt)) agent-workspace-telegram-crew--asked)))
      (setq agent-workspace-telegram-crew--asked (delq asked agent-workspace-telegram-crew--asked)
            agent-workspace-telegram-crew--from-telegram (and asked t)
            agent-workspace-telegram-crew--prompt asked
            agent-workspace-telegram-crew--carried nil
            agent-workspace-telegram-crew--turn (list ""))))
  (agent-workspace-telegram-crew-live-start buffer))

(defun agent-workspace-telegram-crew-talk--carry (buffer)
  "An update of BUFFER's session, its agent working:
if no prompt started its turn since the last one's end, it started it by itself.
After a turn of yours from Telegram that left it waiting on its background work,
yours from Telegram too, a reply to the same message of yours, its live message
posted; after any other, nothing carried.  Late updates of a turn come at rest:
nothing."
  (when-let* ((carried (buffer-local-value 'agent-workspace-telegram-crew--carried buffer))
              (agent (agent-workspace-telegram-crew--agent-of buffer))
              ((eq (agent-workspace-agent-state agent) 'working)))
    (with-current-buffer buffer
      (setq agent-workspace-telegram-crew--carried nil)
      (when (plist-get carried :waiting)
        (setq agent-workspace-telegram-crew--from-telegram t
              agent-workspace-telegram-crew--prompt (plist-get carried :prompt))))
    (when (plist-get carried :waiting)
      (agent-workspace-telegram-crew-live-start buffer))))

(defun agent-workspace-telegram-crew-talk--state-h (agent _old new)
  "AGENT now in NEW (`agent-workspace-state-change-functions'):
waiting on its background work after a turn of yours from Telegram, the turn it
starts by itself when that work ends carries it on."
  (when-let* (((eq new 'waiting))
              (buffer (agent-workspace-agent-buffer agent))
              ((buffer-live-p buffer))
              (carried (buffer-local-value 'agent-workspace-telegram-crew--carried buffer)))
    (plist-put carried :waiting t)))

(defun agent-workspace-telegram-crew-talk--chunk (buffer event)
  "A piece of BUFFER's session's answer (EVENT): kept."
  (agent-workspace-telegram-crew-talk--carry buffer)
  (with-current-buffer buffer
    (let ((text (map-nested-elt event '(:data :text-chunk))))
      (when (stringp text)
        (unless agent-workspace-telegram-crew--turn (setq agent-workspace-telegram-crew--turn (list "")))
        (setcar agent-workspace-telegram-crew--turn (concat (car agent-workspace-telegram-crew--turn) text))))))

(defun agent-workspace-telegram-crew-talk--tool (buffer event)
  "BUFFER's session runs a tool (EVENT): what it says next is a new part;
its live message says the tool."
  (agent-workspace-telegram-crew-talk--carry buffer)
  (with-current-buffer buffer
    (when (and agent-workspace-telegram-crew--turn (not (string-empty-p (string-trim (car agent-workspace-telegram-crew--turn)))))
      (push "" agent-workspace-telegram-crew--turn)))
  (agent-workspace-telegram-crew-live-tool buffer (map-nested-elt event '(:data :tool-call))))

(defun agent-workspace-telegram-crew-talk--stopped (reason)
  "What a turn's stop REASON (agent-shell's) says, or nil: it ended well."
  (pcase reason
    ((or 'nil "end_turn") nil)
    ("cancelled" "Cancelled.")
    ("max_tokens" "Stopped: the answer was too long.")
    ("max_turn_requests" "Stopped: too many steps.")
    ("refusal" "Stopped: it refused.")
    (_ (format "Stopped (%s)." reason))))

(defun agent-workspace-telegram-crew-talk--ended (buffer said &optional note)
  "BUFFER's turn ended, SAID what it says (nil: nothing)
NOTE why it stopped (nil: it ended well): to you in its agent's topic, if you're
away or it was yours from Telegram (a reply to your message).  Not yours from
Telegram: SAID in short, a More button for the rest
\(`agent-workspace-telegram-crew-forward-brief'), NOTE under it all the same;
its agent without a thread of its own, on its message in the Agents topic
instead, whatever your presence.  Its live message deleted; the turn forgotten,
but whether it was yours from Telegram
\(`agent-workspace-telegram-crew--carried')."
  (let* ((agent (agent-workspace-telegram-crew--agent-of buffer))
         (card (and agent (not (buffer-local-value 'agent-workspace-telegram-crew--from-telegram buffer))
                    (not (agent-workspace-telegram-crew-thread-open-p agent))))
         (answers (agent-workspace-telegram-crew-talk-answers-p buffer))
         (prompt (buffer-local-value 'agent-workspace-telegram-crew--prompt buffer))
         (cut (cond ((not answers) nil)
                    ((and said agent-workspace-telegram-crew-forward-brief
                          (not (buffer-local-value 'agent-workspace-telegram-crew--from-telegram buffer)))
                     (agent-workspace-telegram-crew-talk--brief said))
                    (t (list said)))))
    (with-current-buffer buffer
      (setq agent-workspace-telegram-crew--carried (and agent-workspace-telegram-crew--from-telegram (list :prompt prompt :waiting nil))
            agent-workspace-telegram-crew--turn nil
            agent-workspace-telegram-crew--from-telegram nil
            agent-workspace-telegram-crew--prompt nil))
    ;; Deleted before its answer is sent: both queued, in that order.
    (agent-workspace-telegram-crew-live-end buffer)
    (when card
      (agent-workspace-telegram-crew-agents-answer agent said note))
    (when answers
      (agent-workspace-telegram-crew-talk--post agent (cons (string-join (delq nil (list (car cut) note)) "\n\n") (cdr cut))
                                    prompt))))

(defun agent-workspace-telegram-crew-talk--done (buffer event)
  "BUFFER's session's turn ended (EVENT): its last part, and why it stopped."
  (with-current-buffer buffer
    (let ((said (seq-find (lambda (part) (not (string-empty-p part)))
                          (mapcar #'string-trim agent-workspace-telegram-crew--turn)))
          (stopped (agent-workspace-telegram-crew-talk--stopped (map-nested-elt event '(:data :stop-reason)))))
      (agent-workspace-telegram-crew-talk--ended buffer (or said (unless stopped "Done (it said nothing).")) stopped))))

(defun agent-workspace-telegram-crew-talk--failed (buffer event)
  "BUFFER's session stopped on an error (EVENT), in a turn: said."
  (when (buffer-local-value 'agent-workspace-telegram-crew--turn buffer)
    (let ((message (map-nested-elt event '(:data :message))))
      (agent-workspace-telegram-crew-talk--ended
       buffer nil (if (and (stringp message) (not (string-empty-p (string-trim message))))
                      (format "Stopped on an error: %s" (car (split-string (string-trim message) "\n")))
                    "Stopped on an error.")))))

(defvar-local agent-workspace-telegram-crew-talk--watched nil
  "Non-nil once this session's turns are watched: watched once.")

(defun agent-workspace-telegram-crew-talk--watch-h ()
  "A new session: its turns watched, for a crew agent's answers.
Once a session, what it says reaching Telegram only while
`agent-workspace-telegram-mode' is on."
  (let ((buffer (current-buffer)))
    (unless agent-workspace-telegram-crew-talk--watched
      (setq agent-workspace-telegram-crew-talk--watched t)
      (condition-case err
          (dolist (watch `((input-submitted . agent-workspace-telegram-crew-talk--submitted)
                           (agent-message-chunk . agent-workspace-telegram-crew-talk--chunk)
                           (tool-call-update . agent-workspace-telegram-crew-talk--tool)
                           (turn-complete . agent-workspace-telegram-crew-talk--done)
                           (error . agent-workspace-telegram-crew-talk--failed)
                           (clean-up . agent-workspace-telegram-crew-talk--gone)))
            (let ((handler (cdr watch)))
              (agent-shell-subscribe-to :shell-buffer buffer :event (car watch)
                                        :on-event (lambda (event)
                                                    (when (and agent-workspace-telegram-mode
                                                               (agent-workspace-telegram-crew--agent-of buffer))
                                                      (funcall handler buffer event))))))
        (error (message "Telegram: %s's answers won't reach its crew's group (%s)"
                        (buffer-name buffer) (error-message-string err)))))))

(defun agent-workspace-telegram-crew-talk--watch-sessions ()
  "Each session open now watched, as a new one is.
For the mode turned on while agents work."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'agent-shell-mode)
        (agent-workspace-telegram-crew-talk--watch-h)))))

(defun agent-workspace-telegram-crew-talk--gone (buffer _event)
  "BUFFER's session ending (its buffer killed: asleep, reset):
its turn's live message says so."
  (agent-workspace-telegram-crew-live-end buffer (format "⏹ Its session ended at %s." (format-time-string "%H:%M"))))

;; AN ANSWER IN SHORT
(defun agent-workspace-telegram-crew-talk--fence-p (line)
  "Non-nil if LINE opens or closes a Markdown code block (```)."
  (string-match-p "\\` \\{0,3\\}```" line))

(defun agent-workspace-telegram-crew-talk--paragraph-end (text)
  "Where TEXT's first paragraph ends:
its first blank line outside a code block, after a line that isn't a heading (a
heading alone goes with the paragraph under it); nil if there's none."
  (let ((pos 0) fenced body end)
    (while (and (not end) (< pos (length text)))
      (let* ((eol (or (string-search "\n" text pos) (length text)))
             (line (substring text pos eol)))
        (cond ((agent-workspace-telegram-crew-talk--fence-p line) (setq fenced (not fenced) body t))
              (fenced)
              ((string-match-p "\\`[ \t]*\\'" line) (when body (setq end pos)))
              ((not (agent-workspace-telegram-bot--heading line)) (setq body t)))
        (setq pos (1+ eol))))
    end))

(defun agent-workspace-telegram-crew-talk--sentence-cut (text max)
  "Where to cut TEXT (a paragraph longer than MAX characters):
after its last sentence's end within MAX (a numbered item's 1. isn't one), else
its last line's end, else its last space, else at MAX: (POS . MID), MID non-nil
if POS is mid-sentence.  In a code block: before it, else after it (a block
isn't cut)."
  (let ((start 0) cut)
    (while (and (string-match "[.!?…][]\"')’”*_]*\\([ \t\n]\\|\\'\\)" text start)
                (<= (match-beginning 1) max))
      (let ((bol (1+ (or (cl-position ?\n text :end (match-beginning 0) :from-end t) -1))))
        (unless (string-match-p "\\`[ \t]*[0-9]+\\'" (substring text bol (match-beginning 0)))
          (setq cut (match-beginning 1))))
      (setq start (match-end 0)))
    (let* ((mid (not cut))
           (cut (or cut
                    (let ((eol (cl-position ?\n text :end (1+ max) :from-end t)))
                      (and eol (> eol 0) eol))
                    (let ((space (cl-position ?\s text :end (1+ max) :from-end t)))
                      (and space (> space 0) space))
                    max))
           (pos 0) open)
      ;; The code block CUT is in, if any: OPEN its first line's start.
      (while (< pos cut)
        (let ((eol (or (string-search "\n" text pos) (length text))))
          (when (agent-workspace-telegram-crew-talk--fence-p (substring text pos eol))
            (setq open (if open nil pos)))
          (setq pos (1+ eol))))
      (cond ((not open) (cons cut (and mid (not (eql (aref text cut) ?\n)))))
            ((string-match-p "[^ \t\n]" (substring text 0 open)) (cons open nil))
            (t (let ((close (and (string-match "\n \\{0,3\\}```[^\n]*" text (1+ open)) (match-end 0))))
                 (cons (or close (length text)) nil)))))))

(defun agent-workspace-telegram-crew-talk--brief (text)
  "TEXT (an agent's answer) in short: (BRIEF . REST).
BRIEF its first paragraph (`agent-workspace-telegram-crew-talk--paragraph-end'),
cut at a sentence's end if longer than
`agent-workspace-telegram-crew-forward-brief-max' characters (… if
mid-sentence); REST what follows, nil if nothing does: BRIEF TEXT."
  (let* ((text (string-trim text))
         (end (or (agent-workspace-telegram-crew-talk--paragraph-end text) (length text)))
         (cut (if (> end agent-workspace-telegram-crew-forward-brief-max)
                  (agent-workspace-telegram-crew-talk--sentence-cut (substring text 0 end) agent-workspace-telegram-crew-forward-brief-max)
                (list end)))
         (rest (string-trim (substring text (car cut)))))
    (if (string-empty-p rest)
        (list text)
      (cons (concat (string-trim-right (substring text 0 (car cut))) (and (cdr cut) " …")) rest))))

;; THE OUTBOX
(defun agent-workspace-telegram-crew-talk--post (agent answer &optional prompt)
  "AGENT's ANSWER to go to its topic, (TEXT . REST)
REST nil or what a More button under TEXT sends; a reply to your message PROMPT
\(`agent-workspace-telegram-crew--asked''s) if any: at once, or with its others
to the same while the bot's queue is long."
  (if-let* ((entry (seq-find (lambda (entry) (and (eq (car entry) agent) (eq (cadr entry) prompt)))
                             agent-workspace-telegram-crew-talk--outbox)))
      (setcdr (cdr entry) (append (cddr entry) (list answer)))
    (setq agent-workspace-telegram-crew-talk--outbox (append agent-workspace-telegram-crew-talk--outbox (list (list agent prompt answer)))))
  (unless agent-workspace-telegram-crew-talk--outbox-timer
    (setq agent-workspace-telegram-crew-talk--outbox-timer (run-at-time 0 nil #'agent-workspace-telegram-crew-talk--flush))))

(defconst agent-workspace-telegram-crew-talk--between "\n\n· · ·\n\n"
  "Between an agent's answers going together.")

(defun agent-workspace-telegram-crew-talk--flush ()
  "The outbox sent, each agent's answers together.
Their rests together, behind one More button; while the bot's queue is
longer than `agent-workspace-telegram-crew-backlog', a second later."
  (setq agent-workspace-telegram-crew-talk--outbox-timer nil)
  (cond
   ((null agent-workspace-telegram-crew-talk--outbox))
   ((> (length agent-workspace-telegram-bot--queue) agent-workspace-telegram-crew-backlog)
    (setq agent-workspace-telegram-crew-talk--outbox-timer (run-at-time 1 nil #'agent-workspace-telegram-crew-talk--flush)))
   (t
    (let ((outbox agent-workspace-telegram-crew-talk--outbox))
      (setq agent-workspace-telegram-crew-talk--outbox nil)
      (pcase-dolist (`(,agent ,prompt . ,answers) outbox)
        (let ((text (mapconcat #'car answers agent-workspace-telegram-crew-talk--between))
              (rest (delq nil (mapcar #'cdr answers))))
          (agent-workspace-telegram--crew-where
           agent (lambda (where)
                   (agent-workspace-telegram-crew-talk--send-answer
                    agent text (and rest (string-join rest agent-workspace-telegram-crew-talk--between))
                    (agent-workspace-telegram-crew-talk--reply-to prompt (plist-get where :chat) (plist-get where :thread))
                    where)))))))))

(defun agent-workspace-telegram-crew-talk--send-answer (agent text rest reply-to where)
  "AGENT's answer TEXT sent WHERE, a reply to REPLY-TO if any.
WHERE: `agent-workspace-telegram--crew-where''s; REPLY-TO (a message's id) if
any.  REST: a More button under it, which sends REST as a reply to it, then
goes.  Never waiting on you (/status)."
  (let ((about (list :agent agent)))
    (if (not rest)
        (apply #'agent-workspace-telegram-bot-send text :about about :reply-to reply-to where)
      (let (handle)
        (setq handle
              (apply #'agent-workspace-telegram-bot-send text :about about :reply-to reply-to
                     :buttons '(("More")) :still #'ignore
                     :callback (lambda (_value _about)
                                 (let ((id (agent-workspace-telegram-bot-message-id handle)))
                                   (agent-workspace-telegram-bot-drop-buttons handle)
                                   (apply #'agent-workspace-telegram-bot-send rest :about about :reply-to id where)))
                     where))))))

(provide 'agent-workspace-telegram-crew-talk)

;;; agent-workspace-telegram-crew-talk.el ends here
