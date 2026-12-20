;;; agent-workspace-telegram-crew-live.el --- An agent's live message in Telegram while it works  -*- lexical-binding: t; -*-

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

;; An agent's live message while it works (agent-workspace-telegram.el, AN AGENT
;; AT WORK).  Loaded by agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-talk.el (its turns) and
;; agent-workspace-telegram-crew-board.el (its text's helpers).
;;
;; A turn that answers you in Telegram (agent-workspace-telegram-crew-talk.el,
;; AN AGENT TO YOU: one you started from Telegram, any while you're away; one it
;; started by itself, woken by its background work, too) gets one message in its
;; agent's topic as it starts, without a notification: a reply to your message
;; when you started it there, right under it; else in the topic.  You going away
;; mid-turn: one then.  Edited in place as the turn goes, never a new message
;; for a change: its state and for how long (working, asking you: what; waiting
;; on its background work), the tool it runs now (its description or title, an
;; emoji for its kind), where it is (its file and line:
;; `agent-workspace-activity-where').  Its raised hand's own message, with its
;; buttons, still comes as it does (agent-workspace-telegram-crews.el), and
;; notifies.
;;
;; STOP: its one button while the turn runs, sent again with each edit
;; (Telegram's `editMessageText' drops a keyboard it isn't given).  Its data its
;; agent's card's Stop (card:stop:NAME, agent-workspace-telegram-crew-cards.el):
;; pressed, the turn stopped as /stop does, its context kept, said in its topic;
;; the agent no longer working, nothing stopped, said
;; (agent-workspace-telegram-crew-commands.el).  Its last edit (a status) has
;; none.
;;
;; The turn ends: deleted, its answer sent as a new message
;; (agent-workspace-telegram-crew-talk.el), a reply to yours when you started
;; it, so your phone notifies (Telegram never does for an edit).  Stopped
;; (cancelled, an error): said as before, the live message gone too.  A prompt
;; queued while the agent works: its live message when its own turn starts.
;;
;; BATCHED: at most one edit a message every
;; `agent-workspace-telegram-crew-live-interval' seconds, showing the turn as it
;; is then (its time, every half minute); one on its way, the next waits for it.
;; Nothing changed: no edit; Telegram's "not modified": nothing to it.  While
;; the bot's queue is longer than `agent-workspace-telegram-crew-backlog', none
;; goes (the next shows the latest): your answers and hands first.
;;
;; Deleted in Telegram (its edit not found): no longer edited for that turn,
;; never posted again.  Emacs quitting (`kill-emacs-hook', before the crews
;; close): it says Emacs closed (calls of their own, not queued, Emacs waiting
;; `agent-workspace-telegram-crew-live--quit-wait' seconds at most).  The crew
;; closing, the agent leaving it, its session ended (asleep, reset): it says so,
;; no longer edited.  Unlinked, or the bot forgotten: deleted, forgotten.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'map)
(require 'agent-workspace-telegram-crew-cards)

(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-agent-buffer "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-activity-where "agent-workspace-activity")

(defvar agent-workspace-telegram-crew-live--lives (make-hash-table :test #'eq)
  "Each turn's live message, by its session's buffer:
a plist, :buffer, :agent and :project its agent's, :chat its group's id and
:thread its topic (once posted), :message its message's id, :tool what the tool
it runs is (its words), :body what it shows (as last sent), :sent when it was
last sent (a `float-time'), :timer its next edit's, :busy non-nil while a call
of it is on its way, :again non-nil if the turn changed meanwhile, :gone non-nil
once deleted in Telegram (its edit not found), :ended non-nil once its turn is
over (forgotten here), :status what it says then (nil: deleted).")

(defvar agent-workspace-telegram-crew-live--ticker nil
  "While a live message is: every half minute, each updated (its time).")

(defconst agent-workspace-telegram-crew-live--tick 30
  "Seconds between two looks at each live message, its turn unchanged.")

(defconst agent-workspace-telegram-crew-live--quit-wait 2
  "Seconds Emacs quitting waits at most for its live messages to say so.")

(defvar agent-workspace-telegram-crew-live--quitting nil
  "Non-nil once Emacs quits:
no live message posted or edited after (the crews closed), each saying Emacs
closed.")

(defconst agent-workspace-telegram-crew-live--kinds
  '(("read" . "📖") ("search" . "🔎") ("fetch" . "🌐") ("think" . "💭")
    ("edit" . "✏️") ("delete" . "✏️") ("move" . "✏️") ("execute" . "▶️"))
  "A tool call's kind (ACP's) as its emoji; another's 🔧.")

;; ITS TEXT
(defun agent-workspace-telegram-crew-live--words (tool-call)
  "What TOOL-CALL (agent-shell's, an alist) is, for a line:
its emoji, then its description (a command's), else its title, paths by their
file names, on one line, cut."
  (let* ((said (or (map-elt tool-call :description) (map-elt tool-call :title)))
         (said (and (stringp said)
                    ;; A path from / ~/ ./ or ../: its file's name.
                    (replace-regexp-in-string
                     "\\(^\\|[ \t\"'=(]\\)\\(?:~\\|\\.\\.?\\)?/\\(?:[^ \t\n'\"/]*/\\)*\\([^ \t\n'\"/]+\\)" "\\1\\2"
                     (string-replace "`" "" said)))))
    (when (and said (not (string-blank-p said)))
      (concat (or (cdr (assoc (map-elt tool-call :kind) agent-workspace-telegram-crew-live--kinds)) "🔧")
              " " (agent-workspace-telegram-crew-board--cut said 60)))))

(defun agent-workspace-telegram-crew-live--body (live agent)
  "LIVE's message as AGENT's turn is now (Telegram's HTML):
its state and for how long, the tool it runs while it works, where it is."
  (let ((state (agent-workspace-agent-state agent))
        (tool (plist-get live :tool))
        (where (and (fboundp 'agent-workspace-activity-where) (agent-workspace-activity-where agent))))
    (string-join
     (delq nil
           (list
            ;; Its group nil: a raised hand's topic not linked (it's here).
            (agent-workspace-telegram-crew-board--state-line agent nil)
            (and tool (eq state 'working) (agent-workspace-telegram-crew-board--escape tool))
            (and where (memq state '(working hand)) (agent-workspace-telegram-crew-board--place where))))
     "\n")))

(defun agent-workspace-telegram-crew-live--text (live body &optional status)
  "LIVE's message showing BODY: STATUS on top of it (Emacs closed...);
in its group's General (no topic), its agent named on top."
  (let ((text (if status (format "%s\n\n%s" status body) body)))
    (if (plist-get live :thread)
        text
      (format "<b>%s</b>\n%s" (agent-workspace-telegram-crew-board--escape (agent-workspace-telegram--agent-name (plist-get live :agent)))
              text))))

(defun agent-workspace-telegram-crew-live--keyboard (live)
  "LIVE's button while its turn runs: Stop, its agent's card's."
  (agent-workspace-telegram-crew-cards--keyboard (plist-get live :agent) '((("⏹ Stop" . "stop")))))

;; ITS MESSAGE
(defun agent-workspace-telegram-crew-live--on ()
  "Non-nil if turns get live messages: on, the bot paired, Emacs not quitting."
  (and agent-workspace-telegram-crew-live (agent-workspace-telegram-bot-paired-p) (not agent-workspace-telegram-crew-live--quitting)))

(defun agent-workspace-telegram-crew-live--error (answer regexp)
  "Non-nil if ANSWER (Telegram's) is an error whose description matches REGEXP."
  (and answer (not (plist-get answer :ok))
       (string-match-p regexp (downcase (or (plist-get answer :description) "")))))

(defun agent-workspace-telegram-crew-live--current-p (live)
  "Non-nil if LIVE is still its turn's (not over meanwhile)."
  (eq live (gethash (plist-get live :buffer) agent-workspace-telegram-crew-live--lives)))

(defun agent-workspace-telegram-crew-live--of (agent)
  "AGENT's live message, if its turn has one."
  (seq-find (lambda (live) (eq (plist-get live :agent) agent))
            (hash-table-values agent-workspace-telegram-crew-live--lives)))

(defun agent-workspace-telegram-crew-live-start (buffer)
  "BUFFER's turn, if it answers you in Telegram, given its live message.
See agent-workspace-telegram-crew-talk.el.  Its live message, unless it has one
\(or had: deleted in Telegram): posted soon, once its prompt is known (your
message, it replies to)."
  (when-let* (((agent-workspace-telegram-crew-live--on))
              ((not (gethash buffer agent-workspace-telegram-crew-live--lives)))
              (agent (agent-workspace-telegram-crew--agent-of buffer))
              ((agent-workspace-telegram-crew-talk-answers-p buffer)))
    (let ((live (list :buffer buffer :agent agent :project (agent-workspace-agent-project agent))))
      (puthash buffer live agent-workspace-telegram-crew-live--lives)
      (unless agent-workspace-telegram-crew-live--ticker
        (setq agent-workspace-telegram-crew-live--ticker
              (run-at-time agent-workspace-telegram-crew-live--tick agent-workspace-telegram-crew-live--tick #'agent-workspace-telegram-crew-live--tick)))
      (agent-workspace-telegram-crew-live--update live))))

(defun agent-workspace-telegram-crew-live-tool (buffer tool-call)
  "BUFFER's turn runs TOOL-CALL (agent-shell's): its live message says it."
  (when-let* ((live (gethash buffer agent-workspace-telegram-crew-live--lives))
              (words (agent-workspace-telegram-crew-live--words tool-call))
              ((not (equal words (plist-get live :tool)))))
    (plist-put live :tool words)
    (agent-workspace-telegram-crew-live--update live)))

(defun agent-workspace-telegram-crew-live--tick ()
  "Each live message updated: its time goes on, its session may be gone."
  (dolist (live (hash-table-values agent-workspace-telegram-crew-live--lives))
    (agent-workspace-telegram-crew-live--update live)))

(defun agent-workspace-telegram-crew-live--update (live)
  "LIVE posted or edited soon:
at once, or once `agent-workspace-telegram-crew-live-interval' seconds have gone
since the last."
  (when (and (agent-workspace-telegram-crew-live--current-p live) (not (plist-get live :gone)))
    (cond ((plist-get live :timer))
          ((plist-get live :busy) (plist-put live :again t))
          (t (plist-put live :timer
                        (run-at-time (max 0 (- (+ (or (plist-get live :sent) 0) agent-workspace-telegram-crew-live-interval)
                                               (float-time)))
                                     nil #'agent-workspace-telegram-crew-live--flush live))))))

(defun agent-workspace-telegram-crew-live--flush (live)
  "LIVE, its time come:
posted if it has no message, else edited if what it shows changed; the bot's
queue long, a second later.  Its session gone: it says so."
  (plist-put live :timer nil)
  (when (agent-workspace-telegram-crew-live--current-p live)
    (cond
     ((not (agent-workspace-telegram-crew-live--on)) (agent-workspace-telegram-crew-live--end live))
     ((not (eq (agent-workspace-telegram-crew--agent-of (plist-get live :buffer)) (plist-get live :agent)))
      (agent-workspace-telegram-crew-live--end live (format "⏹ Its session ended at %s." (format-time-string "%H:%M"))))
     ((> (length agent-workspace-telegram-bot--queue) agent-workspace-telegram-crew-backlog)
      (plist-put live :timer (run-at-time 1 nil #'agent-workspace-telegram-crew-live--flush live)))
     ((not (plist-get live :message)) (agent-workspace-telegram-crew-live--post live))
     (t (let ((body (agent-workspace-telegram-crew-live--body live (plist-get live :agent))))
          (unless (equal body (plist-get live :body))
            (agent-workspace-telegram-crew-live--edit live body)))))))

(defun agent-workspace-telegram-crew-live--done (live)
  "LIVE's call answered: its turn changed meanwhile, updated again."
  (plist-put live :busy nil)
  (when (plist-get live :again)
    (plist-put live :again nil)
    (agent-workspace-telegram-crew-live--update live)))

(defun agent-workspace-telegram-crew-live--sending (live body)
  "LIVE's call on its way, showing BODY."
  (plist-put live :busy t)
  (plist-put live :sent (float-time))
  (plist-put live :body body))

(defun agent-workspace-telegram-crew-live--post (live)
  "LIVE posted in its agent's topic, no notification.
Made or reopened first; its General when refused, or on demand while
its thread is closed (`agent-workspace-telegram--crew-where').  A reply
to your message when its turn is yours from there.  Its id come after its turn
ended: deleted, or it says why.  Not posted: again with the next change (its
topic refused, told: a new one then)."
  (let ((agent (plist-get live :agent)))
    (plist-put live :busy t)
    (agent-workspace-telegram--crew-where
     agent
     (lambda (where)
       (if (not (agent-workspace-telegram-crew-live--current-p live))
           (plist-put live :busy nil)
         (plist-put live :chat (plist-get where :chat))
         (plist-put live :thread (plist-get where :thread))
         (let* ((chat (plist-get where :chat))
                (thread (plist-get where :thread))
                (body (agent-workspace-telegram-crew-live--body live agent))
                (reply-to (agent-workspace-telegram-crew-talk-reply-to (plist-get live :buffer) chat thread)))
           (agent-workspace-telegram-crew-live--sending live body)
           (agent-workspace-telegram-bot--enqueue
            "sendMessage"
            (append (list :chat_id chat :text (agent-workspace-telegram-crew-live--text live body) :parse_mode "HTML"
                          :disable_notification t :link_preview_options '(:is_disabled t)
                          :reply_markup (agent-workspace-telegram-crew-live--keyboard live))
                    (and thread (list :message_thread_id thread))
                    (and reply-to (list :reply_parameters (list :message_id reply-to :allow_sending_without_reply t))))
            (lambda (answer)
              (if-let* ((id (plist-get (plist-get answer :result) :message_id)))
                  (progn (plist-put live :message id)
                         (when (plist-get live :ended)
                           (agent-workspace-telegram-crew-live--last live)))
                (plist-put live :body nil)
                (when (and thread (agent-workspace-telegram-bot--thread-refused-p answer))
                  (run-hook-with-args 'agent-workspace-telegram-bot-group-thread-failed-functions
                                      chat thread (plist-get answer :description))))
              (agent-workspace-telegram-crew-live--done live)))))))))

(defun agent-workspace-telegram-crew-live--edit (live body)
  "LIVE edited to show BODY, its Stop button sent again.
An edit without it drops it.  Not found (deleted in Telegram): no longer edited,
not posted again; \"not modified\": nothing to it; another error: tried again
with the next change."
  (agent-workspace-telegram-crew-live--sending live body)
  (agent-workspace-telegram-bot--enqueue
   "editMessageText"
   (list :chat_id (plist-get live :chat) :message_id (plist-get live :message)
         :text (agent-workspace-telegram-crew-live--text live body) :parse_mode "HTML"
         :link_preview_options '(:is_disabled t) :reply_markup (agent-workspace-telegram-crew-live--keyboard live))
   (lambda (answer)
     (cond ((or (plist-get answer :ok) (agent-workspace-telegram-crew-live--error answer "not modified")))
           ((agent-workspace-telegram-crew-live--error answer "not found\\|can't be edited\\|message_id_invalid")
            (plist-put live :gone t))
           (t (plist-put live :body nil)))
     (agent-workspace-telegram-crew-live--done live))))

;; ITS END
(defun agent-workspace-telegram-crew-live--last (live)
  "LIVE's last call, its turn over:
deleted, or edited to say why it stopped (its :status), its Stop button gone
\(not sent), no longer updated."
  (if-let* ((status (plist-get live :status)))
      (agent-workspace-telegram-bot--enqueue
       "editMessageText"
       (list :chat_id (plist-get live :chat) :message_id (plist-get live :message)
             :text (agent-workspace-telegram-crew-live--text live (or (plist-get live :body) "") status)
             :parse_mode "HTML" :link_preview_options '(:is_disabled t))
       #'ignore)
    (agent-workspace-telegram-bot--enqueue "deleteMessage"
                               (list :chat_id (plist-get live :chat) :message_id (plist-get live :message))
                               #'ignore)))

(defun agent-workspace-telegram-crew-live--end (live &optional status)
  "LIVE's turn over: forgotten here, its edits cancelled;
deleted (its answer comes after it: agent-workspace-telegram-crew-talk.el), or,
with STATUS, saying it on top of what it showed.  Not posted yet: once it is.
Deleted in Telegram: nothing."
  (when (agent-workspace-telegram-crew-live--current-p live)
    (remhash (plist-get live :buffer) agent-workspace-telegram-crew-live--lives)
    (when (timerp (plist-get live :timer))
      (cancel-timer (plist-get live :timer))
      (plist-put live :timer nil))
    (plist-put live :ended t)
    (plist-put live :status status)
    (when (and (plist-get live :message) (not (plist-get live :gone)))
      (agent-workspace-telegram-crew-live--last live))
    (when (and (hash-table-empty-p agent-workspace-telegram-crew-live--lives) (timerp agent-workspace-telegram-crew-live--ticker))
      (cancel-timer agent-workspace-telegram-crew-live--ticker)
      (setq agent-workspace-telegram-crew-live--ticker nil))))

(defun agent-workspace-telegram-crew-live-end (buffer &optional status)
  "BUFFER's turn over:
its live message deleted, or saying STATUS (see
`agent-workspace-telegram-crew-live--end')."
  (when-let* ((live (gethash buffer agent-workspace-telegram-crew-live--lives)))
    (agent-workspace-telegram-crew-live--end live status)))

(defun agent-workspace-telegram-crew-live--forget ()
  "Every live message forgotten here, none edited again."
  (dolist (live (hash-table-values agent-workspace-telegram-crew-live--lives))
    (when (timerp (plist-get live :timer)) (cancel-timer (plist-get live :timer))))
  (clrhash agent-workspace-telegram-crew-live--lives)
  (when (timerp agent-workspace-telegram-crew-live--ticker) (cancel-timer agent-workspace-telegram-crew-live--ticker))
  (setq agent-workspace-telegram-crew-live--ticker nil))

;; WHEN IT CHANGES
(defun agent-workspace-telegram-crew-live--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'):
its live message updated; its crew closed, or it left the crew, it says so."
  (when-let* ((live (agent-workspace-telegram-crew-live--of agent)))
    (let ((time (format-time-string "%H:%M")))
      (pcase what
        ((or 'panels 'canvas 'settings))
        ('closed (agent-workspace-telegram-crew-live--end live (format "⏹ Its crew closed in Emacs at %s." time)))
        ('forgotten (agent-workspace-telegram-crew-live--end live (format "👋 It left the crew at %s." time)))
        (_ (agent-workspace-telegram-crew-live--update live))))))

(defun agent-workspace-telegram-crew-live--state-h (agent old new)
  "AGENT now working, from OLD at rest: its turn gets its live message.
NEW its state now (`agent-workspace-state-change-functions'): a turn it
started by itself (no prompt) too."
  (when (and (eq new 'working) (not (memq old '(working hand))))
    (when-let* ((buffer (agent-workspace-agent-buffer agent))
                ((buffer-live-p buffer)))
      (agent-workspace-telegram-crew-live-start buffer))))

(defun agent-workspace-telegram-crew-live--presence-h (_old new)
  "You away now: each linked crew's agent at work gets its live message.
Its turn's, your presence NEW away
\(`agent-workspace-telegram-presence-change-functions')."
  (when (and (eq new 'away) (featurep 'agent-workspace-core))
    (dolist (link (agent-workspace-telegram-groups--read))
      (dolist (agent (agent-workspace-agents (car link)))
        (when-let* (((memq (agent-workspace-agent-state agent) '(working hand)))
                    (buffer (agent-workspace-agent-buffer agent))
                    ((buffer-live-p buffer)))
          (agent-workspace-telegram-crew-live-start buffer))))))

(defun agent-workspace-telegram-crew-live--unlinked-h (project _chat)
  "PROJECT's crew no longer linked: its live messages deleted."
  (dolist (live (hash-table-values agent-workspace-telegram-crew-live--lives))
    (when (equal (plist-get live :project) project)
      (agent-workspace-telegram-crew-live--end live))))

(defun agent-workspace-telegram-crew-live--quit-h ()
  "Emacs quitting:
each live message says so, at once (not queued), Emacs waiting
`agent-workspace-telegram-crew-live--quit-wait' seconds at most for Telegram;
then forgotten."
  (setq agent-workspace-telegram-crew-live--quitting t)
  (condition-case nil
      (when (and (agent-workspace-telegram-bot-polling-p) (agent-workspace-telegram-bot-paired-p))
        (let ((end (+ (float-time) agent-workspace-telegram-crew-live--quit-wait))
              (status (format "⏹ Emacs closed at %s" (format-time-string "%H:%M")))
              (left 0))
          (dolist (live (hash-table-values agent-workspace-telegram-crew-live--lives))
            (when (and (plist-get live :message) (not (plist-get live :gone)))
              (cl-incf left)
              (agent-workspace-telegram-bot-call
               "editMessageText"
               (list :chat_id (plist-get live :chat) :message_id (plist-get live :message)
                     :text (agent-workspace-telegram-crew-live--text live (or (plist-get live :body) "") status)
                     :parse_mode "HTML" :link_preview_options '(:is_disabled t))
               (lambda (_answer) (cl-decf left)))))
          (while (and (> left 0) (< (float-time) end))
            (accept-process-output nil 0.05))))
    ;; Quitting goes on whatever happens.
    ((error quit) nil))
  (agent-workspace-telegram-crew-live--forget))

(add-hook 'agent-workspace-telegram-presence-change-functions #'agent-workspace-telegram-crew-live--presence-h)
(add-hook 'agent-workspace-telegram-group-unlinked-functions #'agent-workspace-telegram-crew-live--unlinked-h)
(add-hook 'agent-workspace-telegram-bot-forgotten-functions #'agent-workspace-telegram-crew-live--forget)
;; Before the crews close (agent-workspace's own, as Emacs quits): their agents'
;; live messages say Emacs closed, not their crew.

(provide 'agent-workspace-telegram-crew-live)

;;; agent-workspace-telegram-crew-live.el ends here
