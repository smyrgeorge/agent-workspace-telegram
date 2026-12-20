;;; agent-workspace-telegram-groups.el --- A crew's Telegram group, linked to it by /link  -*- lexical-binding: t; -*-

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

;; A crew's group (agent-workspace-telegram.el, A CREW'S GROUP): a Telegram
;; group of yours, its topics on, the bot an admin with Manage Topics, linked to
;; one crew (Agent workspace's) by /link from you there.  Loaded by
;; agent-workspace-telegram-parts.el.
;;
;; LINKED: `agent-workspace-telegram-groups-file' keeps the links, with the
;; bot's id (a new bot has none: its own to make): each crew's project, its
;; group's chat id and title (renamed in Telegram, or /link sent there again: as
;; it is now), its agents' topics (agent-workspace-telegram-crew-topics.el; on
;; demand, their threads: agent-workspace-telegram-crew-threads.el), its Agents,
;; Monitors, Issues and Pulse topics and their messages
;; (agent-workspace-telegram-crew-agents.el,
;; agent-workspace-telegram-crew-monitors.el,
;; agent-workspace-telegram-crew-issues.el,
;; agent-workspace-telegram-crew-pulse.el).  A group per crew, a crew per group.
;; In one tap, M-x agent-workspace-telegram-crew-link
;; (agent-workspace-telegram-crew-link.el): /link is for a group set up by hand.
;; The bot hears you in a linked group
;; (`agent-workspace-telegram-bot-group-functions'), you alone.
;;
;; /link (from you, in a group): its topics on (its chat says is_forum) and the
;; bot an admin with Manage Topics (getChatMember) checked, else said what to
;; turn on; then the crews open in Emacs as buttons, the one pressed linked (a
;; crew linked elsewhere, or this group to another crew: moved, said).  /unlink
;; there, or M-x agent-workspace-telegram-crew-unlink, undoes it.
;; `agent-workspace-telegram-group-linked-functions' and
;; `agent-workspace-telegram-group-unlinked-functions' are told.
;;
;; THE MENUS: a linked group has its own (the crew's commands: /status, /sleep,
;; /wake, /loop, /reset, /stop, /show, /pulse, /chat, /close), set as it's
;; linked and as the bot starts, deleted as it's unlinked; the groups not
;; linked, /link alone.
;;
;; THE BOT ADDED OR REMOVED: added by you to a group not linked, it says how to
;; link it; made an admin, to /link; removed from a linked group (or unable to
;; write there), the link goes, said.  Added by anyone else, it left already
;; (agent-workspace-telegram-bot.el).
;;
;; THE OLD PINS: a link kept from before has the crew's board, pinned in
;; General, and its agents' cards, pinned in their topics (:board, :cards: their
;; messages).  As the bot starts, each is deleted, its pin with it; refused
;; (Telegram won't delete every old message), unpinned and left saying it's no
;; longer updated, its buttons gone; gone already, nothing.  Then dropped from
;; the link: once.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-questions)

;; Defined by later parts, loaded after this one.
(declare-function agent-workspace-telegram-crew-link-expected-p "agent-workspace-telegram-crew-link")

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-telegram-crew-link-expected-p "crew-link")

(defvar agent-workspace-telegram-groups--links nil
  "The crews' groups:
\((PROJECT :chat ID :title TITLE)...), from
`agent-workspace-telegram-groups-file'.")
(defvar agent-workspace-telegram-groups--read nil "Non-nil once `agent-workspace-telegram-groups-file' was read.")

(defvar agent-workspace-telegram-group-linked-functions nil
  "Functions called with (PROJECT CHAT)
once PROJECT's crew is linked to group CHAT (its id).")

(defvar agent-workspace-telegram-group-unlinked-functions nil
  "Functions called with (PROJECT CHAT)
once PROJECT's crew is no longer linked to group CHAT (its id).")

(defconst agent-workspace-telegram-group-commands
  '(("status" . "The crew's board; in an agent's topic, its card")
    ("sleep" . "Put the agent to sleep: in its topic, or /sleep NAME")
    ("wake" . "Wake the agent: in its topic, or /wake NAME")
    ("loop" . "The agent's loop: /loop on, /loop off, /loop (whether it's on)")
    ("reset" . "Start the agent fresh: in its topic, or /reset NAME")
    ("stop" . "Stop the agent's turn, its context kept: in its topic, or /stop NAME")
    ("show" . "An issue in full: /show ID (the Issues topic shows the ids)")
    ("pulse" . "The crew's pulse: what it closed, what it costs, where work waits")
    ("chat" . "On demand: open the agent's thread, /chat NAME")
    ("close" . "On demand: close the agent's thread, in it"))
  "The bot's commands in a linked group, its own menu.
/link and /unlink still work typed.")

(defconst agent-workspace-telegram-group-link-commands
  '(("link" . "Link this group to a crew of yours, open in Emacs"))
  "The bot's commands in the groups not linked, their menu.")

;; KEPT
(defun agent-workspace-telegram-groups--read ()
  "The links, from `agent-workspace-telegram-groups-file' (once).
Only the current bot's."
  (unless agent-workspace-telegram-groups--read
    (setq agent-workspace-telegram-groups--read t
          agent-workspace-telegram-groups--links
          (let ((kept (and (file-readable-p agent-workspace-telegram-groups-file)
                           (ignore-errors
                             (with-temp-buffer
                               (insert-file-contents agent-workspace-telegram-groups-file)
                               (read (current-buffer)))))))
            (and (equal (plist-get kept :bot-id) (agent-workspace-telegram-bot-id))
                 (plist-get kept :links)))))
  agent-workspace-telegram-groups--links)

(defun agent-workspace-telegram-groups--save ()
  "The links kept in `agent-workspace-telegram-groups-file', with the bot's id."
  (make-directory (file-name-directory agent-workspace-telegram-groups-file) t)
  (with-temp-file agent-workspace-telegram-groups-file
    (insert ";; The crews' Telegram groups (agent-workspace-telegram-groups.el): no secret.\n")
    (prin1 (list :bot-id (agent-workspace-telegram-bot-id) :links agent-workspace-telegram-groups--links) (current-buffer))
    (insert "\n")))

(defun agent-workspace-telegram-group (project)
  "The group PROJECT's crew is linked to (its chat id), or nil."
  (plist-get (cdr (assoc project (agent-workspace-telegram-groups--read))) :chat))

(defun agent-workspace-telegram-group-crew (chat)
  "The project whose crew group CHAT (its id) is linked to, or nil."
  (car (seq-find (lambda (link) (equal (plist-get (cdr link) :chat) chat))
                 (agent-workspace-telegram-groups--read))))

(defun agent-workspace-telegram-group-title (project)
  "The title of PROJECT's crew's group, as it was when linked."
  (plist-get (cdr (assoc project (agent-workspace-telegram-groups--read))) :title))

(defun agent-workspace-telegram-group-topics (project)
  "The topics of PROJECT's crew's agents in its group, kept with its link:
\((NAME :thread ID :closed BOOL)...)."
  (plist-get (cdr (assoc project (agent-workspace-telegram-groups--read))) :topics))

(defun agent-workspace-telegram-group-set-topics (project topics)
  "The topics of PROJECT's crew's agents now TOPICS, kept if it's linked.
See `agent-workspace-telegram-group-topics'."
  (agent-workspace-telegram-groups--set project :topics topics))

(defun agent-workspace-telegram-group-listing (project prop)
  "A listing topic of PROJECT's crew's group, kept under PROP, or nil.
Kept with its link (agent-workspace-telegram-crew-listing.el): (:thread ID
:closed BOOL :icon ICON :messages ((KEY :id ID :text TEXT :footer KIND)...)), or
nil."
  (plist-get (cdr (assoc project (agent-workspace-telegram-groups--read))) prop))

(defun agent-workspace-telegram-group-set-listing (project prop listing)
  "The listing topic of PROJECT's crew's group under PROP now LISTING.
Kept, if it's linked (see `agent-workspace-telegram-group-listing')."
  (agent-workspace-telegram-groups--set project prop listing))

(defun agent-workspace-telegram-group-agents (project)
  "The Agents topic of PROJECT's crew's group, kept with its link.
See agent-workspace-telegram-crew-agents.el; as
`agent-workspace-telegram-group-listing'."
  (agent-workspace-telegram-group-listing project :agents))

(defun agent-workspace-telegram-group-monitors (project)
  "The Monitors topic of PROJECT's crew's group, kept with its link.
See agent-workspace-telegram-crew-monitors.el; as
`agent-workspace-telegram-group-listing'."
  (agent-workspace-telegram-group-listing project :monitors))

(defun agent-workspace-telegram-groups--set (project prop value)
  "PROP of PROJECT's link (:title, :topics, :agents, :monitors) now VALUE:
kept, if it's linked."
  (when-let* ((link (assoc project (agent-workspace-telegram-groups--read))))
    (setcdr link (plist-put (cdr link) prop value))
    (agent-workspace-telegram-groups--save)))

(defun agent-workspace-telegram-project-name (dir)
  "The name of DIR's project: its git root's, else DIR's."
  (let ((root (or (and (not (file-remote-p dir)) (locate-dominating-file dir ".git")) dir)))
    (file-name-nondirectory (directory-file-name (expand-file-name root)))))

(defun agent-workspace-telegram-crew-name (project)
  "PROJECT's crew as Telegram names it: crew · NAME."
  (format "crew · %s" (agent-workspace-telegram-project-name project)))

(add-hook 'agent-workspace-telegram-bot-group-functions #'agent-workspace-telegram-group-crew)

;; LINKING
(defun agent-workspace-telegram-groups--say (chat thread text)
  "TEXT to group CHAT (its id), in topic THREAD (nil: its General)."
  (agent-workspace-telegram-bot-send text :chat chat :thread thread))

(defun agent-workspace-telegram-groups--crews ()
  "The projects whose crews are open in Emacs."
  (and (featurep 'agent-workspace-core) (agent-workspace-crews)))

(defun agent-workspace-telegram-groups--link-ask (message)
  "/link in MESSAGE's group: checked, then the crews to link it to, as buttons."
  (let* ((chat (plist-get message :chat))
         (id (plist-get chat :id))
         (thread (plist-get message :message_thread_id)))
    (cond
     ((equal (plist-get chat :type) "private")
      (agent-workspace-telegram-bot-say "Send /link in the group you want a crew in: your group, its topics on, me an admin with Manage Topics."))
     ((not (plist-get chat :is_forum))
      (agent-workspace-telegram-groups--say id thread "Turn this group's topics on first (its settings: Topics), then send /link again."))
     (t
      (agent-workspace-telegram-bot-call
       "getChatMember" (list :chat_id id :user_id (agent-workspace-telegram-bot-id))
       (lambda (answer)
         (let ((member (plist-get answer :result))
               (crews (agent-workspace-telegram-groups--crews)))
           (cond
            ((not (and (equal (plist-get member :status) "administrator") (plist-get member :can_manage_topics)))
             (agent-workspace-telegram-groups--say id thread "Make me an admin of this group, with Manage Topics (its settings: Administrators), then send /link again."))
            ((null crews)
             (agent-workspace-telegram-groups--say id thread "No crew is open in Emacs: open one (M-x agent-workspace-open in its project), then send /link again."))
            (t
             (let (handle)
               (setq handle
                     (agent-workspace-telegram-bot-send
                      "Link this group to which crew?"
                      :chat id :thread thread
                      :buttons (append (mapcar (lambda (project) (list (cons (agent-workspace-telegram-crew-name project) project)))
                                               crews)
                                       (list (list (cons "Cancel" :cancel))))
                      :callback (lambda (value _about)
                                  (if (eq value :cancel)
                                      (agent-workspace-telegram-bot-settled handle "Not linked")
                                    (agent-workspace-telegram-bot-settled handle (format "Linked to %s" (agent-workspace-telegram-crew-name value)))
                                    (agent-workspace-telegram-groups--link value chat thread)))))))))))))))

(defun agent-workspace-telegram-groups--link (project chat thread)
  "Group CHAT (Telegram's) linked to PROJECT's crew, said there (in topic THREAD)
and in Emacs; the crew's group before, or the group's crew before, unlinked.
Linked there already: its title kept as it is now."
  (let* ((id (plist-get chat :id))
         (title (or (plist-get chat :title) (format "%s" id)))
         (before-group (agent-workspace-telegram-group project))
         (before-crew (agent-workspace-telegram-group-crew id))
         (said nil))
    (when (and before-crew (not (equal before-crew project)))
      (agent-workspace-telegram-groups--unlink before-crew)
      (push (format "It was %s's: no longer." (agent-workspace-telegram-crew-name before-crew)) said))
    (when (and before-group (not (equal before-group id)))
      (let ((old-title (agent-workspace-telegram-group-title project)))
        (agent-workspace-telegram-groups--unlink project)
        (agent-workspace-telegram-groups--say before-group nil (format "%s is in another group now: this one is unlinked."
                                                           (agent-workspace-telegram-crew-name project)))
        (push (format "Its group was %s: no longer." old-title) said)))
    (if (equal before-group id)
        ;; Linked there already: its title as it is now (renamed meanwhile).
        (agent-workspace-telegram-groups--set project :title title)
      (setq agent-workspace-telegram-groups--links
            (cons (list project :chat id :title title) (assoc-delete-all project (agent-workspace-telegram-groups--read))))
      (agent-workspace-telegram-groups--save)
      (run-hook-with-args 'agent-workspace-telegram-group-linked-functions project id))
    (message "Telegram: %s linked to the group %s" (agent-workspace-telegram-crew-name project) title)
    (agent-workspace-telegram-groups--say id thread
                              (string-join (cons (format "Linked to %s: its agents come here, a topic each."
                                                         (agent-workspace-telegram-crew-name project))
                                                 (nreverse said))
                                           " "))))

(defun agent-workspace-telegram-groups--unlink (project)
  "PROJECT's crew no longer linked to its group: its id, or nil."
  (when-let* ((chat (agent-workspace-telegram-group project)))
    (setq agent-workspace-telegram-groups--links (assoc-delete-all project (agent-workspace-telegram-groups--read)))
    (agent-workspace-telegram-groups--save)
    (run-hook-with-args 'agent-workspace-telegram-group-unlinked-functions project chat)
    chat))

(defun agent-workspace-telegram-groups--unlink-here (message)
  "/unlink in MESSAGE's group."
  (let* ((id (plist-get (plist-get message :chat) :id))
         (thread (plist-get message :message_thread_id))
         (project (agent-workspace-telegram-group-crew id)))
    (if (not project)
        (agent-workspace-telegram-groups--say id thread "This group isn't linked to a crew: /link links it.")
      (agent-workspace-telegram-groups--unlink project)
      (message "Telegram: %s unlinked from its group" (agent-workspace-telegram-crew-name project))
      (agent-workspace-telegram-groups--say id thread (format "Unlinked from %s." (agent-workspace-telegram-crew-name project))))))

(defun agent-workspace-telegram-crew-unlink (project)
  "Unlink PROJECT's crew from its Telegram group (read: the crews linked)."
  (interactive
   (let ((choices (or (mapcar (lambda (link) (cons (format "%s (%s)" (agent-workspace-telegram-crew-name (car link))
                                                           (plist-get (cdr link) :title))
                                                   (car link)))
                              (agent-workspace-telegram-groups--read))
                      (user-error "No crew is linked to a Telegram group"))))
     (list (cdr (assoc (completing-read "Unlink from its Telegram group: " choices nil t) choices)))))
  (when-let* ((chat (agent-workspace-telegram-groups--unlink project)))
    (agent-workspace-telegram-groups--say chat nil (format "Unlinked from %s, in Emacs." (agent-workspace-telegram-crew-name project)))
    (message "Telegram: %s unlinked from its group" (agent-workspace-telegram-crew-name project))))

;; /LINK, /UNLINK
(defun agent-workspace-telegram-groups--command-h (message &optional _about)
  "Your MESSAGE, /link or /unlink: done.
Non-nil if it was one (in `agent-workspace-telegram-bot-message-functions',
before the others, and
`agent-workspace-telegram-bot-unlinked-message-functions')."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match "\\`/\\(link\\|unlink\\)\\(?:@[A-Za-z0-9_]+\\)?\\s-*\\'" text)
      (if (equal (match-string 1 text) "link")
          (agent-workspace-telegram-groups--link-ask message)
        (if (equal (plist-get (plist-get message :chat) :type) "private")
            (agent-workspace-telegram-bot-say "Send /unlink in the group, or M-x agent-workspace-telegram-crew-unlink in Emacs.")
          (agent-workspace-telegram-groups--unlink-here message)))
      t)))

(add-hook 'agent-workspace-telegram-bot-message-functions #'agent-workspace-telegram-groups--command-h -60)
(add-hook 'agent-workspace-telegram-bot-unlinked-message-functions #'agent-workspace-telegram-groups--command-h)

;; THE MENUS
;; Telegram gives a group one menu, General's and its topics' alike. A linked
;; group has its own (setMyCommands, scope chat): its crew's commands; the
;; groups not linked (all_group_chats), /link alone.
(defun agent-workspace-telegram-groups--menu (commands)
  "COMMANDS ((NAME . WHAT)...) as setMyCommands takes them."
  (mapcar (lambda (c) (list :command (car c) :description (cdr c))) commands))

(defun agent-workspace-telegram-groups--menu-set (chat)
  "Linked group CHAT's own menu: its crew's commands."
  (agent-workspace-telegram-bot-call "setMyCommands"
                         (list :commands (agent-workspace-telegram-groups--menu agent-workspace-telegram-group-commands)
                               :scope (list :type "chat" :chat_id chat))))

(defun agent-workspace-telegram-groups--register-commands ()
  "The groups' menus: /link in those not linked, each linked one's own."
  (agent-workspace-telegram-bot-call "setMyCommands"
                         (list :commands (agent-workspace-telegram-groups--menu agent-workspace-telegram-group-link-commands)
                               :scope (list :type "all_group_chats")))
  (dolist (link (agent-workspace-telegram-groups--read))
    (agent-workspace-telegram-groups--menu-set (plist-get (cdr link) :chat))))

(add-hook 'agent-workspace-telegram-bot-started-functions #'agent-workspace-telegram-groups--register-commands)
(add-hook 'agent-workspace-telegram-bot-paired-functions #'agent-workspace-telegram-groups--register-commands)

(defun agent-workspace-telegram-groups--menu-linked-h (_project chat)
  "A crew linked to group CHAT: its menu, the crew's commands."
  (when (agent-workspace-telegram-bot-paired-p)
    (agent-workspace-telegram-groups--menu-set chat)))

(defun agent-workspace-telegram-groups--menu-unlinked-h (_project chat)
  "A crew unlinked from group CHAT: its own menu gone (the groups' again:
/link)."
  (when (agent-workspace-telegram-bot-paired-p)
    (agent-workspace-telegram-bot-call "deleteMyCommands" (list :scope (list :type "chat" :chat_id chat)))))

(add-hook 'agent-workspace-telegram-group-linked-functions #'agent-workspace-telegram-groups--menu-linked-h)
(add-hook 'agent-workspace-telegram-group-unlinked-functions #'agent-workspace-telegram-groups--menu-unlinked-h)

;; THE BOT ADDED OR REMOVED
(defun agent-workspace-telegram-groups--membership-h (chat _from status old)
  "The bot's membership in CHAT (Telegram's)
now STATUS, OLD before (`agent-workspace-telegram-bot-membership-functions'):
removed from a linked group, unlinked, said; added by you, or made an admin, how
to link it said (not when a link of M-x agent-workspace-telegram-crew-link
brought it there: that says what's next)."
  (let* ((id (plist-get chat :id))
         (project (agent-workspace-telegram-group-crew id))
         (in '("member" "administrator" "creator" "restricted")))
    (cond
     ((not (member status in))
      (when project
        (agent-workspace-telegram-groups--unlink project)
        (display-warning 'telegram (format "The bot is no longer in %s's group (%s): unlinked"
                                           (agent-workspace-telegram-crew-name project) (or (plist-get chat :title) id))
                         :warning)))
     (project)
     ;; Brought there by M-x agent-workspace-telegram-crew-link: the link says
     ;; what's next (agent-workspace-telegram-crew-link.el).
     ((agent-workspace-telegram-crew-link-expected-p id))
     ((not (member old in))
      (agent-workspace-telegram-groups--say id nil "To talk to a crew here: turn this group's topics on (its settings: Topics), make me an admin with Manage Topics, then send /link."))
     ((and (equal status "administrator") (not (equal old "administrator")))
      (agent-workspace-telegram-groups--say id nil "Now send /link to link this group to a crew.")))))

(add-hook 'agent-workspace-telegram-bot-membership-functions #'agent-workspace-telegram-groups--membership-h)

;; RENAMED IN TELEGRAM
(defun agent-workspace-telegram-groups--changed-h (message)
  "A group renamed: a linked one's new title kept.
MESSAGE's :new_chat_title
\(`agent-workspace-telegram-bot-chat-changed-functions'), as /status and
\[agent-workspace-telegram-crew-unlink] say it."
  (when-let* ((title (plist-get message :new_chat_title))
              (project (agent-workspace-telegram-group-crew (plist-get (plist-get message :chat) :id))))
    (agent-workspace-telegram-groups--set project :title title)))

(add-hook 'agent-workspace-telegram-bot-chat-changed-functions #'agent-workspace-telegram-groups--changed-h)

;; THE OLD PINS
(defconst agent-workspace-telegram-groups--old-pin-text
  "No longer updated: /status sends what's going on now, as a new message."
  "What an old pinned board or card says, left there (not deleted).")

(defun agent-workspace-telegram-groups--old-pin-gone (chat id)
  "Message ID in group CHAT, an old pinned board or card: deleted;
refused, unpinned and left saying it's no longer updated; gone already,
nothing."
  (agent-workspace-telegram-bot--enqueue
   "deleteMessage" (list :chat_id chat :message_id id)
   (lambda (answer)
     (unless (or (plist-get answer :ok)
                 (string-match-p "not found" (downcase (or (plist-get answer :description) ""))))
       (agent-workspace-telegram-bot--enqueue "unpinChatMessage" (list :chat_id chat :message_id id) #'ignore)
       (agent-workspace-telegram-bot--enqueue "editMessageText"
                                  (list :chat_id chat :message_id id :text agent-workspace-telegram-groups--old-pin-text)
                                  #'ignore)))))

(defun agent-workspace-telegram-groups--old-pins-h ()
  "The bot started:
each link's old pinned board and cards gone (see THE OLD PINS above), dropped
from it."
  (let (changed)
    (dolist (link (agent-workspace-telegram-groups--read))
      (let ((kept (cdr link)))
        (when (or (plist-member kept :board) (plist-member kept :cards))
          (dolist (id (delq nil (cons (plist-get (plist-get kept :board) :message)
                                      (mapcar (lambda (card) (plist-get (cdr card) :message))
                                              (plist-get kept :cards)))))
            (agent-workspace-telegram-groups--old-pin-gone (plist-get kept :chat) id))
          (setcdr link (cl-loop for (prop value) on kept by #'cddr
                                unless (memq prop '(:board :cards)) append (list prop value)))
          (setq changed t))))
    (when changed
      (agent-workspace-telegram-groups--save))))

(add-hook 'agent-workspace-telegram-bot-started-functions #'agent-workspace-telegram-groups--old-pins-h)

;; ANOTHER BOT, OR NONE
(defun agent-workspace-telegram-groups--paired-h ()
  "Paired (a bot set up again, maybe another): its links read again."
  (setq agent-workspace-telegram-groups--read nil))

(add-hook 'agent-workspace-telegram-bot-paired-functions #'agent-workspace-telegram-groups--paired-h)

(defun agent-workspace-telegram-groups--forget-h ()
  "The bot forgotten: its groups' links too."
  (setq agent-workspace-telegram-groups--links nil
        agent-workspace-telegram-groups--read t)
  (when (file-exists-p agent-workspace-telegram-groups-file)
    (delete-file agent-workspace-telegram-groups-file)))

(add-hook 'agent-workspace-telegram-bot-forgotten-functions #'agent-workspace-telegram-groups--forget-h)

(provide 'agent-workspace-telegram-groups)

;;; agent-workspace-telegram-groups.el ends here
