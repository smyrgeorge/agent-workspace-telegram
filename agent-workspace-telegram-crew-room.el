;;; agent-workspace-telegram-crew-room.el --- The crew's room in its group's Activity topic  -*- lexical-binding: t; -*-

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

;; A crew's room in its group's Activity topic (agent-workspace-telegram.el, THE
;; ACTIVITY TOPIC).  Loaded by agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-listing.el (the topic's) and
;; agent-workspace-telegram-crew-board.el (the agents' colours, its escaping).
;;
;; In a linked group (agent-workspace-telegram-groups.el), a topic named
;; Activity, its icon 📰: a listing topic without items
;; (agent-workspace-telegram-crew-listing.el: kept with the link, given its
;; icon, left open when the crew closes, made again when deleted in Telegram),
;; made as the group is linked, as an agent joins and as the bot starts.
;;
;; While you're away, what the crew's room says of it goes there
;; (agent-workspace's `agent-workspace-room-post-functions'): agents joining,
;; going home, started again, renamed, leaving, stuck; what they did to issues;
;; their messages to each other (ada → ken) and the events given them.  A line
;; each: the agent's colour, name and role, what happened, the issue's id and title
;; when there is one (its :issue, else one of the crew's issues its text names;
;; the title as the crew last fetched it).  Not your messages, the agents'
;; answers (in full in their topics), their raised hands (there too) or the
;; room's offers: nothing there asks you anything.  A monitor of the crew
;; telling you (agent-workspace's `agent-workspace-monitor-tell-functions':
;; after its last try, or its (:tell-user)) goes there too, instead of a
;; notification
;;.
;;
;; A FEED: sent without a notification.  The first line at once; more within
;; `agent-workspace-telegram-crew-room-batch' seconds together, one message;
;; while the bot's queue is longer than `agent-workspace-telegram-crew-backlog',
;; they wait, then go together (your answers and hands first).  The crew
;; closing: what waited goes before the topic closes.
;;
;; No Activity topic (`agent-workspace-telegram-crew-activity' nil), or Telegram
;; refusing to make it: the lines go to General instead.  The topic deleted in
;; Telegram (a line there refused): made again, the line sent there.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-monitors)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-role "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-colour "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
;; The crew's issues as last fetched, used when they're there.
(declare-function agent-workspace-issues-data "agent-workspace-issues")

(defconst agent-workspace-telegram-crew-room-kinds
  '(joined home restarted renamed left stuck issue note event event-done)
  "The room's entries (their :kind) that go to its group's Activity topic.")

(defconst agent-workspace-telegram-crew-room--max 4000
  "Characters of a message of lines going together, at most.
Telegram takes 4096: more go in another.")

(defvar agent-workspace-telegram-crew-room--pending (make-hash-table :test #'equal)
  "Each crew's lines waiting to go: PROJECT → lines, the latest first.")

(defvar agent-workspace-telegram-crew-room--timers (make-hash-table :test #'equal)
  "Each crew's window, while one is open: PROJECT → the timer ending it.")

(defvar agent-workspace-telegram-crew-room--colours (make-hash-table :test #'equal)
  "Each crew agent's colour as last seen, an emoji:
\(PROJECT . NAME) → it, for the lines of an agent no longer in the crew.")

(agent-workspace-telegram-crew-listing-define
 'activity
 :title "Activity"
 :icon "5434144690511290129"            ; 📰
 :prop :activity
 :on (lambda () agent-workspace-telegram-crew-activity)
 :handles #'ignore)

;; A LINE
(defun agent-workspace-telegram-crew-room--note-colour (agent)
  "AGENT's colour, an emoji, noted (its lines once it's gone say it) and given;
nil if it has none of the board's."
  (when-let* ((emoji (cdr (assoc (agent-workspace-agent-colour agent) agent-workspace-telegram-crew-board--colours))))
    (puthash (cons (agent-workspace-agent-project agent) (agent-workspace-agent-name agent)) emoji
             agent-workspace-telegram-crew-room--colours)))

(defun agent-workspace-telegram-crew-room--colour (project name)
  "The colour of PROJECT's agent NAME, an emoji: its own;
one no longer in the crew, as last seen; never seen, ⚪."
  (or (when-let* ((agent (and (featurep 'agent-workspace-core) (agent-workspace-agent name project))))
        (agent-workspace-telegram-crew-room--note-colour agent))
      (gethash (cons project name) agent-workspace-telegram-crew-room--colours "⚪")))

(defun agent-workspace-telegram-crew-room--role (project entry)
  "The role of the agent the room's ENTRY (PROJECT's) is about, or nil.
Its :role, kept with it; without, that of the crew's agent of that name."
  (or (plist-get entry :role)
      (when-let* (((featurep 'agent-workspace-core))
                  (name (plist-get entry :agent))
                  (agent (agent-workspace-agent name project)))
        (agent-workspace-agent-role agent))))

(defun agent-workspace-telegram-crew-room--words (text)
  "TEXT's words, a sentence's punctuation off."
  (mapcar (lambda (word) (string-trim-right word "[.]+"))
          (split-string text "[][ \t\n,;:()\"'!?]+" t)))

(defun agent-workspace-telegram-crew-room--issue (project entry words)
  "The issue the room's ENTRY (PROJECT's) is about:
\(ID . TITLE), TITLE nil when the crew hasn't fetched it; its :issue, else the
first of the crew's issues its WORDS name; nil if none."
  (let* ((issues (and (fboundp 'agent-workspace-issues-data)
                      (plist-get (agent-workspace-issues-data project) :issues)))
         (find (lambda (id) (seq-find (lambda (issue) (equal (plist-get issue :id) id)) issues)))
         (id (or (plist-get entry :issue) (seq-find find words))))
    (when (and (stringp id) (not (string-empty-p id)))
      (let ((title (plist-get (funcall find id) :title)))
        (cons id (and title (not (string-empty-p title)) title))))))

(defun agent-workspace-telegram-crew-room--line (project entry)
  "The room's ENTRY (PROJECT's)
as a line in the Activity topic (Telegram's HTML): the agent's colour, name
and role (and who it went to), what happened, the issue's id and title when
there is one."
  (let* ((agent (plist-get entry :agent))
         (to (plist-get entry :to))
         (text (string-trim (or (plist-get entry :text) "")))
         (text (or (car (split-string text "\n" t "[ \t]+")) ""))
         (text (if (> (length text) 300) (concat (substring text 0 299) "…") text))
         (words (agent-workspace-telegram-crew-room--words text))
         (issue (agent-workspace-telegram-crew-room--issue project entry words))
         (title (and (cdr issue) (agent-workspace-telegram-crew-board--escape (agent-workspace-telegram-crew-board--cut (cdr issue) 60))))
         (mark (if (eq (plist-get entry :kind) 'stuck) "⚠ " ""))
         (name (lambda (name) (format "<b>%s</b>" (agent-workspace-telegram-crew-board--escape name))))
         (role (agent-workspace-telegram-crew-room--role project entry))
         (role (if role (format " (%s)" role) ""))
         (who (and agent (concat (agent-workspace-telegram-crew-room--colour project agent) " " (funcall name agent)
                                 (agent-workspace-telegram-crew-board--escape role)))))
    (concat
     (cond ((and agent to) (format "%s → %s: %s%s" who (funcall name to) mark (agent-workspace-telegram-crew-board--escape text)))
           ;; "eve (tester) joined": its name where it is, its role once.
           ((and agent (string-match-p (concat "\\`" (regexp-quote agent) "\\([^[:alnum:]_-]\\|\\'\\)") text))
            (concat who (agent-workspace-telegram-crew-board--escape
                         (string-remove-prefix role (substring text (length agent))))))
           (agent (format "%s: %s%s" who mark (agent-workspace-telegram-crew-board--escape text)))
           (t (concat "• " (agent-workspace-telegram-crew-board--escape text))))
     (cond ((null issue) "")
           ;; "claimed proj-7": its title after it.
           ((member (car issue) words) (if title (concat " · " title) ""))
           (t (format " · 📋 %s%s" (agent-workspace-telegram-crew-board--escape (car issue)) (if title (concat " " title) "")))))))

;; WHEN AND WHERE
(defun agent-workspace-telegram-crew-room--live-p (project)
  "Non-nil if PROJECT's room goes to its group now:
you away, the bot set up, the crew open in Emacs and linked."
  (and (eq (agent-workspace-telegram-presence) 'away)
       (agent-workspace-telegram-bot-paired-p)
       (agent-workspace-telegram-group project)
       (featurep 'agent-workspace-core) (member project (agent-workspace-crews))))

(defun agent-workspace-telegram-crew-room--send (project text &optional again)
  "TEXT (Telegram's HTML)
to PROJECT's group's Activity topic, without a notification; General if it has
none (off, or Telegram refused it).  The topic deleted in Telegram: made again,
TEXT sent there; AGAIN (it was): to General."
  (let ((send
         (lambda (chat thread)
           (when chat
             (agent-workspace-telegram-bot--enqueue
              "sendMessage"
              (append (list :chat_id chat :text text :parse_mode "HTML" :disable_notification t
                            :link_preview_options '(:is_disabled t))
                      (and thread (list :message_thread_id thread)))
              (lambda (answer)
                (when (and thread (agent-workspace-telegram-bot--thread-refused-p answer))
                  (if again
                      (agent-workspace-telegram-crew-room--send-general project text)
                    (agent-workspace-telegram-crew-listing--topic-gone 'activity project thread)
                    (agent-workspace-telegram-crew-room--send project text t)))))))))
    (if (agent-workspace-telegram-crew-listing-on-p 'activity)
        (agent-workspace-telegram-crew-listing-topic 'activity project send)
      (funcall send (agent-workspace-telegram-group project) nil))))

(defun agent-workspace-telegram-crew-room--send-general (project text)
  "TEXT (Telegram's HTML) to PROJECT's group's General, without a notification."
  (when-let* ((chat (agent-workspace-telegram-group project)))
    (agent-workspace-telegram-bot--enqueue "sendMessage"
                               (list :chat_id chat :text text :parse_mode "HTML" :disable_notification t
                                     :link_preview_options '(:is_disabled t))
                               #'ignore)))

(defun agent-workspace-telegram-crew-room--messages (lines)
  "LINES going together as messages: a line each, as many as a message holds."
  (let (messages)
    (dolist (line lines)
      (if (and messages (<= (+ (length (car messages)) 1 (length line)) agent-workspace-telegram-crew-room--max))
          (setcar messages (concat (car messages) "\n" line))
        (push line messages)))
    (nreverse messages)))

(defun agent-workspace-telegram-crew-room--add (project line)
  "LINE to PROJECT's Activity topic:
at once if no window is open (one opens), else with its window's others."
  (push line (gethash project agent-workspace-telegram-crew-room--pending))
  (unless (gethash project agent-workspace-telegram-crew-room--timers)
    (agent-workspace-telegram-crew-room--flush project)))

(defun agent-workspace-telegram-crew-room--send-pending (project)
  "What waits for PROJECT's Activity topic sent now, together, forgotten."
  (let ((pending (reverse (gethash project agent-workspace-telegram-crew-room--pending))))
    (remhash project agent-workspace-telegram-crew-room--pending)
    (dolist (text (agent-workspace-telegram-crew-room--messages pending))
      (agent-workspace-telegram-crew-room--send project text))))

(defun agent-workspace-telegram-crew-room--flush (project)
  "What waits for PROJECT's Activity topic sent, together, a new window opening;
the bot's queue long, a second later.  Nothing waited: the window closes.  You
back, or the crew no longer linked: what waited dropped."
  (remhash project agent-workspace-telegram-crew-room--timers)
  (cond ((null (gethash project agent-workspace-telegram-crew-room--pending)))
        ((not (agent-workspace-telegram-crew-room--live-p project))
         (remhash project agent-workspace-telegram-crew-room--pending))
        ((> (length agent-workspace-telegram-bot--queue) agent-workspace-telegram-crew-backlog)
         (puthash project (run-at-time 1 nil #'agent-workspace-telegram-crew-room--flush project)
                  agent-workspace-telegram-crew-room--timers))
        (t (agent-workspace-telegram-crew-room--send-pending project)
           (puthash project
                    (run-at-time agent-workspace-telegram-crew-room-batch nil #'agent-workspace-telegram-crew-room--flush project)
                    agent-workspace-telegram-crew-room--timers))))

;; WHAT GOES THERE
(defun agent-workspace-telegram-crew-room--post-h (project entry)
  "ENTRY just posted in PROJECT's room (`agent-workspace-room-post-functions'):
to its group's Activity topic, at once or with its window's others, if it's one
that goes (see above)."
  (when (and (memq (plist-get entry :kind) agent-workspace-telegram-crew-room-kinds)
             (agent-workspace-telegram-crew-room--live-p project))
    (agent-workspace-telegram-crew-room--add project (agent-workspace-telegram-crew-room--line project entry))))

(defun agent-workspace-telegram-crew-room--monitor-tell (project text _monitor)
  "A monitor of PROJECT's crew tells you TEXT: to its Activity topic.
In `agent-workspace-monitor-tell-functions': to its group's Activity
topic while you're away, then non-nil (told: no notification).  Not away, or not
linked: nil."
  (when (agent-workspace-telegram-crew-room--live-p project)
    (agent-workspace-telegram-crew-room--add project (concat "⏲ " (agent-workspace-telegram-crew-board--escape (string-trim text))))
    t))

;; Before the notification's.

;; THE TOPIC
(defun agent-workspace-telegram-crew-room--topic (project)
  "PROJECT's Activity topic made, or reopened, if it has one.
It's on, the bot set up, the crew linked."
  (when (agent-workspace-telegram-crew-listing-on-p 'activity)
    (agent-workspace-telegram-crew-listing-topic 'activity project #'ignore)))

(defun agent-workspace-telegram-crew-room--linked-h (project _chat)
  "PROJECT's crew just linked to a group: its Activity topic made."
  (agent-workspace-telegram-crew-room--topic project))

(defun agent-workspace-telegram-crew-room--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'):
its colour noted, for its lines once it's gone; joined (or its crew back), its
crew's Activity topic made or reopened."
  (agent-workspace-telegram-crew-room--note-colour agent)
  (when (eq what 'created)
    (agent-workspace-telegram-crew-room--topic (agent-workspace-agent-project agent))))

(defun agent-workspace-telegram-crew-room--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'):
what waited for its Activity topic sent (you still away), the topic left open.
An error only said: the crew closes all the same."
  (with-demoted-errors "Telegram's Activity topic: %S"
    (when-let* ((timer (gethash project agent-workspace-telegram-crew-room--timers)))
      (cancel-timer timer)
      (remhash project agent-workspace-telegram-crew-room--timers))
    (if (agent-workspace-telegram-crew-room--live-p project)
        (agent-workspace-telegram-crew-room--send-pending project)
      (remhash project agent-workspace-telegram-crew-room--pending))))

(defun agent-workspace-telegram-crew-room--started-h ()
  "The bot started: each linked crew's Activity topic made, or reopened."
  (when (agent-workspace-telegram-crew-listing-on-p 'activity)
    (mapc #'agent-workspace-telegram-crew-room--topic (agent-workspace-crews))))

;; After agent-workspace-telegram-crew-listing.el's: a topic refused before
;; asked again.

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh): each
;; linked crew's Activity topic made now, not as an agent next joins.
(when (agent-workspace-telegram-bot-polling-p)
  (agent-workspace-telegram-crew-room--started-h))

(provide 'agent-workspace-telegram-crew-room)

;;; agent-workspace-telegram-crew-room.el ends here
