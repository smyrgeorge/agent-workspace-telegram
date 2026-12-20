;;; agent-workspace-telegram-crew-live-tests.el --- Tests for Agent workspace Telegram: crew-live  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-live.el, on the stand-in Telegram, crew and
;; agent sessions (the test helper), its group linked: a turn answering you in
;; Telegram has a live message in its agent's topic, posted as it starts (no
;; notification; a reply to your message when you started it there), edited in
;; place as it goes (its state and time, the tool it runs, its file and line; a
;; raised hand), batched (nothing changed, no edit; at most one an interval;
;; none while the bot's queue is long), then deleted as its answer comes, a new
;; message replying to yours.  Its Stop button, on the post and each edit, none
;; on its last edit: pressed, the turn stopped; the turn over, nothing stopped,
;; said.  A turn not answering you: none.  Stopped: the same, said.  Deleted in
;; Telegram: no longer edited, never posted again.  A prompt queued: its live
;; message when its turn starts.  A turn it starts by itself, or you going away
;; mid-turn: one then.  At Emacs, a turn it starts by itself after one of yours
;; from Telegram that left it waiting on its background work: yours too, it and
;; its answer replies to your message; not after a turn ending at rest, nor once
;; a prompt from Emacs came.  Emacs quitting, the crew closing, its session
;; ended: it says so.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-live--group (plist-get agent-workspace-telegram-test-group :id))

(defmacro agent-workspace-telegram-test-crew-live (&rest body)
  "BODY with the stand-in crew's sessions
\(`agent-workspace-telegram-test-crew-sessions': `ada-session', `ken-session',
you away), live messages on, a short interval, an agent's file and line its
:where; a prompt sent to an agent makes it work, then its session gets it (as
agent-workspace does)."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew-sessions
     (let ((agent-workspace-telegram-crew-live t)
           (agent-workspace-telegram-crew-live-interval 0.3)
           (agent-workspace-telegram-test-crew-submitted-function
            (lambda (agent text)
              (agent-workspace-telegram-test-crew-live--set (plist-get agent :name) :state 'working)
              (agent-workspace-telegram-test-session-fire (plist-get agent :buffer) 'input-submitted :prompt text))))
       (cl-letf (((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where))))
         ,@body))))

(defun agent-workspace-telegram-test-crew-live--set (name &rest props)
  "Agent NAME's PROPS set, as agent-workspace does: its state changed
told, then the change."
  (let* ((agent (agent-workspace-telegram-test-crew-agent name))
         (old (plist-get agent :state)))
    (while props
      (plist-put agent (pop props) (pop props)))
    (unless (eq old (plist-get agent :state))
      (run-hook-with-args 'agent-workspace-state-change-functions agent old (plist-get agent :state)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

(defun agent-workspace-telegram-test-crew-live--write (name text)
  "TEXT from you in agent NAME's topic: your message's id."
  (let ((update (agent-workspace-telegram-test-bot-message text :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-thread name))))
    (agent-workspace-telegram-test-bot-handled)
    (plist-get (plist-get update :message) :message_id)))

(defun agent-workspace-telegram-test-crew-live--posts (name)
  "The live messages posted in agent NAME's topic (sent without a
notification): their params, oldest first."
  (seq-filter (lambda (params) (plist-get params :disable_notification))
              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-live--group (agent-workspace-telegram-test-crew-thread name))))

(defun agent-workspace-telegram-test-crew-live--posted (session)
  "Wait until SESSION's live message has its id from Telegram."
  (agent-workspace-telegram-test-wait (lambda () (plist-get (gethash session agent-workspace-telegram-crew-live--lives) :message))
                       "the live message's id"))

(defun agent-workspace-telegram-test-crew-live--post (name)
  "Agent NAME's live message, waited for: its params."
  (agent-workspace-telegram-test-wait (lambda () (car (last (agent-workspace-telegram-test-crew-live--posts name)))) (format "%s's live message" name)))

(defun agent-workspace-telegram-test-crew-live--answers (name)
  "What agent NAME's topic got besides its first line and its live
messages: params, oldest first."
  (seq-remove (lambda (params) (or (plist-get params :disable_notification)
                                   (string-prefix-p "Write here to talk to" (plist-get params :text))))
              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-live--group (agent-workspace-telegram-test-crew-thread name))))

(defun agent-workspace-telegram-test-crew-live--edits (post)
  "The edits of live message POST (its params): theirs, oldest first."
  (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) agent-workspace-telegram-test-crew-live--group)
                                    (equal (plist-get params :message_id) (plist-get post :message_id))))
              (agent-workspace-telegram-test-bot-calls-of "editMessageText")))

(defun agent-workspace-telegram-test-crew-live--buttons (params)
  "The buttons a call of the live message's (its PARAMS) has: (LABEL .
DATA), its rows one after the other."
  (mapcar (lambda (button) (cons (plist-get button :text) (plist-get button :callback_data)))
          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun agent-workspace-telegram-test-crew-live--deleted-p (post)
  "Non-nil if live message POST was deleted."
  (seq-some (lambda (params) (equal (plist-get params :message_id) (plist-get post :message_id)))
            (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))

(defun agent-workspace-telegram-test-crew-live--end (session &rest parts)
  "SESSION's turn says PARTS (a tool call between each), then ends."
  (let ((first t))
    (dolist (part parts)
      (unless first (agent-workspace-telegram-test-session-fire session 'tool-call-update))
      (setq first nil)
      (agent-workspace-telegram-test-session-fire session 'agent-message-chunk :text-chunk part)))
  (agent-workspace-telegram-test-session-fire session 'turn-complete :stop-reason "end_turn"))

;; ====== ITS TEXT ======

(ert-deftest agent-workspace-telegram-crew-live/a-tool-s-words ()
  "A tool call: its kind's emoji, its description, else its title; paths
by their file names, backticks gone, on one line, cut."
  (should (equal (agent-workspace-telegram-crew-live--words '((:kind . "execute") (:title . "`tests/run.sh unit x`")
                                                  (:description . "Run the unit tests")))
                 "▶️ Run the unit tests"))
  (should (equal (agent-workspace-telegram-crew-live--words '((:kind . "read") (:title . "Read /Users/me/proj/src/lexer.rs")))
                 "📖 Read lexer.rs"))
  (should (equal (agent-workspace-telegram-crew-live--words '((:kind . "edit") (:title . "Edit `~/proj/src/a b.rs`")))
                 "✏️ Edit a b.rs"))
  (should (equal (agent-workspace-telegram-crew-live--words '((:kind . "execute") (:title . "cd /tmp/x && tests/run.sh all")))
                 "▶️ cd x && tests/run.sh all"))
  (should (equal (agent-workspace-telegram-crew-live--words '((:title . "Skill: agent-ui\nmore"))) "🔧 Skill: agent-ui"))
  (should (= (string-width (agent-workspace-telegram-crew-live--words (list (cons :title (make-string 100 ?x))))) 63))
  (should-not (agent-workspace-telegram-crew-live--words '((:kind . "read") (:title . "  ")))))

;; ====== A TURN OF YOURS FROM TELEGRAM ======

(ert-deftest agent-workspace-telegram-crew-live/your-prompt-gets-a-live-reply-then-the-answer ()
  "You at Emacs, your prompt in ada's topic: a live message right under it
\(a reply, no notification), edited as ada works (its state, the tool it
runs, its file and line), never a new message; the turn ends: deleted,
then the answer, a reply to your prompt that notifies."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-presence-set 'here)
    (let* ((yours (agent-workspace-telegram-test-crew-live--write "ada" "fix the parser"))
           (post (agent-workspace-telegram-test-crew-live--post "ada")))
      (should (equal (plist-get (plist-get post :reply_parameters) :message_id) yours))
      (should (string-prefix-p "⚙️ " (plist-get post :text)))
      (agent-workspace-telegram-test-crew-live--set "ada" :state 'working :where '("src/lexer.rs" . 120))
      (agent-workspace-telegram-test-session-fire ada-session 'tool-call-update
                                   :tool-call '((:kind . "read") (:title . "Read /proj/src/lexer.rs")))
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-search "📍 src/lexer.rs:120" (plist-get params :text)))
                                                (agent-workspace-telegram-test-crew-live--edits post)))
                           "the live message edited")
      (let ((text (plist-get (car (last (agent-workspace-telegram-test-crew-live--edits post))) :text)))
        (should (string-match-p "\\`⚙️ working · just now\n📖 Read lexer.rs\n📍 src/lexer.rs:120\\'" text)))
      (should (= (length (agent-workspace-telegram-test-crew-live--posts "ada")) 1))
      (should-not (agent-workspace-telegram-test-crew-live--answers "ada"))
      (agent-workspace-telegram-test-crew-live--end ada-session "Let me look." "Fixed the parser.")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--answers "ada")) "the answer")
      (should (agent-workspace-telegram-test-crew-live--deleted-p post))
      (let ((answer (car (agent-workspace-telegram-test-crew-live--answers "ada"))))
        (should (equal (plist-get answer :text) "Fixed the parser."))
        (should (equal (plist-get (plist-get answer :reply_parameters) :message_id) yours))
        (should-not (plist-get answer :disable_notification)))
      ;; Deleted first, then the answer: in that order.
      (let ((calls (reverse (mapcar #'car agent-workspace-telegram-test-bot-calls))))
        (should (< (seq-position calls "deleteMessage")
                   (cl-position "sendMessage" calls :from-end t :test #'equal)))))))

(ert-deftest agent-workspace-telegram-crew-live/away-a-turn-not-yours-in-its-topic ()
  "Away: a turn of ada's not from Telegram has its live message in its
topic, no reply; replaced by its answer, no reply either."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "next issue")
    (let ((post (agent-workspace-telegram-test-crew-live--post "ada")))
      (should-not (plist-get post :reply_parameters))
      (agent-workspace-telegram-test-crew-live--end ada-session "Done with it.")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--answers "ada")) "the answer")
      (should (agent-workspace-telegram-test-crew-live--deleted-p post))
      (should-not (plist-get (car (agent-workspace-telegram-test-crew-live--answers "ada")) :reply_parameters)))))

(ert-deftest agent-workspace-telegram-crew-live/here-a-turn-not-yours-none ()
  "At Emacs: a turn not from Telegram has no live message, nor answer."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "next issue")
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-settle 0.4)
    (agent-workspace-telegram-test-crew-live--end ada-session "Not for Telegram.")
    (agent-workspace-telegram-test-settle 0.2)
    (should-not (agent-workspace-telegram-test-crew-live--posts "ada"))
    (should-not (agent-workspace-telegram-test-crew-live--answers "ada"))))

;; ====== BATCHED ======

(ert-deftest agent-workspace-telegram-crew-live/nothing-changed-no-edit-the-latest-shown ()
  "Changes with nothing new: no edit. Several within an interval: one
edit, showing the latest."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (agent-workspace-telegram-test-crew-live--post "ada")))
      (agent-workspace-telegram-test-crew-live--posted ada-session)
      (dotimes (_ 3) (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'activity))
      (agent-workspace-telegram-test-settle 0.5)
      (should-not (agent-workspace-telegram-test-crew-live--edits post))
      (agent-workspace-telegram-test-crew-live--set "ada" :where '("a.el" . 1))
      (agent-workspace-telegram-test-crew-live--set "ada" :where '("b.el" . 2))
      (agent-workspace-telegram-test-crew-live--set "ada" :where '("c.el" . 3))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--edits post)) "an edit")
      (agent-workspace-telegram-test-settle 0.5)
      (should (= (length (agent-workspace-telegram-test-crew-live--edits post)) 1))
      (should (string-suffix-p "📍 c.el:3" (plist-get (car (agent-workspace-telegram-test-crew-live--edits post)) :text))))))

(ert-deftest agent-workspace-telegram-crew-live/the-bot-s-queue-long-none-goes ()
  "The bot's queue longer than its backlog: no live message goes; short
again, it does, showing the turn as it is then."
  (agent-workspace-telegram-test-crew-live
    (let ((agent-workspace-telegram-crew-backlog 0))
      (setq agent-workspace-telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
      (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
      (agent-workspace-telegram-test-crew-live--set "ada" :where '("late.el" . 9))
      (agent-workspace-telegram-test-settle 0.5)
      (should-not (agent-workspace-telegram-test-crew-live--posts "ada"))
      (setq agent-workspace-telegram-bot--queue nil)
      (should (string-suffix-p "📍 late.el:9" (plist-get (agent-workspace-telegram-test-crew-live--post "ada") :text))))))

;; ====== WHAT IT SAYS ======

(ert-deftest agent-workspace-telegram-crew-live/a-raised-hand ()
  "ada's hand raised: its live message says what it asks; the hand's own
message, with its buttons, comes as before."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (agent-workspace-telegram-test-crew-live--post "ada")))
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm test")
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'state)
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-prefix-p "✋ wants to run npm test" (plist-get params :text)))
                                                (agent-workspace-telegram-test-crew-live--edits post)))
                           "the hand in the live message")
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :text) "ada (builder) wants to run npm test"))
                                                (agent-workspace-telegram-test-crew-live--answers "ada")))
                           "the hand's own message"))))

(ert-deftest agent-workspace-telegram-crew-live/stopped-the-live-message-gone ()
  "Cancelled, or an error: said as before, the live message deleted."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (agent-workspace-telegram-test-crew-live--post "ada")))
      (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "Started.")
      (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "cancelled")
      (agent-workspace-telegram-test-wait (lambda () (member "Started.\n\nCancelled." (mapcar (lambda (p) (plist-get p :text)) (agent-workspace-telegram-test-crew-live--answers "ada"))))
                           "cancelled said")
      (should (agent-workspace-telegram-test-crew-live--deleted-p post)))
    (agent-workspace-telegram-test-session-fire ken-session 'input-submitted :prompt "go")
    (let ((post (agent-workspace-telegram-test-crew-live--post "ken")))
      (agent-workspace-telegram-test-session-fire ken-session 'error :message "rate limited")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--answers "ken")) "the error said")
      (should (equal (plist-get (car (agent-workspace-telegram-test-crew-live--answers "ken")) :text) "Stopped on an error: rate limited"))
      (should (agent-workspace-telegram-test-crew-live--deleted-p post)))))

;; ====== ITS STOP BUTTON ======

(ert-deftest agent-workspace-telegram-crew-live/its-stop-button-while-the-turn-runs ()
  "The live message has a Stop button (its agent's card's: card:stop:NAME)
as it's posted, and after each edit; its last edit, saying why the turn
ended, has none."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (agent-workspace-telegram-test-crew-live--post "ada")))
      (should (equal (agent-workspace-telegram-test-crew-live--buttons post) '(("⏹ Stop" . "card:stop:ada"))))
      (agent-workspace-telegram-test-crew-live--posted ada-session)
      (agent-workspace-telegram-test-crew-live--set "ada" :where '("a.el" . 1))
      (let ((edit (agent-workspace-telegram-test-wait (lambda () (car (agent-workspace-telegram-test-crew-live--edits post))) "an edit")))
        (should (string-suffix-p "📍 a.el:1" (plist-get edit :text)))
        (should (equal (agent-workspace-telegram-test-crew-live--buttons edit) '(("⏹ Stop" . "card:stop:ada")))))
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'closed)
      (let ((last (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (string-prefix-p "⏹ Its crew closed" (plist-get params :text)))
                                                            (agent-workspace-telegram-test-crew-live--edits post)))
                                       "its last edit")))
        (should-not (plist-get last :reply_markup))))))

(ert-deftest agent-workspace-telegram-crew-live/its-stop-button-pressed ()
  "Stop pressed on ada's live message while it works: its turn stopped,
its context kept, said in its topic and in the room, nothing asked
first. Pressed again once the turn is over: nothing stopped, said."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (let* ((post (agent-workspace-telegram-test-crew-live--post "ada"))
           (press (lambda ()
                    (agent-workspace-telegram-test-bot-press (cdar (agent-workspace-telegram-test-crew-live--buttons post)) (plist-get post :message_id)
                                              :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-thread "ada"))))
           (said (lambda (text)
                   (agent-workspace-telegram-test-wait (lambda () (member text (mapcar (lambda (params) (plist-get params :text))
                                                                        (agent-workspace-telegram-test-crew-live--answers "ada"))))
                                        text))))
      (agent-workspace-telegram-test-crew-live--posted ada-session)
      (funcall press)
      (funcall said "Stopped ada's turn: its context is kept.")
      (should (equal (seq-filter (lambda (done) (eq (car done) 'interrupt)) agent-workspace-telegram-test-crew-done)
                     '((interrupt "ada"))))
      (should (member '(room :kind you :to "ada" :text "turn stopped  (from Telegram)") agent-workspace-telegram-test-crew-done))
      ;; Its turn ends, cancelled: deleted, said as before.
      (agent-workspace-telegram-test-crew-live--set "ada" :state 'done)
      (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "cancelled")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--deleted-p post)) "the live message deleted")
      ;; Pressed again (a copy of it, the button still shown): said.
      (funcall press)
      (funcall said "ada isn't working: nothing to stop.")
      (should (= (seq-count (lambda (done) (eq (car done) 'interrupt)) agent-workspace-telegram-test-crew-done) 1)))))

;; ====== DELETED, QUEUED, BY ITSELF ======

(ert-deftest agent-workspace-telegram-crew-live/deleted-in-telegram-left-alone ()
  "You delete it: its next edit not found, it's no longer edited, never
posted again, not deleted at the end; the answer comes."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (agent-workspace-telegram-test-crew-live--post "ada")))
      (push (cons agent-workspace-telegram-test-crew-live--group (plist-get post :message_id)) agent-workspace-telegram-test-bot-deleted)
      (agent-workspace-telegram-test-crew-live--set "ada" :where '("a.el" . 1))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--edits post)) "its edit tried")
      (agent-workspace-telegram-test-crew-live--set "ada" :where '("b.el" . 2))
      (agent-workspace-telegram-test-settle 0.6)
      (should (= (length (agent-workspace-telegram-test-crew-live--edits post)) 1))
      (should (= (length (agent-workspace-telegram-test-crew-live--posts "ada")) 1))
      (agent-workspace-telegram-test-crew-live--end ada-session "Done.")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--answers "ada")) "the answer")
      (should-not (agent-workspace-telegram-test-crew-live--deleted-p post)))))

(ert-deftest agent-workspace-telegram-crew-live/a-queued-prompt-its-own-when-its-turn-starts ()
  "At Emacs, ada at work on a turn not yours: your prompt queued (a 👀), no
live message; its turn starts: its live message, a reply to it."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "next issue")
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (let ((yours (agent-workspace-telegram-test-crew-live--write "ada" "and the docs")))
      (should (member '(room :kind you :to "ada" :text "and the docs  (from Telegram; queued for ada: busy)")
                      agent-workspace-telegram-test-crew-done))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "setMessageReaction")) "a 👀")
      (agent-workspace-telegram-test-settle 0.4)
      (should-not (agent-workspace-telegram-test-crew-live--posts "ada"))
      (agent-workspace-telegram-test-crew-live--end ada-session "Not for Telegram.")
      (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "[Telegram] and the docs")
      (should (equal (plist-get (plist-get (agent-workspace-telegram-test-crew-live--post "ada") :reply_parameters) :message_id) yours)))))

(ert-deftest agent-workspace-telegram-crew-live/a-turn-it-starts-by-itself ()
  "Away: ada woken by its background work (no prompt, working): its live
message, deleted as its answer comes."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'waiting)
    (agent-workspace-telegram-test-settle 0.1)
    (should-not (agent-workspace-telegram-test-crew-live--posts "ada"))
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (let ((post (agent-workspace-telegram-test-crew-live--post "ada")))
      (agent-workspace-telegram-test-crew-live--end ada-session "The suite passed.")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--answers "ada")) "the answer")
      (should (agent-workspace-telegram-test-crew-live--deleted-p post)))))

(defun agent-workspace-telegram-test-crew-live--rest (name session text &optional waits)
  "Agent NAME's turn in SESSION says TEXT and ends, as agent-workspace has
it: done, then (WAITS) waiting on its background work, found after."
  (agent-workspace-telegram-test-session-fire session 'agent-message-chunk :text-chunk text)
  (agent-workspace-telegram-test-crew-live--set name :state 'done)
  (agent-workspace-telegram-test-session-fire session 'turn-complete :stop-reason "end_turn")
  (when waits
    (agent-workspace-telegram-test-crew-live--set name :state 'waiting)))

(defun agent-workspace-telegram-test-crew-live--by-itself (name session)
  "Agent NAME woken by its background work (no prompt): working, a tool
call, then a moment (its live message's)."
  (agent-workspace-telegram-test-crew-live--set name :state 'working)
  (agent-workspace-telegram-test-session-fire session 'tool-call-update
                               :tool-call '((:kind . "execute") (:description . "Read the suite's log")))
  (agent-workspace-telegram-test-settle 0.4))

(ert-deftest agent-workspace-telegram-crew-live/your-turn-carried-on-by-its-background-work ()
  "At Emacs, your prompt in ada's topic, its turn ending with ada waiting
on its background work: the turn ada starts by itself when that work
ends is yours from Telegram too (its hands there), its live message and
its answer replies to your message. Again while it waits again; a turn
ending at rest ends it."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-presence-set 'here)
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (yours (agent-workspace-telegram-test-crew-live--write "ada" "run the whole suite")))
      (agent-workspace-telegram-test-crew-live--post "ada")
      (agent-workspace-telegram-test-crew-live--rest "ada" ada-session "It runs in the background: I'll pick it up when it finishes." t)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--answers "ada")) "the first answer")
      (should-not (agent-workspace-telegram-crew-from-telegram-p ada))
      (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
      (agent-workspace-telegram-test-session-fire ada-session 'tool-call-update
                                   :tool-call '((:kind . "execute") (:description . "Read the suite's log")))
      (should (agent-workspace-telegram-crew-from-telegram-p ada))
      (let ((post (agent-workspace-telegram-test-wait (lambda () (cadr (agent-workspace-telegram-test-crew-live--posts "ada"))) "its live message")))
        (should (equal (plist-get (plist-get post :reply_parameters) :message_id) yours))
        (agent-workspace-telegram-test-crew-live--rest "ada" ada-session "3 failed: rerunning them in the background." t)
        (agent-workspace-telegram-test-wait (lambda () (cadr (agent-workspace-telegram-test-crew-live--answers "ada"))) "the second answer")
        (should (agent-workspace-telegram-test-crew-live--deleted-p post)))
      (agent-workspace-telegram-test-crew-live--by-itself "ada" ada-session)
      (should (= (length (agent-workspace-telegram-test-crew-live--posts "ada")) 3))
      (agent-workspace-telegram-test-crew-live--rest "ada" ada-session "The suite passed.")
      (agent-workspace-telegram-test-wait (lambda () (nth 2 (agent-workspace-telegram-test-crew-live--answers "ada"))) "the third answer")
      (let ((answers (agent-workspace-telegram-test-crew-live--answers "ada")))
        (should (equal (mapcar (lambda (params) (plist-get params :text)) answers)
                       '("It runs in the background: I'll pick it up when it finishes."
                         "3 failed: rerunning them in the background." "The suite passed.")))
        (should (seq-every-p (lambda (params) (equal (plist-get (plist-get params :reply_parameters) :message_id) yours))
                             answers)))
      ;; Ended at rest: the turn it starts by itself next isn't yours.
      (agent-workspace-telegram-test-crew-live--by-itself "ada" ada-session)
      (should-not (agent-workspace-telegram-crew-from-telegram-p ada))
      (agent-workspace-telegram-test-crew-live--rest "ada" ada-session "Not for Telegram.")
      (agent-workspace-telegram-test-settle 0.2)
      (should (= (length (agent-workspace-telegram-test-crew-live--answers "ada")) 3))
      (should (= (length (agent-workspace-telegram-test-crew-live--posts "ada")) 3)))))

(ert-deftest agent-workspace-telegram-crew-live/your-prompt-from-emacs-ends-it ()
  "At Emacs, your prompt from Telegram leaving ada waiting on its
background work, then a prompt from Emacs: the turn ada starts by itself
after isn't yours from Telegram."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-crew-live--write "ada" "run the whole suite")
    (agent-workspace-telegram-test-crew-live--post "ada")
    (agent-workspace-telegram-test-crew-live--rest "ada" ada-session "I'll pick it up when it finishes." t)
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-live--answers "ada")) "the answer")
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "meanwhile, the docs")
    (agent-workspace-telegram-test-crew-live--rest "ada" ada-session "Docs done; the suite still runs." t)
    (agent-workspace-telegram-test-crew-live--by-itself "ada" ada-session)
    (should-not (agent-workspace-telegram-crew-from-telegram-p (agent-workspace-telegram-test-crew-agent "ada")))
    (agent-workspace-telegram-test-crew-live--rest "ada" ada-session "The suite passed.")
    (agent-workspace-telegram-test-settle 0.2)
    (should (= (length (agent-workspace-telegram-test-crew-live--answers "ada")) 1))
    (should (= (length (agent-workspace-telegram-test-crew-live--posts "ada")) 1))))

(ert-deftest agent-workspace-telegram-crew-live/you-away-mid-turn ()
  "At Emacs, ada at work: none; you away: its live message then."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "next issue")
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-settle 0.2)
    (should-not (agent-workspace-telegram-test-crew-live--posts "ada"))
    (let ((agent-workspace-telegram-test-presence-change-functions (list #'agent-workspace-telegram-crew-live--presence-h)))
      (agent-workspace-telegram-test-presence-set 'away))
    (agent-workspace-telegram-test-crew-live--post "ada")
    (should-not (agent-workspace-telegram-test-crew-live--posts "ken"))))

;; ====== ITS END ======

(ert-deftest agent-workspace-telegram-crew-live/its-crew-closed-its-session-ended ()
  "The crew closing mid-turn: it says so, no longer edited; a session
ended (its buffer killed): the same."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-crew-live--set "ken" :state 'working)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (agent-workspace-telegram-test-session-fire ken-session 'input-submitted :prompt "go")
    (let ((ada (agent-workspace-telegram-test-crew-live--post "ada"))
          (ken (agent-workspace-telegram-test-crew-live--post "ken")))
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'closed)
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-prefix-p "⏹ Its crew closed in Emacs at " (plist-get params :text)))
                                                (agent-workspace-telegram-test-crew-live--edits ada)))
                           "ada's said")
      (agent-workspace-telegram-test-session-fire ken-session 'clean-up)
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-prefix-p "⏹ Its session ended at " (plist-get params :text)))
                                                (agent-workspace-telegram-test-crew-live--edits ken)))
                           "ken's said")
      (agent-workspace-telegram-test-crew-live--set "ada" :where '("a.el" . 1))
      (agent-workspace-telegram-test-settle 0.5)
      (should (= (length (agent-workspace-telegram-test-crew-live--edits ada)) 1))
      (should-not (agent-workspace-telegram-test-crew-live--deleted-p ada)))))

(ert-deftest agent-workspace-telegram-crew-live/emacs-quitting ()
  "Emacs quitting mid-turn: its live message says Emacs closed, before
the crews close; not edited after."
  (agent-workspace-telegram-test-crew-live
    (agent-workspace-telegram-test-crew-live--set "ada" :state 'working)
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (agent-workspace-telegram-test-crew-live--post "ada")))
      (agent-workspace-telegram-test-crew-live--posted ada-session)
      (agent-workspace-telegram-crew-live--quit-h)
      (let ((edit (car (last (agent-workspace-telegram-test-crew-live--edits post)))))
        (should (string-match-p "\\`⏹ Emacs closed at [0-9:]+\n\n⚙️ working" (plist-get edit :text)))
        ;; Its Stop button gone: nothing to stop once Emacs closed.
        (should-not (plist-get edit :reply_markup)))
      ;; Forgotten: the crews closing then (agent-workspace's own
      ;; quitting, after it) edit nothing.
      (let ((edits (length (agent-workspace-telegram-test-crew-live--edits post))))
        (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'closed)
        (agent-workspace-telegram-test-settle 0.3)
        (should (= (length (agent-workspace-telegram-test-crew-live--edits post)) edits))))
    ;; Before a hook of the default depth (agent-workspace's, closing the
    ;; crews), added after it or not.
    (let ((probe (lambda () nil)))
      (add-hook 'kill-emacs-hook probe)
      (unwind-protect
          (should (< (seq-position kill-emacs-hook #'agent-workspace-telegram-crew-live--quit-h)
                     (seq-position kill-emacs-hook probe)))
        (remove-hook 'kill-emacs-hook probe)))))

;;; agent-workspace-telegram-crew-live-tests.el ends here
