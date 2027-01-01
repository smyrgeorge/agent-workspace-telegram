;;; agent-workspace-telegram-crew-coordinator-tests.el --- Tests for Agent workspace Telegram: crew-coordinator  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-coordinator.el, on the stand-in Telegram and
;; crew (the test helper), its group linked, its Requests topic on, Agent
;; workspace's questions stood in for: one opening while you're away sent with a
;; button for each answer, as you go away if it's still open, not while you're
;; here or quiet; a press answers it, once; answered in Emacs, or closed by
;; itself, its buttons gone, saying why; pressed late, nothing answered.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defvar agent-workspace-question-functions)

(defconst agent-workspace-telegram-test-coordinator--group (plist-get agent-workspace-telegram-test-group :id))

(defconst agent-workspace-telegram-test-coordinator--head
  "🧭 **The coordinator** · about 🔵 ada\n📋 proj-7 Fix the parser's last token\n\n❓ ada holds proj-7. What now?"
  "The question's message, above its answers.")

(defvar agent-workspace-telegram-test-coordinator-questions nil "The open questions, the oldest first.")
(defvar agent-workspace-telegram-test-coordinator-answered nil "The answers given, the latest first: (ID LABEL).")
(defvar agent-workspace-telegram-test-coordinator-later nil
  "Non-nil: an answer is carried out later, its end function kept here.")

(defun agent-workspace-telegram-test-coordinator--open (id &rest more)
  "A question ID of the crew's opened, about ada and proj-7, the hook told.
MORE: what it has instead."
  (let ((question (append more
                          (list :id id :project "/proj/" :issue "proj-7" :agent "ada"
                                :text "ada holds proj-7. What now?"
                                :answers (list (list :label "done: on to review, for the reviewers" :help "As if ada had")
                                               (list :label "Give it back" :help "In its queue again")
                                               (list :label "Leave it"))
                                :answering nil :answered nil))))
    (setq agent-workspace-telegram-test-coordinator-questions
          (append agent-workspace-telegram-test-coordinator-questions (list question)))
    (run-hook-with-args 'agent-workspace-question-functions question 'opened)
    question))

(defun agent-workspace-telegram-test-coordinator--close (question &optional label)
  "QUESTION closed, LABEL its answer, the hook told."
  (when (memq question agent-workspace-telegram-test-coordinator-questions)
    (setq agent-workspace-telegram-test-coordinator-questions
          (remq question agent-workspace-telegram-test-coordinator-questions))
    (plist-put question :answered (or label (plist-get question :answering)))
    (run-hook-with-args 'agent-workspace-question-functions question 'closed)))

(defun agent-workspace-telegram-test-coordinator--find (id)
  "The open question ID."
  (seq-find (lambda (question) (equal (plist-get question :id) id)) agent-workspace-telegram-test-coordinator-questions))

(defun agent-workspace-telegram-test-coordinator--answer (id label &optional then)
  "Question ID answered with LABEL, THEN called, as Agent workspace does."
  (let ((question (or (agent-workspace-telegram-test-coordinator--find id)
                      (user-error "That question is closed: nothing answered"))))
    (when (plist-get question :answering)
      (user-error "The question is being answered: %s" (plist-get question :answering)))
    (plist-put question :answering label)
    (push (list id label) agent-workspace-telegram-test-coordinator-answered)
    (let ((end (lambda (why)
                 (if why
                     (plist-put question :answering nil)
                   (agent-workspace-telegram-test-coordinator--close question label))
                 (when then (funcall then why)))))
      (if agent-workspace-telegram-test-coordinator-later
          (setq agent-workspace-telegram-test-coordinator-later end)
        (funcall end nil)))))

(defmacro agent-workspace-telegram-test-coordinator (&rest body)
  "BODY with the stand-in crew linked, its Requests topic on, ada's issue
proj-7, you away, its questions stood in for; answered ones kept."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-crew-requests t)
           (agent-workspace-telegram-crew-requests-answered-shown nil)
           (agent-workspace-telegram-test-coordinator-questions nil)
           (agent-workspace-telegram-test-coordinator-answered nil)
           (agent-workspace-telegram-test-coordinator-later nil))
       (cl-letf (((symbol-function 'agent-workspace-questions)
                  (lambda (_project) agent-workspace-telegram-test-coordinator-questions))
                 ((symbol-function 'agent-workspace-question) #'agent-workspace-telegram-test-coordinator--find)
                 ((symbol-function 'agent-workspace-question-answer)
                  #'agent-workspace-telegram-test-coordinator--answer))
         (plist-put (agent-workspace-telegram-test-crew-agent "ada") :issue "proj-7")
         (plist-put (agent-workspace-telegram-test-crew-agent "ada") :issue-title "Fix the parser's last token")
         (agent-workspace-telegram-test-crew-link)
         (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-coordinator--thread "the Requests topic")
         (agent-workspace-telegram-test-presence-set 'away)
         (unwind-protect (progn ,@body)
           (agent-workspace-telegram-test-presence-set 'here)
           (agent-workspace-telegram-crew-coordinator--forget))))))

(defun agent-workspace-telegram-test-coordinator--thread ()
  "The crew's Requests topic."
  (plist-get (agent-workspace-telegram-group-listing "/proj/" :requests) :thread))

(defun agent-workspace-telegram-test-coordinator--messages ()
  "The questions sent to the group, the oldest first: their params."
  (seq-filter (lambda (params) (string-search "The coordinator" (or (plist-get params :text) "")))
              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-coordinator--group)))

(defun agent-workspace-telegram-test-coordinator--message ()
  "The question sent, waited for until the bot knows its id: its params."
  (prog1 (agent-workspace-telegram-test-wait
          (lambda () (car (last (agent-workspace-telegram-test-coordinator--messages)))) "the question")
    (agent-workspace-telegram-test-settle)))

(defun agent-workspace-telegram-test-coordinator--press (params label)
  "The button LABEL of the message PARAMS sent pressed: its popup's text."
  (let ((button (seq-find (lambda (button) (equal (plist-get button :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id)
                                             :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-settle 0.1)
    (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery"))) :text)))

(defun agent-workspace-telegram-test-coordinator--edits (params)
  "The edits of the message PARAMS sent, the oldest first."
  (seq-filter (lambda (edit) (equal (plist-get edit :message_id) (plist-get params :message_id)))
              (agent-workspace-telegram-test-bot-calls-of "editMessageText")))

(defun agent-workspace-telegram-test-coordinator--says (params outcome)
  "The message PARAMS sent now ends with OUTCOME, its buttons gone, edited once."
  (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-coordinator--edits params)) "edited")
  (let ((edits (agent-workspace-telegram-test-coordinator--edits params)))
    (should (= (length edits) 1))
    (should (equal (plist-get (car edits) :text)
                   (agent-workspace-telegram-bot-html
                    (concat agent-workspace-telegram-test-coordinator--head "\n\n" outcome))))
    (should-not (plist-get (car edits) :reply_markup))))

(ert-deftest agent-workspace-telegram-crew-coordinator/asked-and-answered-there ()
  "A question opening while you're away: in the Requests topic, though ada
has a topic of its own; who asks, about whom, the issue, what each answer does,
a button each.  Pressed: answered once, the message says so."
  (agent-workspace-telegram-test-coordinator
    (agent-workspace-telegram-test-coordinator--open "q1")
    (let ((message (agent-workspace-telegram-test-coordinator--message)))
      (should (equal (plist-get message :message_thread_id) (agent-workspace-telegram-test-coordinator--thread)))
      (should (equal (plist-get message :text)
                     (agent-workspace-telegram-bot-html
                      (concat agent-workspace-telegram-test-coordinator--head
                              "\n\n• **done: on to review, for the r…**: done: on to review, for the reviewers (As if ada had)"
                              "\n• **Give it back**: In its queue again"))))
      (should (equal (agent-workspace-telegram-test-fits-a-phone (plist-get message :reply_markup))
                     '(("done: on to review, for the r…") ("Give it back") ("Leave it"))))
      (should (equal (agent-workspace-telegram-test-coordinator--press message "done: on to review, for the r…")
                     "Answered: done: on to review, for the reviewers"))
      (agent-workspace-telegram-test-coordinator--says
       message "✓ done: on to review, for the reviewers · you, from Telegram")
      (should (string-search "closed" (agent-workspace-telegram-test-coordinator--press message "Leave it")))
      (should (equal agent-workspace-telegram-test-coordinator-answered
                     '(("q1" "done: on to review, for the reviewers"))))
      (should-not (agent-workspace-telegram-bot-waiting)))))

(ert-deftest agent-workspace-telegram-crew-coordinator/only-while-you-are-away ()
  "Opened while you're here, or quiet: not sent.  Sent as you go away, once;
one closed before isn't."
  (agent-workspace-telegram-test-coordinator
    (agent-workspace-telegram-test-presence-set 'here)
    (let ((closed (agent-workspace-telegram-test-coordinator--open "q0")))
      (agent-workspace-telegram-test-coordinator--open "q1")
      (agent-workspace-telegram-test-coordinator--close closed "Leave it"))
    (agent-workspace-telegram-test-presence-set 'quiet)
    (agent-workspace-telegram-test-coordinator--open "q2")
    (agent-workspace-telegram-test-settle 0.1)
    (should-not (agent-workspace-telegram-test-coordinator--messages))
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-wait
     (lambda () (= (length (agent-workspace-telegram-test-coordinator--messages)) 2)) "both sent")
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-settle 0.1)
    (should (= (length (agent-workspace-telegram-test-coordinator--messages)) 2))))

(ert-deftest agent-workspace-telegram-crew-coordinator/answered-in-emacs ()
  "Answered in Emacs: its message says with what, its buttons gone; a press
on one left there answers nothing, and says it's closed."
  (agent-workspace-telegram-test-coordinator
    (let ((question (agent-workspace-telegram-test-coordinator--open "q1"))
          (message (agent-workspace-telegram-test-coordinator--message)))
      (agent-workspace-telegram-test-coordinator--close question "Give it back")
      (agent-workspace-telegram-test-coordinator--says message "✓ Give it back · you, in Emacs")
      (should (string-search "closed" (agent-workspace-telegram-test-coordinator--press message "Leave it")))
      (should-not agent-workspace-telegram-test-coordinator-answered))))

(ert-deftest agent-workspace-telegram-crew-coordinator/closed-by-itself ()
  "Closed by itself: its message says the issue moved on, or its agent left."
  (agent-workspace-telegram-test-coordinator
    (let ((question (agent-workspace-telegram-test-coordinator--open "q1"))
          (message (agent-workspace-telegram-test-coordinator--message)))
      (agent-workspace-telegram-test-coordinator--close question)
      (agent-workspace-telegram-test-coordinator--says message "— no longer asked: proj-7 moved on"))
    (let ((question (agent-workspace-telegram-test-coordinator--open "q2"))
          (message (agent-workspace-telegram-test-coordinator--message)))
      (setq agent-workspace-telegram-test-crew-agents
            (remq (agent-workspace-telegram-test-crew-agent "ada") agent-workspace-telegram-test-crew-agents))
      (agent-workspace-telegram-test-coordinator--close question)
      (agent-workspace-telegram-test-coordinator--says message "— no longer asked: ada left the crew"))))

(ert-deftest agent-workspace-telegram-crew-coordinator/closed-before-telegram-had-it ()
  "Closed while Telegram is out of reach: not sent once it's back."
  (agent-workspace-telegram-test-coordinator
    (let ((agent-workspace-telegram-bot-retries '(0.1)))
      (push (cons "sendMessage" 'network-error) agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-test-coordinator--close (agent-workspace-telegram-test-coordinator--open "q1"))
      (agent-workspace-telegram-test-settle 0.4)
      (should-not (agent-workspace-telegram-test-coordinator--messages)))))

(ert-deftest agent-workspace-telegram-crew-coordinator/an-answer-that-takes-a-while ()
  "An answer carried out later: the popup says it's being done, another press
answers nothing.  Failed: said under the question, its buttons left; pressed
again, done, its message says so."
  (agent-workspace-telegram-test-coordinator
    (agent-workspace-telegram-test-coordinator--open "q1")
    (let ((message (agent-workspace-telegram-test-coordinator--message)))
      (setq agent-workspace-telegram-test-coordinator-later t)
      (should (equal (agent-workspace-telegram-test-coordinator--press message "Give it back") "Being done: Give it back"))
      (should (equal (agent-workspace-telegram-test-coordinator--press message "Leave it")
                     "Not answered: The question is being answered: Give it back"))
      (funcall agent-workspace-telegram-test-coordinator-later "bd is locked")
      (let ((said (agent-workspace-telegram-test-wait
                   (lambda () (seq-find (lambda (params) (equal (plist-get params :text) "\"Give it back\" not done: bd is locked"))
                                        agent-workspace-telegram-test-bot-sent))
                   "why it failed")))
        (should (equal (plist-get said :message_thread_id) (agent-workspace-telegram-test-coordinator--thread))))
      (should-not (agent-workspace-telegram-test-coordinator--edits message))
      (setq agent-workspace-telegram-test-coordinator-later t)
      (agent-workspace-telegram-test-coordinator--press message "Give it back")
      (agent-workspace-telegram-test-coordinator--press message "Leave it")
      (funcall agent-workspace-telegram-test-coordinator-later nil)
      (agent-workspace-telegram-test-coordinator--says message "✓ Give it back · you, from Telegram")
      (should (equal agent-workspace-telegram-test-coordinator-answered '(("q1" "Give it back") ("q1" "Give it back")))))))

(ert-deftest agent-workspace-telegram-crew-coordinator/pressed-its-closing-not-told ()
  "A question gone without the hook told (its mode off meanwhile), pressed:
nothing answered, said, its message settled."
  (agent-workspace-telegram-test-coordinator
    (agent-workspace-telegram-test-coordinator--open "q1")
    (let ((message (agent-workspace-telegram-test-coordinator--message)))
      (setq agent-workspace-telegram-test-coordinator-questions nil)
      (should (string-search "closed" (agent-workspace-telegram-test-coordinator--press message "Leave it")))
      (agent-workspace-telegram-test-coordinator--says message "— no longer asked")
      (should-not agent-workspace-telegram-test-coordinator-answered))))

(ert-deftest agent-workspace-telegram-crew-coordinator/off-in-general ()
  "No Requests topic: in General; answered, said, and never deleted."
  (agent-workspace-telegram-test-coordinator
    (setq agent-workspace-telegram-crew-requests nil)
    (let ((agent-workspace-telegram-crew-requests-answered-shown 0.1))
      (agent-workspace-telegram-test-coordinator--open "q1")
      (let ((message (agent-workspace-telegram-test-coordinator--message)))
        (should-not (plist-get message :message_thread_id))
        (agent-workspace-telegram-test-coordinator--press message "Leave it")
        (agent-workspace-telegram-test-coordinator--says message "✓ Leave it · you, from Telegram")
        (agent-workspace-telegram-test-settle 0.3)
        (should-not (agent-workspace-telegram-test-bot-calls-of "deleteMessage"))))))

(ert-deftest agent-workspace-telegram-crew-coordinator/about-no-agent-its-crew-closing ()
  "A question about no agent nor issue; its crew closing, it says so.  Still
open with the crew back: sent again as you go away."
  (agent-workspace-telegram-test-coordinator
    (agent-workspace-telegram-test-coordinator--open "q1" :agent nil :issue nil :text "Go on?")
    (let ((message (agent-workspace-telegram-test-coordinator--message)))
      (should (string-prefix-p (agent-workspace-telegram-bot-html "🧭 **The coordinator**\n\n❓ Go on?")
                               (plist-get message :text)))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-coordinator--edits message)) "edited")
      (should (string-suffix-p "— no longer asked: its crew closed in Emacs"
                               (plist-get (car (agent-workspace-telegram-test-coordinator--edits message)) :text)))
      (agent-workspace-telegram-test-presence-set 'here)
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-test-wait
       (lambda () (= (length (agent-workspace-telegram-test-coordinator--messages)) 2)) "sent again"))))

(ert-deftest agent-workspace-telegram-crew-coordinator/a-reply-says-how ()
  "Your words in reply to a question: said that its buttons answer it."
  (agent-workspace-telegram-test-coordinator
    (agent-workspace-telegram-test-coordinator--open "q1")
    (let ((message (agent-workspace-telegram-test-coordinator--message)))
      (agent-workspace-telegram-test-bot-message
       "leave it" :chat agent-workspace-telegram-test-group :reply-to (plist-get message :message_id)
       :thread (agent-workspace-telegram-test-coordinator--thread))
      (agent-workspace-telegram-test-wait
       (lambda () (seq-find (lambda (params) (string-search "answered with its buttons" (or (plist-get params :text) "")))
                            agent-workspace-telegram-test-bot-sent))
       "said how")
      (should-not agent-workspace-telegram-test-coordinator-answered))))

(ert-deftest agent-workspace-telegram-crew-coordinator/an-agent-workspace-without-questions ()
  "An Agent workspace without questions: you going away sends raised hands
as before, no question, and nothing fails."
  (agent-workspace-telegram-test-coordinator
    ;; One open, its hook not told: only `agent-workspace-questions' has it.
    (let ((agent-workspace-question-functions nil))
      (agent-workspace-telegram-test-coordinator--open "q1"))
    (cl-letf (((symbol-function 'agent-workspace-questions) nil))
      (agent-workspace-telegram-test-presence-set 'here)
      (agent-workspace-telegram-crew-coordinator--presence-h 'here 'away)
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-test-wait
       (lambda () (seq-find (lambda (params) (string-search "npm install" (or (plist-get params :text) "")))
                            agent-workspace-telegram-test-bot-sent))
       "ada's hand")
      (should-not (agent-workspace-telegram-test-coordinator--messages)))))

(provide 'agent-workspace-telegram-crew-coordinator-tests)

;;; agent-workspace-telegram-crew-coordinator-tests.el ends here
