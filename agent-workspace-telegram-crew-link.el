;;; agent-workspace-telegram-crew-link.el --- A crew linked to a Telegram group in one tap  -*- lexical-binding: t; -*-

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

;; A crew linked to a group in one tap (agent-workspace-telegram.el, A CREW'S
;; GROUP).  Loaded by agent-workspace-telegram-parts.el.
;;
;; M-x agent-workspace-telegram-crew-link (the crew of the project you're in;
;; several open, picked): a link, and its QR code, that has Telegram add the bot
;; to a group you pick, as its admin, Manage Topics already ticked: Telegram's
;; startgroup link, with a code (32 random characters, good for 10 minutes, the
;; latest link only).  The same link comes to your chat with the bot as a
;; button, to tap on your phone.  Telegram then sends the bot /start CODE from
;; you in that group: the code says which crew, linked there at once
;; (agent-workspace-telegram-groups.el's own link: its agents' topics made; the
;; crew's group before, or the group's crew before, unlinked).  Its topics off,
;; or the bot no admin with Manage Topics (unticked in Telegram's dialog): said
;; there, with Check again.  A basic group made a supergroup (turning its topics
;; on does it: a new id): followed, and checked again by itself.  The group's
;; name is yours: the bot never changes it.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-groups)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-project "agent-workspace-core")

(defvar agent-workspace-telegram-crew-link--waiting nil
  "The link waiting for its group: (:project :code :until :handle), or nil.")

(defvar agent-workspace-telegram-crew-link--groups nil
  "The groups a link reached, waiting to be ready: ((CHAT . LINK)...).
Ready: topics on, the bot an admin with Manage Topics.  LINK as
`agent-workspace-telegram-crew-link--waiting' was.")

(defconst agent-workspace-telegram-crew-link--buffer "*Telegram: link a crew*"
  "The buffer showing a link and its QR code.")

;; THE LINK
(defun agent-workspace-telegram-crew-link--read-project ()
  "The crew to link:
the one of the project you're in, else the only one open, else picked."
  (let* ((crews (or (and (featurep 'agent-workspace-core) (agent-workspace-crews))
                    (user-error "No crew is open: open one (M-x agent-workspace-open in its project), then link it")))
         (here (ignore-errors (agent-workspace-project)))
         (same (lambda (a b) (equal (file-name-as-directory (expand-file-name a))
                                    (file-name-as-directory (expand-file-name b))))))
    (or (and here (seq-find (lambda (project) (funcall same project here)) crews))
        (and (null (cdr crews)) (car crews))
        (let ((choices (mapcar (lambda (project)
                                 (cons (format "%s (%s)" (agent-workspace-telegram-crew-name project) (abbreviate-file-name project))
                                       project))
                               crews)))
          (cdr (assoc (completing-read "Link which crew to a Telegram group? " choices nil t) choices))))))

(defun agent-workspace-telegram-crew-link (project)
  "Link PROJECT's crew to a Telegram group in one tap.
Interactively, the crew of the project you're in.  A link, and its QR code:
opened, Telegram asks which group, then to confirm the bot as its admin; the
crew is linked there (see agent-workspace-telegram.el, A CREW'S GROUP)."
  (interactive
   (progn (unless (agent-workspace-telegram-bot-paired-p)
            (user-error "Set the Telegram bot up first: M-x agent-workspace-telegram-bot-setup"))
          (list (agent-workspace-telegram-crew-link--read-project))))
  (unless (agent-workspace-telegram-bot-paired-p)
    (user-error "Set the Telegram bot up first: M-x agent-workspace-telegram-bot-setup"))
  (let* ((bot (plist-get (agent-workspace-telegram-bot-pairing) :bot))
         (crew (agent-workspace-telegram-crew-name project))
         (code (agent-workspace-telegram-bot--new-code))
         (link (format "https://t.me/%s?startgroup=%s&admin=manage_topics" bot code)))
    (when-let* ((handle (plist-get agent-workspace-telegram-crew-link--waiting :handle)))
      (agent-workspace-telegram-bot-answered handle "replaced by a new link"))
    (setq agent-workspace-telegram-crew-link--waiting
          (list :project project :code code :until (time-add nil (* 60 10))
                :handle (agent-workspace-telegram-bot-send
                         (format "Link %s to a group: press below, pick the group (its topics on), then confirm me as its admin. Good for 10 minutes."
                                 crew)
                         :buttons (list (list (list "Pick a group" :url link))))))
    (agent-workspace-telegram-crew-link--show bot crew link)))

(defun agent-workspace-telegram-crew-link--show (bot crew link)
  "LINK, adding BOT to a group for CREW, shown: its QR code, the steps."
  (let ((qr (agent-workspace-telegram-bot--qr link)))
    (with-current-buffer (get-buffer-create agent-workspace-telegram-crew-link--buffer)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (propertize (format "Link %s to a Telegram group\n\n" crew) 'face 'bold)
                "1. In Telegram, make a group for it (or take one of yours), and turn its\n"
                "   Topics on (its settings: Topics).\n"
                (format "2. %s, pick that group, then confirm @%s\n"
                        (if qr "Scan this with your phone, or open the link" "Open the link") bot)
                "   as its admin (Manage Topics already ticked).\n\n")
        (cond ((stringp qr) (insert qr "\n"))
              (qr (insert "    ") (insert-image qr "[QR code]") (insert "\n\n")))
        (insert "    ")
        (insert-text-button link 'action (lambda (_) (browse-url link)) 'follow-link t
                            'help-echo "Open it in Telegram, then pick the group")
        (insert "\n\nIt's in your chat with the bot too. Good for 10 minutes.\n"))
      (special-mode)
      (goto-char (point-min))
      (pop-to-buffer (current-buffer)))))

(defun agent-workspace-telegram-crew-link-expected-p (chat)
  "Non-nil if the bot in group CHAT (its id) is a link's doing:
a link waits, or CHAT is a link's group not ready yet."
  (or (and agent-workspace-telegram-crew-link--waiting
           (not (time-less-p (plist-get agent-workspace-telegram-crew-link--waiting :until) nil)))
      (and (assoc chat agent-workspace-telegram-crew-link--groups) t)))

;; ITS GROUP
(defun agent-workspace-telegram-crew-link--start-h (message &optional _about)
  "Your MESSAGE in a group, /start CODE (what a link has Telegram send):
the crew the code is for, linked there once the group is ready; a code
spent, replaced or expired, said.  Non-nil if it was one
\(`agent-workspace-telegram-bot-message-functions', before the others, and
`agent-workspace-telegram-bot-unlinked-message-functions')."
  (let ((text (string-trim (or (plist-get message :text) "")))
        (chat (plist-get message :chat)))
    (when (and (member (plist-get chat :type) '("group" "supergroup"))
               (string-match "\\`/start\\(?:@[A-Za-z0-9_]+\\)?[ \t]+\\([A-Za-z0-9_-]+\\)\\'" text))
      (let ((code (match-string 1 text))
            (waiting agent-workspace-telegram-crew-link--waiting))
        (cond ((not (equal code (plist-get waiting :code)))
               (agent-workspace-telegram-bot-say "That link was used, or replaced: M-x agent-workspace-telegram-crew-link in Emacs makes a new one."))
              ((time-less-p (plist-get waiting :until) nil)
               (setq agent-workspace-telegram-crew-link--waiting nil)
               (agent-workspace-telegram-bot-say "That link expired: M-x agent-workspace-telegram-crew-link in Emacs makes a new one."))
              (t
               (setq agent-workspace-telegram-crew-link--waiting nil)
               (push (cons (plist-get chat :id) waiting) agent-workspace-telegram-crew-link--groups)
               (agent-workspace-telegram-crew-link--check (plist-get chat :id)))))
      t)))

(defun agent-workspace-telegram-crew-link--check (id)
  "Group ID, a link's:
its crew linked there once it's ready (topics on, the bot an admin with Manage
Topics); else what's missing said there, with Check again."
  (when-let* ((link (alist-get id agent-workspace-telegram-crew-link--groups nil nil #'equal)))
    (agent-workspace-telegram-bot-call
     "getChat" (list :chat_id id)
     (lambda (answer)
       (let ((chat (plist-get answer :result)))
         (agent-workspace-telegram-bot-call
          "getChatMember" (list :chat_id id :user_id (agent-workspace-telegram-bot-id))
          (lambda (answer)
            (let* ((member (plist-get answer :result))
                   ;; A basic group's admin has no rights of its own: they come
                   ;; once it's a supergroup (its topics on), checked again
                   ;; then.
                   (missing (if (not chat)
                                (list "Telegram didn't answer me")
                              (delq nil (list (unless (plist-get chat :is_forum)
                                                "turn its topics on (its settings: Topics)")
                                              (unless (and (equal (plist-get member :status) "administrator")
                                                           (or (plist-get member :can_manage_topics)
                                                               (equal (plist-get chat :type) "group")))
                                                "make me an admin with Manage Topics (its settings: Administrators)"))))))
              ;; Still waiting there (not linked or moved meanwhile).
              (when (eq (alist-get id agent-workspace-telegram-crew-link--groups nil nil #'equal) link)
                (if missing
                    (agent-workspace-telegram-crew-link--missing id link missing)
                  (agent-workspace-telegram-crew-link--done id (or chat (list :id id)) link)))))))))))

(defun agent-workspace-telegram-crew-link--missing (id link missing)
  "Group ID, LINK's, not ready:
what's MISSING said there, with Check again (its group's id then, if it
changed)."
  (let (handle)
    (setq handle
          (agent-workspace-telegram-bot-send
           (format "Almost: %s. Then press Check again." (string-join missing "; "))
           :chat id
           :buttons (list (list (cons "Check again" 'check)))
           :callback (lambda (_value _about)
                       (agent-workspace-telegram-bot-settled handle "Checked")
                       (when-let* ((now (car (rassq link agent-workspace-telegram-crew-link--groups))))
                         (agent-workspace-telegram-crew-link--check now)))))
    (message "Telegram: the group for %s isn't ready: %s"
             (agent-workspace-telegram-crew-name (plist-get link :project)) (string-join missing "; "))))

(defun agent-workspace-telegram-crew-link--done (id chat link)
  "Group ID (CHAT, Telegram's) ready:
LINK's crew linked there, the link's buffer closed, its message in your chat
settled."
  (setq agent-workspace-telegram-crew-link--groups (assoc-delete-all id agent-workspace-telegram-crew-link--groups))
  (agent-workspace-telegram-groups--link (plist-get link :project) chat nil)
  (agent-workspace-telegram-bot--close-buffer agent-workspace-telegram-crew-link--buffer)
  (when-let* ((handle (plist-get link :handle)))
    (agent-workspace-telegram-bot-settled handle (format "Linked to %s" (or (plist-get chat :title) id)))))

(defun agent-workspace-telegram-crew-link--changed-h (message)
  "A basic group made a supergroup: a link's group followed to its new id.
MESSAGE's :migrate_to_chat_id
\(`agent-workspace-telegram-bot-chat-changed-functions'); checked again
\(its topics turned on did it)."
  (when-let* ((new (plist-get message :migrate_to_chat_id))
              (old (plist-get (plist-get message :chat) :id))
              (link (alist-get old agent-workspace-telegram-crew-link--groups nil nil #'equal)))
    (setq agent-workspace-telegram-crew-link--groups
          (cons (cons new link) (assoc-delete-all old agent-workspace-telegram-crew-link--groups)))
    (agent-workspace-telegram-crew-link--check new)))

(defun agent-workspace-telegram-crew-link--forget-h ()
  "The bot forgotten: no link waits."
  (setq agent-workspace-telegram-crew-link--waiting nil
        agent-workspace-telegram-crew-link--groups nil))

(add-hook 'agent-workspace-telegram-bot-message-functions #'agent-workspace-telegram-crew-link--start-h -65)
(add-hook 'agent-workspace-telegram-bot-unlinked-message-functions #'agent-workspace-telegram-crew-link--start-h)
(add-hook 'agent-workspace-telegram-bot-chat-changed-functions #'agent-workspace-telegram-crew-link--changed-h)
(add-hook 'agent-workspace-telegram-bot-forgotten-functions #'agent-workspace-telegram-crew-link--forget-h)

(provide 'agent-workspace-telegram-crew-link)

;;; agent-workspace-telegram-crew-link.el ends here
