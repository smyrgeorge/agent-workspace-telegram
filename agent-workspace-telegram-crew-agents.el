;;; agent-workspace-telegram-crew-agents.el --- The Agents topic in a crew's group  -*- lexical-binding: t; -*-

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

;; The Agents topic in a crew's group (agent-workspace-telegram.el, THE AGENTS
;; TOPIC): a listing topic (agent-workspace-telegram-crew-listing.el: made,
;; kept, edited while you're away, saying when the crew closes).  Loaded by
;; agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-listing.el,
;; agent-workspace-telegram-crew-cards.el (its text and buttons),
;; agent-workspace-telegram-crew-topics.el and
;; agent-workspace-telegram-crew-pause.el.
;;
;; In a linked group (agent-workspace-telegram-groups.el), a topic named Agents,
;; its icon 🤖: made as the group is linked and as an agent joins (none yet).  In
;; it, a message per agent of the crew, in the crew's order: its colour, name
;; and role, then its card's text (agent-workspace-telegram-crew-cards.el: its
;; state and for how long, a raised hand's link to its topic, its issue, branch,
;; file and line, changed files, loop, events waiting; on demand, its thread
;; open, linked: agent-workspace-telegram-crew-threads.el), and its card's
;; buttons (on demand, Chat or Close chat; Sleep or Wake, Loop on or off, Reset,
;; Stop while it works), which agent-workspace-telegram-crew-commands.el does as
;; on any card, saying what it did in the press's popup (a question asked first:
;; in the agent's own topic), never in a message here.  An agent joining: its
;; message, at the end; renamed or a new role: edited, at Emacs too; leaving the
;; crew: deleted.  While you're away, every
;; `agent-workspace-telegram-crew-agents--tick' seconds too (for how long).
;;
;; THE CREW'S OWN MESSAGE, always the first (the listing's :first): whether it
;; runs or is paused, how many agents it has, and its buttons
;; (agent-workspace-telegram-crew-pause.el).  An item of the topic too, its
;; handle (crew PROJECT) in place of an agent.
;;
;; WRITING THERE: a reply to an agent's message goes to that agent; #name, #role
;; or #all, as in General (agent-workspace-telegram-crew-talk.el).
;;
;; AN AGENT WITHOUT A THREAD (`agent-workspace-telegram-crew-thread-open-p'):
;; its turns not yours from Telegram have nowhere to answer you, so its message
;; ends with its last answer (agent-workspace-telegram-crew-talk.el), in short
;; as an answer in short is (`agent-workspace-telegram-crew-talk--brief'): its
;; first paragraph, cut at a sentence's end, why it stopped under it.  Its
;; message edited at once (while you're away: an edit never notifies).  A turn
;; yours from Telegram answers you where you wrote: not here.  Its thread opened
;; (made or reopened), that answer posted there in full, so nothing is lost, and
;; no longer on its message.  Kept in Emacs alone: gone when it restarts.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-listing)
(require 'agent-workspace-telegram-crew-pause)

;; Defined by later parts, loaded after this one.
(declare-function agent-workspace-telegram-crew-threads-card-line "agent-workspace-telegram-crew-threads")
(declare-function agent-workspace-telegram-crew-modes-rows "agent-workspace-telegram-crew-modes")

(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)

(defconst agent-workspace-telegram-crew-agents--tick 300
  "Seconds between two looks at each message while you're away.
Its agent unchanged: for how long it's been in its state.")

(defun agent-workspace-telegram-crew-agents-about (chat id)
  "What message ID in linked group CHAT is about, if it's an agent's.
An agent's in its Agents topic: (:agent AGENT), (:gone NAME) for one no
longer in the crew; else nil, the crew's own message too."
  (when-let* ((id)
              (project (agent-workspace-telegram-group-crew chat))
              (name (agent-workspace-telegram-crew-listing-key-of 'agents project id))
              ((not (equal name agent-workspace-telegram-crew-pause-key))))
    (if-let* ((agent (and (featurep 'agent-workspace-core) (agent-workspace-agent name project))))
        (list :agent agent)
      (list :gone name))))

(defvar agent-workspace-telegram-crew-agents--answers (make-hash-table :test #'eq)
  "The last answer of each agent without a thread, on its message:
AGENT → (SAID . NOTE), what it said and why it stopped (each nil if none).")

(defun agent-workspace-telegram-crew-agents--answer-text (agent)
  "AGENT's last answer on its message, if it has one (Telegram's HTML):
in short, why it stopped under it; else nil."
  (when-let* ((answer (gethash agent agent-workspace-telegram-crew-agents--answers)))
    (concat "💬 " (agent-workspace-telegram-bot-html
                  (string-join (delq nil (list (and (car answer) (car (agent-workspace-telegram-crew-talk--brief (car answer))))
                                               (cdr answer)))
                               "\n\n")))))

(defun agent-workspace-telegram-crew-agents--text (agent chat)
  "AGENT's message (Telegram's HTML):
its colour, name and role, its card's text (in group CHAT: a raised hand links
its topic), its thread opened on demand, linked; its last answer if it has no
thread."
  (concat (agent-workspace-telegram-crew-board-heading agent) "\n"
          (agent-workspace-telegram-crew-cards--body agent chat)
          (if-let* ((line (and (fboundp 'agent-workspace-telegram-crew-threads-card-line)
                               (agent-workspace-telegram-crew-threads-card-line agent chat))))
              (concat "\n" line)
            "")
          (if-let* ((answer (agent-workspace-telegram-crew-agents--answer-text agent))) (concat "\n\n" answer) "")))

(defun agent-workspace-telegram-crew-agents--member-p (agent)
  "Non-nil if AGENT is still in its crew (not gone, its crew open)."
  (memq agent (agent-workspace-agents (agent-workspace-agent-project agent))))

;; ITS ITEMS: THE CREW, THEN ITS AGENTS
(defun agent-workspace-telegram-crew-agents--handles (project)
  "PROJECT's items in the Agents topic: its crew, then its agents.
Its crew only if it has a message of its own."
  (append (and (agent-workspace-telegram-crew-pause-there-p project)
               (list (agent-workspace-telegram-crew-pause-handle project)))
          (agent-workspace-agents project)))

(defun agent-workspace-telegram-crew-agents--key (handle)
  "HANDLE's key in the Agents topic: its agent's name, or the crew's."
  (if (agent-workspace-telegram-crew-pause-project handle)
      agent-workspace-telegram-crew-pause-key
    (agent-workspace-agent-name handle)))

(defun agent-workspace-telegram-crew-agents--project (handle)
  "The project of HANDLE, an agent or a crew."
  (or (agent-workspace-telegram-crew-pause-project handle)
      (agent-workspace-agent-project handle)))

(defun agent-workspace-telegram-crew-agents--there-p (handle)
  "Non-nil if HANDLE, an agent or a crew, still has its message."
  (if-let* ((project (agent-workspace-telegram-crew-pause-project handle)))
      (agent-workspace-telegram-crew-pause-there-p project)
    (agent-workspace-telegram-crew-agents--member-p handle)))

(defun agent-workspace-telegram-crew-agents--body (handle chat)
  "The message of HANDLE, an agent or a crew, in group CHAT (Telegram's HTML)."
  (if-let* ((project (agent-workspace-telegram-crew-pause-project handle)))
      (agent-workspace-telegram-crew-pause-text project)
    (agent-workspace-telegram-crew-agents--text handle chat)))

(defun agent-workspace-telegram-crew-agents--keyboard (handle)
  "The buttons of HANDLE's message, an agent's or a crew's.
An agent's modes in place of its card's while you choose one."
  (if-let* ((project (agent-workspace-telegram-crew-pause-project handle)))
      (agent-workspace-telegram-crew-pause-keyboard project)
    (agent-workspace-telegram-crew-cards--keyboard
     handle (and (fboundp 'agent-workspace-telegram-crew-modes-rows) (agent-workspace-telegram-crew-modes-rows handle)))))

(agent-workspace-telegram-crew-listing-define
 'agents
 :title "Agents"
 :icon "5309832892262654231"            ; 🤖
 :prop :agents
 :on (lambda () agent-workspace-telegram-crew-agents)
 :interval (lambda () agent-workspace-telegram-crew-agents-interval)
 :tick agent-workspace-telegram-crew-agents--tick
 :handles #'agent-workspace-telegram-crew-agents--handles
 :key #'agent-workspace-telegram-crew-agents--key
 :name (lambda (key) (if (equal key agent-workspace-telegram-crew-pause-key) "The crew" key))
 :first agent-workspace-telegram-crew-pause-key
 :project #'agent-workspace-telegram-crew-agents--project
 :member-p #'agent-workspace-telegram-crew-agents--there-p
 :body #'agent-workspace-telegram-crew-agents--body
 :keyboard #'agent-workspace-telegram-crew-agents--keyboard)

;; WHEN IT CHANGES
(defun agent-workspace-telegram-crew-agents--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'):
joined (or its crew back), the topic made or reopened, its message posted or
brought up to date; a new role or colour, edited; gone, deleted; its crew
closed, said; anything else, its message looked at again.  Its crew's own
message first."
  (when (agent-workspace-telegram-crew-listing-on-p 'agents)
    (agent-workspace-telegram-crew-pause-changed (agent-workspace-agent-project agent) what)
    (pcase what
      ('created (agent-workspace-telegram-crew-listing-topic 'agents (agent-workspace-agent-project agent) #'ignore)
                (agent-workspace-telegram-crew-listing-update 'agents agent t))
      ((or 'role 'colour) (agent-workspace-telegram-crew-listing-update 'agents agent t t))
      ('forgotten (remhash agent agent-workspace-telegram-crew-agents--answers)
                  (agent-workspace-telegram-crew-listing-remove 'agents agent))
      ('closed (agent-workspace-telegram-crew-listing-closed 'agents agent))
      ((or 'panels 'canvas 'settings 'favourite 'usage))
      (_ (agent-workspace-telegram-crew-listing-update 'agents agent)))))

(defun agent-workspace-telegram-crew-agents--renamed-h (agent was)
  "AGENT renamed, WAS its name (`agent-workspace-renamed-functions'):
its message follows it, edited (its buttons name it)."
  (let ((project (agent-workspace-agent-project agent)))
    (when-let* ((message (agent-workspace-telegram-crew-listing-message 'agents project was)))
      (agent-workspace-telegram-crew-listing-put 'agents project was nil)
      (agent-workspace-telegram-crew-listing-put 'agents project (agent-workspace-agent-name agent) message))
    (agent-workspace-telegram-crew-listing-update 'agents agent t t)
    ;; It may name it: who still finishes.
    (agent-workspace-telegram-crew-pause-update project)))

;; AN AGENT WITHOUT A THREAD
(defun agent-workspace-telegram-crew-agents-answer (agent said note)
  "AGENT, without a thread, ended a turn not yours from Telegram:
SAID what it said, NOTE why it stopped (each nil if none), kept as its last
answer; its message brought up to date at once."
  (puthash agent (cons said note) agent-workspace-telegram-crew-agents--answers)
  (agent-workspace-telegram-crew-listing-update 'agents agent t))

(defun agent-workspace-telegram-crew-agents--opened-h (agent chat thread)
  "AGENT's topic THREAD in group CHAT open: its last answer posted there.
In `agent-workspace-telegram-crew-topic-opened-functions'.  Its last
answer, if its message has one, posted there in full, and no longer on
its message."
  (when-let* ((answer (gethash agent agent-workspace-telegram-crew-agents--answers)))
    (remhash agent agent-workspace-telegram-crew-agents--answers)
    (agent-workspace-telegram-bot-send (string-join (delq nil (list (car answer) (cdr answer))) "\n\n")
                           :chat chat :thread thread :about (list :agent agent))
    (agent-workspace-telegram-crew-listing-update 'agents agent t)))

;; Loaded into an Emacs that ran this file before
;; agent-workspace-telegram-crew-listing.el took its calls over
;; (scripts/config-reload.sh, which takes its hooks off): its timers stopped.
(dolist (timer (append timer-list timer-idle-list))
  (when (memq (timer--function timer) '(agent-workspace-telegram-crew-agents--tick agent-workspace-telegram-crew-agents--flush))
    (cancel-timer timer)))

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh): its
;; start gone by, each linked crew's messages brought up to date now, not as
;; each agent next changes.
(when (agent-workspace-telegram-bot-polling-p)
  (agent-workspace-telegram-crew-listing-catch-up 'agents))

(provide 'agent-workspace-telegram-crew-agents)

;;; agent-workspace-telegram-crew-agents.el ends here
