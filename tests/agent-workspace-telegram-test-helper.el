;;; agent-workspace-telegram-test-helper.el --- What Agent workspace Telegram's tests share  -*- lexical-binding: t; -*-

;;; Commentary:

;; Loaded first by `make test', in `emacs -Q --batch': Agent workspace
;; Telegram loaded, with Agent workspace, Agent UI and agent-shell under
;; it, every folder they write to in a temp folder of the run's own
;; (nothing written to the user's Emacs directory, nor to their git
;; config), and its mode on.  Then a stand-in for what's around it: no
;; network, no account, no crew, ever.
;;
;; THE BOT API (the bot the agents reach you through): its HTTPS calls go
;; through `agent-workspace-telegram-bot-http-function' (METHOD PARAMS
;; CALLBACK), bound here to `agent-workspace-telegram-test-bot-http', which
;; answers them as Telegram does, later (as curl would): getMe, getUpdates
;; (held until an update is fed: long polling; answered at once with no timeout,
;; an update kept until a call asks for those after it), sendMessage,
;; editMessageText, editMessageCaption, editMessageReplyMarkup,
;; answerCallbackQuery,
;; sendDocument, sendPhoto, setMyCommands, deleteMyCommands, getFile,
;; deleteMessage, createForumTopic, editForumTopic, deleteForumTopic,
;; setMessageReaction, setMySettings, getChat, getChatMember, leaveChat,
;; closeForumTopic, reopenForumTopic, unpinChatMessage; each call recorded.
;; A text over 4096 characters, or a caption over 1024 (its tags aside), is
;; refused.  A message deleted (deleteMessage) is gone: its edit not found.  A
;; group's latest pinned message (`agent-workspace-telegram-test-bot-pinned')
;; is in its getChat.  Groups (`agent-workspace-telegram-test-bot-groups': a
;; crew's, `agent-workspace-telegram-test-group', topics on, the bot an admin
;; with Manage Topics as `agent-workspace-telegram-test-bot-member' says):
;; messages fed there (`agent-workspace-telegram-test-bot-message' :chat),
;; the bot added or removed (`agent-workspace-telegram-test-bot-membership');
;; messages sent to a topic carry it, and yours in one
;; (`agent-workspace-telegram-test-bot-message' :thread) too.  Updates fed by
;; the test: a message from you (`agent-workspace-telegram-test-bot-message'),
;; a button pressed (`agent-workspace-telegram-test-bot-press').  Errors on
;; demand (`agent-workspace-telegram-test-bot-replies': 401 a revoked token,
;; 429 with retry_after, the network down).  A method it doesn't know fails
;; the test.
;;
;; THE TOKEN, kept in memory (`agent-workspace-telegram-test-keyring').
;; YOUR PRESENCE, kept here (`agent-workspace-telegram-test-presence-set').
;; A CREW, Agent workspace stood in for (`agent-workspace-telegram-test-crew'),
;; and its agents' sessions, agent-shell's events (`agent-workspace-telegram-
;; test-crew-sessions').
;;
;; `agent-workspace-telegram-test-with' runs a test's body with all of it,
;; everything emptied before and after.

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'seq)
(require 'subr-x)

;; ====== FOLDERS ======

(defconst agent-workspace-telegram-test-dir
  (file-name-directory (or load-file-name buffer-file-name))
  "The tests' folder.")

(defconst agent-workspace-telegram-test-root (expand-file-name "../" agent-workspace-telegram-test-dir)
  "The package's folder.")

(defconst agent-workspace-telegram-test-tmp
  (file-name-as-directory
   (file-truename (or (getenv "TEST_TMP") (make-temp-file "agent-workspace-telegram-tests-" t))))
  "This run's temp folder (its true name: buffers visit files by theirs).")

(defun agent-workspace-telegram-test-tmp-file (name)
  "NAME in the run's temp folder, its folders made."
  (let ((file (expand-file-name name agent-workspace-telegram-test-tmp)))
    (make-directory (file-name-directory file) t)
    file))

;; Their folders (`locate-user-emacs-file') in the temp folder.
(setq user-emacs-directory (agent-workspace-telegram-test-tmp-file "emacs.d/")
      temporary-file-directory (agent-workspace-telegram-test-tmp-file "tmp/")
      find-file-visit-truename t
      vc-follow-symlinks t)

;; Nothing compiled to native code as it loads (processes of their own).
;; Declared: an Emacs built without native compilation hasn't them.
(defvar native-comp-jit-compilation)
(defvar native-comp-enable-subr-trampolines)
(setq native-comp-jit-compilation nil
      native-comp-enable-subr-trampolines nil)

;; git: none of the user's settings (their hooks, signing), nor the
;; system's; a test's repository says who commits.
(setenv "GIT_CONFIG_GLOBAL" "/dev/null")
(setenv "GIT_CONFIG_NOSYSTEM" "1")

;; ====== LOADED ======

(add-to-list 'load-path agent-workspace-telegram-test-root)
(add-to-list 'load-path agent-workspace-telegram-test-dir)
(require 'agent-workspace-telegram)
(require 'agent-workspace-telegram-parts)

;; ====== BUFFERS AND FILES ======

(defun agent-workspace-telegram-test-buffer (name &optional content mode)
  "A buffer NAME (made anew) with CONTENT, in MODE."
  (when (get-buffer name)
    (let ((kill-buffer-query-functions nil))
      (kill-buffer name)))
  (let ((buffer (get-buffer-create name)))
    (with-current-buffer buffer
      (when content (insert content))
      (goto-char (point-min))
      (when mode (funcall mode)))
    buffer))

(defun agent-workspace-telegram-test-file (name content)
  "Write CONTENT to NAME in the temp folder; return its path."
  (let ((file (agent-workspace-telegram-test-tmp-file name)))
    (with-temp-file file (insert content))
    file))

;; ====== YOUR PRESENCE ======
;; Kept here, as your own configuration would keep it
;; (`agent-workspace-telegram-presence-function', its set function): here,
;; away or quiet, each change told to the package
;; (`agent-workspace-telegram-presence-changed') through
;; `agent-workspace-telegram-test-presence-change-functions'.

(defvar agent-workspace-telegram-test--presence '(:state here)
  "The stand-in presence: (:state STATE :since TIME :note NOTE :until TIME :by BY).")

(defvar agent-workspace-telegram-test-presence-change-functions
  (list #'agent-workspace-telegram-presence-changed)
  "Functions called with (OLD NEW) as the stand-in presence changes.")

(defun agent-workspace-telegram-test-presence ()
  "The stand-in presence's state: here, away or quiet."
  (plist-get agent-workspace-telegram-test--presence :state))

(defun agent-workspace-telegram-test-presence-info ()
  "The stand-in presence, as `agent-workspace-telegram-presence-function' says it."
  agent-workspace-telegram-test--presence)

(cl-defun agent-workspace-telegram-test-presence-set (state &key note until by)
  "The stand-in presence set to STATE (here, away, quiet): away's NOTE,
quiet's UNTIL (a time), BY what; each change function told if it changed."
  (unless (memq state '(here away quiet))
    (error "No presence %s: here, away or quiet" state))
  (let ((old (agent-workspace-telegram-test-presence)))
    (setq agent-workspace-telegram-test--presence
          (list :state state
                :since (unless (eq state 'here)
                         (or (and (eq state old) (plist-get agent-workspace-telegram-test--presence :since))
                             (current-time)))
                :note (and (eq state 'away) note)
                :until (and (eq state 'quiet) until)
                :by (unless (eq state 'here) by)))
    (unless (eq old state)
      (dolist (function agent-workspace-telegram-test-presence-change-functions)
        (condition-case err
            (funcall function old state)
          (error (message "Presence: %s failed: %s" function (error-message-string err))))))
    state))

(setq agent-workspace-telegram-presence-function #'agent-workspace-telegram-test-presence-info
      agent-workspace-telegram-presence-set-function #'agent-workspace-telegram-test-presence-set)

;; ====== THE BOT API ======

(defvar agent-workspace-telegram-bot-http-function)

(defconst agent-workspace-telegram-test-bot-token "123456:AAStandInTokenOfTheBotForTheTests_42xyz"
  "The stand-in bot's token (as @BotFather's look).")

(defconst agent-workspace-telegram-test-bot-me
  '(:id 777000 :is_bot t :first_name "Emacs" :username "stand_in_emacs_bot")
  "The bot, as getMe says.")

(defconst agent-workspace-telegram-test-you
  '(:id 4242 :is_bot nil :first_name "Me" :username "me" :language_code "en")
  "You, as Telegram sends a message's sender.")

(defconst agent-workspace-telegram-test-stranger
  '(:id 6666 :is_bot nil :first_name "Stranger" :username "stranger")
  "Someone else writing to the bot.")

(defconst agent-workspace-telegram-test-group
  '(:id -1001500 :type "supergroup" :title "Crew proj" :is_forum t)
  "A group of yours, its topics on: a crew's.")

(defconst agent-workspace-telegram-test-other-group
  '(:id -1001600 :type "supergroup" :title "Other" :is_forum t)
  "Another group of yours, topics on.")

(defvar agent-workspace-telegram-test-bot-groups (list agent-workspace-telegram-test-group agent-workspace-telegram-test-other-group)
  "The groups the stand-in knows (getChat), as Telegram describes them.")

(defvar agent-workspace-telegram-test-bot-member '(:status "administrator" :can_manage_topics t)
  "The bot's membership in the groups (getChatMember), its :user added.")

(defvar agent-workspace-telegram-test-bot-pinned nil
  "Each group's latest pinned message: ((CHAT . MESSAGE-ID)...).")

(defvar agent-workspace-telegram-test-bot-deleted nil
  "The messages deleted (deleteMessage): ((CHAT . MESSAGE-ID)...).")

(defvar agent-workspace-telegram-test-bot-calls nil
  "The Bot API calls made, the latest first: (METHOD . PARAMS).")

(defvar agent-workspace-telegram-test-bot-sent nil
  "The messages the bot sent (sendMessage, sendDocument, sendPhoto), the
latest first: their PARAMS, with :message_id the one given.")

(defvar agent-workspace-telegram-test-bot-topics nil
  "Non-nil: the bot has topics on (getMe's has_topics_enabled).")

(defvar agent-workspace-telegram-test-bot-updates nil
  "Updates fed, not taken by a getUpdates yet: oldest first.")

(defvar agent-workspace-telegram-test-bot-replies nil
  "(METHOD . REPLY), tried before the stand-in's own: REPLY a response plist
\(:ok nil :error_code 401 :description \"Unauthorized\"), `network-error'
\(curl failing: no response), or a function of PARAMS returning either. Used
once each, unless REPLY is a function.")

(defvar agent-workspace-telegram-test-bot-unknown nil
  "Methods the stand-in doesn't know that were called: the test fails.")

(defvar agent-workspace-telegram-test-bot--polling nil
  "The getUpdates waiting for an update: (OFFSET . CALLBACK), or nil.")

(defvar agent-workspace-telegram-test-bot--update-id 100 "The last update's id.")
(defvar agent-workspace-telegram-test-bot--message-id 1000 "The last message's id.")
(defvar agent-workspace-telegram-test-bot--date 0 "The last message's date.")
(defun agent-workspace-telegram-test-bot--now ()
  "A message's date: now, after the last one's."
  (setq agent-workspace-telegram-test-bot--date
        (max (1+ agent-workspace-telegram-test-bot--date) (ceiling (float-time)))))

(defvar agent-workspace-telegram-test-bot--run 0
  "How many times the stand-in was emptied: each test's calls have their own.")

(defun agent-workspace-telegram-test-bot--respond (callback response)
  "Give RESPONSE to CALLBACK later, as curl's answer would come.
Not once the stand-in was emptied: a call of the test before, answered in the
next one, would post and delete messages there."
  (let ((run agent-workspace-telegram-test-bot--run))
    (run-at-time 0 nil (lambda ()
                         (when (= run agent-workspace-telegram-test-bot--run)
                           (funcall callback response))))))

(defun agent-workspace-telegram-test-bot--ok (result)
  (list :ok t :result result))

(defun agent-workspace-telegram-test-bot--chat (params)
  "The chat PARAMS' :chat_id names, as Telegram describes it."
  (let ((id (plist-get params :chat_id)))
    (cond ((equal id (plist-get agent-workspace-telegram-test-you :id))
           (list :id id :type "private" :first_name "Me" :username "me"))
          ((seq-find (lambda (chat) (equal (plist-get chat :id) id)) agent-workspace-telegram-test-bot-groups))
          (t (list :id id :type "private")))))

(defun agent-workspace-telegram-test-bot--message (params &rest extra)
  "A message the bot sent with PARAMS, as Telegram returns it."
  (append (list :message_id (cl-incf agent-workspace-telegram-test-bot--message-id)
                :from agent-workspace-telegram-test-bot-me
                :chat (agent-workspace-telegram-test-bot--chat params)
                :date (agent-workspace-telegram-test-bot--now))
          extra
          (and (plist-get params :message_thread_id)
               (list :message_thread_id (plist-get params :message_thread_id) :is_topic_message t))
          (and (plist-get params :text) (list :text (plist-get params :text)))
          (and (plist-get params :caption) (list :caption (plist-get params :caption)))
          (and (plist-get params :reply_markup) (list :reply_markup (plist-get params :reply_markup)))))

(defun agent-workspace-telegram-test-bot--take-updates (offset)
  "The updates fed whose id is OFFSET or more (Telegram forgets the older)."
  (setq agent-workspace-telegram-test-bot-updates
        (seq-filter (lambda (update) (>= (plist-get update :update_id) (or offset 0)))
                    agent-workspace-telegram-test-bot-updates))
  agent-workspace-telegram-test-bot-updates)

(defun agent-workspace-telegram-test-bot--too-long (params)
  "Telegram's refusal of PARAMS' text or caption, if it's too long; else nil."
  (let ((over (lambda (key most)
                (> (length (replace-regexp-in-string
                            "&[a-z]+;" "&" (replace-regexp-in-string "<[^>]+>" "" (or (plist-get params key) ""))))
                   most))))
    (cond ((funcall over :text 4096)
           (list :ok nil :error_code 400 :description "Bad Request: MESSAGE_TOO_LONG"))
          ((funcall over :caption 1024)
           (list :ok nil :error_code 400 :description "Bad Request: message caption is too long")))))

(defun agent-workspace-telegram-test-bot--answer (method params)
  "The stand-in's own answer to METHOD with PARAMS: a response plist, or
`hold' (getUpdates with nothing to give: long polling)."
  (pcase method
    ((and (or "sendMessage" "sendDocument" "sendPhoto" "editMessageText" "editMessageCaption")
          (guard (agent-workspace-telegram-test-bot--too-long params)))
     (agent-workspace-telegram-test-bot--too-long params))
    ("getMe" (agent-workspace-telegram-test-bot--ok (append agent-workspace-telegram-test-bot-me
                                             (and agent-workspace-telegram-test-bot-topics (list :has_topics_enabled t)))))
    ("createForumTopic"
     (agent-workspace-telegram-test-bot--ok (list :message_thread_id (cl-incf agent-workspace-telegram-test-bot--message-id)
                                   :name (plist-get params :name) :icon_color (or (plist-get params :icon_color) 7322096))))
    ("setMySettings"
     (when (plist-member params :has_topics_enabled)
       (setq agent-workspace-telegram-test-bot-topics (plist-get params :has_topics_enabled)))
     (agent-workspace-telegram-test-bot--ok t))
    ("getUpdates"
     (let ((updates (agent-workspace-telegram-test-bot--take-updates (plist-get params :offset))))
       ;; The one waiting, if any, is over: one call at a time.
       (setq agent-workspace-telegram-test-bot--polling nil)
       (if (or updates (eql (plist-get params :timeout) 0))
           (agent-workspace-telegram-test-bot--ok updates)
         'hold)))
    ((or "sendMessage" "sendDocument" "sendPhoto")
     (let ((message (agent-workspace-telegram-test-bot--message
                     params
                     (pcase method
                       ("sendDocument" (list :document (list :file_id "doc" :file_name (file-name-nondirectory (format "%s" (plist-get params :document))))))
                       ("sendPhoto" (list :photo (vector (list :file_id "photo" :width 640 :height 480))))))))
       (push (plist-put (copy-sequence params) :message_id (plist-get message :message_id))
             agent-workspace-telegram-test-bot-sent)
       (agent-workspace-telegram-test-bot--ok message)))
    ((or "editMessageText" "editMessageCaption" "editMessageReplyMarkup")
     (if (member (cons (plist-get params :chat_id) (plist-get params :message_id)) agent-workspace-telegram-test-bot-deleted)
         (list :ok nil :error_code 400 :description "Bad Request: message to edit not found")
       (agent-workspace-telegram-test-bot--ok (agent-workspace-telegram-test-bot--message params))))
    ("deleteMessage"
     (push (cons (plist-get params :chat_id) (plist-get params :message_id)) agent-workspace-telegram-test-bot-deleted)
     (agent-workspace-telegram-test-bot--ok t))
    ("unpinChatMessage"
     (setf (alist-get (plist-get params :chat_id) agent-workspace-telegram-test-bot-pinned nil t #'equal) nil)
     (agent-workspace-telegram-test-bot--ok t))
    ((or "answerCallbackQuery" "setMyCommands" "deleteMyCommands" "editForumTopic" "setMessageReaction"
         "deleteForumTopic" "leaveChat" "closeForumTopic" "reopenForumTopic")
     (agent-workspace-telegram-test-bot--ok t))
    ("getChat"
     (if-let* ((chat (seq-find (lambda (chat) (equal (plist-get chat :id) (plist-get params :chat_id)))
                               agent-workspace-telegram-test-bot-groups)))
         (agent-workspace-telegram-test-bot--ok (append chat
                                         (when-let* ((pinned (alist-get (plist-get chat :id) agent-workspace-telegram-test-bot-pinned
                                                                        nil nil #'equal)))
                                           (list :pinned_message (list :message_id pinned :chat chat)))))
       (list :ok nil :error_code 400 :description "Bad Request: chat not found")))
    ("getChatMember"
     (agent-workspace-telegram-test-bot--ok (append (list :user (if (equal (plist-get params :user_id) (plist-get agent-workspace-telegram-test-bot-me :id))
                                                    agent-workspace-telegram-test-bot-me
                                                  (list :id (plist-get params :user_id))))
                                     agent-workspace-telegram-test-bot-member)))
    ("getFile"
     (agent-workspace-telegram-test-bot--ok (list :file_id (plist-get params :file_id) :file_unique_id "u"
                                   :file_size 1234 :file_path (format "voice/%s.oga" (plist-get params :file_id)))))
    (_ (push method agent-workspace-telegram-test-bot-unknown)
       (list :ok nil :error_code 404 :description (format "Not Found: stand-in doesn't know %s" method)))))

(defun agent-workspace-telegram-test-bot-http (method params callback)
  "The Bot API, stood in for: METHOD with PARAMS answered to CALLBACK later
\(see THE BOT API above)."
  (push (cons method params) agent-workspace-telegram-test-bot-calls)
  (let* ((override (assoc method agent-workspace-telegram-test-bot-replies))
         (reply (cond ((null override) (agent-workspace-telegram-test-bot--answer method params))
                      ((functionp (cdr override)) (funcall (cdr override) params))
                      (t (setq agent-workspace-telegram-test-bot-replies (delq override agent-workspace-telegram-test-bot-replies))
                         (cdr override)))))
    (pcase reply
      ('hold (setq agent-workspace-telegram-test-bot--polling (cons (plist-get params :offset) callback)))
      ('network-error (agent-workspace-telegram-test-bot--respond callback nil))
      (_ (agent-workspace-telegram-test-bot--respond callback reply)))))

(defun agent-workspace-telegram-test-bot-feed (update)
  "Feed UPDATE (its :update_id given): to the getUpdates waiting, if any."
  (let ((update (append (list :update_id (cl-incf agent-workspace-telegram-test-bot--update-id)) update)))
    (setq agent-workspace-telegram-test-bot-updates (append agent-workspace-telegram-test-bot-updates (list update)))
    (when-let* ((polling agent-workspace-telegram-test-bot--polling))
      (setq agent-workspace-telegram-test-bot--polling nil)
      (agent-workspace-telegram-test-bot--respond (cdr polling)
                                   (agent-workspace-telegram-test-bot--ok (agent-workspace-telegram-test-bot--take-updates (car polling)))))
    update))

(cl-defun agent-workspace-telegram-test-bot-message (text &key (from agent-workspace-telegram-test-you) reply-to voice thread chat extra)
  "Feed a message TEXT to the bot from FROM (you): a reply to REPLY-TO (a
message's id the bot sent), a voice note when VOICE (its seconds), in topic
THREAD (not a reply: as Telegram's apps send it, a reply to the topic's
first message), in CHAT (a group, as Telegram describes it; nil: FROM's
chat with the bot), with EXTRA (a plist: more of the message). The
update."
  (agent-workspace-telegram-test-bot-feed
   (list :message
         (append (list :message_id (cl-incf agent-workspace-telegram-test-bot--message-id)
                       :from from
                       :chat (or chat (list :id (plist-get from :id) :type "private" :first_name (plist-get from :first_name)))
                       :date (agent-workspace-telegram-test-bot--now))
                 extra
                 (and text (list :text text))
                 (and thread (list :message_thread_id thread :is_topic_message t))
                 (and thread (not reply-to)
                      (list :reply_to_message
                            (list :message_id thread :from from
                                  :chat (or chat (list :id (plist-get from :id) :type "private"))
                                  :message_thread_id thread
                                  :forum_topic_created (list :name "topic" :icon_color 7322096))))
                 (and voice (list :voice (list :file_id (format "voice%d" agent-workspace-telegram-test-bot--message-id)
                                               :file_unique_id "v" :duration voice :mime_type "audio/ogg")))
                 (and reply-to
                      (list :reply_to_message
                            (let ((sent (seq-find (lambda (params) (equal (plist-get params :message_id) reply-to))
                                                  agent-workspace-telegram-test-bot-sent)))
                              (list :message_id reply-to :from agent-workspace-telegram-test-bot-me
                                    :chat (or chat (list :id (plist-get from :id) :type "private"))
                                    :text (or (plist-get sent :text) "")))))))))

(cl-defun agent-workspace-telegram-test-bot-press (data message-id &key (from agent-workspace-telegram-test-you) chat thread)
  "Feed a button pressed: its DATA, on the bot's message MESSAGE-ID (in
CHAT, a group; nil: FROM's chat with the bot), in topic THREAD (nil: the
one it was sent to, if any). The update."
  (let* ((sent (seq-find (lambda (params) (equal (plist-get params :message_id) message-id))
                         agent-workspace-telegram-test-bot-sent))
         (thread (or thread (plist-get sent :message_thread_id))))
    (agent-workspace-telegram-test-bot-feed
     (list :callback_query
           (list :id (format "cb%d" (1+ agent-workspace-telegram-test-bot--update-id))
                 :from from
                 :message (append (list :message_id message-id :from agent-workspace-telegram-test-bot-me
                                        :chat (or chat (list :id (plist-get from :id) :type "private"))
                                        :text (or (plist-get sent :text) ""))
                                  (and thread (list :message_thread_id thread :is_topic_message t)))
                 :chat_instance "1"
                 :data data)))))

(cl-defun agent-workspace-telegram-test-bot-membership (chat status &key (from agent-workspace-telegram-test-you) (old "left"))
  "Feed the bot's membership in CHAT (a group) changed from OLD to STATUS
\(member, administrator, left, kicked), by FROM. The update."
  (agent-workspace-telegram-test-bot-feed
   (list :my_chat_member
         (list :chat chat :from from :date (agent-workspace-telegram-test-bot--now)
               :old_chat_member (list :user agent-workspace-telegram-test-bot-me :status old)
               :new_chat_member (list :user agent-workspace-telegram-test-bot-me :status status)))))

(defun agent-workspace-telegram-test-bot-sent-to (chat &optional thread)
  "The PARAMS of the messages the bot sent to CHAT (an id), in THREAD if
given, the oldest first."
  (reverse (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) chat)
                                             (or (not thread) (equal (plist-get params :message_thread_id) thread))))
                       agent-workspace-telegram-test-bot-sent)))

(defun agent-workspace-telegram-test-bot-calls-of (method)
  "The PARAMS of each call of METHOD, the oldest first."
  (nreverse (mapcar #'cdr (seq-filter (lambda (call) (equal (car call) method)) agent-workspace-telegram-test-bot-calls))))

(defun agent-workspace-telegram-test-bot-calls-on (method thread)
  "The PARAMS of each call of METHOD on topic THREAD, the oldest first."
  (seq-filter (lambda (params) (equal (plist-get params :message_thread_id) thread))
              (agent-workspace-telegram-test-bot-calls-of method)))

(defun agent-workspace-telegram-test-bot-last-sent ()
  "The PARAMS of the last message the bot sent."
  (car agent-workspace-telegram-test-bot-sent))

(defconst agent-workspace-telegram-test-phone '((3 . 7) (2 . 14) (1 . 30))
  "What a phone shows of a button uncut, by how many share its row:
\((COUNT . COLUMNS)...). A third of its width cut \"📄 raf2.9.2\".")

(defun agent-workspace-telegram-test-fits-a-phone (markup)
  "MARKUP's buttons (a message's reply_markup), checked to read uncut on a
phone (`agent-workspace-telegram-test-phone'): each label's width against its
row's share, no more than three a row.  Their labels, row after row."
  (let ((rows (mapcar (lambda (row) (mapcar (lambda (button) (plist-get button :text)) row))
                      (plist-get markup :inline_keyboard))))
    (dolist (row rows)
      (should (<= (length row) 3))
      (dolist (label row)
        (should (<= (string-width label) (alist-get (length row) agent-workspace-telegram-test-phone)))))
    rows))

(defun agent-workspace-telegram-test-bot-polling-p ()
  "Non-nil if a getUpdates is waiting (the bot polls)."
  (and agent-workspace-telegram-test-bot--polling t))

(defun agent-workspace-telegram-test-bot-handled ()
  "Wait until the bot has handled every update fed so far: its getUpdates'
offset past the last one (set as each is handled, in the same turn)."
  (agent-workspace-telegram-test-wait (lambda () (> agent-workspace-telegram-bot--offset agent-workspace-telegram-test-bot--update-id))
                       "the bot handling the updates fed"))

(defun agent-workspace-telegram-test-bot--reset ()
  (cl-incf agent-workspace-telegram-test-bot--run)
  (setq agent-workspace-telegram-test-bot-calls nil
        agent-workspace-telegram-test-bot-sent nil
        agent-workspace-telegram-test-bot-pinned nil
        agent-workspace-telegram-test-bot-deleted nil
        agent-workspace-telegram-test-bot-updates nil
        agent-workspace-telegram-test-bot-replies nil
        agent-workspace-telegram-test-bot-unknown nil
        agent-workspace-telegram-test-bot-topics nil
        agent-workspace-telegram-test-bot--polling nil
        agent-workspace-telegram-test-bot--update-id 100
        agent-workspace-telegram-test-bot--message-id 1000))

;; ====== THE KEYRING ======
;; Where the bot's token is kept, stood in for, in memory
;; (`agent-workspace-telegram-bot-token-get-function' and the others): no
;; test reaches auth-source's files or the system's keyring.

(defvar agent-workspace-telegram-test-keyring nil
  "What the stand-in keyring holds: ((HOST USER PORT) . SECRET).")

(cl-defun agent-workspace-telegram-test--keyring-get (&key host user port)
  (cdr (assoc (list host user port) agent-workspace-telegram-test-keyring)))

(cl-defun agent-workspace-telegram-test--keyring-save (&key host user port secret)
  (setf (alist-get (list host user port) agent-workspace-telegram-test-keyring nil nil #'equal) secret)
  t)

(cl-defun agent-workspace-telegram-test--keyring-delete (&key host user port)
  (prog1 (and (assoc (list host user port) agent-workspace-telegram-test-keyring) t)
    (setq agent-workspace-telegram-test-keyring (seq-remove (lambda (entry) (equal (car entry) (list host user port)))
                                             agent-workspace-telegram-test-keyring))))

;; ====== THE BOT, SET UP ======

(defvar agent-workspace-telegram-bot-file)
(defvar agent-workspace-telegram-bot--token)
(defvar agent-workspace-telegram-bot--pairing)
(defvar agent-workspace-telegram-bot--pairing-read)
(defvar agent-workspace-telegram-bot--code)
(defvar agent-workspace-telegram-bot--offset)
(defvar agent-workspace-telegram-bot--handles)
(defvar agent-workspace-telegram-bot--by-message)
(defvar agent-workspace-telegram-bot--queue)
(defvar agent-workspace-telegram-bot--sent-times)
(defvar agent-workspace-telegram-bot--queue-timer)
(defvar agent-workspace-telegram-bot-ignored)
(defvar agent-workspace-telegram-bot-qrencode-program)
(defvar agent-workspace-telegram-bot--ignored-chats)
(defvar agent-workspace-telegram-bot--under-way)
(defvar agent-workspace-telegram-bot--late)
(defvar agent-workspace-telegram-groups--links)
(defvar agent-workspace-telegram-groups--read)
(defvar agent-workspace-telegram-groups-file)
(defvar agent-workspace-telegram-crew-topics--waiting)
(defvar agent-workspace-telegram-crew-topics--refused)
(defvar agent-workspace-telegram-crew-link--waiting)
(defvar agent-workspace-telegram-crew-link--groups)
(defvar agent-workspace-telegram-crew-live--quitting)
(defvar agent-workspace-telegram-crew-live)
(defvar agent-workspace-telegram-crew-agents)
(defvar agent-workspace-telegram-crew-monitors)
(defvar agent-workspace-telegram-crew-activity)
(defvar agent-workspace-telegram-crew-agents--answers)
(defvar agent-workspace-telegram-crew-requests)
(defvar agent-workspace-telegram-crew-requests--waiting)
(defvar agent-workspace-telegram-crew-issues)
(defvar agent-workspace-telegram-crew-issues--data)
(defvar agent-workspace-telegram-crew-issues--started)
(defvar agent-workspace-telegram-crew-issues--asking)
(defvar agent-workspace-telegram-crew-pulse)

(defun agent-workspace-telegram-test-bot-paired ()
  "The bot set up (its token in the stand-in keyring) and paired with you,
polling the stand-in."
  (agent-workspace-telegram-bot--save-pairing (list :bot "stand_in_emacs_bot" :bot-id 777000
                                        :user-id 4242 :chat-id 4242 :name "Me"))
  (agent-workspace-telegram-test--keyring-save :host "api.telegram.org" :user "stand_in_emacs_bot"
                                :secret agent-workspace-telegram-test-bot-token)
  (setq agent-workspace-telegram-bot--token nil)
  (agent-workspace-telegram-bot-start)
  (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-polling-p "the bot polling"))

(defun agent-workspace-telegram-test-bot-setup-code ()
  "Set the bot up on the stand-in (`agent-workspace-telegram-bot-setup'): the
pairing's code, from the link *Telegram bot* shows (not popped up)."
  (let (code)
    (cl-letf (((symbol-function 'pop-to-buffer)
               (lambda (buffer &rest _)
                 (with-current-buffer buffer
                   (goto-char (point-min))
                   (re-search-forward "https://t\\.me/[A-Za-z0-9_]+\\?start=\\([A-Za-z0-9_-]+\\)")
                   (setq code (match-string 1))))))
      (agent-workspace-telegram-bot-setup agent-workspace-telegram-test-bot-token)
      (agent-workspace-telegram-test-wait (lambda () code) "the pairing's link shown"))
    code))

(defun agent-workspace-telegram-test-bot--reset-module ()
  "The bot module's state (agent-workspace-telegram-bot.el) emptied, if it's
loaded: not polling, no pairing (its file gone), no message sent."
  (when (fboundp 'agent-workspace-telegram-bot--unneeded)
    (agent-workspace-telegram-bot--unneeded)
    (when (timerp agent-workspace-telegram-bot--queue-timer) (cancel-timer agent-workspace-telegram-bot--queue-timer))
    (when (file-exists-p agent-workspace-telegram-bot-file) (delete-file agent-workspace-telegram-bot-file))
    (agent-workspace-telegram-bot--clear-queue)
    (setq agent-workspace-telegram-bot--token nil
          agent-workspace-telegram-bot--pairing nil
          agent-workspace-telegram-bot--pairing-read nil
          agent-workspace-telegram-bot--code nil
          agent-workspace-telegram-bot--offset 0
          agent-workspace-telegram-bot--queue nil
          agent-workspace-telegram-bot--sent-times nil
          agent-workspace-telegram-bot--queue-timer nil
          ;; The stand-in, emptied, answers none of them.
          agent-workspace-telegram-bot--under-way 0
          agent-workspace-telegram-bot--late nil
          agent-workspace-telegram-bot-ignored nil
          agent-workspace-telegram-bot--ignored-chats nil)
    (clrhash agent-workspace-telegram-bot--handles)
    (clrhash agent-workspace-telegram-bot--by-message))
  (when (boundp 'agent-workspace-telegram-crew-topics--waiting)
    (clrhash agent-workspace-telegram-crew-topics--waiting)
    (setq agent-workspace-telegram-crew-topics--refused nil))
  (when (boundp 'agent-workspace-telegram-crew-link--waiting)
    (setq agent-workspace-telegram-crew-link--waiting nil
          agent-workspace-telegram-crew-link--groups nil))
  (when (boundp 'agent-workspace-telegram-crew-live--quitting)
    (setq agent-workspace-telegram-crew-live--quitting nil))
  (when (fboundp 'agent-workspace-telegram-crew-live--forget)
    (agent-workspace-telegram-crew-live--forget))
  (when (fboundp 'agent-workspace-telegram-crew-listing--forget-all)
    (agent-workspace-telegram-crew-listing--forget-all))
  (when (boundp 'agent-workspace-telegram--hands)
    (clrhash agent-workspace-telegram--hands))
  (when (boundp 'agent-workspace-telegram-crew-agents--answers)
    (clrhash agent-workspace-telegram-crew-agents--answers))
  (when (boundp 'agent-workspace-telegram-crew-requests--waiting)
    (clrhash agent-workspace-telegram-crew-requests--waiting))
  (when (boundp 'agent-workspace-telegram-crew-issues--data)
    (clrhash agent-workspace-telegram-crew-issues--data)
    (clrhash agent-workspace-telegram-crew-issues--started)
    (setq agent-workspace-telegram-crew-issues--asking nil))
  (when (fboundp 'agent-workspace-telegram-crew-pulse--forgotten-h)
    (agent-workspace-telegram-crew-pulse--forgotten-h))
  (when (boundp 'agent-workspace-telegram-groups--links)
    (setq agent-workspace-telegram-groups--links nil
          agent-workspace-telegram-groups--read nil)
    (when (file-exists-p agent-workspace-telegram-groups-file) (delete-file agent-workspace-telegram-groups-file))))

;; ====== A CREW ======
;; Agent workspace stood in for: a
;; crew in /proj/, its agents plists (:name :role :worker :colour :project
;; :state :branch :loop :events...), changed in place by the test; what it's asked
;; recorded. Waking an agent whose role is in
;; `agent-workspace-telegram-test-crew-full' refused, as at its max; looping one
;; that isn't a :worker, refused.

(defvar agent-workspace-telegram-test-crew-agents nil "The stand-in crew's agents, in order.")

(defvar agent-workspace-telegram-test-crew-open t
  "Non-nil while the stand-in crew is open.")

(defvar agent-workspace-telegram-test-crew-done nil
  "What the crew was asked, the latest first: (send NAME TEXT ARGS...),
\(room :kind ...).")

(defvar agent-workspace-telegram-test-crew-full nil
  "Roles at their max in the stand-in crew: waking one of theirs refused.")

(defvar agent-workspace-telegram-test-crew-submitted-function nil
  "Called with (AGENT TEXT) as the stand-in agent-workspace-send submits
TEXT to AGENT (not working): within the call, as agent-shell's
input-submitted comes.")

(defvar agent-workspace-telegram-test-crew-kept nil
  "What the stand-in agent-workspace-send keeps for an agent waking up.
\(AGENT TEXT . ARGS) each, the last first, until
`agent-workspace-telegram-test-crew-up'.")

(defun agent-workspace-telegram-test-crew--sent (agent text args)
  "Note that AGENT was sent TEXT, with ARGS but its :late."
  (push (append (list 'send (plist-get agent :name) text)
                (cl-loop for (key value) on args by #'cddr
                         unless (eq key :late) append (list key value)))
        agent-workspace-telegram-test-crew-done))

(defun agent-workspace-telegram-test-crew-up (agent &optional why)
  "AGENT's session is there: it's sent what was kept for it.
WHY: it never will be, and its senders are told so."
  (let ((kept (reverse agent-workspace-telegram-test-crew-kept)))
    (setq agent-workspace-telegram-test-crew-kept nil)
    (plist-put agent :state (if why 'stuck 'desk))
    (pcase-dolist (`(,_ ,text . ,args) kept)
      (funcall (plist-get args :late) why)
      (unless why
        (agent-workspace-telegram-test-crew--sent agent text args)))))

(defun agent-workspace-telegram-test-crew-agent (name)
  "The stand-in crew's agent NAME."
  (seq-find (lambda (agent) (equal (plist-get agent :name) name)) agent-workspace-telegram-test-crew-agents))

(defun agent-workspace-telegram-test-crew--recipients (_project text)
  "Who TEXT goes to, as the room's compose line says: #NAME, #ROLE (the
first free), #all (those awake): (AGENTS . MESSAGE), or (nil . WHY)."
  (if (not (string-match "\\`#\\([a-z][a-z0-9-]*\\)\\s-*" text))
      (cons nil "Say who: #name, #role or #all")
    (let ((name (match-string 1 text))
          (message (string-trim (substring text (match-end 0)))))
      (cond ((equal name "all")
             (cons (seq-filter (lambda (agent) (not (memq (plist-get agent :state) '(home asleep))))
                               agent-workspace-telegram-test-crew-agents)
                   message))
            ((agent-workspace-telegram-test-crew-agent name) (cons (list (agent-workspace-telegram-test-crew-agent name)) message))
            ((seq-find (lambda (agent) (equal (plist-get agent :role) name)) agent-workspace-telegram-test-crew-agents)
             (cons (list (seq-find (lambda (agent) (equal (plist-get agent :role) name)) agent-workspace-telegram-test-crew-agents))
                   message))
            (t (cons nil (format "No agent or role %s" name)))))))

(defun agent-workspace-telegram-test-crew-ask (agent &optional key)
  "What AGENT's raised hand asks, a plist: the latest, or KEY's.
Nil if its hand is down, or that one no longer waits.  Several: each
under the one asked after it, its :under."
  (when (eq (plist-get agent :state) 'hand)
    (let ((ask (plist-get agent :ask)))
      (when key
        (while (and ask (not (equal (plist-get ask :key) key)))
          (setq ask (plist-get ask :under))))
      ask)))

(defun agent-workspace-telegram-test-crew-asks (agent)
  "All AGENT's raised hand asks, the latest first."
  (let ((ask (agent-workspace-telegram-test-crew-ask agent)))
    (cl-loop while ask collect ask do (setq ask (plist-get ask :under)))))

(defun agent-workspace-telegram-test-crew-over (name key)
  "What agent NAME's hand KEY names asks answered, the hooks told:
the others wait on, or none left, its hand lowered."
  (let* ((agent (agent-workspace-telegram-test-crew-agent name))
         (left (seq-remove (lambda (ask) (equal (plist-get ask :key) key))
                           (agent-workspace-telegram-test-crew-asks agent)))
         (chain nil))
    (dolist (ask (reverse left))
      (setq chain (plist-put (copy-sequence ask) :under chain)))
    (if chain
        (progn (plist-put agent :ask chain)
               (run-hook-with-args 'agent-workspace-change-functions agent 'state))
      (plist-put agent :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions agent 'hand 'working))))

(defun agent-workspace-telegram-test-crew-worker (name)
  "A worker NAME, with no issue, added to the stand-in crew: the agent."
  (let ((worker (list :name name :role nil :worker t :colour "green" :project "/proj/" :state 'desk
                      :issue nil :issue-title nil)))
    (setq agent-workspace-telegram-test-crew-agents (append agent-workspace-telegram-test-crew-agents (list worker)))
    worker))

(defun agent-workspace-telegram-test-crew-takes (worker role issue)
  "WORKER in ROLE with ISSUE (both nil: its issue gone), the hooks told.
As agent-workspace tells it: the issue, then the role."
  (plist-put worker :issue issue)
  (plist-put worker :role role)
  (run-hook-with-args 'agent-workspace-change-functions worker 'issue)
  (run-hook-with-args 'agent-workspace-change-functions worker 'role))

(defmacro agent-workspace-telegram-test-crew (&rest body)
  "BODY on the stand-in Telegram, the bot paired, a crew in /proj/: ada
\(builder, blue) and ken (reviewer, magenta), at their desks; its group
not linked yet (`agent-workspace-telegram-test-crew-link')."
  (declare (indent 0))
  `(agent-workspace-telegram-test-with
     (agent-workspace-telegram-test-bot-paired)
     (let ((agent-workspace-telegram-test-crew-agents
            (list (list :name "ada" :role "builder" :colour "blue" :project "/proj/" :state 'desk)
                  (list :name "ken" :role "reviewer" :colour "magenta" :project "/proj/" :state 'desk)))
           (agent-workspace-telegram-test-crew-open t)
           (agent-workspace-telegram-test-crew-done nil)
           (agent-workspace-telegram-test-crew-full nil)
           (inhibit-message t))
       (cl-letf (((symbol-function 'agent-workspace-crews) (lambda () (and agent-workspace-telegram-test-crew-open (list "/proj/"))))
                 ((symbol-function 'agent-workspace-agents)
                  (lambda (&optional project) (and (equal project "/proj/") agent-workspace-telegram-test-crew-agents)))
                 ;; Its roles' order: as they were made (ada the builder
                 ;; first, then ken the reviewer).
                 ((symbol-function 'agent-workspace-agents-by-role)
                  (lambda (&optional project) (and (equal project "/proj/") agent-workspace-telegram-test-crew-agents)))
                 ((symbol-function 'agent-workspace-agent)
                  (lambda (name &optional project) (and (equal project "/proj/") (agent-workspace-telegram-test-crew-agent name))))
                 ((symbol-function 'agent-workspace-agent-name) (lambda (agent) (plist-get agent :name)))
                 ((symbol-function 'agent-workspace-agent-role) (lambda (agent) (plist-get agent :role)))
                 ((symbol-function 'agent-workspace-role-text) (lambda (agent) (or (plist-get agent :role) "worker")))
                 ((symbol-function 'agent-workspace-worker-p) (lambda (agent) (plist-get agent :worker)))
                 ((symbol-function 'agent-workspace-roles)
                  (lambda (&optional _project)
                    '(("lead" :leads t :labels ("lead")) ("builder" :labels ("build")) ("reviewer" :labels ("review"))
                      ("profiler" :labels ("perf")) ("scribe"))))
                 ((symbol-function 'agent-workspace-role)
                  (lambda (agent) (and (equal (plist-get agent :role) "lead") (list :leads t))))
                 ((symbol-function 'agent-workspace-agent-colour) (lambda (agent) (plist-get agent :colour)))
                 ((symbol-function 'agent-workspace-agent-project) (lambda (agent) (plist-get agent :project)))
                 ((symbol-function 'agent-workspace-agent-state) (lambda (agent) (plist-get agent :state)))
                 ((symbol-function 'agent-workspace-agent-since) (lambda (agent) (plist-get agent :since)))
                 ((symbol-function 'agent-workspace-agent-error) (lambda (agent) (plist-get agent :error)))
                 ((symbol-function 'agent-workspace-agent-issue) (lambda (agent) (plist-get agent :issue)))
                 ((symbol-function 'agent-workspace-agent-issue-title) (lambda (agent) (plist-get agent :issue-title)))
                 ((symbol-function 'agent-workspace-agent-loop) (lambda (agent) (plist-get agent :loop)))
                 ((symbol-function 'agent-workspace-agent-branch) (lambda (agent) (plist-get agent :branch)))
                 ((symbol-function 'agent-workspace-inbox-count) (lambda (agent) (or (plist-get agent :events) 0)))
                 ((symbol-function 'agent-workspace-sleep)
                  (lambda (agent)
                    (push (list 'sleep (plist-get agent :name)) agent-workspace-telegram-test-crew-done)
                    (plist-put agent :state 'asleep)))
                 ((symbol-function 'agent-workspace-wake)
                  (lambda (agent)
                    (when (member (plist-get agent :role) agent-workspace-telegram-test-crew-full)
                      (user-error "1 %s runs already, as many as the role allows" (plist-get agent :role)))
                    (push (list 'wake (plist-get agent :name)) agent-workspace-telegram-test-crew-done)
                    (plist-put agent :state 'waking)))
                 ((symbol-function 'agent-workspace-loop-set)
                  (lambda (agent on &optional _why)
                    (when (and on (not (plist-get agent :worker)))
                      (user-error "%s has a role of its own, %s, so it gets only what you give it"
                                  (plist-get agent :name) (plist-get agent :role)))
                    (push (list 'loop (plist-get agent :name) (and on t)) agent-workspace-telegram-test-crew-done)
                    (plist-put agent :loop (and on t))))
                 ((symbol-function 'agent-workspace-agent-buffer) (lambda (agent) (plist-get agent :buffer)))
                 ((symbol-function 'agent-workspace-live-p)
                  (lambda (agent) (not (memq (plist-get agent :state) '(home asleep)))))
                 ((symbol-function 'agent-workspace-buffer-agent)
                  (lambda (&optional buffer)
                    (seq-find (lambda (agent) (eq (plist-get agent :buffer) (or buffer (current-buffer))))
                              agent-workspace-telegram-test-crew-agents)))
                 ((symbol-function 'agent-workspace-hand-ask) #'agent-workspace-telegram-test-crew-ask)
                 ;; Its hand's keys while it's raised, as agent-workspace's.
                 ((symbol-function 'agent-workspace-hand-key)
                  (lambda (agent) (plist-get (agent-workspace-telegram-test-crew-ask agent) :key)))
                 ((symbol-function 'agent-workspace-hand-keys)
                  (lambda (agent)
                    (reverse (mapcar (lambda (ask) (plist-get ask :key)) (agent-workspace-telegram-test-crew-asks agent)))))
                 ((symbol-function 'agent-workspace-hand-text)
                  (lambda (agent &optional key) (plist-get (agent-workspace-telegram-test-crew-ask agent key) :text)))
                 ((symbol-function 'agent-workspace-hand-description)
                  (lambda (agent &optional key) (plist-get (agent-workspace-telegram-test-crew-ask agent key) :description)))
                 ((symbol-function 'agent-workspace-state-text) (lambda (agent) (plist-get (plist-get agent :ask) :text)))
                 ;; Its ask's :options (a question's), else a permission's.
                 ((symbol-function 'agent-workspace-hand-options)
                  (lambda (agent &optional key)
                    (mapcar (lambda (label) (cons label #'ignore))
                            (or (plist-get (agent-workspace-telegram-test-crew-ask agent key) :options) '("Allow" "Reject" "Go to it")))))
                 ;; A question in its session takes your words if its ask
                 ;; says :takes-text.
                 ((symbol-function 'agent-workspace-hand-takes-text-p)
                  (lambda (agent &optional key)
                    (and (plist-get (agent-workspace-telegram-test-crew-ask agent key) :takes-text) t)))
                 ;; Answered, its hand lowered within the call (as agent-
                 ;; shell's elicitation-response can do it).
                 ((symbol-function 'agent-workspace-hand-answer-text)
                  (lambda (agent text &optional key)
                    (when (and key (not (agent-workspace-telegram-test-crew-ask agent key)))
                      (user-error "%s no longer asks that: nothing answered" (plist-get agent :name)))
                    (unless (plist-get (agent-workspace-telegram-test-crew-ask agent key) :takes-text)
                      (user-error "%s asks nothing a text answers (%s): nothing answered"
                                  (plist-get agent :name) (plist-get (plist-get agent :ask) :text)))
                    (push (list 'answer-text (plist-get agent :name) text) agent-workspace-telegram-test-crew-done)
                    (agent-workspace-telegram-test-crew-over
                     (plist-get agent :name) (or key (plist-get (plist-get agent :ask) :key)))))
                 ((symbol-function 'agent-workspace-hand-answer)
                  (lambda (agent label key)
                    (unless (agent-workspace-telegram-test-crew-ask agent key)
                      (user-error "%s no longer asks that: nothing answered" (plist-get agent :name)))
                    (push (list 'answer (plist-get agent :name) label) agent-workspace-telegram-test-crew-done)
                    ;; One of several: which, and gone within the call; one
                    ;; rejected, the others cancelled with it, as
                    ;; agent-shell does.
                    (when (cdr (agent-workspace-telegram-test-crew-asks agent))
                      (push (list 'answered key label) agent-workspace-telegram-test-crew-done)
                      (agent-workspace-telegram-test-crew-over (plist-get agent :name) key)
                      (when (equal label "Reject")
                        (dolist (ask (agent-workspace-telegram-test-crew-asks agent))
                          (agent-workspace-telegram-test-crew-over (plist-get agent :name) (plist-get ask :key)))))))
                 ;; Its ask's :questions (agent-workspace-hand-questions'
                 ;; plists); answered or declined all at once, with its
                 ;; key, its hand lowered within the call.
                 ((symbol-function 'agent-workspace-hand-questions)
                  (lambda (agent &optional key) (plist-get (agent-workspace-telegram-test-crew-ask agent key) :questions)))
                 ((symbol-function 'agent-workspace-hand-answer-questions)
                  (lambda (agent answers &optional key)
                    (when (and key (not (agent-workspace-telegram-test-crew-ask agent key)))
                      (user-error "%s no longer asks that: nothing answered" (plist-get agent :name)))
                    (dolist (question (plist-get (agent-workspace-telegram-test-crew-ask agent key) :questions))
                      (unless (cdr (assoc (plist-get question :key) answers))
                        (user-error "No answer to \"%s\": nothing answered" (plist-get question :title))))
                    (push (list 'answer-questions (plist-get agent :name) answers) agent-workspace-telegram-test-crew-done)
                    (plist-put agent :state 'working)
                    (run-hook-with-args 'agent-workspace-state-change-functions agent 'hand 'working)))
                 ((symbol-function 'agent-workspace-hand-decline-questions)
                  (lambda (agent &optional key)
                    (when (and key (not (agent-workspace-telegram-test-crew-ask agent key)))
                      (user-error "%s no longer asks that: nothing declined" (plist-get agent :name)))
                    (push (list 'decline-questions (plist-get agent :name)) agent-workspace-telegram-test-crew-done)
                    (plist-put agent :state 'working)
                    (run-hook-with-args 'agent-workspace-state-change-functions agent 'hand 'working)))
                 ((symbol-function 'agent-workspace-restart)
                  (lambda (agent)
                    (push (list 'restart (plist-get agent :name)) agent-workspace-telegram-test-crew-done)
                    (plist-put agent :state 'desk)))
                 ((symbol-function 'agent-workspace-interrupt)
                  (lambda (agent)
                    (when (memq (plist-get agent :state) '(home asleep))
                      (user-error "%s is %s" (plist-get agent :name) (plist-get agent :state)))
                    (push (list 'interrupt (plist-get agent :name)) agent-workspace-telegram-test-crew-done)))
                 ((symbol-function 'agent-workspace-recipients) #'agent-workspace-telegram-test-crew--recipients)
                 ((symbol-function 'agent-workspace-send)
                  (lambda (agent text &rest args)
                    (when (memq (plist-get agent :state) '(home asleep))
                      (user-error "%s is %s" (plist-get agent :name) (plist-get agent :state)))
                    (if (eq (plist-get agent :state) 'waking)
                        (push (cons agent (cons text args)) agent-workspace-telegram-test-crew-kept)
                      (agent-workspace-telegram-test-crew--sent agent text args))
                    (if (memq (plist-get agent :state) '(working hand))
                        'queued
                      ;; Submitted at once, as agent-shell does: its turn
                      ;; starts within the call.
                      (when (and agent-workspace-telegram-test-crew-submitted-function
                                 (not (eq (plist-get agent :state) 'waking)))
                        (funcall agent-workspace-telegram-test-crew-submitted-function agent text))
                      'sent)))
                 ((symbol-function 'agent-workspace-room-post)
                  (lambda (_project &rest entry) (push (cons 'room entry) agent-workspace-telegram-test-crew-done))))
         (provide 'agent-workspace-core)
         ,@body))))

(defun agent-workspace-telegram-test-crew-opens ()
  "The stand-in crew opens, the hooks told of each agent as a saved crew's."
  (setq agent-workspace-telegram-test-crew-open t)
  (dolist (agent agent-workspace-telegram-test-crew-agents)
    (run-hook-with-args 'agent-workspace-change-functions agent 'created)))

(defun agent-workspace-telegram-test-crew-closes ()
  "The stand-in crew closes, the hooks told as agent-workspace does."
  (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
  (setq agent-workspace-telegram-test-crew-open nil)
  (dolist (agent agent-workspace-telegram-test-crew-agents)
    (run-hook-with-args 'agent-workspace-change-functions agent 'closed)))

(defun agent-workspace-telegram-test-crew-link ()
  "The stand-in crew linked to `agent-workspace-telegram-test-group',
each agent's thread opened: its topic made."
  (agent-workspace-telegram-groups--link "/proj/" agent-workspace-telegram-test-group nil)
  (dolist (agent agent-workspace-telegram-test-crew-agents)
    (agent-workspace-telegram-crew-topic agent #'ignore))
  (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-group-topics "/proj/")) (length agent-workspace-telegram-test-crew-agents)))
                       "the agents' topics"))

(defun agent-workspace-telegram-test-crew-raise (name key text &rest ask)
  "Agent NAME raises its hand (its ask KEY saying TEXT, with ASK: :kind
question, :options its labels, :takes-text, :canvas...): its state hand,
the hooks told as agent-workspace does.  Its hand raised already: what it
asked before waits under it, its state's hooks not told."
  (let* ((agent (agent-workspace-telegram-test-crew-agent name))
         (old (plist-get agent :state)))
    (plist-put agent :ask (append (list :key key :text text) ask
                                  (list :under (agent-workspace-telegram-test-crew-ask agent))))
    (plist-put agent :state 'hand)
    (unless (eq old 'hand)
      (run-hook-with-args 'agent-workspace-state-change-functions agent old 'hand))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)
    (run-hook-with-args 'agent-workspace-hand-functions agent)))

(defun agent-workspace-telegram-test-crew-thread (name)
  "Agent NAME's topic in the stand-in crew's group."
  (plist-get (cdr (assoc name (agent-workspace-telegram-group-topics "/proj/"))) :thread))

;; ====== ITS AGENTS' SESSIONS ======
;; agent-shell stood in for: the subscriptions to a session's events kept
;; (`agent-shell-subscribe-to'), its events fired by the test.

(defvar agent-workspace-telegram-test-subscribed nil
  "agent-shell's subscriptions made: (BUFFER EVENT HANDLER), the latest first.")

(defun agent-workspace-telegram-test-session-fire (buffer event &rest data)
  "agent-shell's EVENT in BUFFER, with DATA (a plist): to its subscribers."
  (let ((event-data (cl-loop for (key value) on data by #'cddr collect (cons key value))))
    (pcase-dolist (`(,b ,e ,handler) (reverse agent-workspace-telegram-test-subscribed))
      (when (and (eq b buffer) (eq e event))
        (funcall handler (list (cons :event event) (cons :data event-data)))))))

(defmacro agent-workspace-telegram-test-crew-sessions (&rest body)
  "BODY with the stand-in crew linked, its agents' sessions `ada-session'
and `ken-session' watched (agent-shell stood in for: a prompt sent is
submitted at once), you away
\(`agent-workspace-telegram-test-presence-change-functions' none)."
  (declare (indent 0))
  `(let ((agent-workspace-telegram-test-subscribed nil)
         (agent-workspace-telegram-test-crew-submitted-function
          (lambda (agent text)
            (when (plist-get agent :buffer)
              (agent-workspace-telegram-test-session-fire (plist-get agent :buffer) 'input-submitted :prompt text)))))
     (cl-letf (((symbol-function 'agent-shell-subscribe-to)
                (cl-function (lambda (&key shell-buffer event on-event &allow-other-keys)
                               (push (list shell-buffer event on-event) agent-workspace-telegram-test-subscribed)))))
       (agent-workspace-telegram-test-crew
         (let ((agent-workspace-telegram-test-presence-change-functions nil))
           (agent-workspace-telegram-test-presence-set 'here)
           (agent-workspace-telegram-test-crew-link)
           (let ((ada-session (agent-workspace-telegram-test-buffer "ada · builder"))
                 (ken-session (agent-workspace-telegram-test-buffer "ken · reviewer")))
             (plist-put (agent-workspace-telegram-test-crew-agent "ada") :buffer ada-session)
             (plist-put (agent-workspace-telegram-test-crew-agent "ken") :buffer ken-session)
             (dolist (buffer (list ada-session ken-session))
               (with-current-buffer buffer (agent-workspace-telegram-crew-talk--watch-h)))
             (agent-workspace-telegram-test-presence-set 'away)
             (unwind-protect (progn ,@body)
               (agent-workspace-telegram-test-presence-set 'here)
               (clrhash agent-workspace-telegram--hands)
               (kill-buffer ada-session)
               (kill-buffer ken-session))))))))

;; ====== BOTH ======

(defun agent-workspace-telegram-test-wait (predicate &optional what seconds)
  "Wait until PREDICATE is non-nil (at most SECONDS, 5), timers and processes
running meanwhile; its value. Never: the test fails, saying WHAT."
  (let ((end (+ (float-time) (or seconds 5)))
        value)
    (while (and (not (setq value (funcall predicate)))
                (< (float-time) end))
      (accept-process-output nil 0.01))
    (or value (ert-fail (list "Waited in vain" (or what predicate))))))

(defun agent-workspace-telegram-test-settle (&optional seconds)
  "Let timers and processes run for SECONDS (0.05): what's due delivered."
  (let ((end (+ (float-time) (or seconds 0.05))))
    (while (< (float-time) end)
      (accept-process-output nil 0.01))))

(defmacro agent-workspace-telegram-test-with (&rest body)
  "BODY with the stand-in Telegram (see above): the Bot API's calls answered
by it, the token kept in memory, you here; everything emptied before and
after.  A method or URL the stand-in doesn't know fails the test."
  (declare (indent 0))
  `(progn
     (agent-workspace-telegram-test-bot--reset)
     (agent-workspace-telegram-test-bot--reset-module)
     (setq agent-workspace-telegram-test-keyring nil
           agent-workspace-telegram-test--presence (list :state 'here))
     (dlet ((agent-workspace-telegram-bot-http-function #'agent-workspace-telegram-test-bot-http)
            (agent-workspace-telegram-bot-token-get-function #'agent-workspace-telegram-test--keyring-get)
            (agent-workspace-telegram-bot-token-save-function #'agent-workspace-telegram-test--keyring-save)
            (agent-workspace-telegram-bot-token-delete-function #'agent-workspace-telegram-test--keyring-delete)
            ;; No live message under a turn's prompt: a test of them
            ;; turns them on.
            (agent-workspace-telegram-crew-live nil)
            ;; No Agents topic in a linked group: a test of it turns it
            ;; on.
            (agent-workspace-telegram-crew-agents nil)
            ;; No Monitors topic either: a test of it turns it on.
            (agent-workspace-telegram-crew-monitors nil)
            ;; No Activity topic either (the feed in General): a test of
            ;; it turns it on.
            (agent-workspace-telegram-crew-activity nil)
            ;; No Requests topic either: a test of it turns it on.
            (agent-workspace-telegram-crew-requests nil)
            ;; No Issues topic either: a test of it turns it on.
            (agent-workspace-telegram-crew-issues nil)
            ;; No Pulse topic either: a test of it turns it on.
            (agent-workspace-telegram-crew-pulse nil)
            ;; No qrencode run: a test wanting the pairing's QR code gives
            ;; its stand-in.
            (agent-workspace-telegram-bot-qrencode-program "agent-workspace-telegram-test-no-qrencode"))
       (cl-letf ((;; Nothing reaches the network: no URL fetched.
                  (symbol-function 'url-retrieve)
                  (lambda (url &rest _) (push url agent-workspace-telegram-test-bot-unknown) nil)))
         (unwind-protect
             (progn ,@body
                    (should-not agent-workspace-telegram-test-bot-unknown))
           (agent-workspace-telegram-test-bot--reset-module)
           (agent-workspace-telegram-test-bot--reset))))))

;; ====== THE MODE ======
;; On, as a user turns it on: its hooks added.  No crew is open: the bot doesn't
;; start.
(agent-workspace-telegram-mode 1)

(provide 'agent-workspace-telegram-test-helper)

;;; agent-workspace-telegram-test-helper.el ends here
