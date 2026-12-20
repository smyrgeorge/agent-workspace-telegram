;;; agent-workspace-telegram-crew-link-tests.el --- Tests for Agent workspace Telegram: crew-link  -*- lexical-binding: t; -*-

;;; Commentary:

;; A crew linked to a group in one tap (agent-workspace-telegram-crew-link.el),
;; on the stand-in Telegram (the test helper), the bot paired: M-x
;; agent-workspace-telegram-crew-link's link (startgroup with a code, the bot's
;; admin rights) shown and sent to your chat as a button; /start CODE from you
;; in the group: that crew linked, no "send /link" hint, the group's name left
;; alone, the link's message settled, its buffer closed.  A code used, replaced
;; or expired: said.  Topics off, the bot no admin: said, Check again links once
;; fixed; a basic group made a supergroup: followed.  A linked group renamed in
;; Telegram, or /link sent there again: its title kept.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defmacro agent-workspace-telegram-test-linking (&rest body)
  "BODY on the stand-in Telegram, the bot paired, crews open in /proj/ and
/other/."
  (declare (indent 0))
  `(agent-workspace-telegram-test-with
     (agent-workspace-telegram-test-bot-paired)
     (let ((inhibit-message t))
       (cl-letf (((symbol-function 'agent-workspace-crews) (lambda () '("/proj/" "/other/")))
                 ((symbol-function 'agent-workspace-agents) #'ignore)
                 ((symbol-function 'agent-workspace-project) #'ignore))
         (provide 'agent-workspace-core)
         ,@body))))

(defconst agent-workspace-telegram-test-linking--id (plist-get agent-workspace-telegram-test-group :id))

(defun agent-workspace-telegram-test-linking--start (project)
  "M-x agent-workspace-telegram-crew-link for PROJECT: the link it shows (not
popped up)."
  (let (link)
    (cl-letf (((symbol-function 'pop-to-buffer)
               (lambda (buffer &rest _)
                 (with-current-buffer buffer
                   (goto-char (point-min))
                   (re-search-forward "https://t\\.me/[^ \n]+")
                   (setq link (match-string 0))))))
      (agent-workspace-telegram-crew-link project))
    link))

(defun agent-workspace-telegram-test-linking--code (link)
  "The code LINK carries."
  (and (string-match "startgroup=\\([A-Za-z0-9_-]+\\)" link) (match-string 1 link)))

(defun agent-workspace-telegram-test-linking--texts (chat)
  "The texts the bot sent to CHAT (an id), oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (agent-workspace-telegram-test-bot-sent-to chat)))

(defun agent-workspace-telegram-test-linking--wait-text (chat regexp)
  "Wait until the bot sent CHAT a text matching REGEXP."
  (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (text) (string-match-p regexp text))
                                            (agent-workspace-telegram-test-linking--texts chat)))
                       regexp))

(defun agent-workspace-telegram-test-linking--wait-edit (regexp)
  "Wait until the bot edited a message to a text matching REGEXP."
  (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-match-p regexp (plist-get params :text)))
                                            (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
                       regexp))

(defun agent-workspace-telegram-test-linking--press (chat label)
  "Press LABEL on the last message with buttons the bot sent to CHAT."
  (let* ((params (car (last (seq-filter (lambda (params) (plist-get params :reply_markup))
                                        (agent-workspace-telegram-test-bot-sent-to chat)))))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (should button)
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id)
                              :chat (agent-workspace-telegram-test-bot--chat (list :chat_id chat)))
    (agent-workspace-telegram-test-settle 0.1)))

(defun agent-workspace-telegram-test-linking--linked (project chat)
  "Wait until PROJECT's crew is linked to group CHAT (its id)."
  (agent-workspace-telegram-test-wait (lambda () (equal (agent-workspace-telegram-group project) chat)) "linked"))

;; ====== IN ONE TAP ======

(ert-deftest agent-workspace-telegram-crew-link/linked-in-one-tap ()
  "The link: the bot's, a code, its admin right (Manage Topics alone); in
your chat with the bot as a button. Added by you, the bot says nothing;
/start CODE there: linked, the group's name left alone, the message
settled, the buffer closed. The code again: used."
  (agent-workspace-telegram-test-linking
    (let* ((link (agent-workspace-telegram-test-linking--start "/proj/"))
           (code (agent-workspace-telegram-test-linking--code link)))
      (should (string-match-p "\\`https://t\\.me/stand_in_emacs_bot\\?startgroup=[A-Za-z0-9_-]\\{32\\}&admin=manage_topics\\'"
                              link))
      (should (get-buffer "*Telegram: link a crew*"))
      (agent-workspace-telegram-test-linking--wait-text 4242 "Link crew · proj to a group")
      (should (equal (plist-get (car (last (agent-workspace-telegram-test-bot-sent-to 4242))) :reply_markup)
                     (list :inline_keyboard (list (list (list :text "Pick a group" :url link))))))
      (agent-workspace-telegram-test-bot-membership agent-workspace-telegram-test-group "administrator")
      (agent-workspace-telegram-test-bot-message (format "/start@stand_in_emacs_bot %s" code) :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-linking--linked "/proj/" agent-workspace-telegram-test-linking--id)
      (agent-workspace-telegram-test-linking--wait-text agent-workspace-telegram-test-linking--id "Linked to crew · proj: its agents come here")
      (should-not (seq-some (lambda (text) (string-search "/link" text)) (agent-workspace-telegram-test-linking--texts agent-workspace-telegram-test-linking--id)))
      (agent-workspace-telegram-test-linking--wait-edit "✓ Linked to Crew proj")
      (should-not (get-buffer "*Telegram: link a crew*"))
      (should-not (agent-workspace-telegram-test-bot-calls-of "setChatTitle"))
      (should (equal (agent-workspace-telegram-group-title "/proj/") "Crew proj"))
      (agent-workspace-telegram-test-bot-message (format "/start %s" code) :chat agent-workspace-telegram-test-other-group)
      (agent-workspace-telegram-test-linking--wait-text (plist-get agent-workspace-telegram-test-other-group :id) "That link was used, or replaced")
      (should-not (agent-workspace-telegram-group-crew (plist-get agent-workspace-telegram-test-other-group :id))))))

(ert-deftest agent-workspace-telegram-crew-link/a-code-replaced-or-expired ()
  "A new link replaces the one before (its message says so); an expired
one: said. Nothing linked."
  (agent-workspace-telegram-test-linking
    (let ((first (agent-workspace-telegram-test-linking--code (agent-workspace-telegram-test-linking--start "/proj/")))
          (second (agent-workspace-telegram-test-linking--code (agent-workspace-telegram-test-linking--start "/other/"))))
      (agent-workspace-telegram-test-linking--wait-edit "replaced by a new link")
      (agent-workspace-telegram-test-bot-message (format "/start %s" first) :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-linking--wait-text agent-workspace-telegram-test-linking--id "That link was used, or replaced")
      (plist-put agent-workspace-telegram-crew-link--waiting :until (time-subtract nil 1))
      (agent-workspace-telegram-test-bot-message (format "/start %s" second) :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-linking--wait-text agent-workspace-telegram-test-linking--id "That link expired")
      (should-not (agent-workspace-telegram-groups--read)))))

(ert-deftest agent-workspace-telegram-crew-link/not-ready-check-again ()
  "Topics off and the bot no admin: both said; Check again with topics on:
the admin said; then ready: linked."
  (let ((group (list :id -1001700 :type "supergroup" :title "New" :is_forum nil)))
    (agent-workspace-telegram-test-linking
      (let ((agent-workspace-telegram-test-bot-groups (cons group agent-workspace-telegram-test-bot-groups))
            (agent-workspace-telegram-test-bot-member '(:status "member")))
        (agent-workspace-telegram-test-bot-message (format "/start %s" (agent-workspace-telegram-test-linking--code (agent-workspace-telegram-test-linking--start "/proj/")))
                                    :chat group)
        (agent-workspace-telegram-test-linking--wait-text -1001700 "Almost: turn its topics on.*; make me an admin with Manage Topics")
        (plist-put group :is_forum t)
        (agent-workspace-telegram-test-linking--press -1001700 "Check again")
        (agent-workspace-telegram-test-linking--wait-text -1001700 "Almost: make me an admin")
        (should-not (agent-workspace-telegram-group "/proj/"))
        (setq agent-workspace-telegram-test-bot-member '(:status "administrator" :can_manage_topics t))
        (agent-workspace-telegram-test-linking--press -1001700 "Check again")
        (agent-workspace-telegram-test-linking--linked "/proj/" -1001700)))))

(ert-deftest agent-workspace-telegram-crew-link/a-basic-group-made-a-supergroup ()
  "In a basic group (the bot its admin): only its topics said; turned on,
Telegram makes it a supergroup, a new id: followed, linked there."
  (let ((basic (list :id -4001 :type "group" :title "Basic"))
        (super (list :id -1001800 :type "supergroup" :title "Basic" :is_forum t)))
    (agent-workspace-telegram-test-linking
      (let ((agent-workspace-telegram-test-bot-groups (append (list basic super) agent-workspace-telegram-test-bot-groups))
            (agent-workspace-telegram-test-bot-member '(:status "administrator")))
        (agent-workspace-telegram-test-bot-message (format "/start %s" (agent-workspace-telegram-test-linking--code (agent-workspace-telegram-test-linking--start "/proj/")))
                                    :chat basic)
        (agent-workspace-telegram-test-linking--wait-text -4001 "\\`Almost: turn its topics on (its settings: Topics)\\. Then")
        (setq agent-workspace-telegram-test-bot-member '(:status "administrator" :can_manage_topics t))
        (agent-workspace-telegram-test-bot-message nil :chat basic :extra (list :migrate_to_chat_id -1001800))
        (agent-workspace-telegram-test-linking--linked "/proj/" -1001800)
        (should-not agent-workspace-telegram-crew-link--groups)))))

;; ====== ITS TITLE KEPT ======

(ert-deftest agent-workspace-telegram-crew-link/a-linked-group-s-title-kept ()
  "A linked group renamed in Telegram: its new title kept; /link sent there
again: its title as it is now."
  (agent-workspace-telegram-test-linking
    (agent-workspace-telegram-test-bot-message (format "/start %s" (agent-workspace-telegram-test-linking--code (agent-workspace-telegram-test-linking--start "/proj/")))
                                :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-linking--linked "/proj/" agent-workspace-telegram-test-linking--id)
    (agent-workspace-telegram-test-bot-message nil :chat agent-workspace-telegram-test-group :extra (list :new_chat_title "Renamed"))
    (agent-workspace-telegram-test-wait (lambda () (equal (agent-workspace-telegram-group-title "/proj/") "Renamed")) "renamed")
    (agent-workspace-telegram-test-bot-message "/link" :chat (plist-put (copy-sequence agent-workspace-telegram-test-group) :title "Again"))
    (agent-workspace-telegram-test-linking--wait-text agent-workspace-telegram-test-linking--id "which crew")
    (agent-workspace-telegram-test-linking--press agent-workspace-telegram-test-linking--id "crew · proj")
    (agent-workspace-telegram-test-wait (lambda () (equal (agent-workspace-telegram-group-title "/proj/") "Again")) "its title now")
    (should (equal (agent-workspace-telegram-group "/proj/") agent-workspace-telegram-test-linking--id))))

;;; agent-workspace-telegram-crew-link-tests.el ends here
