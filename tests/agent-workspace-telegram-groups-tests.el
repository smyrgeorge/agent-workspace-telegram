;;; agent-workspace-telegram-groups-tests.el --- Tests for Agent workspace Telegram: groups  -*- lexical-binding: t; -*-

;;; Commentary:

;; The bot in groups (agent-workspace-telegram-bot.el) and a crew's group linked
;; (agent-workspace-telegram-groups.el), on the stand-in Telegram (tests/helper-
;; telegram.el), the bot paired: a message sent to a group's topic, its
;; General, your chat with the bot; heard only from you, in your chat or a
;; linked group (anyone else, anywhere: ignored; you in a group not linked:
;; only /link); a reply traced in its own chat; a press in a group. /link:
;; topics off or the bot no admin, said; no crew open, said; the crews as
;; buttons, the one pressed linked, kept for that bot; moved; /unlink and
;; M-x agent-workspace-telegram-crew-unlink.  The bot added by someone else: it
;; leaves; by you: how to link said; removed, or unable to write: unlinked.  The
;; pairing's code in a group: nothing.  The old pinned board and cards of a link
;; kept from before: gone as the bot starts, once.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defvar agent-workspace-telegram-test-groups--heard nil "Your messages the handlers got: (TEXT CHAT ABOUT), the latest first.")

(defun agent-workspace-telegram-test-groups--hear (message about)
  "A handler taking every message of yours but commands."
  (unless (string-prefix-p "/" (or (plist-get message :text) ""))
    (push (list (plist-get message :text) (plist-get (plist-get message :chat) :id) about)
          agent-workspace-telegram-test-groups--heard)
    t))

(defmacro agent-workspace-telegram-test-groups (&rest body)
  "BODY on the stand-in Telegram, the bot paired, a crew open in /proj/,
your messages heard by `agent-workspace-telegram-test-groups--hear'."
  (declare (indent 0))
  `(agent-workspace-telegram-test-with
     (agent-workspace-telegram-test-bot-paired)
     (let ((agent-workspace-telegram-test-groups--heard nil)
           (agent-workspace-telegram-bot-message-functions (cons #'agent-workspace-telegram-test-groups--hear agent-workspace-telegram-bot-message-functions))
           (inhibit-message t))
       (cl-letf (((symbol-function 'agent-workspace-crews) (lambda () '("/proj/" "/other/")))
                 ((symbol-function 'agent-workspace-agents) #'ignore))
         (provide 'agent-workspace-core)
         ,@body))))

(defun agent-workspace-telegram-test-groups--texts (chat &optional thread)
  "The texts the bot sent to CHAT (an id), in THREAD if given, oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (agent-workspace-telegram-test-bot-sent-to chat thread)))

(defun agent-workspace-telegram-test-groups--wait-text (chat regexp)
  "Wait until the bot sent CHAT a text matching REGEXP."
  (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (text) (string-match-p regexp text))
                                            (agent-workspace-telegram-test-groups--texts chat)))
                       regexp))

(defun agent-workspace-telegram-test-groups--press (chat label)
  "Press LABEL on the last message with buttons the bot sent to CHAT."
  (let* ((params (car (last (seq-filter (lambda (params) (plist-get params :reply_markup))
                                        (agent-workspace-telegram-test-bot-sent-to chat)))))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (should button)
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id)
                              :chat (agent-workspace-telegram-test-bot--chat (list :chat_id chat)))
    (agent-workspace-telegram-test-settle 0.1)))

(defun agent-workspace-telegram-test-groups--link (&optional group project)
  "/link in GROUP (default the crew's), then PROJECT's crew pressed
\(default /proj/'s): linked."
  (let* ((group (or group agent-workspace-telegram-test-group))
         (project (or project "/proj/"))
         (offers (lambda () (seq-count (lambda (text) (string-search "which crew" text))
                                       (agent-workspace-telegram-test-groups--texts (plist-get group :id)))))
         (before (funcall offers)))
    (agent-workspace-telegram-test-bot-message "/link" :chat group)
    (agent-workspace-telegram-test-wait (lambda () (> (funcall offers) before)) "a new offer")
    (agent-workspace-telegram-test-groups--press (plist-get group :id) (agent-workspace-telegram-crew-name project))
    (agent-workspace-telegram-test-wait (lambda () (equal (agent-workspace-telegram-group project) (plist-get group :id))) "linked")))

(defconst agent-workspace-telegram-test-groups--id (plist-get agent-workspace-telegram-test-group :id))

;; ====== SENDING ======

(ert-deftest agent-workspace-telegram-groups/sent-to-a-topic-its-general-your-chat ()
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-bot-send "in a topic" :chat agent-workspace-telegram-test-groups--id :thread 77)
    (agent-workspace-telegram-bot-send "in its General" :chat agent-workspace-telegram-test-groups--id)
    (agent-workspace-telegram-bot-send "to you")
    (agent-workspace-telegram-test-wait (lambda () (= (length agent-workspace-telegram-test-bot-sent) 3)) "3 sent")
    (should (equal (agent-workspace-telegram-test-groups--texts agent-workspace-telegram-test-groups--id 77) '("in a topic")))
    (should (equal (agent-workspace-telegram-test-groups--texts agent-workspace-telegram-test-groups--id) '("in a topic" "in its General")))
    (should-not (plist-get (car (last (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-groups--id))) :message_thread_id))
    (should (equal (agent-workspace-telegram-test-groups--texts 4242) '("to you")))))

;; ====== HEARD ======

(ert-deftest agent-workspace-telegram-groups/heard-only-from-you-in-yours-and-linked ()
  "You in your chat and in a linked group: heard; you in a group not
linked, anyone else anywhere: ignored (and the bot answers no one)."
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-groups--link)
    (setq agent-workspace-telegram-test-bot-sent nil)
    (agent-workspace-telegram-test-bot-message "in my chat")
    (agent-workspace-telegram-test-bot-message "in the crew's group" :chat agent-workspace-telegram-test-group :thread 77)
    (agent-workspace-telegram-test-bot-message "in another group" :chat agent-workspace-telegram-test-other-group)
    (agent-workspace-telegram-test-bot-message "a stranger in the crew's group" :chat agent-workspace-telegram-test-group :from agent-workspace-telegram-test-stranger)
    (agent-workspace-telegram-test-bot-message "a stranger to the bot" :from agent-workspace-telegram-test-stranger)
    (agent-workspace-telegram-test-settle 0.2)
    (should (equal (reverse (mapcar #'car agent-workspace-telegram-test-groups--heard)) '("in my chat" "in the crew's group")))
    (should (equal (nth 1 (car agent-workspace-telegram-test-groups--heard)) agent-workspace-telegram-test-groups--id))
    (should-not agent-workspace-telegram-test-bot-sent)
    (should (equal (sort (mapcar (lambda (entry) (plist-get entry :text)) agent-workspace-telegram-bot-ignored) #'string<)
                   '("a stranger in the crew's group" "a stranger to the bot")))))

(ert-deftest agent-workspace-telegram-groups/telegram-s-own-messages-nothing ()
  "A message with nothing in it (you added a member, a topic was made): no
handler, no answer."
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-groups--link)
    (setq agent-workspace-telegram-test-bot-sent nil)
    (agent-workspace-telegram-test-bot-message nil :chat agent-workspace-telegram-test-group
                                :extra (list :forum_topic_created (list :name "mine" :icon_color 7322096)))
    (agent-workspace-telegram-test-settle 0.1)
    (should-not agent-workspace-telegram-test-groups--heard)
    (should-not agent-workspace-telegram-test-bot-sent)))

(ert-deftest agent-workspace-telegram-groups/a-reply-traced-in-its-own-chat ()
  "A reply in the group to a message the bot sent there: what it's about;
the same id in your chat with the bot isn't it."
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-groups--link)
    (agent-workspace-telegram-bot-send "about ada" :chat agent-workspace-telegram-test-groups--id :thread 77 :about '(:agent "ada"))
    (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "about ada")
    (let ((id (plist-get (car (last (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-groups--id))) :message_id)))
      (agent-workspace-telegram-test-bot-message "go on" :chat agent-workspace-telegram-test-group :thread 77 :reply-to id)
      (agent-workspace-telegram-test-bot-message "elsewhere" :reply-to id)
      (agent-workspace-telegram-test-settle 0.1))
    (should (equal (nth 2 (assoc "go on" agent-workspace-telegram-test-groups--heard)) '(:agent "ada")))
    (should-not (nth 2 (assoc "elsewhere" agent-workspace-telegram-test-groups--heard)))))

(ert-deftest agent-workspace-telegram-groups/a-press-in-a-group ()
  "Your press on the bot's message in a group: its callback, what the bot
says then going there; anyone else's: nothing."
  (agent-workspace-telegram-test-groups
    (let (pressed)
      (agent-workspace-telegram-bot-send "pick" :chat agent-workspace-telegram-test-groups--id :thread 77 :buttons '(("A" "B"))
                             :callback (lambda (value _) (push value pressed) (agent-workspace-telegram-bot-say "got it")))
      (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "pick")
      (let* ((params (car (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-groups--id)))
             (data (plist-get (cadr (car (plist-get (plist-get params :reply_markup) :inline_keyboard))) :callback_data)))
        (agent-workspace-telegram-test-bot-press data (plist-get params :message_id) :chat agent-workspace-telegram-test-group :from agent-workspace-telegram-test-stranger)
        (agent-workspace-telegram-test-settle 0.1)
        (should-not pressed)
        (agent-workspace-telegram-test-bot-press data (plist-get params :message_id) :chat agent-workspace-telegram-test-group)
        (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "got it"))
      (should (equal pressed '("B")))
      (should (equal (plist-get (car (last (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-groups--id))) :message_thread_id) 77)))))

(ert-deftest agent-workspace-telegram-groups/the-pairing-code-in-a-group-nothing ()
  (agent-workspace-telegram-test-with
    (let ((code (agent-workspace-telegram-test-bot-setup-code))
          (inhibit-message t))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-polling-p "polling")
      (agent-workspace-telegram-test-bot-message (concat "/start " code) :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-bot-paired-p))
      (agent-workspace-telegram-test-bot-message (concat "/start " code))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-bot-paired-p "paired"))))

;; ====== /LINK ======

(ert-deftest agent-workspace-telegram-groups/link-a-crew ()
  "/link: the crews open as buttons, Cancel; the one pressed linked, said
there and in Emacs, kept in its file with the bot's id; read again, still
linked; another bot's file: none."
  (agent-workspace-telegram-test-groups
    (let (linked)
      ;; Bound: its own hooks (the topics', the board's...) kept for the
      ;; tests after it.
      (let ((agent-workspace-telegram-group-linked-functions
             (cons (lambda (project chat) (push (list project chat) linked)) agent-workspace-telegram-group-linked-functions)))
        (agent-workspace-telegram-test-bot-message "/link@stand_in_emacs_bot" :chat agent-workspace-telegram-test-group :thread 5)
        (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "which crew")
        (let ((offer (car (last (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-groups--id)))))
          (should (equal (plist-get offer :message_thread_id) 5))
          (should (equal (mapcar (lambda (row) (plist-get (car row) :text))
                                 (plist-get (plist-get offer :reply_markup) :inline_keyboard))
                         '("crew · proj" "crew · other" "Cancel"))))
        (agent-workspace-telegram-test-groups--press agent-workspace-telegram-test-groups--id "crew · proj")
        (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "Linked to crew · proj: its agents come here"))
      (should (equal linked (list (list "/proj/" agent-workspace-telegram-test-groups--id))))
      (should (equal (agent-workspace-telegram-group "/proj/") agent-workspace-telegram-test-groups--id))
      (should (equal (agent-workspace-telegram-group-crew agent-workspace-telegram-test-groups--id) "/proj/"))
      (should (string-search "✓ Linked to crew · proj"
                             (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageText"))) :text)))
      (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
      (should (equal (agent-workspace-telegram-group "/proj/") agent-workspace-telegram-test-groups--id))
      (let ((pairing (agent-workspace-telegram-bot-pairing)))
        (agent-workspace-telegram-bot--save-pairing (plist-put (copy-sequence pairing) :bot-id 999))
        (setq agent-workspace-telegram-groups--read nil)
        (should-not (agent-workspace-telegram-group "/proj/"))
        (agent-workspace-telegram-bot--save-pairing pairing)))))

(ert-deftest agent-workspace-telegram-groups/link-refused-until-ready ()
  "Topics off: said; the bot no admin with Manage Topics: said; no crew
open: said. Nothing linked; in your chat with the bot: where to send it."
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-bot-message "/link" :chat (plist-put (copy-sequence agent-workspace-telegram-test-group) :is_forum nil))
    (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "topics on first")
    (let ((agent-workspace-telegram-test-bot-member '(:status "member")))
      (agent-workspace-telegram-test-bot-message "/link" :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "Make me an admin"))
    (let ((agent-workspace-telegram-test-bot-member '(:status "administrator" :can_manage_topics nil)))
      (setq agent-workspace-telegram-test-bot-sent nil)
      (agent-workspace-telegram-test-bot-message "/link" :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "Make me an admin"))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (agent-workspace-telegram-test-bot-message "/link" :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "No crew is open in Emacs"))
    (agent-workspace-telegram-test-bot-message "/link")
    (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (text) (string-search "Send /link in the group" text))
                                              (agent-workspace-telegram-test-groups--texts 4242)))
                         "where to send it")
    (should-not (agent-workspace-telegram-groups--read))))

(ert-deftest agent-workspace-telegram-groups/link-cancelled ()
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-bot-message "/link" :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "which crew")
    (agent-workspace-telegram-test-groups--press agent-workspace-telegram-test-groups--id "Cancel")
    (should-not (agent-workspace-telegram-groups--read))))

(ert-deftest agent-workspace-telegram-groups/moved ()
  "The crew linked in another group: moved there, the first told; that
group linked to another crew before: that crew unlinked."
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-groups--link)
    (agent-workspace-telegram-test-groups--link agent-workspace-telegram-test-other-group)
    (agent-workspace-telegram-test-groups--wait-text (plist-get agent-workspace-telegram-test-other-group :id) "Its group was Crew proj: no longer")
    (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "crew · proj is in another group now")
    (should (equal (agent-workspace-telegram-group "/proj/") (plist-get agent-workspace-telegram-test-other-group :id)))
    (should-not (agent-workspace-telegram-group-crew agent-workspace-telegram-test-groups--id))
    (agent-workspace-telegram-test-groups--link agent-workspace-telegram-test-other-group "/other/")
    (agent-workspace-telegram-test-groups--wait-text (plist-get agent-workspace-telegram-test-other-group :id) "It was crew · proj's: no longer")
    (should-not (agent-workspace-telegram-group "/proj/"))
    (should (equal (agent-workspace-telegram-group "/other/") (plist-get agent-workspace-telegram-test-other-group :id)))))

(ert-deftest agent-workspace-telegram-groups/unlink ()
  "/unlink in the group; M-x agent-workspace-telegram-crew-unlink, the group told."
  (agent-workspace-telegram-test-groups
    (let (unlinked)
      ;; Bound: its own hooks (the topics', the board's...) kept for the
      ;; tests after it.
      (let ((agent-workspace-telegram-group-unlinked-functions
             (cons (lambda (project chat) (push (list project chat) unlinked)) agent-workspace-telegram-group-unlinked-functions)))
        (agent-workspace-telegram-test-groups--link)
        (agent-workspace-telegram-test-bot-message "/unlink" :chat agent-workspace-telegram-test-group)
        (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "Unlinked from crew · proj\\.")
        (should-not (agent-workspace-telegram-group "/proj/"))
        (agent-workspace-telegram-test-bot-message "/unlink" :chat agent-workspace-telegram-test-group)
        (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "isn't linked")
        (agent-workspace-telegram-test-groups--link)
        (cl-letf (((symbol-function 'completing-read) (lambda (_prompt choices &rest _) (caar choices))))
          (call-interactively #'agent-workspace-telegram-crew-unlink))
        (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "Unlinked from crew · proj, in Emacs")
        (should-not (agent-workspace-telegram-group "/proj/")))
      (should (equal unlinked (list (list "/proj/" agent-workspace-telegram-test-groups--id) (list "/proj/" agent-workspace-telegram-test-groups--id)))))))

(defun agent-workspace-telegram-test-groups--menu (scope)
  "The commands of the last menu set for SCOPE (setMyCommands), or nil."
  (when-let* ((set (car (last (seq-filter (lambda (params) (equal (plist-get params :scope) scope))
                                          (agent-workspace-telegram-test-bot-calls-of "setMyCommands"))))))
    (mapcar (lambda (c) (plist-get c :command)) (plist-get set :commands))))

(ert-deftest agent-workspace-telegram-groups/menus-per-group ()
  "The groups not linked: /link alone in their menu, as the bot starts. A
linked group: its own, the crew's commands (no /link, no /unlink), set as
it's linked and as the bot starts; unlinked, its own deleted."
  (agent-workspace-telegram-test-groups
    (let ((own (list :type "chat" :chat_id agent-workspace-telegram-test-groups--id)))
      (should (equal (agent-workspace-telegram-test-groups--menu '(:type "all_group_chats")) '("link")))
      (should-not (agent-workspace-telegram-test-groups--menu own))
      (agent-workspace-telegram-test-groups--link)
      (should (equal (agent-workspace-telegram-test-groups--menu own)
                     '("status" "sleep" "wake" "loop" "reset" "stop" "show" "pulse" "chat" "close")))
      ;; The bot starting again: set again, the links' too.
      (setq agent-workspace-telegram-test-bot-calls nil)
      (agent-workspace-telegram-bot-stop)
      (agent-workspace-telegram-bot-start)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-groups--menu own)) "set as it starts")
      (should (equal (agent-workspace-telegram-test-groups--menu '(:type "all_group_chats")) '("link")))
      ;; /unlink still works typed: its own menu deleted.
      (agent-workspace-telegram-test-bot-message "/unlink" :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "Unlinked from crew · proj.")
      (should (equal (agent-workspace-telegram-test-bot-calls-of "deleteMyCommands") (list (list :scope own)))))))

;; ====== ADDED, REMOVED ======

(ert-deftest agent-workspace-telegram-groups/added-by-someone-else-it-leaves ()
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-bot-membership agent-workspace-telegram-test-other-group "member" :from agent-workspace-telegram-test-stranger)
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "leaveChat")) "left")
    (should (equal (car (agent-workspace-telegram-test-bot-calls-of "leaveChat")) (list :chat_id (plist-get agent-workspace-telegram-test-other-group :id))))
    (should-not (agent-workspace-telegram-test-bot-sent-to (plist-get agent-workspace-telegram-test-other-group :id)))))

(ert-deftest agent-workspace-telegram-groups/added-by-you-how-to-link ()
  "Added by you: how to link it said there; made an admin: /link said."
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-bot-membership agent-workspace-telegram-test-group "member")
    (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "turn this group's topics on")
    (agent-workspace-telegram-test-bot-membership agent-workspace-telegram-test-group "administrator" :old "member")
    (agent-workspace-telegram-test-groups--wait-text agent-workspace-telegram-test-groups--id "Now send /link")
    (should-not (agent-workspace-telegram-test-bot-calls-of "leaveChat"))))

(ert-deftest agent-workspace-telegram-groups/removed-unlinked ()
  "Removed from the crew's group: unlinked, said; unable to write there
\(403): unlinked."
  (agent-workspace-telegram-test-groups
    (let (warned)
      (cl-letf (((symbol-function 'display-warning) (lambda (_type text &rest _) (push text warned))))
        (agent-workspace-telegram-test-groups--link)
        (agent-workspace-telegram-test-bot-membership agent-workspace-telegram-test-group "kicked" :old "administrator")
        (agent-workspace-telegram-test-wait (lambda () (not (agent-workspace-telegram-group "/proj/"))) "unlinked")
        (should (string-search "no longer in crew · proj's group" (car warned)))
        (agent-workspace-telegram-test-groups--link)
        (push '("sendMessage" . (:ok nil :error_code 403 :description "Forbidden: bot was kicked from the supergroup chat"))
              agent-workspace-telegram-test-bot-replies)
        (agent-workspace-telegram-bot-send "hello?" :chat agent-workspace-telegram-test-groups--id)
        (agent-workspace-telegram-test-wait (lambda () (not (agent-workspace-telegram-group "/proj/"))) "unlinked on a 403")))))

(ert-deftest agent-workspace-telegram-groups/forgotten-with-the-bot ()
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-groups--link)
    (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t)))
      (agent-workspace-telegram-bot-forget))
    (should-not (file-exists-p agent-workspace-telegram-groups-file))
    (should-not (agent-workspace-telegram-group "/proj/"))))

;; ====== THE OLD PINS ======

(defun agent-workspace-telegram-test-groups--old-pin-edit ()
  "The edit of the old card Telegram wouldn't delete (message 503), if
made: its params."
  (seq-find (lambda (params) (equal (plist-get params :message_id) 503))
            (agent-workspace-telegram-test-bot-calls-of "editMessageText")))

(ert-deftest agent-workspace-telegram-groups/old-pins-gone-once ()
  "A link kept with its old pinned board and cards: as the bot starts,
each deleted; one Telegram won't delete, unpinned and left saying it's
no longer updated, nothing said in Emacs; one deleted already, nothing more; then dropped from
the link, never tried again."
  (agent-workspace-telegram-test-groups
    (agent-workspace-telegram-test-groups--link)
    (let ((link (assoc "/proj/" (agent-workspace-telegram-groups--read))))
      (setcdr link (append (cdr link) (list :board '(:message 501 :pin-said nil)
                                            :cards '(("ada" :thread 7 :message 502) ("ken" :thread 8 :message 503)))))
      (agent-workspace-telegram-groups--save))
    (setq agent-workspace-telegram-test-bot-pinned (list (cons agent-workspace-telegram-test-groups--id 503)))
    (push (cons "deleteMessage"
                (lambda (params)
                  (pcase (plist-get params :message_id)
                    (503 '(:ok nil :error_code 400 :description "Bad Request: message can't be deleted for everyone"))
                    (502 '(:ok nil :error_code 400 :description "Bad Request: message to delete not found"))
                    (_ '(:ok t :result t)))))
          agent-workspace-telegram-test-bot-replies)
    ;; Emacs restarted: the links read from the file.
    (setq agent-workspace-telegram-groups--read nil
          agent-workspace-telegram-groups--links nil)
    (agent-workspace-telegram-bot-stop)
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (agent-workspace-telegram-bot-start)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-groups--old-pin-edit)) "the one not deleted said"))
      (should-not (seq-some (lambda (line) (string-search "deleteMessage" line)) said)))
    (should (equal (mapcar (lambda (params) (plist-get params :message_id)) (agent-workspace-telegram-test-bot-calls-of "deleteMessage"))
                   '(501 502 503)))
    (agent-workspace-telegram-test-settle 0.1)
    (should (equal (agent-workspace-telegram-test-bot-calls-of "unpinChatMessage")
                   (list (list :chat_id agent-workspace-telegram-test-groups--id :message_id 503))))
    (should-not (seq-find (lambda (params) (equal (plist-get params :message_id) 502))
                          (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
    (should-not agent-workspace-telegram-test-bot-pinned)
    (let ((edit (agent-workspace-telegram-test-groups--old-pin-edit)))
      (should (equal (plist-get edit :chat_id) agent-workspace-telegram-test-groups--id))
      (should (string-prefix-p "No longer updated: /status" (plist-get edit :text)))
      (should-not (plist-get edit :reply_markup)))
    ;; Dropped from the link, in its file too; the rest kept.
    (setq agent-workspace-telegram-groups--read nil
          agent-workspace-telegram-groups--links nil)
    (let ((kept (cdr (assoc "/proj/" (agent-workspace-telegram-groups--read)))))
      (should (equal (plist-get kept :chat) agent-workspace-telegram-test-groups--id))
      (should-not (plist-member kept :board))
      (should-not (plist-member kept :cards)))
    ;; Started again: nothing more.
    (agent-workspace-telegram-bot-stop)
    (agent-workspace-telegram-bot-start)
    (agent-workspace-telegram-test-settle 0.2)
    (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 3))))

;;; agent-workspace-telegram-groups-tests.el ends here
