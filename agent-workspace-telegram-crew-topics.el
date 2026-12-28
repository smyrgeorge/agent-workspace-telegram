;;; agent-workspace-telegram-crew-topics.el --- A topic per agent in its crew's Telegram group  -*- lexical-binding: t; -*-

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

;; A topic per crew agent in its crew's group (agent-workspace-telegram.el, A
;; CREW'S GROUP).  Loaded by agent-workspace-telegram-parts.el.
;;
;; In a linked group (agent-workspace-telegram-groups.el), each agent of the
;; crew a topic of its own, named by its name and role ("ada · builder"), its
;; icon the nearest of Telegram's six colours to the agent's: made when the
;; group is linked (each agent there) and when an agent joins; renamed with it
;; (a new name, a new role; a worker's stays "bob · worker" whatever role its
;; issue gives it, as each renaming is a line in the group); closed when it
;; leaves the crew or the crew closes, reopened when it's back (a crew started
;; again from its crew.json: its agents by their names; a name used again, by a
;; worker now or no longer: renamed too).  Telegram's line for each close and
;; reopen ("closed the topic"), the bot's own, deleted as it comes, after Emacs
;; restarts too (a close sent as it quit); left if Telegram refuses (the bot
;; can't delete messages there, the line over 48 hours old), not said.  One you
;; close or reopen by hand is yours: left.  Kept with the link, by the agent's
;; name: the same topic the next time Emacs starts.  A topic deleted in Telegram
;; (a message there refused: sent to General instead): made again with the next
;; one.  Telegram refusing to make one (the bot no longer an admin, the group's
;; topics off): said once, there and in Emacs.
;;
;; ON DEMAND (`agent-workspace-telegram-crew-threads-of': its crew.json's
;; setting, else `agent-workspace-telegram-crew-threads'): a topic of its own
;; only for a lead (agent-workspace's role that leads), as above.  Any other
;; agent's is its thread, made when you open it
;; (agent-workspace-telegram-crew-threads.el: Chat on its card), kept marked
;; :chat, closed and reopened with its crew, deleted when you close it or it
;; leaves the crew.  Laid out again
;; (`agent-workspace-telegram-crew-topics-lay-out') as an agent joins (its crew
;; back) and as its crew's mode changes
;; (agent-workspace-telegram-crew-threads.el): on demand, a topic not marked
;; (made per agent) deleted, but one where something waits for you (a raised
;; hand, a question, a turn of yours from Telegram), marked, its thread until
;; you close it; per agent, each one's made or reopened, the marks gone.
;;
;; `agent-workspace-telegram-crew-topic' gives an agent's (made or reopened
;; first); `agent-workspace-telegram-crew-topic-agent' the agent a topic is;
;; `agent-workspace-telegram-crew-thread-open-p' whether an agent has its thread
;; open (else what it asks goes to the Requests topic:
;; agent-workspace-telegram-crew-requests.el; its answers, on its message in the
;; Agents topic: agent-workspace-telegram-crew-agents.el).

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-link)

;; Defined by later parts, loaded after this one.
(declare-function agent-workspace-telegram-crew-from-telegram-p "agent-workspace-telegram-crew-talk")

(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-role-text "agent-workspace-core")
(declare-function agent-workspace-worker-p "agent-workspace-core")
(declare-function agent-workspace-agent-colour "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(declare-function agent-workspace-role "agent-workspace-core")
(declare-function agent-workspace-crew-setting "agent-workspace-saved")

(defconst agent-workspace-telegram-crew-topics--colors
  '(("blue" . 7322096) ("cyan" . 7322096) ("magenta" . 13338331) ("black" . 13338331)
    ("green" . 9367192) ("yellow" . 16766590) ("white" . 16749490) ("red" . 16478047))
  "An agent's colour (agent-workspace's)
to the nearest of the six a topic's icon may have.")

(defvar agent-workspace-telegram-crew-topics--waiting (make-hash-table :test #'equal)
  "Agents whose topic is being made or reopened:
\(PROJECT . NAME) → the functions waiting for it.")

(defvar agent-workspace-telegram-crew-topics--refused nil
  "The groups where Telegram refused to make a topic, said once each.")

(defvar agent-workspace-telegram-crew-topic-made-functions nil
  "Functions called with (AGENT CHAT THREAD)
once AGENT's topic THREAD is made in group CHAT.")

(defvar agent-workspace-telegram-crew-topic-opened-functions nil
  "Functions called with (AGENT CHAT THREAD)
once AGENT's topic THREAD in group CHAT is open to talk in: made (after
`agent-workspace-telegram-crew-topic-made-functions'), or reopened.")

(defun agent-workspace-telegram-crew-topics--title (agent)
  "AGENT's topic's name: its name and role, \"ada · builder\".
A worker's is always \"bob · worker\": its role changes with each issue."
  (format "%s · %s" (agent-workspace-agent-name agent)
          (if (agent-workspace-worker-p agent) "worker" (agent-workspace-role-text agent))))

(defun agent-workspace-telegram-crew-topics--get (project name)
  "The topic of PROJECT's agent NAME: (:thread ID :closed BOOL), or nil."
  (cdr (assoc name (agent-workspace-telegram-group-topics project))))

(defun agent-workspace-telegram-crew-topics--put (project name topic)
  "The topic of PROJECT's agent NAME now TOPIC (nil: none), kept."
  (let ((topics (assoc-delete-all name (copy-sequence (agent-workspace-telegram-group-topics project)))))
    (agent-workspace-telegram-group-set-topics project (if topic (cons (cons name topic) topics) topics))))

(defun agent-workspace-telegram-crew-topics--set (project name &rest props)
  "The topic of PROJECT's agent NAME, if it has one, with PROPS (:closed t...)
the rest as it was: kept."
  (when-let* ((topic (copy-sequence (agent-workspace-telegram-crew-topics--get project name))))
    (cl-loop for (prop value) on props by #'cddr
             do (setq topic (plist-put topic prop value)))
    (agent-workspace-telegram-crew-topics--put project name topic)))

;; AN AGENT'S TOPIC
(defun agent-workspace-telegram-crew-topic (agent then)
  "AGENT's topic in its crew's group, to THEN as (CHAT THREAD):
its own, made first if it has none, reopened if closed; THREAD nil when Telegram
refused (its group's General then).  Its crew not linked: nothing."
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (key (cons project name))
         (chat (agent-workspace-telegram-group project))
         (topic (and chat (agent-workspace-telegram-crew-topics--get project name))))
    (cond ((not chat))
          ((and topic (not (plist-get topic :closed)))
           (funcall then chat (plist-get topic :thread)))
          ((gethash key agent-workspace-telegram-crew-topics--waiting)
           (push then (gethash key agent-workspace-telegram-crew-topics--waiting)))
          (t (puthash key (list then) agent-workspace-telegram-crew-topics--waiting)
             (if topic
                 (agent-workspace-telegram-crew-topics--reopen agent chat (plist-get topic :thread))
               (agent-workspace-telegram-crew-topics--make agent chat))))))

(defun agent-workspace-telegram-crew-topics--ready (agent chat thread)
  "AGENT's topic THREAD in CHAT ready (nil: refused):
open as AGENT's (not refused, its group not linked again meanwhile),
`agent-workspace-telegram-crew-topic-opened-functions' first (what they send
before what was waiting; one failing, said, the rest go on); then those waiting
told."
  (let* ((project (agent-workspace-agent-project agent))
         (key (cons project (agent-workspace-agent-name agent)))
         (waiting (reverse (gethash key agent-workspace-telegram-crew-topics--waiting)))
         (topic (agent-workspace-telegram-crew-topics--get project (agent-workspace-agent-name agent))))
    (remhash key agent-workspace-telegram-crew-topics--waiting)
    (when (and thread (equal (agent-workspace-telegram-group project) chat)
               (eql (plist-get topic :thread) thread) (not (plist-get topic :closed)))
      (with-demoted-errors "Telegram: an agent's topic opened: %S"
        (run-hook-with-args 'agent-workspace-telegram-crew-topic-opened-functions agent chat thread)))
    (dolist (then waiting)
      (funcall then chat thread))))

(defun agent-workspace-telegram-crew-topics--make (agent chat)
  "AGENT's topic made in group CHAT, kept; refused, said once."
  (let ((project (agent-workspace-agent-project agent))
        (name (agent-workspace-agent-name agent))
        (color (alist-get (agent-workspace-agent-colour agent) agent-workspace-telegram-crew-topics--colors nil nil #'equal)))
    (agent-workspace-telegram-bot--enqueue
     "createForumTopic"
     (append (list :chat_id chat :name (agent-workspace-telegram-crew-topics--title agent))
             (and color (list :icon_color color)))
     (lambda (answer)
       (let ((thread (plist-get (plist-get answer :result) :message_thread_id)))
         (cond ((and thread (equal (agent-workspace-telegram-group project) chat))
                (setq agent-workspace-telegram-crew-topics--refused (delete chat agent-workspace-telegram-crew-topics--refused))
                ;; Not its own: its thread, opened on demand.
                (agent-workspace-telegram-crew-topics--put project name (append (list :thread thread)
                                                                    (and (agent-workspace-worker-p agent) (list :worker t))
                                                                    (unless (agent-workspace-telegram-crew-own-topic-p agent)
                                                                      (list :chat t))))
                (run-hook-with-args 'agent-workspace-telegram-crew-topic-made-functions agent chat thread))
               (thread)
               (t (agent-workspace-telegram-crew-topics--refuse agent chat (or (plist-get answer :description) "no answer"))))
         (agent-workspace-telegram-crew-topics--ready agent chat thread))))))

(defun agent-workspace-telegram-crew-topics--refuse (agent chat why)
  "Telegram refused to make AGENT's topic in CHAT (WHY):
said once there, in its General, and in Emacs."
  (unless (member chat agent-workspace-telegram-crew-topics--refused)
    (push chat agent-workspace-telegram-crew-topics--refused)
    (message "Telegram: no topic for %s in its crew's group (%s)" (agent-workspace-agent-name agent) why)
    (agent-workspace-telegram-bot-send (format "I can't make a topic for %s here (%s): make me an admin with Manage Topics, its topics on. Until then, its messages come here."
                                   (agent-workspace-agent-name agent) why)
                           :chat chat)))

(defun agent-workspace-telegram-crew-topics--reopen (agent chat thread)
  "AGENT's closed topic THREAD in CHAT reopened;
gone (deleted in Telegram), a new one made."
  (let ((project (agent-workspace-agent-project agent))
        (name (agent-workspace-agent-name agent)))
    (agent-workspace-telegram-bot--enqueue
     "reopenForumTopic" (list :chat_id chat :message_thread_id thread)
     (lambda (answer)
       (if (or (plist-get answer :ok)
               (string-match-p "TOPIC_NOT_MODIFIED" (or (plist-get answer :description) "")))
           (progn (agent-workspace-telegram-crew-topics--set project name :closed nil)
                  ;; Its name used again: a worker where an agent with a role
                  ;; was, or the other way round.
                  (unless (eq (and (agent-workspace-worker-p agent) t)
                              (plist-get (agent-workspace-telegram-crew-topics--get project name) :worker))
                    (agent-workspace-telegram-crew-topics--set project name :worker (and (agent-workspace-worker-p agent) t))
                    (agent-workspace-telegram-crew-topics--rename agent))
                  (agent-workspace-telegram-crew-topics--ready agent chat thread))
         (agent-workspace-telegram-crew-topics--put project name nil)
         (agent-workspace-telegram-crew-topics--make agent chat))))))

(defun agent-workspace-telegram-crew-topics--close (project name)
  "The topic of PROJECT's agent NAME closed (its messages kept), if it's open."
  (when-let* ((chat (agent-workspace-telegram-group project))
              (topic (agent-workspace-telegram-crew-topics--get project name))
              ((not (plist-get topic :closed))))
    (agent-workspace-telegram-crew-topics--set project name :closed t)
    (agent-workspace-telegram-bot--enqueue "closeForumTopic"
                               (list :chat_id chat :message_thread_id (plist-get topic :thread))
                               #'ignore)))

(defun agent-workspace-telegram-crew-topics--own-line-h (message)
  "The bot's own MESSAGE deleted if it's its closing or reopening a topic.
Telegram's line in an agent's topic of a linked group (\"closed the
topic\"): two each time a crew closes and opens again.  Called by
`agent-workspace-telegram-bot-own-message-functions', after Emacs restarts
too (a close sent as it quit).  Telegram refusing (the bot can't delete
messages there, the line is over 48 hours old): left, not said."
  (when-let* (((or (plist-member message :forum_topic_closed)
                   (plist-member message :forum_topic_reopened)))
              (chat (plist-get (plist-get message :chat) :id))
              (thread (plist-get message :message_thread_id))
              ((agent-workspace-telegram-crew-topic-agent chat thread)))
    (agent-workspace-telegram-bot--enqueue "deleteMessage"
                               (list :chat_id chat :message_id (plist-get message :message_id))
                               #'ignore t)))

(defun agent-workspace-telegram-crew-topics--rename (agent)
  "AGENT's topic renamed after its name and role, if it has one."
  (let ((project (agent-workspace-agent-project agent)))
    (when-let* ((chat (agent-workspace-telegram-group project))
                (topic (agent-workspace-telegram-crew-topics--get project (agent-workspace-agent-name agent))))
      (agent-workspace-telegram-bot--enqueue "editForumTopic"
                                 (list :chat_id chat :message_thread_id (plist-get topic :thread)
                                       :name (agent-workspace-telegram-crew-topics--title agent))
                                 #'ignore))))

(defun agent-workspace-telegram-crew-topics--delete (project name)
  "The topic of PROJECT's agent NAME deleted in its group (its messages with it)
forgotten, if it has one."
  (when-let* ((chat (agent-workspace-telegram-group project))
              (topic (agent-workspace-telegram-crew-topics--get project name)))
    (agent-workspace-telegram-crew-topics--put project name nil)
    (agent-workspace-telegram-bot--enqueue "deleteForumTopic"
                               (list :chat_id chat :message_thread_id (plist-get topic :thread))
                               #'ignore)))

;; PER AGENT OR ON DEMAND
(defun agent-workspace-telegram-crew-threads-of (project)
  "How PROJECT's crew's agents get a topic in its group:
`per-agent' or `on-demand', as its crew.json says (\"settings\": {\"telegram\":
{\"threads\": ...}}), else `agent-workspace-telegram-crew-threads'."
  (let* ((said (and project (fboundp 'agent-workspace-crew-setting)
                    (agent-workspace-crew-setting project 'telegram 'threads)))
         (mode (if (stringp said) (intern said) said)))
    (cond ((memq mode '(per-agent on-demand)) mode)
          ((eq agent-workspace-telegram-crew-threads 'on-demand) 'on-demand)
          (t 'per-agent))))

(defun agent-workspace-telegram-crew-lead-p (agent)
  "Non-nil if AGENT's role leads its crew (agent-workspace's roles: leads)."
  (and (fboundp 'agent-workspace-role)
       (plist-get (agent-workspace-role agent) :leads)
       t))

(defun agent-workspace-telegram-crew-own-topic-p (agent)
  "Non-nil if AGENT has a topic of its own, always:
its crew's agents each one (per agent), or it's a lead."
  (or (eq (agent-workspace-telegram-crew-threads-of (agent-workspace-agent-project agent)) 'per-agent)
      (agent-workspace-telegram-crew-lead-p agent)))

(defun agent-workspace-telegram-crew-topics--waiting-p (agent)
  "Non-nil if something in AGENT's topic waits for you:
a message with buttons not pressed or a text not given (a raised hand, a
question), or its turn now yours from Telegram."
  (when-let* ((project (agent-workspace-agent-project agent))
              (chat (agent-workspace-telegram-group project))
              (topic (agent-workspace-telegram-crew-topics--get project (agent-workspace-agent-name agent))))
    (or (agent-workspace-telegram-bot-topic-waiting chat (plist-get topic :thread))
        (and (fboundp 'agent-workspace-telegram-crew-from-telegram-p) (agent-workspace-telegram-crew-from-telegram-p agent)))))

(defun agent-workspace-telegram-crew-topics-lay-out (agent)
  "AGENT's topic as its crew's mode says (see ON DEMAND above), its crew linked:
its own made or reopened, a thread's mark gone; on demand, a topic not its
thread deleted, unless something there waits for you (then its thread, marked)."
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (topic (agent-workspace-telegram-crew-topics--get project name)))
    (cond ((not (agent-workspace-telegram-group project)))
          ((agent-workspace-telegram-crew-own-topic-p agent)
           (when (plist-get topic :chat)
             (agent-workspace-telegram-crew-topics--set project name :chat nil))
           (agent-workspace-telegram-crew-topic agent #'ignore))
          ((not topic))
          ((plist-get topic :chat) (agent-workspace-telegram-crew-topic agent #'ignore))
          ((agent-workspace-telegram-crew-topics--waiting-p agent)
           (agent-workspace-telegram-crew-topics--set project name :chat t)
           (agent-workspace-telegram-crew-topic agent #'ignore))
          (t (agent-workspace-telegram-crew-topics--delete project name)))))

(defun agent-workspace-telegram-crew-thread-open-p (agent)
  "Non-nil if AGENT has a thread open in its crew's group:
what it asks you goes there, else to the crew's Requests topic
\(agent-workspace-telegram-crew-requests.el); its answers go there, else on its
message in the Agents topic (agent-workspace-telegram-crew-agents.el).  A topic
of its own (`agent-workspace-telegram-crew-own-topic-p'), made or reopened as
it's needed (`agent-workspace-telegram-crew-topic'); on demand, the one you
opened \(closed with its crew too), until you close it
\(agent-workspace-telegram-crew-threads.el)."
  (or (agent-workspace-telegram-crew-own-topic-p agent)
      (and (agent-workspace-telegram-crew-topics--get (agent-workspace-agent-project agent) (agent-workspace-agent-name agent))
           t)))

(defun agent-workspace-telegram-crew-topic-agent (chat thread)
  "The agent whose topic THREAD is in group CHAT:
its crew's agent, or its name (a string) when it's no longer in the crew (or its
crew isn't open); nil if THREAD is no agent's."
  (when-let* ((project (agent-workspace-telegram-group-crew chat))
              (name (car (seq-find (lambda (topic) (equal (plist-get (cdr topic) :thread) thread))
                                   (agent-workspace-telegram-group-topics project)))))
    (or (and (featurep 'agent-workspace-core) (agent-workspace-agent name project))
        name)))

;; THE CREW CHANGING
(defun agent-workspace-telegram-crew-topics--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'):
joined (its crew back too), its topic laid out
\(`agent-workspace-telegram-crew-topics-lay-out': made or reopened; on demand,
only a lead's, or its thread); a new role, renamed (made, a lead's now; on
demand, a lead's no longer, its thread until you close it), but a worker's,
its issue's, nothing; its crew closed, closed; gone, closed (on demand, its
thread deleted)."
  (let ((project (agent-workspace-agent-project agent))
        (name (agent-workspace-agent-name agent)))
    (pcase what
      ('created (agent-workspace-telegram-crew-topics-lay-out agent))
      ('role (cond ((agent-workspace-worker-p agent))
                   ((not (agent-workspace-telegram-crew-topics--get project name))
                    (when (agent-workspace-telegram-crew-own-topic-p agent)
                      (agent-workspace-telegram-crew-topic agent #'ignore)))
                   (t (agent-workspace-telegram-crew-topics--rename agent)
                      ;; A lead no longer, on demand: its topic its thread.
                      (unless (agent-workspace-telegram-crew-own-topic-p agent)
                        (agent-workspace-telegram-crew-topics--set project name :chat t)))))
      ('forgotten (if (agent-workspace-telegram-crew-own-topic-p agent)
                      (agent-workspace-telegram-crew-topics--close project name)
                    (agent-workspace-telegram-crew-topics--delete project name)))
      ('closed (agent-workspace-telegram-crew-topics--close project name)))))

(defun agent-workspace-telegram-crew-topics--renamed-h (agent was)
  "AGENT renamed, WAS its name (`agent-workspace-renamed-functions'):
its topic follows it, renamed."
  (let ((project (agent-workspace-agent-project agent)))
    (when-let* ((topic (agent-workspace-telegram-crew-topics--get project was)))
      (agent-workspace-telegram-crew-topics--put project was nil)
      (agent-workspace-telegram-crew-topics--put project (agent-workspace-agent-name agent) topic)
      (agent-workspace-telegram-crew-topics--rename agent))))

(defun agent-workspace-telegram-crew-topics--linked-h (project _chat)
  "PROJECT's crew just linked to a group:
a topic for each of its agents (on demand, each lead)."
  (dolist (agent (and (featurep 'agent-workspace-core) (agent-workspace-agents project)))
    (agent-workspace-telegram-crew-topics-lay-out agent)))

(defun agent-workspace-telegram-crew-topics--failed-h (chat thread why)
  "Telegram refused a message to topic THREAD of group CHAT (WHY;
`agent-workspace-telegram-bot-group-thread-failed-functions'): an agent's topic
deleted there, forgotten, a new one made with its next message."
  (when-let* ((project (agent-workspace-telegram-group-crew chat))
              (name (car (seq-find (lambda (topic) (equal (plist-get (cdr topic) :thread) thread))
                                   (agent-workspace-telegram-group-topics project)))))
    (agent-workspace-telegram-crew-topics--put project name nil)
    (message "Telegram: %s's topic is gone (%s): a new one with its next message" name why)))

(provide 'agent-workspace-telegram-crew-topics)

;;; agent-workspace-telegram-crew-topics.el ends here
