;;; agent-workspace-telegram-crew-cards.el --- An agent's card, sent by /status in its topic  -*- lexical-binding: t; -*-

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

;; An agent's card (agent-workspace-telegram.el, THE CREW'S BOARD).  Loaded by
;; agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-board.el (its text's helpers).
;;
;; What /status in an agent's topic (or /status NAME in the group) sends, as a
;; new message there: its card, the agent as it is now
;; (agent-workspace-telegram-crew-commands.el).  Never pinned nor edited after:
;; each /status a message of its own.  Its state and for how long (a raised
;; hand: what it asks; waiting: on what); its issue, id and full title; its
;; branch; where it is in its turn (its file and line); its changed files, a few
;; by name; its loop on or off; the mode its session is in; its events waiting.
;; Under it, when it was made.
;; Its buttons, for it alone (agent-workspace-telegram-crew-commands.el does
;; what they say): Sleep or Wake, Loop on or Loop off, Reset, Stop while it
;; works, and Mode (agent-workspace-telegram-crew-modes.el: the one that edits its
;; card); but on a lead's, above them, 💬 Chat (its thread closed) or Close chat
;; (open: agent-workspace-telegram-crew-threads.el).  Their data name the agent
;; (card:ACTION:NAME), not a message's handle: they work on any card sent, after
;; Emacs restarts too.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-board)

;; Defined by later parts, loaded after this one.
(declare-function agent-workspace-telegram-crew-threads-buttons "agent-workspace-telegram-crew-threads")

(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-state "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-issue "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-issue-title "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-branch "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-loop "agent-workspace-core" (agent) t)
(declare-function agent-workspace-worker-p "agent-workspace-core")
(declare-function agent-workspace-activity "agent-workspace-minimap-activity")
(declare-function agent-workspace-activity-where "agent-workspace-minimap-activity")
(declare-function agent-workspace-inbox-count "agent-workspace-inbox")
(declare-function agent-workspace-session-modes "agent-workspace-inbox")

(defconst agent-workspace-telegram-crew-cards--most-files 3
  "The changed files a card names at most (the rest counted).")

;; ITS TEXT
(defun agent-workspace-telegram-crew-cards--files (files)
  "FILES (paths) by their names, a few, the rest counted."
  (let ((names (mapcar #'file-name-nondirectory files))
        (most agent-workspace-telegram-crew-cards--most-files))
    (concat (string-join (seq-take names most) ", ")
            (if (> (length names) most) (format " and %d more" (- (length names) most)) ""))))

(defun agent-workspace-telegram-crew-cards--mode (agent)
  "The mode AGENT's session is in, by its name, or nil (none known).
Only for the turn an event started: said."
  (when-let* (((fboundp 'agent-workspace-session-modes))
              (mode (seq-find (lambda (mode) (plist-get mode :current)) (agent-workspace-session-modes agent))))
    (concat (plist-get mode :name) (if (plist-get mode :event) " (for this event)" ""))))

(defun agent-workspace-telegram-crew-cards--body (agent &optional chat)
  "AGENT's card above its last line (Telegram's HTML).  CHAT, its group:
a raised hand links its topic (its message in the Agents topic,
agent-workspace-telegram-crew-agents.el); nil, not (a card is in its topic)."
  (let* ((escape #'agent-workspace-telegram-crew-board--escape)
         (state (agent-workspace-agent-state agent))
         (issue (agent-workspace-agent-issue agent))
         (title (agent-workspace-agent-issue-title agent))
         (branch (and (fboundp 'agent-workspace-agent-branch) (agent-workspace-agent-branch agent)))
         (activity (and (fboundp 'agent-workspace-activity) (agent-workspace-activity agent)))
         (where (and (eq state 'working) (fboundp 'agent-workspace-activity-where)
                     (agent-workspace-activity-where agent)))
         (changed (plist-get activity :changed))
         (mode (agent-workspace-telegram-crew-cards--mode agent))
         (events (or (and (fboundp 'agent-workspace-inbox-count) (agent-workspace-inbox-count agent))
                     0)))
    (string-join
     (delq nil
           (list
            (agent-workspace-telegram-crew-board--state-line agent chat)
            (and issue (format "📋 %s%s" (funcall escape issue)
                               (if title (concat " " (funcall escape (agent-workspace-telegram-crew-board--cut title nil))) "")))
            (and branch (format "⑂ %s" (funcall escape branch)))
            (and where (agent-workspace-telegram-crew-board--place where))
            (and changed (format "📝 %s" (funcall escape (agent-workspace-telegram-crew-cards--files changed))))
            (agent-workspace-telegram-crew-board-loop agent)
            (and mode (format "🔐 mode: %s" (funcall escape mode)))
            (and (> events 0) (format "✉ %d event%s waiting" events (if (= events 1) "" "s")))))
     "\n")))

(defun agent-workspace-telegram-crew-cards--buttons (agent)
  "AGENT's card's buttons: rows of (LABEL . ACTION);
its thread's first, a lead's none
\(agent-workspace-telegram-crew-threads.el)."
  (let ((state (agent-workspace-agent-state agent))
        (thread (and (fboundp 'agent-workspace-telegram-crew-threads-buttons) (agent-workspace-telegram-crew-threads-buttons agent))))
    (append (and thread (list thread))
            (list (cons (if (memq state '(asleep home)) '("🌅 Wake" . "wake") '("💤 Sleep" . "sleep"))
                        ;; Only a worker is given issues by itself.
                        (and (agent-workspace-worker-p agent)
                             (list (if (agent-workspace-agent-loop agent)
                                       '("⏸ Loop off" . "loop-off")
                                     '("🔁 Loop on" . "loop-on")))))
                  (cons '("↺ Reset" . "reset")
                        (and (memq state '(working hand)) (list '("⏹ Stop" . "stop")))))
            (and (fboundp 'agent-workspace-session-modes) '((("🔐 Mode" . "mode")))))))

(defun agent-workspace-telegram-crew-cards--keyboard (agent &optional rows)
  "AGENT's card's buttons, or ROWS of (LABEL . ACTION), as an inline keyboard.
ROWS: its live message's (agent-workspace-telegram-crew-live.el), its modes
\(agent-workspace-telegram-crew-modes.el).  Each
one's data card:ACTION:NAME (agent-workspace-telegram-crew-commands.el)."
  (let ((name (agent-workspace-agent-name agent)))
    (list :inline_keyboard
          (mapcar (lambda (row)
                    (mapcar (lambda (button)
                              (list :text (car button) :callback_data (format "card:%s:%s" (cdr button) name)))
                            row))
                  (or rows (agent-workspace-telegram-crew-cards--buttons agent))))))

(defun agent-workspace-telegram-crew-card-text (agent)
  "AGENT's card as it is now (Telegram's HTML): when it's made (now), under it."
  (format "%s\n\n<i>updated %s</i>" (agent-workspace-telegram-crew-cards--body agent) (format-time-string "%H:%M")))

;; /STATUS IN ITS TOPIC
(defun agent-workspace-telegram-crew-card-show (agent chat &optional thread)
  "AGENT's card as it is now, a new message in CHAT (topic THREAD)
with its buttons."
  (agent-workspace-telegram-bot--enqueue
   "sendMessage"
   (append (list :chat_id chat :text (agent-workspace-telegram-crew-card-text agent) :parse_mode "HTML"
                 :link_preview_options '(:is_disabled t) :reply_markup (agent-workspace-telegram-crew-cards--keyboard agent))
           (and thread (list :message_thread_id thread)))
   #'ignore))

(provide 'agent-workspace-telegram-crew-cards)

;;; agent-workspace-telegram-crew-cards.el ends here
