;;; agent-workspace-telegram-crew-threads.el --- An agent's thread in its crew's group, on demand  -*- lexical-binding: t; -*-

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

;; An agent's thread, on demand (agent-workspace-telegram.el, AN AGENT'S
;; THREAD).  Loaded by agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-topics.el (the topics),
;; agent-workspace-telegram-crew-cards.el and
;; agent-workspace-telegram-crew-agents.el (its card),
;; agent-workspace-telegram-crew-commands.el (its buttons' presses).
;;
;; A crew on demand (`agent-workspace-telegram-crew-threads-of'): an agent not a
;; lead has no topic until you open its thread, with 💬 Chat on its card (its
;; message in the Agents topic, or /status's), or /chat NAME anywhere in the
;; group.  Its topic made (agent-workspace-telegram-crew-topics.el: named and
;; coloured as an agent's topic is; one closed with its crew, reopened), its
;; first message what it's for, with a Close chat button; its card then links
;; it, its Chat button now Close chat.  From then on what you write there goes
;; to the agent, and its answers, its questions and its live message come there
;; (`agent-workspace-telegram-crew-thread-open-p'), its last answer on its card
;; posted there in full first (agent-workspace-telegram-crew-agents.el).
;;
;; CLOSED: Close chat (in the thread, or on its card), or /close in it (/close
;; NAME elsewhere): its topic deleted, its messages with it (a topic closed
;; stays in Telegram's list), forgotten; the agent back to its card (its
;; answers) and the Requests topic (its questions).  Something waiting for you
;; there: a raised hand asked again in Requests
;; (agent-workspace-telegram-crews.el), anything else (the agent command's
;; question) in General, labelled.  Its history stays in Emacs, in its session.
;; Said in the press's popup, or where you wrote /close (in the thread itself,
;; the topic going says it).
;;
;; A lead, or a crew per agent: a topic of its own, always; no Chat nor Close
;; chat on its card, /chat says where it is, /close that it stays.
;;
;; THE MODE CHANGING: a crew's setting in its crew.json changed (by hand then
;; gR, or `agent-workspace-crew-setting-set':
;; agent-workspace-crew-setting-functions), each of its agents' topics laid out
;; again (`agent-workspace-telegram-crew-topics-lay-out'), its card's buttons
;; with it, said in General when its mode is another; on demand, the topics of
;; agents gone from the crew deleted too (closed as they left, per agent), once
;; the crew is open and was laid out (as it opens, its settings come before its
;; agents).  As the bot starts (and this file is loaded into a running Emacs),
;; each linked crew's laid out: `agent-workspace-telegram-crew-threads' changed
;; meanwhile.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-commands)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(defvar agent-workspace-telegram-bot--reply-chat)
(defvar agent-workspace-telegram-bot--reply-thread)

(defvar agent-workspace-telegram-crew-threads--laid-out (make-hash-table :test #'equal)
  "Each linked crew's mode its topics were last laid out in:
PROJECT → `per-agent' or `on-demand'.")

(defconst agent-workspace-telegram-crew-threads--regexp
  "\\`/\\(chat\\|close\\)\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+#?\\([^ \t\n]+\\)\\)?\\s-*\\'"
  "/chat or /close, and the agent's name after it, if given.")

;; ITS THREAD
(defun agent-workspace-telegram-crew-chat-p (agent)
  "Non-nil if AGENT's thread opens on demand:
its crew linked and on demand, it not a lead."
  (and (agent-workspace-telegram-group (agent-workspace-agent-project agent))
       (not (agent-workspace-telegram-crew-own-topic-p agent))))

(defun agent-workspace-telegram-crew-thread (agent)
  "AGENT's thread, opened on demand, if it's open: (:thread ID...)."
  (and (agent-workspace-telegram-crew-chat-p agent)
       (agent-workspace-telegram-crew-topics--get (agent-workspace-agent-project agent) (agent-workspace-agent-name agent))))

(defun agent-workspace-telegram-crew-threads-card-line (agent chat)
  "What AGENT's card in group CHAT's Agents topic says of its thread.
In Telegram's HTML: open, linked; else nil."
  (when-let* ((topic (agent-workspace-telegram-crew-thread agent))
              (url (agent-workspace-telegram-crew-board--topic-link chat (plist-get topic :thread))))
    (format "💬 <a href=\"%s\">its chat</a> is open" url)))

(defun agent-workspace-telegram-crew-threads-buttons (agent)
  "AGENT's card's row for its thread, on demand:
Close chat while it's open, else Chat; nil if it has a topic of its own."
  (when (agent-workspace-telegram-crew-chat-p agent)
    (list (if (agent-workspace-telegram-crew-thread agent) '("✕ Close chat" . "close") '("💬 Chat" . "chat")))))

(defun agent-workspace-telegram-crew-threads--card (agent)
  "AGENT's message in the Agents topic brought up to date at once.
Its thread opened or closed: its line and buttons."
  (when (fboundp 'agent-workspace-telegram-crew-listing-update)
    (agent-workspace-telegram-crew-listing-update 'agents agent t t)))

(defun agent-workspace-telegram-crew-threads--say (format-string &rest args)
  "FORMAT-STRING with ARGS said where you asked, a sentence."
  (agent-workspace-telegram-bot-say (concat (apply #'format format-string args) ".")))

;; OPENED
(defun agent-workspace-telegram-crew-chat (agent)
  "Open AGENT's thread (see above): made, or reopened; said where you asked."
  (let ((name (agent-workspace-agent-name agent))
        (title (agent-workspace-telegram-crew-topics--title agent)))
    (cond ((not (agent-workspace-telegram-group (agent-workspace-agent-project agent)))
           (agent-workspace-telegram-crew-threads--say "%s's crew isn't linked to a group" name))
          ((not (agent-workspace-telegram-crew-chat-p agent))
           (agent-workspace-telegram-crew-threads--say "%s has a topic of its own: %s" name title))
          ((agent-workspace-telegram-crew-thread agent)
           (agent-workspace-telegram-crew-topic agent #'ignore)
           (agent-workspace-telegram-crew-threads--say "%s's chat is open: its topic, %s" name title))
          (t
           (agent-workspace-telegram-crew-topic agent (lambda (_chat thread)
                                            (when thread
                                              (agent-workspace-telegram-crew-threads--card agent))))
           (agent-workspace-telegram-crew-threads--say "Opening %s's chat: its topic, %s" name title)))))

(defun agent-workspace-telegram-crew-threads--made-h (agent chat thread)
  "AGENT's topic THREAD just made in CHAT: what it's for, said there.
In `agent-workspace-telegram-crew-topic-made-functions': its thread,
opened on demand: what it's for, with its Close chat button."
  (unless (agent-workspace-telegram-crew-own-topic-p agent)
    (let ((name (agent-workspace-agent-name agent)))
      (agent-workspace-telegram-bot--enqueue
       "sendMessage"
       (list :chat_id chat :message_thread_id thread
             :text (format "Write here to talk to %s (%s). Close the chat when you're done: this topic goes, %s back to its card in Agents."
                           name (agent-workspace-agent-role agent) name)
             :reply_markup (agent-workspace-telegram-crew-cards--keyboard agent '((("✕ Close chat" . "close")))))
       #'ignore))))

(add-hook 'agent-workspace-telegram-crew-topic-made-functions #'agent-workspace-telegram-crew-threads--made-h)

;; CLOSED
(defun agent-workspace-telegram-crew-close (agent)
  "Close AGENT's thread (see above):
its topic deleted, what waits for you there asked again elsewhere; said where
you asked, unless in the thread."
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (chat (agent-workspace-telegram-group project))
         (topic (agent-workspace-telegram-crew-thread agent))
         (thread (plist-get topic :thread)))
    (cond ((not chat)
           (agent-workspace-telegram-crew-threads--say "%s's crew isn't linked to a group" name))
          ((not (agent-workspace-telegram-crew-chat-p agent))
           (agent-workspace-telegram-crew-threads--say "%s has a topic of its own: it stays" name))
          ((not topic)
           (agent-workspace-telegram-crew-threads--say "%s has no chat open" name))
          (t
           (let ((waiting (agent-workspace-telegram-bot-topic-waiting chat thread))
                 (here (and (not (agent-workspace-telegram-bot-popup-p))
                            (equal agent-workspace-telegram-bot--reply-chat chat)
                            (eql agent-workspace-telegram-bot--reply-thread thread))))
             (agent-workspace-telegram-crew-topics--delete project name)
             ;; Its hand to Requests; the rest to General, labelled.
             (agent-workspace-telegram--hand-move agent)
             (dolist (handle waiting)
               (unless (plist-get (gethash handle agent-workspace-telegram-bot--handles) :answered)
                 (agent-workspace-telegram-bot-move handle nil (agent-workspace-telegram--agent-name agent))))
             (agent-workspace-telegram-crew-threads--card agent)
             (unless here
               (agent-workspace-telegram-crew-threads--say "Closed %s's chat: it's back on its card in Agents" name)))))))

;; /CHAT AND /CLOSE
(defun agent-workspace-telegram-crew-threads--command-h (message &optional _about)
  "Your MESSAGE, /chat or /close (see above):
done in a linked group, the agent its name's, else its topic's; elsewhere, where
to send it said.  Non-nil if it took it
\(`agent-workspace-telegram-bot-message-functions')."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match agent-workspace-telegram-crew-threads--regexp text)
      (let* ((command (match-string 1 text))
             (name (or (match-string 2 text) ""))
             (chat (plist-get (plist-get message :chat) :id))
             (thread (plist-get message :message_thread_id))
             (agent (and (agent-workspace-telegram-group-crew chat)
                         (agent-workspace-telegram-crew-commands--agent command chat thread name))))
        (cond ((not (agent-workspace-telegram-group-crew chat))
               (agent-workspace-telegram-bot-say (format "Send /%s in its crew's group: /%s NAME, or in the agent's chat." command command)))
              ((stringp agent) (agent-workspace-telegram-bot-say agent))
              ((equal command "chat") (agent-workspace-telegram-crew-chat agent))
              (t (agent-workspace-telegram-crew-close agent)))
        t))))

(add-hook 'agent-workspace-telegram-bot-message-functions #'agent-workspace-telegram-crew-threads--command-h -55)

;; THE MODE CHANGING
(defun agent-workspace-telegram-crew-threads--lay-out (project &optional sweep)
  "PROJECT's crew's agents' topics laid out as its mode says.
Their cards' buttons with them (it linked, open in Emacs, its agents
there).  SWEEP,
on demand: the topics of agents no longer in the crew deleted too, but
threads (a topic made per agent, closed as it left).  The mode it was
laid out in before, or nil (none yet)."
  (when-let* (((and (agent-workspace-telegram-group project) (featurep 'agent-workspace-core)
                    (fboundp 'agent-workspace-agents)))
              (agents (agent-workspace-agents project)))
    (dolist (agent agents)
      (agent-workspace-telegram-crew-topics-lay-out agent))
    (when (and sweep (eq (agent-workspace-telegram-crew-threads-of project) 'on-demand))
      (dolist (topic (agent-workspace-telegram-group-topics project))
        (unless (or (plist-get (cdr topic) :chat)
                    (seq-find (lambda (agent) (equal (agent-workspace-agent-name agent) (car topic))) agents))
          (agent-workspace-telegram-crew-topics--delete project (car topic)))))
    (mapc #'agent-workspace-telegram-crew-threads--card agents)
    (prog1 (gethash project agent-workspace-telegram-crew-threads--laid-out)
      (puthash project (agent-workspace-telegram-crew-threads-of project) agent-workspace-telegram-crew-threads--laid-out))))

(defun agent-workspace-telegram-crew-threads--setting-h (project package key)
  "PROJECT's crew's setting KEY of PACKAGE changed.
In `agent-workspace-crew-setting-functions': Telegram's threads, its
agents' topics laid out again, said in its group's General if its mode
is another now."
  (when-let* (((and (eq package 'telegram) (eq key 'threads)))
              (project (seq-find (lambda (crew) (equal (file-name-as-directory (expand-file-name crew))
                                                       (file-name-as-directory (expand-file-name project))))
                                 (mapcar #'car (agent-workspace-telegram-groups--read))))
              (chat (agent-workspace-telegram-group project)))
    ;; Its agents gone swept only in a crew laid out already: as a crew opens,
    ;; its settings come before its agents.
    (let ((was (agent-workspace-telegram-crew-threads--lay-out
                project (gethash project agent-workspace-telegram-crew-threads--laid-out)))
          (mode (agent-workspace-telegram-crew-threads-of project)))
      (when (and (agent-workspace-telegram-bot-paired-p) (not (eq was mode)))
        (agent-workspace-telegram-bot-send
         (if (eq mode 'on-demand)
             "Your agents' chats are on demand now: press 💬 Chat on an agent's message in Agents (or send /chat NAME) to open its thread. Leads keep their own topics."
           "Every agent has its own topic again.")
         :chat chat)))))

(defun agent-workspace-telegram-crew-threads--linked-h (project _chat)
  "PROJECT's crew just linked: its topics laid out in its mode, kept.
In `agent-workspace-telegram-group-linked-functions'.  Its topics laid out in
its mode (agent-workspace-telegram-crew-topics.el), kept."
  (puthash project (agent-workspace-telegram-crew-threads-of project) agent-workspace-telegram-crew-threads--laid-out))

(add-hook 'agent-workspace-telegram-group-linked-functions #'agent-workspace-telegram-crew-threads--linked-h)

(defun agent-workspace-telegram-crew-threads--forget (project &rest _)
  "PROJECT's crew no longer linked, or closing: how it was laid out forgotten.
In `agent-workspace-telegram-group-unlinked-functions', or closing
\(`agent-workspace-closing-functions'): how it was laid out forgotten."
  (remhash project agent-workspace-telegram-crew-threads--laid-out))

(add-hook 'agent-workspace-telegram-group-unlinked-functions #'agent-workspace-telegram-crew-threads--forget)

(defun agent-workspace-telegram-crew-threads--started-h ()
  "The bot started:
each linked crew open in Emacs laid out (its mode changed meanwhile: the
default's)."
  (dolist (project (and (featurep 'agent-workspace-core) (fboundp 'agent-workspace-crews) (agent-workspace-crews)))
    (agent-workspace-telegram-crew-threads--lay-out project)))

(add-hook 'agent-workspace-telegram-bot-started-functions #'agent-workspace-telegram-crew-threads--started-h 90)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh): each
;; linked crew laid out now.
(when (agent-workspace-telegram-bot-polling-p)
  (agent-workspace-telegram-crew-threads--started-h))

(provide 'agent-workspace-telegram-crew-threads)

;;; agent-workspace-telegram-crew-threads.el ends here
