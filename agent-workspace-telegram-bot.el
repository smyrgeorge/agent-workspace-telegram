;;; agent-workspace-telegram-bot.el --- The bot: Emacs's line to you on Telegram  -*- lexical-binding: t; -*-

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

;; The bot: Emacs's line to you on Telegram (agent-workspace-telegram.el, THE
;; BOT).  Loaded by agent-workspace-telegram-parts.el.
;;
;; WHO IT TALKS TO: the bot you made (its token kept: host api.telegram.org,
;; user its name; `agent-workspace-telegram-bot-token-get-function') and you,
;; paired once: your Telegram user and chat ids, with the bot's name and id, in
;; `agent-workspace-telegram-bot-file' (no secret).  Anyone else writing to it
;; is ignored, never answered.
;;
;; WHEN IT RUNS: while something needs it (`agent-workspace-telegram-bot-need'):
;; a crew open in this Emacs, its pairing, a question of the agent command.
;; None left: stopped, once what was being sent is.  In one Emacs at a time
;; (agent-workspace-telegram-bot-lock.el): while another runs it, looked at
;; again every `agent-workspace-telegram-bot--held-every' seconds.  Sending
;; needs none of it.  What you wrote before it started isn't passed on: you're
;; told so, there.
;;
;; RECEIVING: long polling (getUpdates,
;; `agent-workspace-telegram-bot-poll-timeout'), a call at a time, again as soon
;; as one answers; the network down: again after a while, longer each time
;; (`agent-workspace-telegram-bot-retries'); the token refused (401): stopped,
;; said once.  Your messages go to
;; `agent-workspace-telegram-bot-message-functions' with what the message they
;; reply to was about; a button pressed, to the callback of the message it's on.
;;
;; SENDING: `agent-workspace-telegram-bot-send' (text, buttons, a file or a
;; photo, what it's about, a callback for its buttons, a label on top; to your
;; chat with it, or a linked group's topic), queued, at most
;; `agent-workspace-telegram-bot-rate' a minute (Telegram's own limit: a 429's
;; retry_after, waited for).  Telegram out of reach (no answer, a server error):
;; what waits for you (its :still says so) sent again, after a while, longer
;; each time (`agent-workspace-telegram-bot-retries'), until it no longer
;; waits; refused for good, its short form instead (:short), or a warning in
;; Emacs.  It returns a handle:
;; `agent-workspace-telegram-bot-edit' changes the message later (a question
;; answered in Emacs meanwhile: its buttons gone).  Buttons laid out to read
;; whole on a phone: as many a row as it shows uncut
;; (`agent-workspace-telegram-bot-per-row'), a label too long for a row of its
;; own cut (`agent-workspace-telegram-bot-short-labels').
;;
;; GROUPS (agent-workspace-telegram-groups.el): your message in a linked group's
;; topic is about what the topic is
;; (`agent-workspace-telegram-bot-group-thread-about-function'); what the bot
;; says while handling it goes to that topic too.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-bot-http)
(require 'agent-workspace-telegram-bot-lock)

(declare-function agent-workspace-crews "agent-workspace-core")

;; Defined by later parts, loaded after this one.
(declare-function agent-workspace-telegram-crew-talk--about "agent-workspace-telegram-crew-talk")

(defvar agent-workspace-telegram-bot--pairing nil
  "Who the bot talks to:
\(:bot NAME :bot-id ID :user-id ID :chat-id ID :name FIRST-NAME), read from
`agent-workspace-telegram-bot-file'; :user-id nil while not paired yet.")
(defvar agent-workspace-telegram-bot--pairing-read nil "Non-nil once the file was read.")
(defvar agent-workspace-telegram-bot--code nil
  "The pairing's code while it waits:
\(:code CODE :until TIME :wrong WHO), WHO those who sent a wrong one, the latest
first.")

(defvar agent-workspace-telegram-bot--polling nil "Non-nil while the bot polls.")
(defvar agent-workspace-telegram-bot--generation 0
  "Bumped when polling stops: an answer to an earlier call is dropped.")
(defvar agent-workspace-telegram-bot--offset 0 "The next update's id (getUpdates' offset).")
(defvar agent-workspace-telegram-bot--failures 0 "Calls failed in a row (the network down).")
(defvar agent-workspace-telegram-bot--poll-timer nil "The next poll, when waiting to retry.")

(defvar agent-workspace-telegram-bot--poll-call nil
  "The getUpdates waiting for an update, its curl's process, or nil.")
(defvar agent-workspace-telegram-bot--started 0
  "When the bot last started (`float-time', whole seconds, as Telegram's dates).")

(defvar agent-workspace-telegram-bot--needs nil
  "What needs the bot to run: `crews', `setup', (ask . DIR)...")
(defvar agent-workspace-telegram-bot--crews-timer nil "The next look at the crews open.")
(defvar agent-workspace-telegram-bot--held-timer nil
  "The next looks at the lock, while another Emacs runs the bot needed here.")
(defconst agent-workspace-telegram-bot--held-every 60
  "Seconds between two looks at the lock another Emacs has.")
(defvar agent-workspace-telegram-bot--finish-timer nil
  "The looks at what's still to send, while the bot is stopping.")
(defvar agent-workspace-telegram-bot--finish-last nil
  "Non-nil while the bot, stopping, makes its last call.")
(defconst agent-workspace-telegram-bot--finish-most 60
  "Seconds the bot, stopping, polls on at most for what's still to send.
The rate's minute (`agent-workspace-telegram-bot-rate-window'): a crew
closing may send more than it lets go at once.")

(defvar agent-workspace-telegram-bot--late nil
  "Your messages from before the bot started, to tell you of.
\(CHAT THREAD WHAT) each, the latest first: CHAT nil in your chat with it.")

(defvar agent-workspace-telegram-bot--next 0 "The last handle given.")
(defvar agent-workspace-telegram-bot--handles (make-hash-table)
  "Each message sent, by handle:
\(:about :callback :popup :values :chat :message-id :ids :text...), :message-id
its last part's (the one with its buttons), :ids each of its parts', :shown
what each shows, by its id (HTML . KEYBOARD), :earlier the ids of its copies
asked again below, :sending non-nil while its parts are being sent, :attachment
the id of its part that's a file, :left-out its text if parts of it weren't
sent, as it no longer waited.")
(defvar agent-workspace-telegram-bot--by-message (make-hash-table :test #'equal)
  "Each message sent's handle, by its chat and Telegram message id.
Keyed (CHAT . ID): an id is its chat's own.")
(defvar agent-workspace-telegram-bot--queue nil "Calls waiting for the rate:
\(METHOD PARAMS DONE QUIET STILL TRIES), as they're given to
`agent-workspace-telegram-bot--enqueue', TRIES how many times it got no
answer.")
(defvar agent-workspace-telegram-bot--sent-times nil "When the last calls went, the latest first.")
(defvar agent-workspace-telegram-bot--queue-timer nil "The queue's next turn, when waiting.")
(defvar agent-workspace-telegram-bot--sending 0
  "Bumped when the queue is cleared (the bot forgotten):
a call waiting to be sent again (after a 429, or no answer) is dropped.")

(defconst agent-workspace-telegram-bot--undeletable "message can't be deleted"
  "A regexp: Telegram's error for a message a bot can't delete.
One over 48 hours old, most often: deleting it is refused, editing it
isn't.  A QUIET of `agent-workspace-telegram-bot--enqueue', for a caller
that does something about it.")

(defvar agent-workspace-telegram-bot-ignored nil
  "Updates from someone else than you, the latest first (their sender and text):
ignored, never answered.")

(defvar agent-workspace-telegram-bot-message-functions nil
  "Functions called with (MESSAGE ABOUT) for each message of yours to the bot:
MESSAGE Telegram's (a plist: :text, :voice, :reply_to_message...), ABOUT what
the message it replies to was about (nil: no reply, or one to a message sent
before Emacs started).  The first returning non-nil took it; none did: the bot
says how to answer.")

(defvar agent-workspace-telegram-bot--reply-thread nil
  "The topic of your message (or button) being handled:
what the bot says meanwhile goes there.")

(defvar agent-workspace-telegram-bot--reply-chat nil
  "The group of your message (or button)
being handled, nil in your chat with the bot: what the bot says meanwhile goes
there.")

(defvar agent-workspace-telegram-bot-button-functions nil
  "Functions called with (DATA CHAT MESSAGE-ID)
for a button of yours pressed whose data isn't a sent message's handle
\(KEY:INDEX): buttons that work whenever pressed, after Emacs restarts too (an
agent's card's, agent-workspace-telegram-crew-cards.el; a monitor's message's,
agent-workspace-telegram-crew-monitors.el).  The first returning non-nil took
it; what the bot says meanwhile goes where the message is.  A string returned:
the press's popup, on your phone (`agent-workspace-telegram-bot-popup');
what `agent-workspace-telegram-bot-popup-later' returned, its popup once its
text is known.")

(defvar agent-workspace-telegram-bot--popup nil
  "Non-nil while a button's press is answered with a popup.
See `agent-workspace-telegram-bot-popup': a cons whose cdr is what the
bot says meanwhile, the latest first, kept for it rather than sent.")

(defconst agent-workspace-telegram-bot--popup-max 200
  "The characters a press's popup shows at most.
Telegram's answerCallbackQuery's text.")

(defvar agent-workspace-telegram-bot-group-functions nil
  "Functions called with a group's chat id:
non-nil if it's linked, a chat the bot hears you in besides yours with it
\(agent-workspace-telegram-groups.el).")

(defvar agent-workspace-telegram-bot-unlinked-message-functions nil
  "Functions called with your MESSAGE in a group not linked:
the first returning non-nil took it (/link); none did, it's ignored.")

(defvar agent-workspace-telegram-bot-group-thread-about-function #'agent-workspace-telegram-crew-talk--about
  "Function called with (CHAT THREAD):
what your message in topic THREAD of linked group CHAT, not a reply, is about,
or nil.")

(defvar agent-workspace-telegram-bot-group-thread-failed-functions nil
  "Functions called with (CHAT THREAD DESCRIPTION)
when Telegram refused a message to topic THREAD of group CHAT.  The message is
sent again to the group's General.")

(defvar agent-workspace-telegram-bot-membership-functions nil
  "Functions called with (CHAT FROM STATUS OLD)
when you add the bot to a group, change its rights or remove it, or it can't
write there any more: CHAT Telegram's (a plist), FROM who did it (nil: unknown),
STATUS its new one, OLD its one before (member, administrator, left, kicked;
nil: unknown).  Added by anyone else, it leaves.")

(defvar agent-workspace-telegram-bot-chat-changed-functions nil
  "Functions called with (MESSAGE)
Telegram's own message saying a group the bot is in changed, whoever did it:
renamed (its :new_chat_title), or made a supergroup, its id a new one (its
:migrate_to_chat_id; turning a basic group's topics on does it).")

(defvar agent-workspace-telegram-bot-own-message-functions nil
  "Functions called with (MESSAGE), each of the bot's own it's told of.
Telegram's lines for what the bot did in a group (a topic made, closed or
reopened: :forum_topic_closed...), in a group not linked too.")

(defvar agent-workspace-telegram-bot--ignored-chats nil
  "The chats whose messages were ignored and said so: said once each.")

(defvar agent-workspace-telegram-bot-forgotten-functions nil
  "Functions called with no argument once the bot is forgotten.
By `agent-workspace-telegram-bot-forget': what they kept of it, gone
too.")

(defvar agent-workspace-telegram-bot-paired-functions nil
  "Functions called with no argument once you're paired.")

(defvar agent-workspace-telegram-bot-started-functions nil
  "Functions called with no argument when the bot starts polling.
Set up and paired (its commands registered:
agent-workspace-telegram-commands.el).")

;; YOUR PRESENCE, CHANGED: told by whoever keeps it
;; (`agent-workspace-telegram-presence-function').
(defvar agent-workspace-telegram-presence-change-functions nil
  "Functions called with (OLD NEW) when your presence changes (here, away, quiet)
once told by `agent-workspace-telegram-presence-changed'.")

;; WHO IT TALKS TO
(defun agent-workspace-telegram-bot-pairing ()
  "Who the bot talks to (see `agent-workspace-telegram-bot--pairing'), or nil."
  (unless agent-workspace-telegram-bot--pairing-read
    (setq agent-workspace-telegram-bot--pairing-read t
          agent-workspace-telegram-bot--pairing
          (and (file-readable-p agent-workspace-telegram-bot-file)
               ;; Not Lisp (cut short, written by hand): taken as none.
               (condition-case nil
                   (with-temp-buffer
                     (insert-file-contents agent-workspace-telegram-bot-file)
                     (read (current-buffer)))
                 ((end-of-file invalid-read-syntax file-error) nil)))))
  agent-workspace-telegram-bot--pairing)

(defun agent-workspace-telegram-bot--save-pairing (pairing)
  "Remember PAIRING (no secret in it)."
  (setq agent-workspace-telegram-bot--pairing pairing
        agent-workspace-telegram-bot--pairing-read t)
  (make-directory (file-name-directory agent-workspace-telegram-bot-file) t)
  (with-temp-file agent-workspace-telegram-bot-file
    (insert ";; The Telegram bot and who it talks to (agent-workspace-telegram-bot.el): no secret.\n")
    (prin1 pairing (current-buffer))
    (insert "\n")))

(defun agent-workspace-telegram-bot-id ()
  "The bot's Telegram user id, or nil."
  (plist-get (agent-workspace-telegram-bot-pairing) :bot-id))

(defun agent-workspace-telegram-bot-paired-p ()
  "Non-nil once the bot has you: set up and paired."
  (and (plist-get (agent-workspace-telegram-bot-pairing) :user-id) t))

(defun agent-workspace-telegram-bot--token-get ()
  "The bot's token: from memory, else where it's kept (then held)."
  (or agent-workspace-telegram-bot--token
      (when-let* ((bot (plist-get (agent-workspace-telegram-bot-pairing) :bot)))
        (setq agent-workspace-telegram-bot--token
              (funcall agent-workspace-telegram-bot-token-get-function :host "api.telegram.org" :user bot)))))

(defun agent-workspace-telegram-bot--you-p (user)
  "Non-nil if USER (Telegram's, a plist) is you."
  (and user (equal (plist-get user :id) (plist-get (agent-workspace-telegram-bot-pairing) :user-id))))

(defun agent-workspace-telegram-bot-chat ()
  "Your chat with the bot (its id), or nil."
  (plist-get (agent-workspace-telegram-bot-pairing) :chat-id))

(defun agent-workspace-telegram-bot-group-p (chat)
  "Non-nil if CHAT (an id) is a linked group: the bot hears you there."
  (and chat (not (equal chat (agent-workspace-telegram-bot-chat)))
       (run-hook-with-args-until-success 'agent-workspace-telegram-bot-group-functions chat)
       t))

(defun agent-workspace-telegram-bot--still-p (entry)
  "Non-nil if what ENTRY's message asks still waits, as its :still says.
Its :still is the sender's: one failing is taken as no longer waiting,
said."
  (condition-case err
      (funcall (plist-get entry :still))
    (error (message "Telegram: whether a message still waits unknown: %s" (error-message-string err))
           nil)))

(defun agent-workspace-telegram-bot--asks-p (entry)
  "Non-nil if ENTRY's message asks you something that still waits.
Its :still says so, and it isn't answered."
  (and (plist-get entry :still)
       (not (plist-get entry :answered))
       (agent-workspace-telegram-bot--still-p entry)))

(defun agent-workspace-telegram-bot--message-key (chat id)
  "Message ID of CHAT (nil: yours with the bot)
as `agent-workspace-telegram-bot--by-message' keys it: an id is its chat's own."
  (cons (or chat (agent-workspace-telegram-bot-chat)) id))

;; ITS TOKEN, KEPT: by default in auth-source, host api.telegram.org, user the
;; bot's name, port 443 (a file of auth-source's asks for one). Read in any of
;; `auth-sources'; saved in the first that can write (a file there already, the
;; Secret Service); deleted where it can (neither its files nor macOS's Keychain
;; nor the Secret Service can: said, to do by hand).
(defvar auth-sources)
(defvar auth-source-netrc-cache)
(declare-function auth-source-search "auth-source")
(declare-function auth-source-delete "auth-source")
(declare-function auth-source-forget+ "auth-source")

(cl-defun agent-workspace-telegram-bot-auth-source-get (&key host user)
  "The secret auth-source keeps for USER at HOST (`auth-sources'), or nil."
  (require 'auth-source)
  (let ((secret (plist-get (car (auth-source-search :host host :user user :max 1 :require '(:secret)))
                           :secret)))
    (if (functionp secret) (funcall secret) secret)))

(cl-defun agent-workspace-telegram-bot-auth-source-save (&key host user secret)
  "SECRET kept for USER at HOST by auth-source:
in the first of `auth-sources' that can write (a file there already, the Secret
Service; not macOS's Keychain, which auth-source can't write), asked first as
`auth-source-save-behavior' says.  A user error if it didn't take (read back to
check): none could write, or one kept for them already stays (auth-source can't
replace it)."
  (require 'auth-source)
  (auth-source-forget+ :host host :user user)
  (dlet ((auth-sources (seq-remove (lambda (source) (string-search "macos-keychain" (format "%s" source)))
                                   auth-sources)))
    (let* ((found (car (auth-source-search :host host :user user :port "443" :secret secret
                                           :max 1 :create t)))
           (save (plist-get found :save-function)))
      (when (functionp save)
        (funcall save))))
  (auth-source-forget+ :host host :user user)
  ;; Its files' contents are kept by their modification time: the file just
  ;; written, on a disk counting whole seconds (HFS), would read as it was.
  (setq auth-source-netrc-cache nil)
  (unless (equal (agent-workspace-telegram-bot-auth-source-get :host host :user user) secret)
    (user-error "Not kept: none of auth-source's sources could write it (a file there already can), or one kept for %s at %s stays (delete it first)"
                user host))
  t)

(cl-defun agent-workspace-telegram-bot-auth-source-delete (&key host user)
  "The secret auth-source keeps for USER at HOST deleted, where its source can;
non-nil if it's gone.  Still there: said, a warning, to delete by hand."
  (require 'auth-source)
  ;; A source that can't delete fails an assertion: why, said below if the
  ;; secret is still there.
  (let ((why (condition-case err
                 (progn (auth-source-delete :host host :user user) nil)
               (error (error-message-string err)))))
    (auth-source-forget+ :host host :user user)
    (if (not (agent-workspace-telegram-bot-auth-source-get :host host :user user))
        t
      (display-warning 'telegram (format "The secret for %s at %s is still in auth-source (%s%s): delete it there by hand"
                                         user host
                                         (string-join (mapcar (lambda (source) (format "%s" source)) auth-sources) ", ")
                                         (if why (format "; %s" why) "")))
      nil)))

;; YOUR PRESENCE: `agent-workspace-telegram-presence-function''s.
(defun agent-workspace-telegram-presence-info ()
  "Your presence:
\(:state STATE :since TIME :note NOTE :until TIME), or nil when it isn't known
\(see `agent-workspace-telegram-presence-function')."
  (and agent-workspace-telegram-presence-function (funcall agent-workspace-telegram-presence-function)))

(defun agent-workspace-telegram-presence ()
  "Where you are: here, away or quiet; nil when it isn't known."
  (plist-get (agent-workspace-telegram-presence-info) :state))

(defun agent-workspace-telegram-presence-changed (old new)
  "Your presence changed from OLD to NEW (here, away, quiet):
each of `agent-workspace-telegram-presence-change-functions' told, one failing
said, the others told still.  Whoever keeps your presence calls it."
  (run-hook-wrapped 'agent-workspace-telegram-presence-change-functions
                    (lambda (function)
                      (condition-case err
                          (funcall function old new)
                        (error (message "Telegram: %s failed: %s" function (error-message-string err))))
                      nil)))

;; RECEIVING
(defun agent-workspace-telegram-bot-polling-p ()
  "Non-nil while the bot polls."
  agent-workspace-telegram-bot--polling)

(defun agent-workspace-telegram-bot-start ()
  "Start polling, if the bot is set up (its token there).
Not while another Emacs runs it: said.  Non-nil if it polls."
  (interactive)
  (agent-workspace-telegram-bot--finish-cancel)
  (when (and (agent-workspace-telegram-bot--token-get)
             (agent-workspace-telegram-bot--lock-ours)
             (not agent-workspace-telegram-bot--polling))
    (setq agent-workspace-telegram-bot--polling t
          agent-workspace-telegram-bot--failures 0
          agent-workspace-telegram-bot--started (floor (float-time)))
    (agent-workspace-telegram-bot--poll)
    (when (agent-workspace-telegram-bot-paired-p)
      (run-hooks 'agent-workspace-telegram-bot-started-functions)))
  agent-workspace-telegram-bot--polling)

(defun agent-workspace-telegram-bot-stop ()
  "Stop polling: an answer still on its way is dropped.
Another Emacs may run the bot then."
  (interactive)
  (agent-workspace-telegram-bot--halt)
  (agent-workspace-telegram-bot--held-end)
  (agent-workspace-telegram-bot--lock-release))

(defun agent-workspace-telegram-bot--halt ()
  "Poll no more, the lock kept."
  (agent-workspace-telegram-bot--finish-end)
  (setq agent-workspace-telegram-bot--polling nil)
  (agent-workspace-telegram-bot--poll-end))

(defun agent-workspace-telegram-bot--poll-end ()
  "The poll under way, or the next one waiting, called off.
Its curl stopped: left waiting at Telegram, it would be in the way of the
next one, this Emacs's or another's."
  (cl-incf agent-workspace-telegram-bot--generation)
  (when (timerp agent-workspace-telegram-bot--poll-timer)
    (cancel-timer agent-workspace-telegram-bot--poll-timer)
    (setq agent-workspace-telegram-bot--poll-timer nil))
  (let ((call agent-workspace-telegram-bot--poll-call))
    (setq agent-workspace-telegram-bot--poll-call nil)
    (when (processp call)
      (delete-process call))))

(defun agent-workspace-telegram-bot--poll ()
  "Ask for the updates after the last one, waiting for some (long polling)."
  (setq agent-workspace-telegram-bot--poll-timer nil)
  (agent-workspace-telegram-bot--updates agent-workspace-telegram-bot-poll-timeout
                                         #'agent-workspace-telegram-bot--polled))

(defun agent-workspace-telegram-bot--updates (timeout then)
  "Ask for the updates after the last one, waiting TIMEOUT seconds for some.
THEN gets the answer, unless polling stopped meanwhile."
  (when agent-workspace-telegram-bot--polling
    (let ((generation agent-workspace-telegram-bot--generation))
      (setq agent-workspace-telegram-bot--poll-call
            (agent-workspace-telegram-bot-call
             "getUpdates" (list :offset agent-workspace-telegram-bot--offset
                                :timeout timeout
                                :allowed_updates ["message" "callback_query" "my_chat_member"])
             (lambda (answer)
               (when (and agent-workspace-telegram-bot--polling (= generation agent-workspace-telegram-bot--generation))
                 (setq agent-workspace-telegram-bot--poll-call nil)
                 (funcall then answer))))))))

(defun agent-workspace-telegram-bot--poll-later (seconds)
  "The next poll in SECONDS: Telegram out of reach meanwhile."
  (setq agent-workspace-telegram-bot--poll-timer (run-at-time seconds nil #'agent-workspace-telegram-bot--poll)))

(defun agent-workspace-telegram-bot--retry-delay (failures)
  "The seconds before a new try, after FAILURES before this one."
  (nth (min failures (1- (length agent-workspace-telegram-bot-retries))) agent-workspace-telegram-bot-retries))

(defun agent-workspace-telegram-bot--polled (answer)
  "ANSWER to getUpdates: its updates handled, then the next poll."
  (cond
   ((null answer)
    (let ((delay (agent-workspace-telegram-bot--retry-delay agent-workspace-telegram-bot--failures)))
      (cl-incf agent-workspace-telegram-bot--failures)
      (agent-workspace-telegram-bot--poll-later delay)))
   ((plist-get answer :ok)
    (setq agent-workspace-telegram-bot--failures 0)
    (dolist (update (plist-get answer :result))
      (setq agent-workspace-telegram-bot--offset (max agent-workspace-telegram-bot--offset (1+ (plist-get update :update_id))))
      (condition-case err
          (agent-workspace-telegram-bot--update update)
        (error (message "Telegram bot: an update not handled: %s"
                        (agent-workspace-telegram-bot-redact (error-message-string err))))))
    ;; As many as an answer holds: more to come.
    (when (< (length (plist-get answer :result)) 100)
      (with-demoted-errors "Telegram bot: what wasn't delivered, not said: %S"
        (agent-workspace-telegram-bot--late-tell)))
    ;; Stopped by what one of them asked.
    (when agent-workspace-telegram-bot--polling
      (agent-workspace-telegram-bot--poll-later 0)))
   ((eql (plist-get answer :error_code) 401)
    (agent-workspace-telegram-bot-stop)
    (setq agent-workspace-telegram-bot--token nil)
    (display-warning 'telegram "Telegram refused the bot's token (revoked?): M-x agent-workspace-telegram-bot-setup"
                     :error))
   ((eql (plist-get answer :error_code) 429)
    (agent-workspace-telegram-bot--poll-later (or (plist-get (plist-get answer :parameters) :retry_after) 5)))
   (t
    (message "Telegram bot: %s" (agent-workspace-telegram-bot-redact (or (plist-get answer :description) "an error")))
    (cl-incf agent-workspace-telegram-bot--failures)
    (agent-workspace-telegram-bot--poll-later (car (last agent-workspace-telegram-bot-retries))))))

(defun agent-workspace-telegram-bot--update (update)
  "One UPDATE:
a message, a button pressed, or the bot added to a group or removed."
  (cond ((plist-get update :message) (agent-workspace-telegram-bot--message (plist-get update :message)))
        ((plist-get update :callback_query) (agent-workspace-telegram-bot--press (plist-get update :callback_query)))
        ((plist-get update :my_chat_member) (agent-workspace-telegram-bot--membership (plist-get update :my_chat_member)))))

(defun agent-workspace-telegram-bot--who (from)
  "FROM (Telegram's user, a plist) as Emacs says it:
their username, else first name, and id."
  (format "%s, id %s" (or (plist-get from :username) (plist-get from :first_name) "?") (plist-get from :id)))

(defun agent-workspace-telegram-bot--ignore (from text chat)
  "Someone else, FROM, wrote TEXT in CHAT (Telegram's):
kept in `agent-workspace-telegram-bot-ignored', unanswered; said, in a group
once."
  (push (list :from from :text text :chat (plist-get chat :id)) agent-workspace-telegram-bot-ignored)
  (if (equal (plist-get chat :type) "private")
      (message "Telegram bot: a message from someone else (%s) ignored" (agent-workspace-telegram-bot--who from))
    (agent-workspace-telegram-bot--ignore-chat chat)))

(defun agent-workspace-telegram-bot--ignore-chat (chat)
  "CHAT's messages (Telegram's chat: a group not linked, others' in a group)
ignored: said once."
  (unless (member (plist-get chat :id) agent-workspace-telegram-bot--ignored-chats)
    (push (plist-get chat :id) agent-workspace-telegram-bot--ignored-chats)
    (message "Telegram bot: messages in %s ignored (only yours, in your chat with it and in linked groups, are heard)"
             (or (plist-get chat :title) (plist-get chat :id)))))

(defconst agent-workspace-telegram-bot--content-keys
  '(:text :caption :voice :audio :photo :document :video :video_note :sticker :animation
    :location :venue :contact :poll :dice)
  "A message's keys saying it has something in it:
without one, it's Telegram's own (a member added, a topic made, a message
pinned).")

(defun agent-workspace-telegram-bot--content-p (message)
  "Non-nil if MESSAGE has something in it (not one of Telegram's own)."
  (seq-some (lambda (key) (plist-member message key)) agent-workspace-telegram-bot--content-keys))

(defun agent-workspace-telegram-bot--start-code (text)
  "The code TEXT gives with /start (what the pairing's link sends, or typed)
or nil: a bare /start has none."
  (and (string-match "\\`/start\\(?:@[A-Za-z0-9_]+\\)?[ \t]+\\([^ \t\n]+\\)\\'" text)
       (match-string 1 text)))

(defun agent-workspace-telegram-bot--message (message)
  "A MESSAGE to the bot:
the pairing's code, yours (in your chat with it, or in a linked group), or
someone else's.  In a group not linked, yours only for /link
\(`agent-workspace-telegram-bot-unlinked-message-functions')."
  (let* ((from (plist-get message :from))
         (text (string-trim (or (plist-get message :text) "")))
         (chat (plist-get message :chat))
         (chat-id (plist-get chat :id)))
    (cond
     ((and agent-workspace-telegram-bot--code (equal (plist-get chat :type) "private")
           (agent-workspace-telegram-bot--start-code text))
      (agent-workspace-telegram-bot--pairing-try from chat-id (agent-workspace-telegram-bot--start-code text)))
     ;; A group renamed, or made a supergroup (a new id): whoever did it, the
     ;; bot itself too (it names a crew's group).
     ((or (plist-get message :new_chat_title) (plist-get message :migrate_to_chat_id))
      (run-hook-with-args 'agent-workspace-telegram-bot-chat-changed-functions message))
     ;; Its own (a topic made, renamed, closed or reopened, with topics on).
     ((and from (equal (plist-get from :id) (agent-workspace-telegram-bot-id)))
      (run-hook-with-args 'agent-workspace-telegram-bot-own-message-functions message))
     ((not (agent-workspace-telegram-bot--you-p from))
      (agent-workspace-telegram-bot--ignore from text chat))
     ;; Telegram's own (a member added, a topic made...): nothing to it.
     ((not (agent-workspace-telegram-bot--content-p message)))
     ((agent-workspace-telegram-bot--late-p message)
      (agent-workspace-telegram-bot--late-keep message))
     ((equal chat-id (agent-workspace-telegram-bot-chat))
      (agent-workspace-telegram-bot--yours message nil))
     ((agent-workspace-telegram-bot-group-p chat-id)
      (agent-workspace-telegram-bot--yours message chat-id))
     ((member (plist-get chat :type) '("group" "supergroup"))
      (let ((agent-workspace-telegram-bot--reply-chat chat-id)
            (agent-workspace-telegram-bot--reply-thread (plist-get message :message_thread_id)))
        (unless (run-hook-with-args-until-success 'agent-workspace-telegram-bot-unlinked-message-functions message)
          (agent-workspace-telegram-bot--ignore-chat chat))))
     (t (agent-workspace-telegram-bot--ignore-chat chat)))))

;; WHAT YOU WROTE WHILE IT DIDN'T RUN: Telegram keeps it for a day.  By then an
;; agent may be at something else: nothing is done with it, and you're told so,
;; where you wrote it.
(defun agent-workspace-telegram-bot--late-p (message)
  "Non-nil if MESSAGE, yours, is from before the bot started.
In a group not linked, a command alone: the bot doesn't answer anything else
there."
  (let ((chat (plist-get message :chat)))
    (and (< (or (plist-get message :date) agent-workspace-telegram-bot--started)
            agent-workspace-telegram-bot--started)
         (or (equal (plist-get chat :id) (agent-workspace-telegram-bot-chat))
             (agent-workspace-telegram-bot-group-p (plist-get chat :id))
             (string-prefix-p "/" (or (plist-get message :text) ""))))))

(defun agent-workspace-telegram-bot--late-keep (message)
  "MESSAGE, from before the bot started, kept to tell you of it."
  (let ((chat (plist-get (plist-get message :chat) :id))
        (text (or (plist-get message :text) (plist-get message :caption))))
    (push (list (unless (equal chat (agent-workspace-telegram-bot-chat)) chat)
                (plist-get message :message_thread_id)
                (cond (text (truncate-string-to-width (string-join (split-string text) " ") 200 nil nil "…"))
                      ((plist-get message :voice) "a voice note")
                      ((plist-get message :photo) "a photo")
                      (t "a message without text")))
          agent-workspace-telegram-bot--late)))

(defun agent-workspace-telegram-bot--late-tell ()
  "Tell you, once in each chat or topic, what wasn't delivered there."
  (let ((places (seq-group-by (lambda (late) (list (nth 0 late) (nth 1 late)))
                              (reverse agent-workspace-telegram-bot--late))))
    (setq agent-workspace-telegram-bot--late nil)
    (pcase-dolist (`((,chat ,thread) . ,late) places)
      (let ((more (- (length late) 20)))
        (agent-workspace-telegram-bot-send
         (concat "Not delivered: the bot wasn't running in Emacs when you sent this.\n\n"
                 (mapconcat (lambda (each) (concat "• " (agent-workspace-telegram-bot-literal (nth 2 each))))
                            (seq-take late 20) "\n")
                 (if (> more 0) (format "\n• and %d more" more) "")
                 "\n\nSend it again if it still holds.")
         :chat chat :thread thread)))))

(defun agent-workspace-telegram-bot--yours (message group)
  "Your MESSAGE, in your chat with the bot (GROUP nil)
or in linked GROUP (its id): to
`agent-workspace-telegram-bot-message-functions', with what the message it
replies to, or its topic, is about; what the bot says meanwhile goes where you
wrote.  None took it: the bot says how to reach an agent."
  (let* ((text (string-trim (or (plist-get message :text) "")))
         (thread (plist-get message :message_thread_id))
         (replied (agent-workspace-telegram-bot--replied message))
         (handle (and replied (gethash (agent-workspace-telegram-bot--message-key group replied) agent-workspace-telegram-bot--by-message)))
         (about (cond (handle (plist-get (gethash handle agent-workspace-telegram-bot--handles) :about))
                      ((or (not thread) replied (not group)) nil)
                      (agent-workspace-telegram-bot-group-thread-about-function
                       (funcall agent-workspace-telegram-bot-group-thread-about-function group thread))))
         (agent-workspace-telegram-bot--reply-chat group)
         (agent-workspace-telegram-bot--reply-thread thread))
    (unless (run-hook-with-args-until-success 'agent-workspace-telegram-bot-message-functions message about)
      (agent-workspace-telegram-bot-say
       (cond ((and (not replied) (string-prefix-p "/" text)) "Emacs doesn't know that command.")
             ((and (not replied) group) "To reach an agent, write in its topic.")
             ((not replied)
              "Your agents are in their crews' groups: write to one in its topic there. Here: /status, /away, /quiet, /here, /help.")
             ((not handle)
              "That message is from before Emacs started: its agent can't get your reply.")
             (t "That message takes no answer: it only told you something."))))))

(defun agent-workspace-telegram-bot--replied (message)
  "The id of the message MESSAGE replies to, or nil.
In a topic, the topic's own first message (Telegram's way of saying which topic)
isn't one."
  (when-let* ((reply (plist-get message :reply_to_message)))
    (unless (or (plist-get reply :forum_topic_created)
                (equal (plist-get reply :message_id) (plist-get message :message_thread_id)))
      (plist-get reply :message_id))))

(defun agent-workspace-telegram-bot--pairing-try (from chat-id code)
  "FROM, in CHAT-ID, sent CODE with /start while the pairing's code waits:
paired if it's that code; else a wrong one, counted (anyone may try: the
code says who you are), and at `agent-workspace-telegram-bot-pairing-tries' the
code dropped.  The code expired: dropped."
  (let ((waiting agent-workspace-telegram-bot--code))
    (cond
     ((time-less-p (plist-get waiting :until) nil)
      (agent-workspace-telegram-bot--code-expired waiting))
     ((equal code (plist-get waiting :code))
      (agent-workspace-telegram-bot--pair from chat-id))
     (t
      (let* ((wrong (cons (agent-workspace-telegram-bot--who from) (plist-get waiting :wrong)))
             (tries (length wrong)))
        (setq agent-workspace-telegram-bot--code (plist-put waiting :wrong wrong))
        (if (< tries agent-workspace-telegram-bot-pairing-tries)
            (message "Telegram bot: a wrong pairing code from %s (%d of %d)"
                     (car wrong) tries agent-workspace-telegram-bot-pairing-tries)
          (agent-workspace-telegram-bot--code-drop)
          (display-warning
           'telegram
           (format "The bot's pairing code was dropped after %d wrong ones (from %s): M-x agent-workspace-telegram-bot-setup makes a new one"
                   tries (string-join (delete-dups (reverse wrong)) "; "))
           :warning)))))))

(defun agent-workspace-telegram-bot--code-drop ()
  "The pairing's code no longer waits: nothing of it needs the bot."
  (setq agent-workspace-telegram-bot--code nil)
  (agent-workspace-telegram-bot-release 'setup))

(defun agent-workspace-telegram-bot--code-expired (code)
  "CODE, a pairing's, expired: dropped and said, if it still waits."
  (when (and code (eq code agent-workspace-telegram-bot--code))
    (agent-workspace-telegram-bot--code-drop)
    (message "Telegram bot: the pairing's code expired: M-x agent-workspace-telegram-bot-setup")))

(defun agent-workspace-telegram-bot--pair (from chat-id)
  "You (FROM, in CHAT-ID) sent the pairing's code:
paired, the window showing its QR code closed."
  (setq agent-workspace-telegram-bot--code nil)
  (agent-workspace-telegram-bot--save-pairing
   (append (list :user-id (plist-get from :id) :chat-id chat-id :name (plist-get from :first_name))
           (cl-loop for key in '(:bot :bot-id)
                    append (list key (plist-get (agent-workspace-telegram-bot-pairing) key)))))
  (agent-workspace-telegram-bot--close-setup)
  (agent-workspace-telegram-bot-say "Paired. Your crews' agents reach you in their groups: M-x agent-workspace-telegram-crew-link in Emacs links a crew to one.")
  (message "Telegram bot: paired with %s" (or (plist-get from :first_name) "you"))
  (run-hooks 'agent-workspace-telegram-bot-paired-functions)
  ;; A crew open already needs it from now on.
  (agent-workspace-telegram-bot--crews-look)
  (agent-workspace-telegram-bot-release 'setup))

(defun agent-workspace-telegram-bot--close-setup ()
  "*Telegram bot* (the pairing's QR code and link), its code spent: closed."
  (agent-workspace-telegram-bot--close-buffer "*Telegram bot*"))

(defun agent-workspace-telegram-bot--close-buffer (name)
  "Buffer NAME (a QR code and its link, its code spent):
its windows quit (a pane made for it closes, another shows what it showed
before), the buffer killed."
  (when-let* ((buffer (get-buffer name)))
    (dolist (window (get-buffer-window-list buffer nil t))
      (quit-window t window))
    (when (buffer-live-p buffer)
      (kill-buffer buffer))))

(defun agent-workspace-telegram-bot-popup (function)
  "FUNCTION called (no argument)
for a button pressed, in a function of
`agent-workspace-telegram-bot-button-functions': what the bot says meanwhile
\(`agent-workspace-telegram-bot-say') shown as the press's popup on your phone,
not sent as a message.  What that function returns: the popup's text, or t when
nothing was said."
  (let ((agent-workspace-telegram-bot--popup (list 'popup)))
    (funcall function)
    (if (cdr agent-workspace-telegram-bot--popup)
        (string-join (reverse (cdr agent-workspace-telegram-bot--popup)) " ")
      t)))

(defvar agent-workspace-telegram-bot--popup-wait 10
  "Seconds a press's popup waits at most for what it says.
Telegram forgets a press not answered soon.")

(defun agent-workspace-telegram-bot-popup-later (function waiting)
  "What a button's function returns when its popup's text isn't known yet.
In a function of `agent-workspace-telegram-bot-button-functions': FUNCTION
is called with SAY, a function of the popup's text, to call once it's
known; not called after `agent-workspace-telegram-bot--popup-wait'
seconds, the popup says WAITING, and what SAY is told later is sent as a
message where the button is."
  (let ((chat agent-workspace-telegram-bot--reply-chat)
        (thread agent-workspace-telegram-bot--reply-thread))
    (lambda (answer)
      (let* ((late nil)
             (timer (run-at-time agent-workspace-telegram-bot--popup-wait nil
                                 (lambda () (setq late t) (funcall answer waiting)))))
        (funcall function (lambda (text)
                            (cancel-timer timer)
                            (if late
                                (agent-workspace-telegram-bot-send text :chat chat :thread thread)
                              (funcall answer text))))))))

(defun agent-workspace-telegram-bot-popup-p ()
  "Non-nil while what the bot says goes to a press's popup.
See `agent-workspace-telegram-bot-popup'."
  (and agent-workspace-telegram-bot--popup t))

(defun agent-workspace-telegram-bot--popup-text (text)
  "TEXT as a press's popup shows it, cut to its most characters.
Its most: `agent-workspace-telegram-bot--popup-max', an ellipsis ending
it if cut."
  (if (> (length text) agent-workspace-telegram-bot--popup-max)
      (concat (substring text 0 (1- agent-workspace-telegram-bot--popup-max)) "…")
    text))

(defun agent-workspace-telegram-bot--press-own (query)
  "QUERY's button, its data not a handle's (KEY:INDEX):
taken by `agent-workspace-telegram-bot-button-functions', what the bot says
meanwhile going where its message is; what the one that took it returned (a
string: its popup; a function: `agent-workspace-telegram-bot-popup-later''s),
nil if none did."
  (let* ((data (or (plist-get query :data) ""))
         (message (plist-get query :message))
         (chat (plist-get (plist-get message :chat) :id)))
    (and (not (string-match-p "\\`[0-9]+:[0-9]+\\'" data))
         (let ((agent-workspace-telegram-bot--reply-chat (unless (equal chat (agent-workspace-telegram-bot-chat)) chat))
               (agent-workspace-telegram-bot--reply-thread (plist-get message :message_thread_id)))
           (run-hook-with-args-until-success 'agent-workspace-telegram-bot-button-functions
                                             data chat (plist-get message :message_id))))))

(defun agent-workspace-telegram-bot--press (query)
  "A button pressed (QUERY), by you, on a message the bot sent:
acknowledged at once (its spinner stopped); its message's callback called with
the button's value and what the message is about, what the bot says meanwhile
going where the message is, or in the press's popup, if it was sent with POPUP
\(`agent-workspace-telegram-bot-send'): acknowledged with it then, once the
callback returned.  Its data not a handle's: to
`agent-workspace-telegram-bot-button-functions', acknowledged with the popup the
one that took it returned, if any.  A message answered already (its buttons
left there, the edit that removes them refused), or from before Emacs started:
said in the press's popup, its buttons gone, nothing called.  Anyone else's
press: nothing."
  (when (agent-workspace-telegram-bot--you-p (plist-get query :from))
    (pcase-let* ((`(,key ,index) (mapcar #'string-to-number (split-string (or (plist-get query :data) "") ":")))
                 (entry (gethash key agent-workspace-telegram-bot--handles))
                 (message-id (plist-get (plist-get query :message) :message_id))
                 (chat (plist-get (plist-get (plist-get query :message) :chat) :id))
                 (took (agent-workspace-telegram-bot--press-own query))
                 ;; Handles start again with Emacs: one from before may be another's now.
                 (known (and entry (eql key (gethash (agent-workspace-telegram-bot--message-key chat message-id)
                                                     agent-workspace-telegram-bot--by-message))))
                 (closed (and known (plist-get entry :answered)))
                 (answer (lambda (text)
                           (agent-workspace-telegram-bot-call
                            "answerCallbackQuery"
                            (append (list :callback_query_id (plist-get query :id))
                                    (and (stringp text) (list :text (agent-workspace-telegram-bot--popup-text text))))))))
      (cond
       ((functionp took) (funcall took answer))
       (took (funcall answer took))
       ((or closed (not known))
        (agent-workspace-telegram-bot-call "answerCallbackQuery"
                               (list :callback_query_id (plist-get query :id)
                                     :text (if closed
                                               "It's closed: it no longer waits for an answer."
                                             "From before Emacs started: answer it in Emacs.")))
        (agent-workspace-telegram-bot-call "editMessageReplyMarkup" (list :chat_id chat :message_id message-id)))
       (t
        (let* ((agent-workspace-telegram-bot--reply-chat (unless (equal chat (agent-workspace-telegram-bot-chat)) chat))
               (agent-workspace-telegram-bot--reply-thread (plist-get entry :thread))
               (call (lambda ()
                       (when-let* ((callback (plist-get entry :callback)))
                         (funcall callback (nth index (plist-get entry :values)) (plist-get entry :about)))))
               (said (and (plist-get entry :popup) (agent-workspace-telegram-bot-popup call))))
          (agent-workspace-telegram-bot-call "answerCallbackQuery"
                                 (append (list :callback_query_id (plist-get query :id))
                                         (and (stringp said) (list :text (agent-workspace-telegram-bot--popup-text said)))))
          (unless said
            (funcall call))))))))

(defun agent-workspace-telegram-bot--membership (change)
  "The bot added to a chat or removed from it, CHANGE Telegram's word of it.
CHANGE: Telegram's my_chat_member.  Newly in a group or channel by anyone but
you, or in a channel at all: it leaves, said.  Else told
`agent-workspace-telegram-bot-membership-functions'.  Your chat with it (you
blocked it, or not): nothing."
  (let* ((chat (plist-get change :chat))
         (from (plist-get change :from))
         (in '("member" "administrator" "creator" "restricted"))
         (status (plist-get (plist-get change :new_chat_member) :status))
         (old (plist-get (plist-get change :old_chat_member) :status))
         (added (and (member status in) (not (member old in)))))
    (cond ((equal (plist-get chat :type) "private"))
          ((and (member status in)
                (or (equal (plist-get chat :type) "channel")
                    (and added (not (agent-workspace-telegram-bot--you-p from)))))
           (agent-workspace-telegram-bot-call "leaveChat" (list :chat_id (plist-get chat :id)) #'ignore)
           (message "Telegram bot: added to %s by %s: left it (only you add it, and only to groups)"
                    (or (plist-get chat :title) (plist-get chat :id)) (agent-workspace-telegram-bot--who from)))
          (t (run-hook-with-args 'agent-workspace-telegram-bot-membership-functions chat from status old)))))

;; SENDING
(defun agent-workspace-telegram-bot--escape (text)
  "TEXT with <, > and & escaped, for Telegram's HTML."
  (replace-regexp-in-string "[<>&]" (lambda (c) (pcase c ("<" "&lt;") (">" "&gt;") ("&" "&amp;"))) text t t))

(defun agent-workspace-telegram-bot-html (text &optional label)
  "TEXT as Telegram's HTML: <, > and & escaped;
Markdown's code blocks (```) and tables (in aligned columns) as preformatted
text, headings (# to ######) in bold, inline code (`x`) and bold (**x**) as
theirs.  TEXT laid out already (`agent-workspace-telegram-bot--layout') or not.
LABEL: in bold, on its own line above it."
  (let ((text (mapconcat
               (pcase-lambda (`(,kind . ,part))
                 (let ((part (agent-workspace-telegram-bot--escape (substring-no-properties part))))
                   (pcase kind
                     ((or 'code 'table) (concat "<pre>" part "</pre>"))
                     ('heading (concat "<b>" part "</b>"))
                     ('literal part)
                     (_ (replace-regexp-in-string
                         "\\*\\*\\([^*\n]+\\)\\*\\*" "<b>\\1</b>"
                         (replace-regexp-in-string "`\\([^`\n]+\\)`" "<code>\\1</code>" part t)
                         t)))))
               (agent-workspace-telegram-bot--parts (agent-workspace-telegram-bot--layout text))
               "")))
    (if label
        (concat "<b>" (agent-workspace-telegram-bot--escape label) "</b>" (if (string-empty-p text) "" "\n") text)
      text)))

;; Markdown laid out for Telegram: a code block's text, a table in aligned
;; columns, a heading's text, each marked (a text property) as what it shows as,
;; so a message cut in pieces (`agent-workspace-telegram-bot--chunks') shows
;; each piece of it as the whole would: a table's columns the same in each.

(defun agent-workspace-telegram-bot--mark (kind text)
  "TEXT marked as a block of KIND (code, table, heading, literal or text):
one of its own, its marks not those of the block beside it."
  (propertize text 'agent-workspace-telegram-bot-block (list kind)))

(defun agent-workspace-telegram-bot--parts (text)
  "TEXT in parts, each a block or what isn't marked: (KIND . PART).
A block as `agent-workspace-telegram-bot--mark' marks it; KIND nil where
not marked."
  (let ((pos 0) parts)
    (while (< pos (length text))
      (let ((next (next-single-property-change pos 'agent-workspace-telegram-bot-block text (length text))))
        (push (cons (car (get-text-property pos 'agent-workspace-telegram-bot-block text)) (substring text pos next)) parts)
        (setq pos next)))
    (nreverse parts)))

(defun agent-workspace-telegram-bot--layout (text)
  "TEXT's Markdown laid out for Telegram, its parts marked:
a code block's text alone, a table in aligned columns, a heading's text, the
rest as typed.  What's laid out already stays as it is."
  (let ((bol t))
    (mapconcat (pcase-lambda (`(,kind . ,part))
                 (prog1 (if kind part (agent-workspace-telegram-bot--lay-out-markdown (substring-no-properties part) bol))
                   (setq bol (string-suffix-p "\n" part))))
               (agent-workspace-telegram-bot--parts text)
               "")))

(defun agent-workspace-telegram-bot--lay-out-markdown (text bol)
  "TEXT (Markdown) laid out:
its code blocks, then, outside them, its tables and headings.  BOL: TEXT begins
a line."
  (let ((start 0) block parts)
    (while (setq block (agent-workspace-telegram-bot--code-block text start))
      (pcase-let ((`(,from ,code ,end) block))
        (push (agent-workspace-telegram-bot--lay-out-lines (substring text start from) bol) parts)
        (push (agent-workspace-telegram-bot--mark 'code code) parts)
        (setq start end bol nil)))
    (push (agent-workspace-telegram-bot--lay-out-lines (substring text start) bol) parts)
    (apply #'concat (nreverse parts))))

(defun agent-workspace-telegram-bot--code-block (text start)
  "TEXT's first code block (```) from START on: (FROM CODE END).
FROM and END: where it starts and ends, its fences in it.  CODE: its text,
without its language or the line ends at its fences.  Nil if none is closed."
  ;; Searched, not matched by one regexp: that overflows its stack on a long one.
  (when-let* ((from (string-search "```" text start))
              (open (or (string-match-p "[^a-zA-Z0-9_+-]" text (+ from 3)) (length text)))
              (code (if (and (< open (length text)) (eq (aref text open) ?\n)) (1+ open) open))
              (close (string-search "```" text code)))
    (list from
          (string-remove-suffix "\n" (substring text code close))
          (+ close 3))))

(defun agent-workspace-telegram-bot--lay-out-lines (text bol)
  "TEXT (Markdown, no code block in it) laid out:
a table or a heading starting at a line's start (its first line's only if BOL)
as such, the rest as text."
  (let* ((lines (vconcat (split-string text "\n")))
         (i (if bol 0 1))
         (pos (if bol 0 (1+ (length (aref lines 0)))))
         (start 0)
         parts)
    (while (< i (length lines))
      (let* ((heading (agent-workspace-telegram-bot--heading (aref lines i)))
             (table (unless heading (agent-workspace-telegram-bot--table lines i)))
             (count (if table (cdr table) 1))
             (end (+ pos (length (aref lines i)))))
        (when (or heading table)
          (cl-loop for k from (1+ i) below (+ i count)
                   do (cl-incf end (1+ (length (aref lines k)))))
          (when (< start pos)
            (push (agent-workspace-telegram-bot--mark 'text (substring text start pos)) parts))
          (push (if heading (agent-workspace-telegram-bot--mark 'heading heading) (agent-workspace-telegram-bot--mark 'table (car table)))
                parts)
          (setq start end))
        (setq pos (1+ end) i (+ i count))))
    (when (< start (length text))
      (push (agent-workspace-telegram-bot--mark 'text (substring text start)) parts))
    (apply #'concat (nreverse parts))))

(defun agent-workspace-telegram-bot--plain (markdown)
  "MARKDOWN's inline code (`x`) and bold (**x**) as plain text."
  (replace-regexp-in-string "`\\([^`\n]+\\)`\\|\\*\\*\\([^*\n]+\\)\\*\\*"
                            (lambda (match) (or (match-string 1 match) (match-string 2 match)))
                            markdown t t))

(defun agent-workspace-telegram-bot--heading (line)
  "LINE's text, its inline markup plain, if it's a Markdown heading; else nil.
A heading: # to ######, then a space."
  (when (string-match "\\` \\{0,3\\}#\\{1,6\\}[ \t]" line)
    (let ((heading (agent-workspace-telegram-bot--heading-text (substring line (match-end 0)))))
      (unless (string-empty-p heading)
        (agent-workspace-telegram-bot--plain heading)))))

(defun agent-workspace-telegram-bot--heading-text (text)
  "The heading in TEXT, what follows its first #s.
Without the blanks around it, nor the #s that close it, after a blank:
\" Done ## \" is \"Done\"."
  ;; Skipped from its ends, not matched by a regexp: that tries each blank of a
  ;; long run again from each one before it.
  (with-temp-buffer
    (insert text)
    (goto-char (point-min))
    (skip-chars-forward " \t")
    (let ((start (point)) end)
      (goto-char (point-max))
      (skip-chars-backward " \t" start)
      (setq end (point))
      (skip-chars-backward "#" start)
      (when (and (> (point) start) (memq (char-before) '(?\s ?\t)))
        (skip-chars-backward " \t" start)
        (setq end (point)))
      (buffer-substring-no-properties start end))))

(defun agent-workspace-telegram-bot--table-cells (line)
  "LINE's cells (a Markdown table's row):
split at its |s (not \\|), the outer ones dropped, each trimmed, \\| in it as |."
  (let* ((line (string-trim line))
         (line (if (string-prefix-p "|" line) (substring line 1) line))
         (line (if (and (string-suffix-p "|" line) (not (string-suffix-p "\\|" line)))
                   (substring line 0 -1)
                 line))
         (start 0) (from 0) cells)
    (while (string-match "\\\\.\\||" line from)
      (when (equal (match-string 0 line) "|")
        (push (substring line start (match-beginning 0)) cells)
        (setq start (match-end 0)))
      (setq from (match-end 0)))
    (push (substring line start) cells)
    (mapcar (lambda (cell) (string-replace "\\|" "|" (string-trim cell))) (nreverse cells))))

(defun agent-workspace-telegram-bot--table (lines i)
  "The Markdown table whose header is the line I of LINES (a vector):
its lines laid out and how many of LINES it takes, (TEXT . COUNT); nil if none
starts there.  Its rows: the lines after its rule with a | in them."
  (when (and (< (1+ i) (length lines))
             (string-search "|" (aref lines i))
             (string-search "|" (aref lines (1+ i)))
             (string-match-p "\\`[ \t]*|?[ \t]*:?-+:?[ \t]*\\(?:|[ \t]*:?-+:?[ \t]*\\)*|?[ \t]*\\'"
                             (aref lines (1+ i))))
    (let ((header (agent-workspace-telegram-bot--table-cells (aref lines i)))
          (rule (agent-workspace-telegram-bot--table-cells (aref lines (1+ i))))
          (j (+ i 2))
          rows)
      (when (= (length header) (length rule))
        (while (and (< j (length lines)) (string-search "|" (aref lines j)))
          (push (agent-workspace-telegram-bot--table-cells (aref lines j)) rows)
          (cl-incf j))
        (cons (agent-workspace-telegram-bot--table-text
               header
               (mapcar (lambda (cell)
                         (cond ((string-match-p "\\`:.*:\\'" cell) 'center)
                               ((string-suffix-p ":" cell) 'right)))
                       rule)
               (nreverse rows))
              (- j i))))))

(defun agent-workspace-telegram-bot--table-text (header aligns rows)
  "A table's HEADER and ROWS (lists of cells, in Markdown)
in columns padded to line up (by `string-width'), each aligned as ALIGNS says
\(nil left, right or center), a ─ line under the header, two spaces between
columns.  A row's cells beyond the header's dropped, missing ones empty; their
inline markup plain."
  (let* ((rows (mapcar (lambda (row)
                         (mapcar #'agent-workspace-telegram-bot--plain
                                 (seq-take (append row (make-list (length header) "")) (length header))))
                       (cons header rows)))
         (widths (apply #'cl-mapcar (lambda (&rest cells) (apply #'max (mapcar #'string-width cells))) rows))
         (line (lambda (cells)
                 (string-trim-right
                  (string-join (cl-mapcar (lambda (cell width align)
                                            (let* ((gap (- width (string-width cell)))
                                                   (left (pcase align ('right gap) ('center (/ gap 2)) (_ 0))))
                                              (concat (make-string left ?\s) cell (make-string (- gap left) ?\s))))
                                          cells widths aligns)
                               "  ")))))
    (string-join (append (list (funcall line (car rows))
                               (string-join (mapcar (lambda (width) (make-string width ?─)) widths) "  "))
                         (mapcar line (cdr rows)))
                 "\n")))

(defun agent-workspace-telegram-bot--chunks (text size)
  "TEXT cut in pieces of SIZE characters at most.
At a line's end where it can be."
  (let (chunks)
    (while (> (length text) size)
      (let* ((cut (or (cl-position ?\n text :end size :from-end t) size))
             (cut (if (< cut (/ size 2)) size cut)))
        (push (substring text 0 cut) chunks)
        (setq text (string-trim-left (substring text cut) "\n"))))
    (nreverse (cons text chunks))))

;; A text that fits one message. Telegram's limit is in UTF-16 units: a
;; character outside the BMP (most emoji) is two.
(defconst agent-workspace-telegram-bot-text-max 4096
  "The longest text of a message, in Telegram's units.
See `agent-workspace-telegram-bot-units'.")

(defconst agent-workspace-telegram-bot--part-max 4000
  "The characters of a message's text beyond which it's cut in parts.")

(defun agent-workspace-telegram-bot-units (text)
  "TEXT's length as Telegram counts it: in UTF-16 units, \"a🙂\" 3."
  (+ (length text) (seq-count (lambda (char) (> char #xffff)) text)))

(defun agent-workspace-telegram-bot-fits-p (text &optional label)
  "Non-nil if TEXT (Markdown), LABEL on top if any, goes in one message."
  (let ((text (agent-workspace-telegram-bot--layout text)))
    (and (<= (length text) agent-workspace-telegram-bot--part-max)
         (<= (+ (agent-workspace-telegram-bot-units text)
                (if label (1+ (agent-workspace-telegram-bot-units label)) 0))
             agent-workspace-telegram-bot-text-max))))

(defun agent-workspace-telegram-bot-cut (text max)
  "The start of TEXT in MAX units at most, and what's left out in words.
\(START . LEFT), LEFT \"96 more lines\", or, cut within a line (a very long
one), \"3120 more characters\"; nil if it's whole.  Units:
`agent-workspace-telegram-bot-units'.  An emoji of several characters isn't
cut in two."
  (if (<= (agent-workspace-telegram-bot-units text) max)
      (cons text nil)
    (let ((end 0) (units 0))
      (while (<= (cl-incf units (if (> (aref text end) #xffff) 2 1)) max)
        (cl-incf end))
      (if-let* ((line (cl-position ?\n text :end (1+ end) :from-end t))
                ((>= line (/ end 2))))
          (let ((lines (1+ (cl-count ?\n text :start (1+ line)))))
            (cons (substring text 0 line) (format "%d more line%s" lines (if (= lines 1) "" "s"))))
        (while (and (> end 1)
                    (or (memq (aref text end) '(#x200d #xfe0f))
                        (<= #x1f3fb (aref text end) #x1f3ff)
                        (eq (aref text (1- end)) #x200d)))
          (cl-decf end))
        (let ((left (- (length text) end)))
          (cons (substring text 0 end) (format "%d more character%s" left (if (= left 1) "" "s"))))))))

(defun agent-workspace-telegram-bot-verbatim (text)
  "TEXT shown as it is, as preformatted text, none of it taken as Markdown.
Its own ``` too, as a code block's can't be."
  (agent-workspace-telegram-bot--mark 'code text))

(defun agent-workspace-telegram-bot-literal (text &optional bold)
  "TEXT shown as it is within a line, none of it taken as Markdown.
As `agent-workspace-telegram-bot-verbatim', but not preformatted: \"**x**\"
shows its asterisks.  BOLD: all of it in bold."
  (agent-workspace-telegram-bot--mark (if bold 'heading 'literal) text))

;; Buttons that fit a phone. Telegram gives each button of a row an equal share
;; of its width and cuts its label to one line, with "…".
(defconst agent-workspace-telegram-bot-row-widths '((3 . 7) (2 . 14) (1 . 30))
  "What a phone shows of a button's label uncut, by the buttons in its row.
\((COUNT . COLUMNS)...), the most first.  A third of its width
cuts \"📄 raf2.9.2\"; wider than its whole width, cut alone too.")

(defun agent-workspace-telegram-bot-per-row (labels)
  "How many of the buttons of LABELS go in a row:
as many as a phone shows uncut (`agent-workspace-telegram-bot-row-widths'), by
the widest; none fits, one."
  (let ((widest (apply #'max 0 (mapcar #'string-width labels))))
    (or (car (seq-find (lambda (entry) (<= widest (cdr entry))) agent-workspace-telegram-bot-row-widths))
        1)))

(defun agent-workspace-telegram-bot-short-labels (labels)
  "LABELS as their buttons show them, each uncut on a phone:
as it is if it fits a row of its own
\(`agent-workspace-telegram-bot-row-widths'), else cut to fit, \"…\" at its end;
cut alike another, numbered (\"2. \", its place in LABELS) before it's cut, so
each still tells its option from the others."
  (let* ((width (alist-get 1 agent-workspace-telegram-bot-row-widths))
         (cut (lambda (label) (if (<= (string-width label) width)
                                  label
                                (concat (string-trim-right (truncate-string-to-width label (1- width))) "…"))))
         (shorts (mapcar cut labels)))
    (seq-map-indexed (lambda (short index)
                       (let ((label (nth index labels)))
                         (if (and (not (equal short label))
                                  (> (seq-count (apply-partially #'equal short) shorts) 1))
                             (funcall cut (format "%d. %s" (1+ index) label))
                           short)))
                     shorts)))

(defun agent-workspace-telegram-bot--keyboard (key buttons)
  "BUTTONS as an inline keyboard, and their values: (KEYBOARD . VALUES).
BUTTONS: rows of LABEL, (LABEL . VALUE), or (LABEL :url URL), a link it
opens, nothing pressed.  Each button's data KEY:INDEX; their values in
order (a link's none)."
  (let ((index -1) values)
    (cons (list :inline_keyboard
                (mapcar (lambda (row)
                          (mapcar (lambda (button)
                                    (let ((label (if (consp button) (car button) button))
                                          (value (if (consp button) (cdr button) button)))
                                      (if (eq (car-safe value) :url)
                                          (list :text label :url (cadr value))
                                        (push value values)
                                        (list :text label :callback_data (format "%d:%d" key (cl-incf index))))))
                                  row))
                        buttons))
          (nreverse values))))

(cl-defun agent-workspace-telegram-bot-send (text &key buttons file photo about callback popup still short label takes-text sent chat thread reply-to silent)
  "Send TEXT to you, its Markdown as `agent-workspace-telegram-bot-html' shows it:
with BUTTONS (rows of LABEL, (LABEL . VALUE), or (LABEL :url URL): a
link), a FILE or a PHOTO (a path; TEXT its caption), ABOUT what it's
about (a reply to it gets it), CALLBACK called with (VALUE ABOUT) when a
button is pressed, POPUP non-nil to show what the bot says meanwhile as the
press's popup (`agent-workspace-telegram-bot-popup'), not as a message,
STILL a function saying whether what it asks still waits (/status:
agent-workspace-telegram-commands.el; while it does, sent again if Telegram is
out of reach), SHORT a plain text sent instead if Telegram refuses it for good
while it waits (who asks, and to answer in Emacs; nil: only a warning in
Emacs), LABEL a line in bold on top \(who it's from), TAKES-TEXT
non-nil if a reply's text answers it (in a topic, what you write there
does, while it waits), SENT called once Telegram answered: with nil (it
has it all), or why not, CHAT a group to send it to (its id; nil: your
chat with the bot), THREAD its topic there \(nil: its General, or, while
the bot answers you there, where you wrote), REPLY-TO the id of a message
there it replies to, SILENT non-nil for no notification.  A handle (for
`agent-workspace-telegram-bot-edit')."
  (unless (agent-workspace-telegram-bot-paired-p)
    (user-error "The Telegram bot isn't set up: M-x agent-workspace-telegram-bot-setup"))
  (let* ((key (cl-incf agent-workspace-telegram-bot--next))
         (keyboard (and buttons (agent-workspace-telegram-bot--keyboard key buttons)))
         (deliver (lambda (thread)
                    (agent-workspace-telegram-bot--deliver key thread (or text "") (or file photo) (and photo t) keyboard))))
    (puthash key (list :about about :callback callback :popup popup :values (cdr keyboard) :text text
                       :label label :time (float-time) :answered nil :buttons buttons :still still :short short
                       :takes-text takes-text :sent sent :chat (or chat (agent-workspace-telegram-bot-chat))
                       :reply-to reply-to :silent silent)
             agent-workspace-telegram-bot--handles)
    (funcall deliver (or thread (and (equal chat agent-workspace-telegram-bot--reply-chat) agent-workspace-telegram-bot--reply-thread)))
    key))

(defun agent-workspace-telegram-bot--shown-label (entry)
  "The label ENTRY's message shows on top:
its own, unless it's in a topic (whose name says it)."
  (and (not (plist-get entry :thread)) (plist-get entry :label)))

(defun agent-workspace-telegram-bot--thread-refused-p (answer)
  "Non-nil if ANSWER (Telegram's, an error) refuses a message's topic."
  (and answer (not (plist-get answer :ok))
       (string-match-p "thread\\|topic" (downcase (or (plist-get answer :description) "")))))

(defun agent-workspace-telegram-bot--pieces (entry text &optional captioned)
  "TEXT as ENTRY's message shows it, in HTML: a piece for each of its parts.
Its label on the first; each within Telegram's limit (a caption's, if
CAPTIONED: its first part is a file)."
  ;; Laid out before it's cut: a table cut in two keeps its columns.
  (agent-workspace-telegram-bot--chunks-html
   entry (agent-workspace-telegram-bot--chunks (agent-workspace-telegram-bot--layout text)
                                   (agent-workspace-telegram-bot--piece-max captioned))))

(defun agent-workspace-telegram-bot--piece-max (captioned)
  "The characters of a message's part at most, CAPTIONED if one is a file."
  (if captioned 1000 agent-workspace-telegram-bot--part-max))

(defun agent-workspace-telegram-bot--chunks-html (entry chunks)
  "CHUNKS (laid out) of ENTRY's message in HTML, its label on the first."
  (seq-map-indexed
   (lambda (chunk index)
     (agent-workspace-telegram-bot-html chunk (and (= index 0) (agent-workspace-telegram-bot--shown-label entry))))
   chunks))

(defun agent-workspace-telegram-bot--edit-pieces (entry text)
  "TEXT as ENTRY's message edited to it shows it: its pieces, in HTML.
Parts of it left out, as it no longer waited (:left-out, its text then): no
more pieces than the parts there, the last ending with what TEXT says
after that one, how it was answered."
  (let* ((captioned (memql (plist-get entry :attachment) (plist-get entry :ids)))
         (max (agent-workspace-telegram-bot--piece-max captioned))
         (count (length (plist-get entry :ids)))
         (chunks (agent-workspace-telegram-bot--chunks (agent-workspace-telegram-bot--layout text) max)))
    (if (or (not (plist-get entry :left-out)) (<= (length chunks) count))
        (agent-workspace-telegram-bot--pieces entry text captioned)
      (let* ((ending (agent-workspace-telegram-bot--ending text (plist-get entry :left-out)))
             (ending (concat "\n…\n\n" (substring ending 0 (min (length ending) (/ max 2)))))
             (last (nth (1- count) chunks)))
        (agent-workspace-telegram-bot--chunks-html
         entry (append (seq-take chunks (1- count))
                       (list (concat (substring last 0 (min (length last) (- max (length ending))))
                                     ending))))))))

(defun agent-workspace-telegram-bot--ending (text before)
  "What TEXT says that BEFORE, its message's text until now, didn't.
From the line where they differ: \"Allow?\\n\\n— answered\", \"Allow?\"
before, gives \"— answered\"."
  (let* ((same (compare-strings text nil nil before nil nil))
         (at (if (eq same t) (length text) (1- (abs same)))))
    (string-trim (substring text (or (cl-position ?\n text :end (min (length text) (1+ at)) :from-end t) 0)))))

(defun agent-workspace-telegram-bot--part-ids (entry)
  "The ids of ENTRY's message's parts, the first part's first."
  (sort (copy-sequence (plist-get entry :ids)) #'<))

(defun agent-workspace-telegram-bot--text-calls (entry pieces keyboard &optional silent)
  "The calls sending PIECES (HTML), a message each, where ENTRY's goes.
KEYBOARD under the last.  SILENT: without a notification, as ENTRY's
:silent too.  Each (METHOD PARAMS SHOWN), as
`agent-workspace-telegram-bot--send-parts' takes them."
  (let ((last (1- (length pieces))))
    (seq-map-indexed
     (lambda (piece index)
       (let ((keyboard (and (= index last) keyboard)))
         (list "sendMessage"
               (append (agent-workspace-telegram-bot--where entry silent)
                       (list :text piece :parse_mode "HTML" :link_preview_options '(:is_disabled t))
                       (and keyboard (list :reply_markup keyboard)))
               (cons piece keyboard))))
     pieces)))

(defun agent-workspace-telegram-bot--where (entry &optional silent)
  "Where ENTRY's message goes: its chat and topic, as Telegram's parameters.
SILENT, or its :silent: without a notification."
  (append (list :chat_id (plist-get entry :chat))
          (and (plist-get entry :thread) (list :message_thread_id (plist-get entry :thread)))
          (and (or silent (plist-get entry :silent)) (list :disable_notification t))))

(defun agent-workspace-telegram-bot--reply (entry)
  "What ENTRY's message replies to, if anything, as Telegram's parameters."
  (when-let* ((reply-to (plist-get entry :reply-to)))
    (list :reply_parameters (list :message_id reply-to :allow_sending_without_reply t))))

(defun agent-workspace-telegram-bot--deliver (key thread text attachment photo keyboard)
  "KEY's message sent:
TEXT, with ATTACHMENT (a PHOTO or a file), KEYBOARD on its last part; to THREAD
\(a topic), else the chat itself, its label on top.  Refused in its topic: told
\(`agent-workspace-telegram-bot-group-thread-failed-functions'), then sent to
the chat itself."
  (when-let* ((entry (gethash key agent-workspace-telegram-bot--handles)))
    (plist-put entry :thread thread)
    (plist-put entry :left-out nil)
    (let* ((pieces (agent-workspace-telegram-bot--pieces entry text attachment))
           (keyboard (car keyboard))
           (rest (agent-workspace-telegram-bot--text-calls entry (if attachment (cdr pieces) pieces) keyboard))
           (file-keyboard (and (not rest) keyboard))
           (calls (if attachment
                      (cons (list (if photo "sendPhoto" "sendDocument")
                                  (append (agent-workspace-telegram-bot--where entry)
                                          (list (if photo :photo :document) (list :file attachment))
                                          (unless (string-empty-p (car pieces))
                                            (list :caption (car pieces) :parse_mode "HTML"))
                                          (and file-keyboard (list :reply_markup file-keyboard)))
                                  (cons (car pieces) file-keyboard))
                            rest)
                    rest)))
      (setf (cadar calls) (append (cadar calls) (agent-workspace-telegram-bot--reply entry)))
      (agent-workspace-telegram-bot--send-parts
       key calls nil
       (and thread
            (lambda (why)
              (run-hook-with-args 'agent-workspace-telegram-bot-group-thread-failed-functions
                                  (plist-get entry :chat) thread why)
              (agent-workspace-telegram-bot--deliver key nil text attachment photo (list keyboard))))))))

(defun agent-workspace-telegram-bot--send-parts (key calls ids &optional thread-refused)
  "CALLS sent, KEY's message's parts, each once Telegram answered the one before.
So they arrive in order.  Each (METHOD PARAMS SHOWN), SHOWN what it
shows, (HTML . KEYBOARD).  IDS: its parts there already, kept, before
these.  Once all are answered, its ids are these, its last part's its
:message-id; an edit asked meanwhile is done then.  THREAD-REFUSED, if
any: called with why, the rest not sent, if Telegram refuses its topic.
Sent anew meanwhile (moved): the rest not sent.
While what it asks waits: a part Telegram doesn't answer is sent again
until it does, or it no longer waits, the rest then not sent; one refused,
it's sent in short instead (`agent-workspace-telegram-bot--send-short')."
  (let* ((entry (gethash key agent-workspace-telegram-bot--handles))
         (sending agent-workspace-telegram-bot--sending)
         (run (list key))
         (still (and (agent-workspace-telegram-bot--asks-p entry)
                     (lambda () (and (eq (plist-get entry :sending) run)
                                     (agent-workspace-telegram-bot--asks-p entry)))))
         (ids (reverse ids)))
    (plist-put entry :sending run)
    (plist-put entry :delivered nil)
    (cl-labels
        ((next ()
           (if (not calls)
               (agent-workspace-telegram-bot--parts-sent key (reverse ids))
             (pcase-let ((`(,method ,params ,shown) (pop calls)))
               (agent-workspace-telegram-bot--enqueue
                method params
                (lambda (answer)
                  (when (and (eq (plist-get entry :sending) run) (= sending agent-workspace-telegram-bot--sending))
                    (answered answer method shown)))
                nil still))))
         (answered (answer method shown)
           (if-let* (((plist-get answer :ok))
                     (id (plist-get (plist-get answer :result) :message_id)))
               (progn
                 (push id ids)
                 (puthash (agent-workspace-telegram-bot--message-key (plist-get entry :chat) id) key
                          agent-workspace-telegram-bot--by-message)
                 (agent-workspace-telegram-bot--shown-put entry id shown)
                 (when (member method '("sendPhoto" "sendDocument"))
                   (plist-put entry :attachment id))
                 (next))
             (if (and thread-refused (agent-workspace-telegram-bot--thread-refused-p answer))
                 (funcall thread-refused (plist-get answer :description))
               (let ((why (agent-workspace-telegram-bot--why answer)))
                 (agent-workspace-telegram-bot--sent-said entry why)
                 (cond ((plist-get answer :dropped)
                        (when ids
                          (plist-put entry :left-out (or (plist-get entry :text) "")))
                        (agent-workspace-telegram-bot--parts-sent key (reverse ids)))
                       ((and still (funcall still))
                        (agent-workspace-telegram-bot--send-short key ids why))
                       (t (next))))))))
      (next))))

(defun agent-workspace-telegram-bot--why (answer)
  "Why ANSWER, not ok, says a message wasn't sent: Telegram's words."
  (agent-workspace-telegram-bot-redact
   (or (plist-get answer :description) "no answer from Telegram (the network?)")))

(defun agent-workspace-telegram-bot--parts-sent (key ids)
  "KEY's message's parts all answered, IDS those Telegram has, in order.
Edited as asked meanwhile, those waiting for it told.  None: its earlier
ones, if any, stay its own."
  (let ((entry (gethash key agent-workspace-telegram-bot--handles)))
    (plist-put entry :sending nil)
    (when ids
      (dolist (id (seq-difference (plist-get entry :ids) ids))
        (remhash (agent-workspace-telegram-bot--message-key (plist-get entry :chat) id) agent-workspace-telegram-bot--by-message))
      (plist-put entry :ids ids)
      (plist-put entry :message-id (car (last ids))))
    ;; Nothing if a part was refused: told then.
    (agent-workspace-telegram-bot--sent-said entry nil)
    (when-let* (((plist-get entry :message-id))
                (pending (plist-get entry :pending)))
      (plist-put entry :pending nil)
      (apply #'agent-workspace-telegram-bot-edit key pending))
    ;; Not when that edit sends more parts: once they're sent.
    (when (and (plist-get entry :ids) (not (plist-get entry :sending)))
      (agent-workspace-telegram-bot--delivered entry))))

(defun agent-workspace-telegram-bot--shown-put (entry id shown)
  "ENTRY's part ID shows SHOWN, (HTML . KEYBOARD); nil: not known."
  (plist-put entry :shown (cons (cons id shown) (assq-delete-all id (plist-get entry :shown)))))

(defun agent-workspace-telegram-bot--send-short (key ids why)
  "KEY's message, refused for good (WHY) while it waits, sent in short.
Its :short, plain, without buttons, a reply and silent as it was, in
place of IDS, the parts of it Telegram has, deleted.  None, or refused
too: a warning in Emacs."
  (let* ((entry (gethash key agent-workspace-telegram-bot--handles))
         (short (plist-get entry :short))
         (left (seq-difference (plist-get entry :ids) ids)))
    (dolist (id ids)
      (agent-workspace-telegram-bot--delete-part entry id))
    (plist-put entry :ids left)
    (plist-put entry :message-id (and left (apply #'max left)))
    (plist-put entry :buttons nil)
    (plist-put entry :values nil)
    (if (and short (not (plist-get entry :shortened)))
        (progn
          (plist-put entry :text short)
          (plist-put entry :shortened t)
          (agent-workspace-telegram-bot--send-parts
           key
           (list (list "sendMessage"
                       (append (agent-workspace-telegram-bot--where entry) (list :text short)
                               (agent-workspace-telegram-bot--reply entry))
                       (list (agent-workspace-telegram-bot--escape short))))
           nil))
      (display-warning 'telegram
                       (format "%s (Telegram refused it: %s)"
                               (or short "Something that waits for you wasn't sent: answer it in Emacs.")
                               why)
                       :warning)
      (agent-workspace-telegram-bot--parts-sent key nil))))

(defun agent-workspace-telegram-bot-short-text (handle)
  "The short text HANDLE's message was sent as, refused as it was.
Nil if it wasn't: what an edit says above how it was answered, as Telegram
would refuse the whole again."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles))
              ((plist-get entry :shortened)))
    (plist-get entry :short)))

(defun agent-workspace-telegram-bot--sent-said (entry why)
  "ENTRY's message sent (WHY nil) or not (WHY): its :sent told, once."
  (when-let* ((sent (plist-get entry :sent)))
    (plist-put entry :sent nil)
    (funcall sent why)))

(defun agent-workspace-telegram-bot--delivered (entry)
  "ENTRY's message sent, each of its parts: those waiting for it told.
Its :when-sent (`agent-workspace-telegram-bot--when-sent'), each called once."
  (plist-put entry :delivered t)
  (let ((waiting (plist-get entry :when-sent)))
    (plist-put entry :when-sent nil)
    (dolist (function waiting)
      (funcall function (agent-workspace-telegram-bot--all-ids entry)))))

(defun agent-workspace-telegram-bot--all-ids (entry)
  "The ids of ENTRY's message's parts, and of its copies asked again below.
The oldest first."
  (sort (delete-dups (append (plist-get entry :earlier) (plist-get entry :ids) nil)) #'<))

(defun agent-workspace-telegram-bot--when-sent (handle function)
  "FUNCTION called with the ids of HANDLE's message, once Telegram has it:
now if it has, else once it has each of its parts.  The ids of its parts
\(a long text cut in pieces, a file and its text), and of its copies asked
again below (`agent-workspace-telegram-bot-resend'), the oldest first:
\(501 502).  A part refused or no longer to send: those of the
others.  Never sent (refused, answered before, the handle forgotten): never
called."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles)))
    (if (plist-get entry :delivered)
        (funcall function (agent-workspace-telegram-bot--all-ids entry))
      (plist-put entry :when-sent (append (plist-get entry :when-sent) (list function))))))

(defun agent-workspace-telegram-bot-delete (handle)
  "HANDLE's message deleted in Telegram, each of its parts, once it's sent.
One Telegram won't delete (over 48 hours old): left there, not said."
  (when-let* ((chat (plist-get (gethash handle agent-workspace-telegram-bot--handles) :chat)))
    (agent-workspace-telegram-bot--when-sent
     handle (lambda (ids)
              (dolist (id ids)
                (agent-workspace-telegram-bot--enqueue "deleteMessage" (list :chat_id chat :message_id id)
                                           #'ignore agent-workspace-telegram-bot--undeletable))))))

(defun agent-workspace-telegram-bot-react (message emoji)
  "EMOJI (one of Telegram's reactions) on your MESSAGE."
  (agent-workspace-telegram-bot--enqueue "setMessageReaction"
                             (list :chat_id (plist-get (plist-get message :chat) :id)
                                   :message_id (plist-get message :message_id)
                                   :reaction (list (list :type "emoji" :emoji emoji)))
                             #'ignore))

(defun agent-workspace-telegram-bot-waiting-text (thread &optional chat)
  "The latest message waiting in topic THREAD of CHAT that a reply answers.
CHAT a group's id; nil: your chat with the bot.  Its reply's text
answers it, and it still waits (not answered, its :still saying so):
its handle, or nil."
  (let ((chat (or chat (agent-workspace-telegram-bot-chat)))
        found)
    (maphash (lambda (handle entry)
               (when (and (eql (plist-get entry :thread) thread) (equal (plist-get entry :chat) chat)
                          (plist-get entry :takes-text)
                          (not (plist-get entry :answered))
                          (or (not (plist-get entry :still)) (agent-workspace-telegram-bot--still-p entry))
                          (or (not found) (> handle found)))
                 (setq found handle)))
             agent-workspace-telegram-bot--handles)
    found))

(defun agent-workspace-telegram-bot-say (text)
  "Send TEXT to you, about nothing:
where you wrote, while the bot answers you, else in your chat with it.  While a
press is answered with a popup (`agent-workspace-telegram-bot-popup'): in that
popup, nothing sent."
  (if agent-workspace-telegram-bot--popup
      (progn (push text (cdr agent-workspace-telegram-bot--popup)) nil)
    (agent-workspace-telegram-bot-send text :chat agent-workspace-telegram-bot--reply-chat)))

(cl-defun agent-workspace-telegram-bot-edit (handle text &key buttons)
  "Change the message of HANDLE to TEXT, with BUTTONS (none: its buttons gone).
In several parts: each to its piece of TEXT, BUTTONS under the last; those it
lacks sent, those too many deleted.  Not sent yet (no id from Telegram), or its
parts being sent: changed once they are."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles)))
    (if (or (plist-get entry :sending) (not (plist-get entry :message-id)))
        (plist-put entry :pending (list text :buttons buttons))
      (let* ((keyboard (and buttons (agent-workspace-telegram-bot--keyboard handle buttons)))
             (pieces (agent-workspace-telegram-bot--edit-pieces entry text))
             (ids (agent-workspace-telegram-bot--part-ids entry))
             (kept (seq-take ids (length pieces)))
             (missing (nthcdr (length kept) pieces)))
        (plist-put entry :values (cdr keyboard))
        ;; Sent again as it is now (`agent-workspace-telegram-bot-resend').
        (plist-put entry :buttons buttons)
        (plist-put entry :text text)
        (seq-do-indexed
         (lambda (id index)
           (agent-workspace-telegram-bot--edit-part entry id (nth index pieces)
                                        (and (= (1+ index) (length pieces)) (car keyboard))))
         kept)
        (dolist (id (nthcdr (length kept) ids))
          (agent-workspace-telegram-bot--delete-part entry id))
        (plist-put entry :ids kept)
        (plist-put entry :message-id (car (last kept)))
        (when missing
          (agent-workspace-telegram-bot--send-parts
           handle
           (agent-workspace-telegram-bot--text-calls entry missing (car keyboard) t)
           kept))))))

(defun agent-workspace-telegram-bot--edit-part (entry id html keyboard)
  "ENTRY's part ID changed to HTML, with KEYBOARD (nil: none).
Showing that already: nothing.  Telegram refusing it, KEYBOARD nil: the
buttons it had, or may have, removed all the same."
  (let* ((shown (cons html keyboard))
         (caption (eql id (plist-get entry :attachment)))
         (was (alist-get id (plist-get entry :shown)))
         (had (or (not was) (cdr was))))
    (unless (equal shown was)
      (agent-workspace-telegram-bot--shown-put entry id shown)
      (agent-workspace-telegram-bot--enqueue
       (if caption "editMessageCaption" "editMessageText")
       (append (list :chat_id (plist-get entry :chat) :message_id id
                     (if caption :caption :text) html :parse_mode "HTML")
               (and keyboard (list :reply_markup keyboard)))
       (lambda (answer)
         (unless (plist-get answer :ok)
           (agent-workspace-telegram-bot--shown-put entry id nil)
           (when (and had answer (not keyboard))
             (agent-workspace-telegram-bot--enqueue
              "editMessageReplyMarkup" (list :chat_id (plist-get entry :chat) :message_id id)
              #'ignore t))))))))

(defun agent-workspace-telegram-bot--delete-part (entry id)
  "ENTRY's part ID, one too many now, deleted.
Too old to delete: left as a dash, its buttons gone."
  (let ((chat (plist-get entry :chat)))
    (remhash (agent-workspace-telegram-bot--message-key chat id) agent-workspace-telegram-bot--by-message)
    (agent-workspace-telegram-bot--enqueue
     "deleteMessage" (list :chat_id chat :message_id id)
     (lambda (answer)
       (when (and (not (plist-get answer :ok))
                  (agent-workspace-telegram-bot--quiet-p agent-workspace-telegram-bot--undeletable answer))
         (agent-workspace-telegram-bot--enqueue "editMessageText" (list :chat_id chat :message_id id :text "—") #'ignore)))
     agent-workspace-telegram-bot--undeletable)))

(defun agent-workspace-telegram-bot-drop-buttons (handle)
  "HANDLE's message's buttons gone, its text as it is.
A press on one then calls nothing."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles))
              ((plist-get entry :message-id)))
    (plist-put entry :values nil)
    (plist-put entry :buttons nil)
    (plist-put entry :callback nil)
    (agent-workspace-telegram-bot-clear-buttons handle)))

(defun agent-workspace-telegram-bot-clear-buttons (handle)
  "Telegram asked to remove the buttons HANDLE's message shows, no more:
for one closed whose buttons stayed (the edit removing them refused).  A press
on one still calls its callback.  Gone already: not said in Emacs."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles))
              (id (plist-get entry :message-id)))
    (agent-workspace-telegram-bot--shown-put entry id nil)
    (agent-workspace-telegram-bot--enqueue "editMessageReplyMarkup" (list :chat_id (plist-get entry :chat) :message_id id)
                               #'ignore "message is not modified")))

(defun agent-workspace-telegram-bot-message-id (handle)
  "The Telegram id of HANDLE's message once sent, else nil.
Cut in pieces: its last part's, the one with its buttons, once it has all."
  (plist-get (gethash handle agent-workspace-telegram-bot--handles) :message-id))

(defun agent-workspace-telegram-bot-resend (handle)
  "Send HANDLE's message again, at the bottom of the chat, with its buttons.
Its earlier one's gone, \"asked again below\" (under its last part): the
same handle, a press on it as on the first.  Its file, if any, isn't sent
again.  Being sent already: nothing."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles))
              ((plist-get entry :message-id))
              ((not (plist-get entry :sending)))
              (text (or (plist-get entry :text) ""))
              (ids (agent-workspace-telegram-bot--part-ids entry))
              (old (car (last ids))))
    (agent-workspace-telegram-bot--edit-part
     entry old
     (concat (or (car (alist-get old (plist-get entry :shown)))
                 (car (last (agent-workspace-telegram-bot--edit-pieces entry text))))
             "\n\n(asked again below)")
     nil)
    (plist-put entry :earlier (append ids (plist-get entry :earlier)))
    (plist-put entry :reply-to nil)
    (agent-workspace-telegram-bot--deliver handle (plist-get entry :thread) text nil nil
                               (and (plist-get entry :buttons)
                                    (agent-workspace-telegram-bot--keyboard handle (plist-get entry :buttons))))))

(defun agent-workspace-telegram-bot-waiting ()
  "The handles of the messages sent that still wait for you, oldest first.
Their buttons not pressed, not answered in Emacs, what they ask still
waiting: their :still."
  (let (waiting)
    (maphash (lambda (handle entry)
               (when (and (plist-get entry :values) (not (plist-get entry :answered))
                          (or (not (plist-get entry :still))
                              (agent-workspace-telegram-bot--still-p entry)))
                 (push (cons (plist-get entry :time) handle) waiting)))
             agent-workspace-telegram-bot--handles)
    (mapcar #'cdr (sort waiting (lambda (a b) (< (car a) (car b)))))))

(defun agent-workspace-telegram-bot-handle-thread (handle)
  "The topic HANDLE's message went to (its id), or nil: its chat itself."
  (plist-get (gethash handle agent-workspace-telegram-bot--handles) :thread))

(defun agent-workspace-telegram-bot-topic-waiting (chat thread)
  "The handles of the messages to topic THREAD of CHAT still waiting.
Waiting for you: their buttons not pressed, or a reply's text answering
them; not answered, what they ask still waiting (their :still)."
  (let (waiting)
    (maphash (lambda (handle entry)
               (when (and (eql (plist-get entry :thread) thread) (equal (plist-get entry :chat) chat)
                          (or (plist-get entry :values) (plist-get entry :takes-text))
                          (not (plist-get entry :answered))
                          (or (not (plist-get entry :still))
                              (agent-workspace-telegram-bot--still-p entry)))
                 (push handle waiting)))
             agent-workspace-telegram-bot--handles)
    (sort waiting #'<)))

(defun agent-workspace-telegram-bot-move (handle thread &optional label)
  "HANDLE's message sent again in topic THREAD of its chat (nil: its General)
LABEL on top there if it had none, with its buttons: its topic deleted, its
message with it.  The same handle: a press on it, or a reply to it, as on the
first."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles)))
    (unless (plist-get entry :label)
      (plist-put entry :label label))
    (plist-put entry :reply-to nil)
    (plist-put entry :ids nil)
    (plist-put entry :message-id nil)
    (agent-workspace-telegram-bot--deliver handle thread (or (plist-get entry :text) "") nil nil
                               (and (plist-get entry :buttons)
                                    (agent-workspace-telegram-bot--keyboard handle (plist-get entry :buttons))))))

(defun agent-workspace-telegram-bot-handle-text (handle)
  "The text HANDLE's message was sent (or last edited)
with (its label not in it: kept by edits)."
  (plist-get (gethash handle agent-workspace-telegram-bot--handles) :text))

(defun agent-workspace-telegram-bot-set-text (handle text)
  "HANDLE's message's text TEXT from its next edit on, nothing sent.
What `agent-workspace-telegram-bot-answered' says how it was answered under."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles)))
    (plist-put entry :text text)))

(defun agent-workspace-telegram-bot-answered (handle how)
  "HANDLE's message answered in Emacs (HOW: \"answered in Emacs\"):
said under its text, its buttons gone, so it isn't answered twice."
  (when-let* ((text (agent-workspace-telegram-bot-handle-text handle)))
    (agent-workspace-telegram-bot-mark-answered handle 'emacs)
    (agent-workspace-telegram-bot-edit handle (format "%s\n\n— %s" text how))))

(defun agent-workspace-telegram-bot-mark-answered (handle where)
  "HANDLE's message answered, WHERE: `emacs' or `telegram'."
  (when-let* ((entry (gethash handle agent-workspace-telegram-bot--handles)))
    (plist-put entry :answered where)))

(defun agent-workspace-telegram-bot-settled (handle text)
  "HANDLE's message settled from Telegram: TEXT under it, its buttons gone."
  (agent-workspace-telegram-bot-mark-answered handle 'telegram)
  (agent-workspace-telegram-bot-edit handle (format "%s\n\n✓ %s" (agent-workspace-telegram-bot-handle-text handle) text)))

;; THE RATE
(defun agent-workspace-telegram-bot--enqueue (method params done &optional quiet still tries)
  "METHOD with PARAMS, queued for the rate; DONE gets the answer once sent.
QUIET non-nil: Telegram refusing it isn't said in Emacs (deleting a line
of Telegram's own that may be too old to delete); a string, a regexp:
only a refusal whose description it matches isn't
\(`agent-workspace-telegram-bot--undeletable').  STILL, a function: whether
it's still to be sent.  While it is, no answer or a server error: again after
a while, TRIES how many times that happened already; once it isn't, not sent,
DONE told so: (:ok nil :dropped t).  Nil: sent once, whatever comes.
An answer lost on its way back is no answer: that message comes twice."
  (setq agent-workspace-telegram-bot--queue (append agent-workspace-telegram-bot--queue (list (list method params done quiet still (or tries 0)))))
  (unless agent-workspace-telegram-bot--queue-timer
    (agent-workspace-telegram-bot--drain)))

(defun agent-workspace-telegram-bot--drain ()
  "Send what's queued, as the rate allows; the rest when it allows it."
  (setq agent-workspace-telegram-bot--queue-timer nil)
  (let ((go t))
    (while (and go agent-workspace-telegram-bot--queue)
      (let* ((now (float-time))
             (recent (seq-filter (lambda (time) (> time (- now agent-workspace-telegram-bot-rate-window)))
                                 agent-workspace-telegram-bot--sent-times)))
        (setq agent-workspace-telegram-bot--sent-times recent)
        (if (>= (length recent) agent-workspace-telegram-bot-rate)
            (setq go nil
                  agent-workspace-telegram-bot--queue-timer
                  (run-at-time (max 0.01 (- (+ (car (last recent)) agent-workspace-telegram-bot-rate-window) now))
                               nil #'agent-workspace-telegram-bot--drain))
          (pcase-let* ((call (pop agent-workspace-telegram-bot--queue))
                       (`(,method ,params ,done ,_quiet ,still) call)
                       (sending agent-workspace-telegram-bot--sending))
            (if (and still (not (funcall still)))
                ;; Later: what it does may queue more.
                (run-at-time 0 nil done (list :ok nil :dropped t :description "no longer asked"))
              (push now agent-workspace-telegram-bot--sent-times)
              (agent-workspace-telegram-bot-call
               method params
               (lambda (answer) (agent-workspace-telegram-bot--sent call answer sending))))))))))

(defun agent-workspace-telegram-bot--clear-queue ()
  "Nothing more sent: the queue emptied, its wait and any retry dropped."
  (cl-incf agent-workspace-telegram-bot--sending)
  (when (timerp agent-workspace-telegram-bot--queue-timer)
    (cancel-timer agent-workspace-telegram-bot--queue-timer))
  (setq agent-workspace-telegram-bot--queue nil
        agent-workspace-telegram-bot--queue-timer nil))

(defun agent-workspace-telegram-bot--quiet-p (quiet answer)
  "Non-nil if ANSWER, Telegram's error, isn't said in Emacs, as QUIET says.
QUIET as `agent-workspace-telegram-bot--enqueue' takes it."
  (if (stringp quiet)
      (string-match-p quiet (or (plist-get answer :description) ""))
    quiet))

(defun agent-workspace-telegram-bot--so-already-p (method answer)
  "Non-nil if ANSWER, Telegram's error to METHOD, says it's so already.
Nothing failed, and its caller expects it: a message to delete that's gone
already (deleted by hand in Telegram), \"message to delete not found\"; a topic
to reopen, close or edit that's so already, \"TOPIC_NOT_MODIFIED\" (open
already: its close never reached Telegram)."
  (let ((description (or (plist-get answer :description) "")))
    (pcase method
      ("deleteMessage" (string-match-p "message to delete not found" description))
      ((or "reopenForumTopic" "closeForumTopic" "editForumTopic")
       (string-match-p "TOPIC_NOT_MODIFIED" description)))))

(defun agent-workspace-telegram-bot--sent (call answer sending)
  "ANSWER to CALL, one of the queue's, made when the queue was SENDING's.
Its DONE told.  Too many (429): again after its retry_after.  No answer or
a server error, its STILL given: again after a while, longer each time,
said the first time.  The queue cleared since: not again.  Another error:
said, unless its QUIET (`agent-workspace-telegram-bot--quiet-p') or it says
it's so already (`agent-workspace-telegram-bot--so-already-p')."
  (pcase-let* ((`(,method ,params ,done ,quiet ,still ,tries) call)
               (again (lambda (seconds tries)
                        (cl-incf agent-workspace-telegram-bot--under-way)
                        (run-at-time seconds nil
                                     (lambda ()
                                       (cl-decf agent-workspace-telegram-bot--under-way)
                                       (when (= sending agent-workspace-telegram-bot--sending)
                                         (agent-workspace-telegram-bot--enqueue method params done quiet still tries)))))))
    (cond ((eql (plist-get answer :error_code) 429)
           (funcall again (or (plist-get (plist-get answer :parameters) :retry_after) 5) tries))
          ((and still (or (null answer) (>= (or (plist-get answer :error_code) 0) 500)))
           (when (and (= tries 0) (= sending agent-workspace-telegram-bot--sending))
             (message "Telegram bot: out of reach (%s): what waits for you is sent once it answers"
                      (agent-workspace-telegram-bot--why answer)))
           (funcall again (agent-workspace-telegram-bot--retry-delay tries) (1+ tries)))
          ((and answer (not (plist-get answer :ok)))
           (unless (or (agent-workspace-telegram-bot--quiet-p quiet answer)
                       (agent-workspace-telegram-bot--so-already-p method answer))
             (message "Telegram bot: %s failed: %s" method
                      (agent-workspace-telegram-bot-redact (or (plist-get answer :description) "?"))))
           ;; A group it can't write to any more (removed, the group gone).
           (let ((chat (plist-get params :chat_id)))
             (when (and (eql (plist-get answer :error_code) 403) chat (not (equal chat (agent-workspace-telegram-bot-chat))))
               (run-hook-with-args 'agent-workspace-telegram-bot-membership-functions (list :id chat) nil "kicked" nil)))
           (funcall done answer))
          (t (funcall done answer)))))

;; SETTING IT UP
(defun agent-workspace-telegram-bot-setup (token)
  "Set up the bot, Emacs's line to you (see agent-workspace-telegram.el):
its TOKEN \(from @BotFather in Telegram: /newbot) checked and kept
\(`agent-workspace-telegram-bot-token-save-function'); then a link to open (or
its QR code to scan) and Start in Telegram, which pairs you.  The bot runs until
then, a crew open or not; refused while another Emacs runs it."
  (interactive (list (funcall (progn (agent-workspace-telegram-bot--elsewhere-check)
                                     agent-workspace-telegram-bot-token-read-function)
                              "Your bot's token (in Telegram, @BotFather: /newbot, then its token): " nil)))
  (let ((token (string-trim token)))
    (unless (string-match-p "\\`[0-9]+:[A-Za-z0-9_-]\\{30,\\}\\'" token)
      (user-error "Not a bot's token (digits, a colon, then letters): @BotFather gives it"))
    (agent-workspace-telegram-bot--elsewhere-check)
    (let ((agent-workspace-telegram-bot--token token))
      (agent-workspace-telegram-bot-call
       "getMe" nil
       (lambda (answer)
         (if (not (plist-get answer :ok))
             (message "Telegram bot: that token was refused: %s"
                      (or (plist-get answer :description) "no answer (the network?)"))
           (agent-workspace-telegram-bot--set-up token (plist-get answer :result))))))))

(defun agent-workspace-telegram-bot--new-code ()
  "A new pairing code:
24 random bytes (the system's) as 32 of base64url's characters, those a Telegram
link's /start carries."
  (base64url-encode-string (agent-workspace-telegram-bot--random-bytes 24) t))

(defun agent-workspace-telegram-bot--random-bytes (n)
  "N random bytes, the system's (/dev/urandom), as a unibyte string:
for secrets (Emacs's `random' isn't made for them)."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (let ((coding-system-for-read 'binary))
      (call-process "head" nil t nil "-c" (number-to-string n) "/dev/urandom"))
    (unless (= (buffer-size) n)
      (error "No random bytes from /dev/urandom"))
    (buffer-string)))

(defun agent-workspace-telegram-bot--qr (text)
  "TEXT as a QR code to insert, or nil without qrencode.
Drawn by qrencode, TEXT on its stdin, not on its command line: an image
where Emacs shows SVG, else lines of text, dark on light."
  (when-let* ((program (executable-find agent-workspace-telegram-bot-qrencode-program)))
    (let ((svg (and (display-images-p) (image-type-available-p 'svg)))
          (coding-system-for-read 'utf-8)
          (coding-system-for-write 'utf-8))
      (with-temp-buffer
        (insert text)
        (when (eq 0 (call-process-region (point-min) (point-max) program t t nil
                                         "-t" (if svg "SVG" "UTF8") "-m" "2" "-o" "-"))
          (if svg
              ;; Big enough for a phone's camera (qrencode's own size is about
              ;; 110 pixels).
              (create-image (buffer-string) 'svg t :width 280)
            (propertize (buffer-string) 'face '(:foreground "black" :background "white"))))))))

(defun agent-workspace-telegram-bot--set-up (token bot)
  "TOKEN is BOT's (getMe's):
kept, then the pairing's link shown, and its QR code: opened, Telegram sends the
bot /start CODE."
  (let* ((name (plist-get bot :username))
         (code (agent-workspace-telegram-bot--new-code))
         (link (format "https://t.me/%s?start=%s" name code))
         (qr (agent-workspace-telegram-bot--qr link)))
    (funcall agent-workspace-telegram-bot-token-save-function :host "api.telegram.org" :user name :secret token)
    ;; With the token before: started again with this one.
    (agent-workspace-telegram-bot--halt)
    (setq agent-workspace-telegram-bot--token token
          agent-workspace-telegram-bot--code (list :code code :until (time-add nil (* 60 10)) :wrong nil))
    (agent-workspace-telegram-bot--save-pairing (list :bot name :bot-id (plist-get bot :id)))
    (run-at-time (* 60 10) nil #'agent-workspace-telegram-bot--code-expired agent-workspace-telegram-bot--code)
    (if (agent-workspace-telegram-bot-need 'setup)
        (agent-workspace-telegram-bot--show-setup name link qr)
      ;; Another Emacs started it meanwhile: said.
      (agent-workspace-telegram-bot--code-drop))))

(defun agent-workspace-telegram-bot--show-setup (name link qr)
  "The pairing's window: bot NAME's LINK, and its QR code QR, if any."
  (let ((code (plist-get agent-workspace-telegram-bot--code :code)))
    (with-current-buffer (get-buffer-create "*Telegram bot*")
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (propertize "The Telegram bot\n\n" 'face 'bold)
                (format "Its token is kept. Now pair @%s with your Telegram account, within 10 minutes:\n" name)
                (if qr "scan this with your phone, or open the link, then press Start in Telegram.\n\n"
                  "open the link, then press Start in Telegram.\n\n"))
        (cond ((stringp qr) (insert qr "\n"))
              (qr (insert "    ") (insert-image qr "[QR code]") (insert "\n\n")))
        (insert "    ")
        (insert-text-button link 'action (lambda (_) (browse-url link)) 'follow-link t
                            'help-echo "Open it in Telegram, then press Start")
        (insert "\n\nOr send it this, from your account:\n\n"
                (propertize (format "    /start %s\n\n" code) 'face 'success)
                "The sender becomes the only one it talks to; anyone else is ignored.\n"))
      (special-mode)
      (goto-char (point-min))
      (pop-to-buffer (current-buffer)))))

(defun agent-workspace-telegram-bot-forget ()
  "Forget the bot:
its token no longer kept, who it talks to deleted, polling stopped.  Revoke the
token in Telegram too (@BotFather: /revoke)."
  (interactive)
  (when (y-or-n-p "Forget the Telegram bot (its token, who it talks to)? ")
    (agent-workspace-telegram-bot--unneeded)
    (agent-workspace-telegram-bot--clear-queue)
    (when-let* ((bot (plist-get (agent-workspace-telegram-bot-pairing) :bot)))
      (funcall agent-workspace-telegram-bot-token-delete-function :host "api.telegram.org" :user bot))
    (when (file-exists-p agent-workspace-telegram-bot-file)
      (delete-file agent-workspace-telegram-bot-file))
    (run-hooks 'agent-workspace-telegram-bot-forgotten-functions)
    (setq agent-workspace-telegram-bot--token nil
          agent-workspace-telegram-bot--pairing nil
          agent-workspace-telegram-bot--code nil)
    (message "Telegram bot forgotten: revoke its token in Telegram too (@BotFather: /revoke)")))

;; WHEN IT RUNS
;; What needs the bot is kept, not who started it: several things can at once
;; (a crew, and an agent's question), and it stops with the last.
(defun agent-workspace-telegram-bot-need (what)
  "WHAT needs the bot, until `agent-workspace-telegram-bot-release' is told so.
It's started if it isn't running.  Non-nil if it polls; nil: not set up,
or another Emacs runs it (started here once that one no longer does).
WHAT: `crews', `setup', (ask . DIR)."
  (cl-pushnew what agent-workspace-telegram-bot--needs :test #'equal)
  (agent-workspace-telegram-bot-start))

(defun agent-workspace-telegram-bot-release (what)
  "WHAT no longer needs the bot: stopped if nothing else does.
Once what's being sent is (`agent-workspace-telegram-bot--finish')."
  (when (member what agent-workspace-telegram-bot--needs)
    (setq agent-workspace-telegram-bot--needs (delete what agent-workspace-telegram-bot--needs))
    (unless agent-workspace-telegram-bot--needs
      (agent-workspace-telegram-bot--held-end)
      (when agent-workspace-telegram-bot--polling
        (agent-workspace-telegram-bot--finish)))))

(defun agent-workspace-telegram-bot--unneeded ()
  "Nothing needs the bot any more, whatever did: stopped now."
  (setq agent-workspace-telegram-bot--needs nil)
  (when (timerp agent-workspace-telegram-bot--crews-timer)
    (cancel-timer agent-workspace-telegram-bot--crews-timer))
  (setq agent-workspace-telegram-bot--crews-timer nil)
  (agent-workspace-telegram-bot-stop))

;; A CREW OPEN
(defun agent-workspace-telegram-bot--crews-h (_agent what)
  "An agent's crew may have opened or closed: WHAT says so.
In `agent-workspace-change-functions'."
  (when (memq what '(created closed forgotten))
    (agent-workspace-telegram-bot-crews-look-soon)))

(defun agent-workspace-telegram-bot-crews-look-soon ()
  "Look at the crews open once what changes them is over.
A saved crew's agents come one by one: the bot started at the first would
take the others' messages for those of agents gone."
  (unless (timerp agent-workspace-telegram-bot--crews-timer)
    (setq agent-workspace-telegram-bot--crews-timer
          (run-at-time 0 nil #'agent-workspace-telegram-bot--crews-look))))

(defun agent-workspace-telegram-bot--crews-look ()
  "The bot needed while a crew is open in this Emacs, once it's paired.
Stopped by hand, it stays so until a crew opens with none open before."
  (setq agent-workspace-telegram-bot--crews-timer nil)
  (if (and (featurep 'agent-workspace-core) (fboundp 'agent-workspace-crews) (agent-workspace-crews)
           (agent-workspace-telegram-bot-paired-p))
      (unless (memq 'crews agent-workspace-telegram-bot--needs)
        (agent-workspace-telegram-bot-need 'crews))
    (agent-workspace-telegram-bot-release 'crews)))

;; ANOTHER EMACS RUNS IT
(defun agent-workspace-telegram-bot-elsewhere ()
  "The pid of the other Emacs that runs the bot, or nil."
  (unless agent-workspace-telegram-bot--polling
    (agent-workspace-telegram-bot--lock-holder (agent-workspace-telegram-bot--lock-file))))

(defun agent-workspace-telegram-bot--elsewhere-check ()
  "A user error if another Emacs runs the bot, saying which."
  (when-let* ((pid (agent-workspace-telegram-bot-elsewhere)))
    (user-error "Another Emacs (pid %d) runs the Telegram bot: set it up there, or close its crews first" pid)))

(defun agent-workspace-telegram-bot--lock-ours ()
  "The bot's lock taken: non-nil if this Emacs has it, else why not is said."
  (condition-case err
      (if-let* ((pid (agent-workspace-telegram-bot--lock-take)))
          (progn (agent-workspace-telegram-bot--held pid) nil)
        (agent-workspace-telegram-bot--held-end)
        t)
    (file-error
     (message "Telegram bot: not started, its lock can't be made: %s" (error-message-string err))
     nil)))

(defun agent-workspace-telegram-bot--held (pid)
  "The bot not started, as the Emacs of PID runs it: said once.
Needed here: looked at again until it can start."
  (agent-workspace-telegram-bot--halt)
  (unless agent-workspace-telegram-bot--held-timer
    (message "Telegram bot: not started, another Emacs (pid %d) runs it%s" pid
             (if agent-workspace-telegram-bot--needs ": it starts here once that one stops it" ""))
    (when agent-workspace-telegram-bot--needs
      (setq agent-workspace-telegram-bot--held-timer
            (run-at-time agent-workspace-telegram-bot--held-every agent-workspace-telegram-bot--held-every
                         #'agent-workspace-telegram-bot-start)))))

(defun agent-workspace-telegram-bot--held-end ()
  "The other Emacs's lock looked at no more."
  (when (timerp agent-workspace-telegram-bot--held-timer)
    (cancel-timer agent-workspace-telegram-bot--held-timer))
  (setq agent-workspace-telegram-bot--held-timer nil))

;; STOPPING
(defun agent-workspace-telegram-bot--finish ()
  "Stop the bot once what's being sent is, or after a while.
`agent-workspace-telegram-bot--finish-most' at most; what's left then is
sent all the same, as sending doesn't need it."
  (unless agent-workspace-telegram-bot--finish-timer
    (setq agent-workspace-telegram-bot--finish-timer
          (run-at-time 0.2 0.2 #'agent-workspace-telegram-bot--finish-look
                       (+ (float-time) agent-workspace-telegram-bot--finish-most)))))

(defun agent-workspace-telegram-bot--finish-look (until)
  "The bot stopped if nothing is being sent, or it's past UNTIL.
Its last call first: Telegram forgets the updates handled as it's asked for
those after them, and would give them again at the next start (as from before
it) otherwise.  What it answers is left there, for then."
  (when (or (> (float-time) until)
            (and (null agent-workspace-telegram-bot--queue) (<= agent-workspace-telegram-bot--under-way 0)))
    (agent-workspace-telegram-bot--finish-end)
    (agent-workspace-telegram-bot--poll-end)
    (setq agent-workspace-telegram-bot--finish-last t)
    (agent-workspace-telegram-bot--updates 0 (lambda (_answer) (agent-workspace-telegram-bot-stop)))))

(defun agent-workspace-telegram-bot--finish-end ()
  "The bot no longer stopping: stopped, or needed again."
  (when (timerp agent-workspace-telegram-bot--finish-timer)
    (cancel-timer agent-workspace-telegram-bot--finish-timer))
  (setq agent-workspace-telegram-bot--finish-timer nil
        agent-workspace-telegram-bot--finish-last nil))

(defun agent-workspace-telegram-bot--finish-cancel ()
  "The bot, if it was stopping, goes on: polling again if it no longer was."
  (let ((last agent-workspace-telegram-bot--finish-last))
    (agent-workspace-telegram-bot--finish-end)
    (when last
      (agent-workspace-telegram-bot--poll-end)
      (agent-workspace-telegram-bot--poll))))

(defun agent-workspace-telegram-bot--quit-h ()
  "Emacs quits: the bot stopped, its lock released.  In `kill-emacs-hook'."
  (agent-workspace-telegram-bot-stop))

;; Loaded again into an Emacs with a crew open: needed from now on.
(when agent-workspace-telegram-mode
  (agent-workspace-telegram-bot-crews-look-soon))

(provide 'agent-workspace-telegram-bot)

;;; agent-workspace-telegram-bot.el ends here
