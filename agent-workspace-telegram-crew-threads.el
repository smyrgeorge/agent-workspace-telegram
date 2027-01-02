;;; agent-workspace-telegram-crew-threads.el --- An agent's thread in its crew's group  -*- lexical-binding: t; -*-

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

;; An agent's thread (agent-workspace-telegram.el, AN AGENT'S THREAD).  Loaded
;; by agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-topics.el (the topics),
;; agent-workspace-telegram-crew-cards.el and
;; agent-workspace-telegram-crew-agents.el (its card),
;; agent-workspace-telegram-crew-commands.el (its buttons' presses).
;;
;; An agent not a lead has no topic until you open its thread, with 💬 Chat on
;; its card (its message in the Agents topic, or /status's), or /chat NAME
;; anywhere in the group.  Its topic made
;; (agent-workspace-telegram-crew-topics.el: named and coloured as an agent's
;; topic is; one closed with its crew, reopened), its first message what it's
;; for, with a Close chat button; its card then links it, its Chat button now
;; Close chat.  From then on what you write there goes to the agent, and its
;; answers, its questions and its live message come there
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
;; A lead (`agent-workspace-telegram-crew-lead-p'): a topic of its own, always;
;; no Chat nor Close chat on its card, /chat says where it is, /close that it
;; stays.
;;
;; AS THE BOT STARTS (and this file is loaded into a running Emacs), each
;; linked crew's topics are laid out
;; (`agent-workspace-telegram-crew-topics-lay-out'), its cards' buttons with
;; them: a group from when each agent had a topic of its own.

;;; Code:

(require 'subr-x)
(require 'agent-workspace-telegram-crew-commands)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-role-text "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(defvar agent-workspace-telegram-bot--reply-chat)
(defvar agent-workspace-telegram-bot--reply-thread)

(defconst agent-workspace-telegram-crew-threads--regexp
  "\\`/\\(chat\\|close\\)\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+#?\\([^ \t\n]+\\)\\)?\\s-*\\'"
  "/chat or /close, and the agent's name after it, if given.")

;; ITS THREAD
(defun agent-workspace-telegram-crew-chat-p (agent)
  "Non-nil if AGENT's topic is a thread you open: its crew linked, it no lead."
  (and (agent-workspace-telegram-group (agent-workspace-agent-project agent))
       (not (agent-workspace-telegram-crew-lead-p agent))))

(defun agent-workspace-telegram-crew-thread (agent)
  "AGENT's thread, if you opened it: (:thread ID...)."
  (and (agent-workspace-telegram-crew-chat-p agent)
       (agent-workspace-telegram-crew-topics--get (agent-workspace-agent-project agent) (agent-workspace-agent-name agent))))

(defun agent-workspace-telegram-crew-threads-card-line (agent chat)
  "What AGENT's card in group CHAT's Agents topic says of its thread.
In Telegram's HTML: open, linked; else nil."
  (when-let* ((topic (agent-workspace-telegram-crew-thread agent))
              (url (agent-workspace-telegram-crew-board--topic-link chat (plist-get topic :thread))))
    (format "💬 <a href=\"%s\">its chat</a> is open" url)))

(defun agent-workspace-telegram-crew-threads-buttons (agent)
  "AGENT's card's row for its thread:
Close chat while it's open, else Chat; nil for a lead, its topic its own."
  (when (agent-workspace-telegram-crew-chat-p agent)
    (list (if (agent-workspace-telegram-crew-thread agent) '("✕ Close chat" . "close") '("💬 Chat" . "chat")))))

(defun agent-workspace-telegram-crew-threads--card (agent)
  "AGENT's message in the Agents topic brought up to date at once.
Its thread opened or closed: its line and buttons."
  (when (fboundp 'agent-workspace-telegram-crew-listing-update)
    (agent-workspace-telegram-crew-listing-update 'agents agent t t)))

;; OPENED
(defun agent-workspace-telegram-crew-chat (agent)
  "Open AGENT's thread (see above): made, or reopened; said where you asked."
  (let ((name (agent-workspace-agent-name agent))
        (title (agent-workspace-telegram-crew-topics--title agent)))
    (cond ((not (agent-workspace-telegram-group (agent-workspace-agent-project agent)))
           (agent-workspace-telegram--crew-say "%s's crew isn't linked to a group" name))
          ((not (agent-workspace-telegram-crew-chat-p agent))
           (agent-workspace-telegram--crew-say "%s has a topic of its own: %s" name title))
          ((agent-workspace-telegram-crew-thread agent)
           (agent-workspace-telegram-crew-topic agent #'ignore)
           (agent-workspace-telegram--crew-say "%s's chat is open: its topic, %s" name title))
          (t
           (agent-workspace-telegram-crew-topic agent (lambda (_chat thread)
                                            (when thread
                                              (agent-workspace-telegram-crew-threads--card agent))))
           (agent-workspace-telegram--crew-say "Opening %s's chat: its topic, %s" name title)))))

(defun agent-workspace-telegram-crew-threads--made-h (agent chat thread)
  "AGENT's topic THREAD just made in CHAT: what it's for, said there.
In `agent-workspace-telegram-crew-topic-made-functions': a thread's, with its
Close chat button; a lead's own topic has its own line
\(agent-workspace-telegram-crew-talk.el)."
  (unless (agent-workspace-telegram-crew-lead-p agent)
    (let ((name (agent-workspace-agent-name agent)))
      (agent-workspace-telegram-bot--enqueue
       "sendMessage"
       (list :chat_id chat :message_thread_id thread
             :text (format "Write here to talk to %s (%s). Close the chat when you're done: this topic goes, %s back to its card in Agents."
                           name (agent-workspace-role-text agent) name)
             :reply_markup (agent-workspace-telegram-crew-cards--keyboard agent '((("✕ Close chat" . "close")))))
       #'ignore))))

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
           (agent-workspace-telegram--crew-say "%s's crew isn't linked to a group" name))
          ((not (agent-workspace-telegram-crew-chat-p agent))
           (agent-workspace-telegram--crew-say "%s has a topic of its own: it stays" name))
          ((not topic)
           (agent-workspace-telegram--crew-say "%s has no chat open" name))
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
               (agent-workspace-telegram--crew-say "Closed %s's chat: it's back on its card in Agents" name)))))))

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

;; AS THE BOT STARTS
(defun agent-workspace-telegram-crew-threads--started-h ()
  "The bot started: each linked crew's topics laid out, its cards with them.
In `agent-workspace-telegram-bot-started-functions'."
  (dolist (project (and (featurep 'agent-workspace-core) (fboundp 'agent-workspace-crews) (agent-workspace-crews)))
    (when (agent-workspace-telegram-group project)
      (let ((agents (agent-workspace-agents project)))
        (mapc #'agent-workspace-telegram-crew-topics-lay-out agents)
        (mapc #'agent-workspace-telegram-crew-threads--card agents)))))

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh): each
;; linked crew laid out now.
(when (agent-workspace-telegram-bot-polling-p)
  (agent-workspace-telegram-crew-threads--started-h))

(provide 'agent-workspace-telegram-crew-threads)

;;; agent-workspace-telegram-crew-threads.el ends here
