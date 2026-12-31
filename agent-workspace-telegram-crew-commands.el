;;; agent-workspace-telegram-crew-commands.el --- What you do to an agent from its crew's group  -*- lexical-binding: t; -*-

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

;; What you do to an agent from its crew's group (agent-workspace-telegram.el, A
;; CREW'S GROUP).  Loaded by agent-workspace-telegram-parts.el.
;;
;; Its card's buttons (agent-workspace-telegram-crew-cards.el), and the commands
;; typed in its topic (that agent: no name needed) or anywhere in the group with
;; its name (/sleep ada): /status (its card, a new message with its buttons; in
;; General without a name, the crew's board:
;; agent-workspace-telegram-commands.el), /sleep, /wake (or /wakeup), /loop on,
;; /loop off (/loop: whether it's on, its button with it), /reset, /stop.  In
;; General without a name: where to send it, said; in your chat with the bot,
;; the same.
;;
;; SLEEP and RESET on an agent at rest (at the desk, done, napping, waking up,
;; stuck; Reset asleep or gone home too, as its crew's r): at once.  Working,
;; waiting on its background work, or asking you: asked first (Sleep / Cancel,
;; Reset / Cancel), its turn cut only then.  WAKE: its role at its max, said,
;; nothing done.  STOP: while it works (its context kept).  LOOP: an agent with
;; a role of its own, its project without Beads, said.  Each said where you asked
;; (a question asked first: under it), and in the crew's room as yours from
;; Telegram.  A button pressed in the Agents topic
;; (agent-workspace-telegram-crew-agents.el): said in the press's popup, on your
;; phone, a question asked first going to the agent's topic (the popup saying
;; so; on demand, its thread closed, General): nothing posted there but the
;; agents' messages.  Chat and Close chat (an agent's thread, on demand:
;; agent-workspace-telegram-crew-threads.el, /chat and /close too): said in the
;; popup wherever they're pressed.  Mode: agent-workspace-telegram-crew-modes.el.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-pulse)

;; Defined by later parts, loaded after this one.
(declare-function agent-workspace-telegram-crew-chat "agent-workspace-telegram-crew-threads")
(declare-function agent-workspace-telegram-crew-close "agent-workspace-telegram-crew-threads")
(declare-function agent-workspace-telegram-crew-modes-press "agent-workspace-telegram-crew-modes")

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-state "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-error "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-loop "agent-workspace-core" (agent) t)
(declare-function agent-workspace-sleep "agent-workspace-core")
(declare-function agent-workspace-wake "agent-workspace-core")
(declare-function agent-workspace-restart "agent-workspace-core")
(declare-function agent-workspace-interrupt "agent-workspace-core")
(declare-function agent-workspace-worker-p "agent-workspace-core")
(declare-function agent-workspace-role-text "agent-workspace-core")
(declare-function agent-workspace-loop-set "agent-workspace-coordinator-dispatch")
(declare-function agent-workspace-room-post "agent-workspace-room")
(declare-function agent-workspace-telegram-crew-chat "agent-workspace-telegram-crew-threads")
(declare-function agent-workspace-telegram-crew-close "agent-workspace-telegram-crew-threads")
(defvar agent-workspace-telegram-bot--reply-chat)
(defvar agent-workspace-telegram-bot--reply-thread)

(defconst agent-workspace-telegram-crew-commands--busy
  '((working . "is working") (waiting . "is waiting on its background work") (hand . "is asking you something"))
  "The states Sleep and Reset ask first in, and how they're said.")

(defconst agent-workspace-telegram-crew-commands--regexp
  "\\`/\\(status\\|sleep\\|wake\\|wakeup\\|loop\\|reset\\|stop\\)\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+\\(.*\\)\\)?\\'"
  "A command for an agent: its name, and what follows it (a name, on or off).")

;; WHAT'S SAID
(defun agent-workspace-telegram-crew-commands--did (agent what)
  "WHAT done to AGENT from Telegram: in its crew's room, as yours."
  (agent-workspace-room-post (agent-workspace-agent-project agent)
                             :kind 'you :to (agent-workspace-agent-name agent)
                             :text (format "%s  (from Telegram)" what)))

(defun agent-workspace-telegram-crew-commands--ask (agent question yes no then)
  "QUESTION about AGENT asked where you asked, YES and Cancel its buttons:
YES pressed, THEN called (no argument), what it returns said under it;
Cancel, NO.  A press answered with a popup (in the Agents topic): asked in
AGENT's topic instead (on demand, its thread closed: its group's
General), the popup saying so."
  (if (agent-workspace-telegram-bot-popup-p)
      (let ((open (agent-workspace-telegram-crew-thread-open-p agent)))
        (agent-workspace-telegram--crew-where
         agent (lambda (where)
                 (agent-workspace-telegram-crew-commands--question (plist-get where :chat) (plist-get where :thread)
                                                       question yes no then)))
        (if open
            (agent-workspace-telegram--crew-say "Asked in %s's topic" (agent-workspace-agent-name agent))
          (agent-workspace-telegram--crew-say "Asked in General")))
    (agent-workspace-telegram-crew-commands--question agent-workspace-telegram-bot--reply-chat agent-workspace-telegram-bot--reply-thread
                                          question yes no then)))

(defun agent-workspace-telegram-crew-commands--question (chat thread question yes no then)
  "QUESTION sent to CHAT (a group's id; nil: your chat with the bot)
topic THREAD, as `agent-workspace-telegram-crew-commands--ask' says."
  (let (handle)
    (setq handle
          (agent-workspace-telegram-bot-send question
                                 :chat chat :thread thread
                                 :buttons `(((,yes . yes) ("Cancel" . cancel)))
                                 :callback (lambda (value _about)
                                             (agent-workspace-telegram-bot-settled handle (if (eq value 'yes) (funcall then) no)))))))

;; WHAT YOU DO
(defun agent-workspace-telegram-crew-commands--sleep-now (agent)
  "AGENT put to sleep (its turn cut, if it works): what's said."
  (let ((name (agent-workspace-agent-name agent))
        (cut (assq (agent-workspace-agent-state agent) agent-workspace-telegram-crew-commands--busy)))
    (if (memq (agent-workspace-agent-state agent) '(asleep home))
        (format "%s isn't awake: nothing to put to sleep" name)
      (condition-case err
          (progn (agent-workspace-sleep agent)
                 (agent-workspace-telegram-crew-commands--did agent "put to sleep")
                 (format "%s is asleep now%s" name (if cut " (its turn cut)" "")))
        (user-error (concat "Not put to sleep: " (error-message-string err)))))))

(defun agent-workspace-telegram-crew-sleep (agent)
  "Put AGENT to sleep: at once at rest;
asked first while it works, waits or asks you."
  (let ((name (agent-workspace-agent-name agent))
        (busy (cdr (assq (agent-workspace-agent-state agent) agent-workspace-telegram-crew-commands--busy))))
    (if busy
        (agent-workspace-telegram-crew-commands--ask
         agent (format "%s %s: put it to sleep anyway? Its turn is cut; its worktree, branch and issue stay." name busy)
         "Sleep" "Not put to sleep" (lambda () (agent-workspace-telegram-crew-commands--sleep-now agent)))
      (agent-workspace-telegram--crew-say "%s" (agent-workspace-telegram-crew-commands--sleep-now agent)))))

(defun agent-workspace-telegram-crew-wake (agent)
  "Wake AGENT (asleep or gone home): a fresh session.  Its role at its max:
said, nothing done."
  (let ((name (agent-workspace-agent-name agent)))
    (if (not (memq (agent-workspace-agent-state agent) '(asleep home)))
        (agent-workspace-telegram--crew-say "%s is awake already" name)
      (condition-case err
          (progn (agent-workspace-wake agent)
                 (agent-workspace-telegram-crew-commands--did agent "woken")
                 (agent-workspace-telegram--crew-say "%s is waking up" name))
        (user-error (agent-workspace-telegram--crew-say "Not woken: %s" (error-message-string err)))))))

(defun agent-workspace-telegram-crew-commands--loop-now (agent on)
  "AGENT's loop turned ON or off: what's said."
  (let ((name (agent-workspace-agent-name agent)))
    (cond ((and on (agent-workspace-agent-loop agent)) (format "%s loops already" name))
          ((not (or on (agent-workspace-agent-loop agent))) (format "%s doesn't loop" name))
          (t (condition-case err
                 (progn (agent-workspace-loop-set agent on)
                        (agent-workspace-telegram-crew-commands--did agent (if on "loop on" "loop off"))
                        (if on
                            (format "%s loops now: once free, it takes the next ready issue, of any role" name)
                          (format "%s no longer loops" name)))
               (user-error (concat (if on "Not looping: " "Not changed: ") (error-message-string err))))))))

(defun agent-workspace-telegram-crew-loop (agent on)
  "Turn AGENT's loop ON (non-nil) or off."
  (agent-workspace-telegram--crew-say "%s" (agent-workspace-telegram-crew-commands--loop-now agent on)))

(defun agent-workspace-telegram-crew-loop-ask (agent)
  "Whether AGENT's loop is on, said with its button: Loop off, or Loop on.
No worker: that it has none, with no button."
  (let* ((name (agent-workspace-agent-name agent))
         (on (agent-workspace-agent-loop agent))
         handle)
    (if (not (agent-workspace-worker-p agent))
        (agent-workspace-telegram--crew-say
         "%s has a role of its own, %s: it gets only what you give it, and has no loop" name
         (agent-workspace-role-text agent))
      (setq handle
            (agent-workspace-telegram-bot-send
             (format "%s's loop is %s." name (if on "on" "off"))
             :chat agent-workspace-telegram-bot--reply-chat
             :buttons (list (list (if on '("⏸ Loop off" . off) '("🔁 Loop on" . on))))
             :callback (lambda (value _about)
                         (agent-workspace-telegram-bot-settled
                          handle (agent-workspace-telegram-crew-commands--loop-now agent (eq value 'on)))))))))

(defun agent-workspace-telegram-crew-commands--reset-now (agent)
  "AGENT started again, fresh (its turn cut, if it works): what's said.
Always something: a press on Reset is answered, whatever came of it.  Its
session not there yet (bd asked first, or its start cut, tried again by
itself): that it's starting."
  (let* ((name (agent-workspace-agent-name agent))
         (cut (assq (agent-workspace-agent-state agent) agent-workspace-telegram-crew-commands--busy))
         (said (lambda (how)
                 (agent-workspace-telegram-crew-commands--did agent (format "reset: %s again, fresh" (string-remove-prefix "is " how)))
                 (format "%s %s again, fresh%s" name how (if cut " (its turn cut)" "")))))
    (condition-case err
        (let ((session (agent-workspace-restart agent)))
          (pcase (agent-workspace-agent-state agent)
            ('stuck (format "%s didn't start again: %s" name (or (agent-workspace-agent-error agent) "it's stuck")))
            ((and 'waking (guard (not session))) (funcall said "is starting"))
            (_ (funcall said "started"))))
      (quit (if (eq (agent-workspace-agent-state agent) 'waking)
                (funcall said "is starting")
              "Not reset: Quit"))
      (error (concat "Not reset: " (error-message-string err))))))

(defun agent-workspace-telegram-crew-reset (agent)
  "Start AGENT fresh (its worktree, branch and issue kept): at once at rest;
asked first while it works, waits or asks you."
  (let ((name (agent-workspace-agent-name agent))
        (busy (cdr (assq (agent-workspace-agent-state agent) agent-workspace-telegram-crew-commands--busy))))
    (if busy
        (agent-workspace-telegram-crew-commands--ask
         agent (format "%s %s: reset it anyway? Its turn is cut, its conversation lost; its worktree, branch and issue stay."
                       name busy)
         "Reset" "Not reset" (lambda () (agent-workspace-telegram-crew-commands--reset-now agent)))
      (agent-workspace-telegram--crew-say "%s" (agent-workspace-telegram-crew-commands--reset-now agent)))))

(defun agent-workspace-telegram-crew-stop (agent)
  "Stop AGENT's turn, its context kept; not working: said."
  (let ((name (agent-workspace-agent-name agent)))
    (if (not (memq (agent-workspace-agent-state agent) '(working hand)))
        (agent-workspace-telegram--crew-say "%s isn't working: nothing to stop" name)
      (condition-case err
          (progn (agent-workspace-interrupt agent)
                 (agent-workspace-telegram-crew-commands--did agent "turn stopped")
                 (agent-workspace-telegram--crew-say "Stopped %s's turn: its context is kept" name))
        (user-error (agent-workspace-telegram--crew-say "Not stopped: %s" (error-message-string err)))))))

(defun agent-workspace-telegram-crew-act (agent action)
  "ACTION done to AGENT, a card's button's.
ACTION: sleep, wake, loop-on, loop-off, reset, stop; chat, close: its
thread (agent-workspace-telegram-crew-threads.el)."
  (pcase action
    ("chat" (agent-workspace-telegram-crew-chat agent))
    ("close" (agent-workspace-telegram-crew-close agent))
    ("sleep" (agent-workspace-telegram-crew-sleep agent))
    ("wake" (agent-workspace-telegram-crew-wake agent))
    ("loop-on" (agent-workspace-telegram-crew-loop agent t))
    ("loop-off" (agent-workspace-telegram-crew-loop agent nil))
    ("reset" (agent-workspace-telegram-crew-reset agent))
    ("stop" (agent-workspace-telegram-crew-stop agent))))

;; WHICH AGENT
(defun agent-workspace-telegram-crew-commands--open-p (project)
  "Non-nil if PROJECT's crew is open in Emacs."
  (member project (and (featurep 'agent-workspace-core) (agent-workspace-crews))))

(defun agent-workspace-telegram-crew-commands--agent (command chat thread name)
  "The agent COMMAND in group CHAT (topic THREAD) is for:
NAME's, else its topic's.  The agent, or why not (a string)."
  (let* ((project (agent-workspace-telegram-group-crew chat))
         (crew (agent-workspace-telegram-crew-name project))
         (agent (cond ((not (string-empty-p name))
                       (and (featurep 'agent-workspace-core) (agent-workspace-agent name project)))
                      (thread (agent-workspace-telegram-crew-topic-agent chat thread)))))
    (cond ((not (agent-workspace-telegram-crew-commands--open-p project))
           (format "%s isn't open in Emacs: open it (M-x agent-workspace-open in its project) first." crew))
          ((stringp agent) (format "%s is no longer in %s." agent crew))
          (agent)
          ((not (string-empty-p name)) (format "No agent %s in %s." name crew))
          (t (format "Say which: send it in the agent's topic, or add its name (/%s %s)."
                     command (or (car (mapcar #'agent-workspace-agent-name (agent-workspace-agents project)))
                                 "NAME"))))))

;; THE COMMANDS
(defun agent-workspace-telegram-crew-commands--command-h (message &optional _about)
  "Your MESSAGE, a command for an agent (/sleep...: see above):
done in a linked group, else where to send it said.  /status not in an agent's
topic nor with a name: left to the board's
\(agent-workspace-telegram-commands.el).  Non-nil if it took it
\(`agent-workspace-telegram-bot-message-functions', before the others)."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match agent-workspace-telegram-crew-commands--regexp text)
      (let* ((command (match-string 1 text))
             (words (split-string (or (match-string 2 text) "")))
             (switch (car (member (car (last words)) '("on" "off"))))
             (switch (or switch (car (member (car words) '("on" "off")))))
             (name (string-remove-prefix "#" (or (car (remove switch words)) "")))
             (chat (plist-get (plist-get message :chat) :id))
             (thread (plist-get message :message_thread_id))
             (linked (agent-workspace-telegram-group-crew chat)))
        (cond
         ((equal command "status")
          ;; In an agent's topic (one in the crew), or with a name: its card;
          ;; else the board.
          (when-let* ((linked)
                      ((agent-workspace-telegram-crew-commands--open-p linked))
                      (agent (if (string-empty-p name)
                                 (and thread (agent-workspace-telegram-crew-topic-agent chat thread))
                               (agent-workspace-telegram-crew-commands--agent command chat thread name))))
            (if (stringp agent)
                (if (string-empty-p name) nil (progn (agent-workspace-telegram-bot-say agent) t))
              (agent-workspace-telegram-crew-card-show agent chat thread)
              t)))
         ((not linked)
          (agent-workspace-telegram-bot-say (format "Send /%s in an agent's topic, in its crew's group." command))
          t)
         (t
          (let ((agent (agent-workspace-telegram-crew-commands--agent command chat thread name)))
            (cond ((stringp agent) (agent-workspace-telegram-bot-say agent))
                  ((equal command "sleep") (agent-workspace-telegram-crew-sleep agent))
                  ((member command '("wake" "wakeup")) (agent-workspace-telegram-crew-wake agent))
                  ((and (equal command "loop") switch) (agent-workspace-telegram-crew-loop agent (equal switch "on")))
                  ((equal command "loop") (agent-workspace-telegram-crew-loop-ask agent))
                  ((equal command "reset") (agent-workspace-telegram-crew-reset agent))
                  (t (agent-workspace-telegram-crew-stop agent))))
          t))))))

;; THE CARDS' BUTTONS
(defun agent-workspace-telegram-crew-commands--press (action name project)
  "ACTION (a card's button's) done to PROJECT's agent NAME;
its crew not open, or it gone: said."
  (if (not (agent-workspace-telegram-crew-commands--open-p project))
      (agent-workspace-telegram--crew-say "%s isn't open in Emacs: open it (M-x agent-workspace-open in its project) first"
                                          (agent-workspace-telegram-crew-name project))
    (if-let* ((agent (agent-workspace-agent name project)))
        (agent-workspace-telegram-crew-act agent action)
      (agent-workspace-telegram--crew-say "%s is no longer in %s" name (agent-workspace-telegram-crew-name project)))))

(defun agent-workspace-telegram-crew-commands--button-h (data chat message)
  "A card's button pressed (DATA card:ACTION:NAME, on MESSAGE in group CHAT;
`agent-workspace-telegram-bot-button-functions'): ACTION done to agent NAME,
said where the card is.  In the Agents topic
\(agent-workspace-telegram-crew-agents.el), said in the press's popup instead, a
question asked first going to the agent's topic: the topic holds the agents'
messages alone.  The group no longer linked: said in the popup (which topic the
press was in isn't known any more).  Mode, and the buttons it shows: on the card
itself (agent-workspace-telegram-crew-modes.el).  Non-nil if it was a card's
\(the popup's text, if any)."
  (when (string-match "\\`card:\\([a-z0-9-]+\\):\\(.+\\)\\'" data)
    (let ((action (match-string 1 data))
          (name (match-string 2 data))
          (project (agent-workspace-telegram-group-crew chat)))
      (cond ((not project)
             (agent-workspace-telegram-bot-popup
              (lambda () (agent-workspace-telegram--crew-say "This group isn't linked to a crew any more"))))
            ((string-prefix-p "mode" action)
             (if-let* (((agent-workspace-telegram-crew-commands--open-p project))
                       (agent (agent-workspace-agent name project)))
                 (agent-workspace-telegram-crew-modes-press agent action chat message)
               (agent-workspace-telegram-bot-popup
                (lambda () (agent-workspace-telegram-crew-commands--press action name project)))))
            ;; Chat and Close chat: said in the popup too (the thread going, or
            ;; the topic to go to).
            ((or (member action '("chat" "close"))
                 (agent-workspace-telegram-crew-listing-topic-p chat agent-workspace-telegram-bot--reply-thread 'agents))
             (agent-workspace-telegram-bot-popup (lambda () (agent-workspace-telegram-crew-commands--press action name project))))
            (t (agent-workspace-telegram-crew-commands--press action name project) t)))))

(provide 'agent-workspace-telegram-crew-commands)

;;; agent-workspace-telegram-crew-commands.el ends here
