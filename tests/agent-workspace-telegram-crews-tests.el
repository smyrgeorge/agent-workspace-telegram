;;; agent-workspace-telegram-crews-tests.el --- Tests for Agent workspace Telegram: crews  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crews.el, on the stand-in Telegram and crew (the
;; test helper), its group linked, you away: a crew's agent raising its hand
;; reaches its topic with its options, a press answering it (with its key:
;; changed meanwhile, said); a question in its session: its options too, your
;; own words asked for if it takes them; "Go to it" alone: in Emacs; lowered in
;; Emacs first: said; here (a turn not from Telegram), or the crew not linked:
;; nothing; raised here or in quiet, still up as you go away: sent then, once.
;; Several questions: each its own message, its options as buttons,
;; picks kept (✓), your words a reply to one, all sent with Submit (one left:
;; said, nothing sent), or none with Decline; answered in Emacs first: each says
;; so.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defvar agent-workspace-telegram-bot-retries)
(declare-function agent-workspace-hand-keys "agent-workspace-core")

(defconst agent-workspace-telegram-test-crews--group (plist-get agent-workspace-telegram-test-group :id))

(defmacro agent-workspace-telegram-test-crews (&rest body)
  "BODY with the stand-in crew linked, you away."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil))
       (agent-workspace-telegram-test-crew-link)
       (agent-workspace-telegram-test-presence-set 'away)
       (unwind-protect (progn ,@body)
         (agent-workspace-telegram-test-presence-set 'here)
         (clrhash agent-workspace-telegram--hands)))))

(defun agent-workspace-telegram-test-crews--hand (name)
  "The hand sent to agent NAME's topic: its params, waited for."
  (let ((hand (lambda ()
                (seq-find (lambda (params) (string-match-p " \\(wants\\|asks:\\) " (plist-get params :text)))
                          (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crews--group (agent-workspace-telegram-test-crew-thread name))))))
    (agent-workspace-telegram-test-wait hand "the hand")))

(defun agent-workspace-telegram-test-crews--buttons (params)
  (mapcar (lambda (b) (plist-get b :text)) (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun agent-workspace-telegram-test-crews--press (params label)
  (let ((button (seq-find (lambda (b) (equal (plist-get b :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-settle 0.1)))

(defun agent-workspace-telegram-test-crews--edited ()
  "The text of the last edit the bot made."
  (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageText"))) :text))

(ert-deftest agent-workspace-telegram-crews/a-hand-answered-from-telegram ()
  "In its topic, its options (not Go to it) as buttons; a press answers it,
with its key; the message settled."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((hand (agent-workspace-telegram-test-crews--hand "ada")))
      (should (equal (plist-get hand :text) "ada (builder) wants to run npm install"))
      (should (equal (mapcar (lambda (b) (plist-get b :text))
                             (car (plist-get (plist-get hand :reply_markup) :inline_keyboard)))
                     '("Allow" "Reject")))
      (agent-workspace-telegram-test-crews--press hand "Allow"))
    (should (member '(answer "ada" "Allow") agent-workspace-telegram-test-crew-done))
    (agent-workspace-telegram-test-wait (lambda () (string-search "✓ Allow" (or (agent-workspace-telegram-test-crews--edited) ""))) "settled")))

(defconst agent-workspace-telegram-test-crews--permission
  '("Yes (y)" "No (C-c C-c)" "Yes, and don't ask again for git log commands (!)")
  "Claude Code's permission options, as agent-shell's buttons say them.")

(ert-deftest agent-workspace-telegram-crews/a-hand-s-long-options-fit-a-phone ()
  "Claude Code's permission options: as many a row as a phone shows uncut,
here one a row; the one too long for a row of its own cut there, whole in
the message above them. A press on it answers it with its whole label."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run git log" :options agent-workspace-telegram-test-crews--permission)
    (let ((hand (agent-workspace-telegram-test-crews--hand "ada")))
      (should (equal (agent-workspace-telegram-test-fits-a-phone (plist-get hand :reply_markup))
                     '(("Yes (y)") ("No (C-c C-c)") ("Yes, and don't ask again for…"))))
      (should (equal (plist-get hand :text)
                     (agent-workspace-telegram-bot-html
                      (concat "ada (builder) wants to run git log\n\n"
                              "• **Yes, and don't ask again for…**: Yes, and don't ask again for git log commands (!)"))))
      (agent-workspace-telegram-test-crews--press hand "Yes, and don't ask again for…"))
    (should (member '(answer "ada" "Yes, and don't ask again for git log commands (!)") agent-workspace-telegram-test-crew-done))
    (agent-workspace-telegram-test-wait (lambda () (string-search "✓ Yes, and don't ask again for git log commands (!)"
                                                   (or (agent-workspace-telegram-test-crews--edited) "")))
                         "settled")))

(ert-deftest agent-workspace-telegram-crews/a-hand-that-changed-meanwhile ()
  "Its ask changed before the press: nothing answered, said."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((hand (agent-workspace-telegram-test-crews--hand "ada")))
      (plist-put (plist-get (agent-workspace-telegram-test-crew-agent "ada") :ask) :key "req-2")
      (agent-workspace-telegram-test-crews--press hand "Allow"))
    (should-not (assq 'answer agent-workspace-telegram-test-crew-done))
    (should (equal (agent-workspace-telegram-test-crews--popup) "Not answered: ada no longer asks that: nothing answered"))
    (agent-workspace-telegram-test-wait (lambda () (string-search "not answered: ada no longer asks that" (or (agent-workspace-telegram-test-crews--edited) "")))
                         "said")))

(defun agent-workspace-telegram-test-crews--popup ()
  "The text of the last press's popup."
  (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery"))) :text))

(ert-deftest agent-workspace-telegram-crews/a-press-says-it-answered ()
  "A press that answers: its popup says so, no message sent for it."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((hand (agent-workspace-telegram-test-crews--hand "ada"))
          (sent (length agent-workspace-telegram-test-bot-sent)))
      (agent-workspace-telegram-test-crews--press hand "Allow")
      (should (equal (agent-workspace-telegram-test-crews--popup) "Answered: Allow"))
      (should (= (length agent-workspace-telegram-test-bot-sent) sent)))))

(defun agent-workspace-telegram-test-crews--asking (name text)
  "The message in agent NAME's topic saying TEXT: its params, waited for."
  (agent-workspace-telegram-test-wait
   (lambda ()
     (seq-find (lambda (params) (string-search text (plist-get params :text)))
               (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crews--group
                                                          (agent-workspace-telegram-test-crew-thread name))))
   text))

(defun agent-workspace-telegram-test-crews--last-edit (params)
  "The text the message PARAMS sent was last edited to, or nil."
  (plist-get (car (last (seq-filter (lambda (edit) (equal (plist-get edit :message_id) (plist-get params :message_id)))
                                    (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))
             :text))

(ert-deftest agent-workspace-telegram-crews/two-permissions-each-its-own ()
  "ada asks for a second permission while the first waits: a message each,
with its buttons.  A press answers its own, in either order, the other left
waiting as it was; then that one."
  (dolist (order '((0 1) (1 0)))
    (agent-workspace-telegram-test-crews
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
      (agent-workspace-telegram-test-crew-raise "ada" "req-2" "wants to run npm test")
      (let* ((keys '("req-1" "req-2"))
             (hands (list (agent-workspace-telegram-test-crews--asking "ada" "npm install")
                          (agent-workspace-telegram-test-crews--asking "ada" "npm test")))
             (first (nth (car order) hands))
             (second (nth (cadr order) hands)))
        (dolist (hand hands)
          (should (equal (agent-workspace-telegram-test-crews--buttons hand) '("Allow" "Reject"))))
        (agent-workspace-telegram-test-crews--press first "Allow")
        (should (equal (agent-workspace-telegram-test-crews--popup) "Answered: Allow"))
        (should (member (list 'answered (nth (car order) keys) "Allow") agent-workspace-telegram-test-crew-done))
        (agent-workspace-telegram-test-wait
         (lambda () (string-search "✓ Allow" (or (agent-workspace-telegram-test-crews--last-edit first) ""))) "settled")
        (should-not (agent-workspace-telegram-test-crews--last-edit second))
        (setq agent-workspace-telegram-test-crew-done nil)
        (agent-workspace-telegram-test-crews--press second "Allow")
        (should (member '(answer "ada" "Allow") agent-workspace-telegram-test-crew-done))
        (agent-workspace-telegram-test-wait
         (lambda () (string-search "✓ Allow" (or (agent-workspace-telegram-test-crews--last-edit second) ""))) "settled")))))

(ert-deftest agent-workspace-telegram-crews/two-permissions-one-answered-in-emacs ()
  "One of two permissions answered in Emacs: its message alone says so, the
other's buttons answering it still."
  (dolist (over '("req-1" "req-2"))
    (agent-workspace-telegram-test-crews
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
      (agent-workspace-telegram-test-crew-raise "ada" "req-2" "wants to run npm test")
      (let* ((one (agent-workspace-telegram-test-crews--asking "ada" "npm install"))
             (two (agent-workspace-telegram-test-crews--asking "ada" "npm test"))
             (gone (if (equal over "req-1") one two))
             (left (if (equal over "req-1") two one)))
        (agent-workspace-telegram-test-crew-over "ada" over)
        (agent-workspace-telegram-test-wait
         (lambda () (string-search "answered in Emacs" (or (agent-workspace-telegram-test-crews--last-edit gone) ""))) "said")
        (agent-workspace-telegram-test-settle 0.1)
        (should-not (agent-workspace-telegram-test-crews--last-edit left))
        (agent-workspace-telegram-test-crews--press gone "Allow")
        (should (string-search "closed" (agent-workspace-telegram-test-crews--popup)))
        (should-not (assq 'answer agent-workspace-telegram-test-crew-done))
        (agent-workspace-telegram-test-crews--press left "Allow")
        (should (equal (agent-workspace-telegram-test-crews--popup) "Answered: Allow"))))))

(ert-deftest agent-workspace-telegram-crews/two-permissions-one-rejected ()
  "One of two permissions rejected from Telegram, the other cancelled with
it: its message says why, not that it was answered in Emacs."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-crew-raise "ada" "req-2" "wants to run npm test")
    (let ((one (agent-workspace-telegram-test-crews--asking "ada" "npm install"))
          (two (agent-workspace-telegram-test-crews--asking "ada" "npm test")))
      (agent-workspace-telegram-test-crews--press one "Reject")
      (agent-workspace-telegram-test-wait
       (lambda () (string-search "✓ Reject" (or (agent-workspace-telegram-test-crews--last-edit one) ""))) "settled")
      (agent-workspace-telegram-test-wait
       (lambda () (string-search "not answered: your other answer stopped ada"
                                 (or (agent-workspace-telegram-test-crews--last-edit two) "")))
       "said"))))

(ert-deftest agent-workspace-telegram-crews/two-raised-before-you-went-away ()
  "Two permissions asked while you're at Emacs: both sent as you go away,
once each."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-crew-raise "ada" "req-2" "wants to run npm test")
    (agent-workspace-telegram-test-settle 0.1)
    (should-not (gethash (agent-workspace-telegram-test-crew-agent "ada") agent-workspace-telegram--hands))
    (agent-workspace-telegram-test-presence-set 'away)
    (dotimes (_ 2)
      (agent-workspace-telegram--crew-hands-presence-h 'here 'away))
    (agent-workspace-telegram-test-crews--asking "ada" "npm install")
    (agent-workspace-telegram-test-crews--asking "ada" "npm test")
    (agent-workspace-telegram-test-settle 0.1)
    (should (= (seq-count (lambda (params) (string-search "wants to run" (plist-get params :text)))
                          (agent-workspace-telegram-test-bot-sent-to
                           agent-workspace-telegram-test-crews--group (agent-workspace-telegram-test-crew-thread "ada")))
               2))))

(ert-deftest agent-workspace-telegram-crews/words-for-a-question-under-a-permission ()
  "ada asks a question, then a permission: your words answer the question,
the permission left waiting; the question gone, a reply to it says so."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Which branch?" :kind 'question :options '("Go to it") :takes-text t)
    (agent-workspace-telegram-test-crew-raise "ada" "req-2" "wants to run npm test" :kind 'permission)
    (let* ((ada (agent-workspace-telegram-test-crew-agent "ada"))
           (two (agent-workspace-telegram-test-crews--asking "ada" "npm test")))
      (should (equal (agent-workspace-telegram--hand-question-key ada) "q-1"))
      (should (equal (agent-workspace-telegram--hand-question-key ada "q-1") "q-1"))
      (should-not (agent-workspace-telegram--hand-question-key ada "req-2"))
      (agent-workspace-telegram--hand-answer-text ada "main" "q-1")
      (should (member '(answer-text "ada" "main") agent-workspace-telegram-test-crew-done))
      (should-not (agent-workspace-telegram--hand-question-key ada))
      (should (equal (agent-workspace-hand-keys ada) '("req-2")))
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-test-crews--last-edit two)))))

(ert-deftest agent-workspace-telegram-crews/an-old-hand-s-button ()
  "A closed hand's button left on the phone, another hand raised since:
pressed, its popup says it's closed, each time, its buttons removed again,
nothing answered; the new one waits still, its button answering it."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((old (agent-workspace-telegram-test-crews--hand "ada"))
          (ada (agent-workspace-telegram-test-crew-agent "ada")))
      (plist-put ada :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ada 'hand 'working)
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-crews--edited "the old one settled")
      (agent-workspace-telegram-test-crew-raise "ada" "req-2" "wants to run npm test")
      (let ((new (agent-workspace-telegram-test-wait
                  (lambda ()
                    (seq-find (lambda (params) (string-search "npm test" (plist-get params :text)))
                              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crews--group (agent-workspace-telegram-test-crew-thread "ada"))))
                  "the new one"))
            (edits (length (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))
        (agent-workspace-telegram-test-settle 0.1)
        (dotimes (n 2)
          (agent-workspace-telegram-test-crews--press old "Allow")
          (should (string-search "closed" (agent-workspace-telegram-test-crews--popup)))
          (let ((cleared (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")))
            (should (= (length cleared) (1+ n)))
            (should (equal (plist-get (car (last cleared)) :message_id) (plist-get old :message_id)))
            (should-not (plist-get (car (last cleared)) :reply_markup))))
        (should-not (assq 'answer agent-workspace-telegram-test-crew-done))
        (should (= (length (agent-workspace-telegram-test-bot-calls-of "editMessageText")) edits))
        (agent-workspace-telegram-test-crews--press new "Reject")
        (should (member '(answer "ada" "Reject") agent-workspace-telegram-test-crew-done))
        (should (equal (agent-workspace-telegram-test-crews--popup) "Answered: Reject"))
        ;; None raised now: closed all the same.
        (agent-workspace-telegram-test-crews--press old "Allow")
        (should (string-search "closed" (agent-workspace-telegram-test-crews--popup)))))))

(ert-deftest agent-workspace-telegram-crews/an-answer-that-fails-tried-again ()
  "An answer signalling an error, a user's or any other, the hand still
raised for the same: its popup says why, its message as it was; pressed
again, answered."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((hand (agent-workspace-telegram-test-crews--hand "ada")))
      (dolist (failure '((user-error "Its session isn't ready") (error "Its session isn't ready")))
        (cl-letf (((symbol-function 'agent-workspace-hand-answer)
                   (lambda (&rest _) (signal (car failure) (cdr failure)))))
          (agent-workspace-telegram-test-crews--press hand "Allow"))
        (should (equal (agent-workspace-telegram-test-crews--popup) "Not answered: Its session isn't ready"))
        (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
        (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")))
      (agent-workspace-telegram-test-crews--press hand "Allow")
      (should (member '(answer "ada" "Allow") agent-workspace-telegram-test-crew-done))
      (agent-workspace-telegram-test-wait (lambda () (string-search "✓ Allow" (or (agent-workspace-telegram-test-crews--edited) ""))) "settled"))))

(ert-deftest agent-workspace-telegram-crews/a-question-s-options-as-buttons ()
  "A question in its session (Claude Code's AskUserQuestion): its options
as buttons in its topic, your own words asked for; a press answers it."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                               :kind 'question :options '("Restore" "Rebuild") :takes-text t)
    (let ((hand (agent-workspace-telegram-test-crews--hand "ada")))
      (should (equal (plist-get hand :text) "ada (builder) asks: Restore or rebuild?\n\nOr write your own answer here."))
      (should (equal (agent-workspace-telegram-test-crews--buttons hand) '("Restore" "Rebuild")))
      (agent-workspace-telegram-test-crews--press hand "Rebuild"))
    (should (member '(answer "ada" "Rebuild") agent-workspace-telegram-test-crew-done))
    (agent-workspace-telegram-test-wait (lambda () (string-search "✓ Rebuild" (or (agent-workspace-telegram-test-crews--edited) ""))) "settled")))

(ert-deftest agent-workspace-telegram-crews/a-question-in-words-or-in-emacs ()
  "A text field alone: write your answer; several questions (Go to it
alone, no words): in Emacs; a question with no free answer: its buttons
alone."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Which branch?" :kind 'question :options '("Go to it") :takes-text t)
    (let ((hand (agent-workspace-telegram-test-crews--hand "ada")))
      (should (equal (plist-get hand :text) "ada (builder) asks: Which branch?\n\nWrite your answer here."))
      (should-not (plist-get hand :reply_markup)))
    (agent-workspace-telegram-test-crew-raise "ken" "q-2" "asks: Two things" :kind 'question :options '("Go to it"))
    (should (equal (plist-get (agent-workspace-telegram-test-crews--hand "ken") :text) "ken (reviewer) asks: Two things\n\nAnswer it in Emacs."))
    (clrhash agent-workspace-telegram--hands)
    (plist-put (agent-workspace-telegram-test-crew-agent "ken") :state 'working)
    (agent-workspace-telegram-test-crew-raise "ken" "q-3" "asks: Yes or no?" :kind 'question :options '("Yes" "No"))
    (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :text) "ken (reviewer) asks: Yes or no?"))
                                              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crews--group (agent-workspace-telegram-test-crew-thread "ken"))))
                         "its buttons alone")))

(ert-deftest agent-workspace-telegram-crews/a-question-asked-as-a-permission-in-words ()
  "A question the agent workspace says takes your words, its form without
a free answer (Qwen Code's, asked as a permission): write your answer."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Which branch?" :kind 'question :options '("Go to it") :takes-text t)
    (should (equal (plist-get (agent-workspace-telegram-test-crews--hand "ada") :text)
                   "ada (builder) asks: Which branch?\n\nWrite your answer here."))))

(ert-deftest agent-workspace-telegram-crews/lowered-in-emacs-first ()
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise "ken" "req-1" "wants to run rm -rf build")
    (agent-workspace-telegram-test-crews--hand "ken")
    (let ((ken (agent-workspace-telegram-test-crew-agent "ken")))
      (plist-put ken :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'hand 'working))
    (agent-workspace-telegram-test-wait (lambda () (string-search "answered in Emacs" (or (agent-workspace-telegram-test-crews--edited) ""))) "said")))

(ert-deftest agent-workspace-telegram-crews/only-go-to-it-in-emacs ()
  "A hand whose only option is Go to it: said, to answer in Emacs."
  (agent-workspace-telegram-test-crews
    (cl-letf (((symbol-function 'agent-workspace-hand-options) (lambda (&rest _) (list (cons "Go to it" #'ignore)))))
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants an answer")
      (let ((hand (agent-workspace-telegram-test-crews--hand "ada")))
        (should (equal (plist-get hand :text) "ada (builder) wants an answer\n\nAnswer it in Emacs."))
        (should-not (plist-get hand :reply_markup))))))

(ert-deftest agent-workspace-telegram-crews/here-or-not-linked-nothing ()
  "Here (a turn not from Telegram): nothing; away, the crew not linked:
nothing."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-groups--unlink "/proj/")
    (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
    (agent-workspace-telegram-test-settle 0.1)
    (should-not (seq-some (lambda (params) (string-search " wants " (plist-get params :text))) agent-workspace-telegram-test-bot-sent))))

(ert-deftest agent-workspace-telegram-crews/your-presence-as-its-function-says ()
  "Your presence read through `agent-workspace-telegram-presence-function'
\(the tests' stand-in): none (its default), not known, nothing goes,
though the stand-in says away; another, its word taken."
  (agent-workspace-telegram-test-crews
    (let ((agent-workspace-telegram-presence-function nil))
      (should-not (agent-workspace-telegram-presence))
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (seq-some (lambda (params) (string-search " wants " (plist-get params :text))) agent-workspace-telegram-test-bot-sent)))
    (agent-workspace-telegram-test-presence-set 'here)
    (let ((agent-workspace-telegram-presence-function (lambda () (list :state 'away))))
      (should (eq (agent-workspace-telegram-presence) 'away))
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (should (equal (plist-get (agent-workspace-telegram-test-crews--hand "ken") :text) "ken (reviewer) wants to run npm test")))))

;; TOO LONG FOR ONE MESSAGE
(defun agent-workspace-telegram-test-crews--command (size)
  "A command of SIZE characters or a few more, in lines, each numbered."
  (let ((lines nil) (count 0))
    (while (< (* 40 count) size)
      (push (format "%-39s" (format "echo \"%d\" <in >out && true # %d" count count)) lines)
      (cl-incf count))
    (string-trim-right (string-join (nreverse lines) "\n"))))

(defun agent-workspace-telegram-test-crews--plain (html)
  "HTML's text as Telegram counts it: its tags gone, its entities read."
  (string-replace "&amp;" "&" (string-replace "&gt;" ">" (string-replace "&lt;" "<"
                                                          (replace-regexp-in-string "</?\\(?:b\\|pre\\|code\\)>" "" html)))))

(defun agent-workspace-telegram-test-crews--raise-long (command &rest ask)
  "ada wants to run COMMAND, with ASK."
  (apply #'agent-workspace-telegram-test-crew-raise "ada" "req-1" (concat "wants to run " command)
         :kind 'permission :title command :tool-kind "execute" ask))

(defun agent-workspace-telegram-test-crews--gone-p (id)
  "Non-nil if message ID was deleted."
  (member (cons agent-workspace-telegram-test-crews--group id) agent-workspace-telegram-test-bot-deleted))

(defmacro agent-workspace-telegram-test-crews-attached (file content &rest body)
  "BODY with FILE and CONTENT bound to the last file's name and text.
Both nil till one is sent: read as Telegram gets it, as it's gone after."
  (declare (indent 2))
  `(let* ((,file nil) (,content nil)
          (agent-workspace-telegram-test-bot-replies
           (list (cons "sendDocument"
                       (lambda (params)
                         (let ((path (cadr (plist-get params :document))))
                           (setq ,file path
                                 ,content (with-temp-buffer (insert-file-contents path) (buffer-string))))
                         (let ((agent-workspace-telegram-test-bot-replies nil))
                           (agent-workspace-telegram-test-bot--answer "sendDocument" params)))))))
     ,@body))

(ert-deftest agent-workspace-telegram-crews/a-long-command-is-one-message ()
  "A command of about 5,000 and 8,000 characters, in ada's topic, the
Requests topic and General: one message, its buttons, the agent's words
for it, its start and how many lines are left out; all of it in a file, a
silent reply.  Answered: edited within Telegram's limit, the file deleted
with it."
  (dolist (size '(5000 8000))
    (dolist (place '(topic requests general))
      (agent-workspace-telegram-test-crews
        (let* ((agent-workspace-telegram-crew-requests (eq place 'requests))
               (agent-workspace-telegram-crew-requests-answered-shown 0.3)
               (command (agent-workspace-telegram-test-crews--command size)))
          (cl-letf (((symbol-function 'agent-workspace-telegram-crew-thread-open-p) (lambda (_) (eq place 'topic))))
            (agent-workspace-telegram-test-crews-attached file content
              (setq agent-workspace-telegram-test-bot-sent nil)
              (agent-workspace-telegram-test-crews--raise-long command :description "Write the <recorder>,\nthen start it")
              (agent-workspace-telegram-test-wait (lambda () file) "the file")
              (agent-workspace-telegram-test-settle 0.1)
              (pcase-let* ((`(,request ,attached . ,others) (reverse agent-workspace-telegram-test-bot-sent))
                           (text (agent-workspace-telegram-test-crews--plain (plist-get request :text))))
                (should-not others)
                (should (<= (agent-workspace-telegram-bot-units text) 4096))
                (should (equal (agent-workspace-telegram-test-crews--buttons request) '("Allow" "Reject")))
                (should (string-search "wants to run:\nIn ada's own words: “Write the <recorder>, then start it”\n\n" text))
                (should (string-search "\n\nThe whole command is in the file below." text))
                ;; What's shown and what's left out are all of it.
                (should (string-match "<pre>\\(\\(?:.\\|\n\\)*\\)</pre>\n… \\([0-9]+\\) more lines\n" (plist-get request :text)))
                (let ((left (string-to-number (match-string 2 (plist-get request :text))))
                      (shown (agent-workspace-telegram-test-crews--plain (match-string 1 (plist-get request :text)))))
                  (should (string-prefix-p (concat shown "\n") command))
                  (should (= (+ left (length (split-string shown "\n"))) (length (split-string command "\n")))))
                (should (equal content command))
                (should (equal (file-name-nondirectory file) "command.txt"))
                (should-not (file-exists-p (file-name-directory file)))
                (should (eq (plist-get attached :disable_notification) t))
                (should (equal (plist-get attached :message_thread_id) (plist-get request :message_thread_id)))
                (should (equal (plist-get (plist-get attached :reply_parameters) :message_id) (plist-get request :message_id)))
                (agent-workspace-telegram-test-crews--press request "Allow")
                (should (member '(answer "ada" "Allow") agent-workspace-telegram-test-crew-done))
                (agent-workspace-telegram-test-wait
                 (lambda () (agent-workspace-telegram-test-crews--gone-p (plist-get attached :message_id))) "the file deleted")
                (let ((edit (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageText")))))
                  (should (equal (plist-get edit :message_id) (plist-get request :message_id)))
                  (should (string-search "✓ Allow" (plist-get edit :text)))
                  (should (string-search "more lines" (plist-get edit :text)))
                  (should-not (plist-get edit :reply_markup))
                  (should (<= (agent-workspace-telegram-bot-units
                               (agent-workspace-telegram-test-crews--plain (plist-get edit :text)))
                              4096)))
                (agent-workspace-telegram-test-settle 0.1)
                (should (eq (and (agent-workspace-telegram-test-crews--gone-p (plist-get request :message_id)) t)
                            (eq place 'requests)))))))))))

(ert-deftest agent-workspace-telegram-crews/a-long-command-cut-anywhere ()
  "One line of <, & and emoji, one with ``` and a heading in it, the
option to allow it always as long: cut within Telegram's limit, no tag
or entity broken, what's left out said, each option's too."
  (dolist (command (list (apply #'concat (make-list 2000 "<&🙂"))
                         (concat "cat <<'E'\n```\n# not a heading\n**x** `y`\n```\n" (make-string 6000 ?&))))
    (agent-workspace-telegram-test-crews
      (agent-workspace-telegram-test-crews-attached file content
        (agent-workspace-telegram-test-crews--raise-long
         command :options (list "Yes (y)" (concat "Yes, and always allow " command)))
        (agent-workspace-telegram-test-wait (lambda () file) "the file")
        (let* ((request (agent-workspace-telegram-test-crews--hand "ada"))
               (html (plist-get request :text)))
          (should (<= (agent-workspace-telegram-bot-units (agent-workspace-telegram-test-crews--plain html)) 4096))
          (should (string-match "<pre>\\(\\(?:.\\|\n\\)*\\)</pre>\n… \\([0-9]+\\) more characters\n" html))
          (let ((left (string-to-number (match-string 2 html)))
                (shown (match-string 1 html)))
            (should-not (string-match-p "[<>]" shown))
            (should-not (string-match-p "&\\(?:[^agl]\\|\\'\\)" shown))
            (should (string-prefix-p (agent-workspace-telegram-test-crews--plain shown) command))
            (should (= (+ left (length (agent-workspace-telegram-test-crews--plain shown))) (length command))))
          (should-not (string-search "In ada's own words" html))
          (should (string-match-p "Yes, and always allow .*… ([0-9]+ more \\(?:characters\\|lines?\\))" (string-replace "\n" " " html)))
          (should (string-prefix-p command content))
          (should (string-search (concat "Yes, and always allow " command) content))
          (agent-workspace-telegram-test-crews--press request (cadr (agent-workspace-telegram-test-crews--buttons request)))
          (should (<= (agent-workspace-telegram-bot-units
                       (agent-workspace-telegram-test-crews--plain (agent-workspace-telegram-test-crews--edited)))
                      4096)))))))

(ert-deftest agent-workspace-telegram-crews/a-command-that-fits-is-as-it-was ()
  "A command that fits one message: whole there, no file, no words of the
agent's added."
  (agent-workspace-telegram-test-crews
    (let ((command (make-string 3900 ?x)))
      (agent-workspace-telegram-test-crews--raise-long command :description "Print it")
      (should (equal (plist-get (agent-workspace-telegram-test-crews--hand "ada") :text)
                     (concat "ada (builder) wants to run\n<pre>" command "</pre>")))
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-test-bot-calls-of "sendDocument")))))

(defconst agent-workspace-telegram-test-crews--marked
  '("grep `date` <in >out && echo `id`"
    "ls **/*.el **/*.md && echo **x**"
    "cat <<'E'\n```sh\nmake all\n```\nE"
    "# a comment\n## another ##\nmake"
    "cat <<'E'\n| a | b |\n|---|--:|\n| `1` | **2** |\nE"
    "run run, being given run")
  "Commands with each kind of Markdown the bot formats, and their own words.")

(defun agent-workspace-telegram-test-crews--shows-p (params command)
  "Non-nil if the message of PARAMS shows COMMAND as it is, preformatted."
  (string-search (concat "wants to run\n<pre>" (agent-workspace-telegram-bot--escape command) "</pre>")
                 (plist-get params :text)))

(ert-deftest agent-workspace-telegram-crews/a-short-command-as-it-is ()
  "Commands with Markdown in them, in ada's topic, the Requests topic and
General: whole and unchanged, as is a long option with the command in it;
so when sent again, and once answered."
  (dolist (place '(topic requests general))
    (dolist (command agent-workspace-telegram-test-crews--marked)
      (agent-workspace-telegram-test-crews
        (let* ((agent-workspace-telegram-crew-requests (eq place 'requests))
               (agent-workspace-telegram-crew-requests-answered-shown nil)
               (always (concat "Yes, and always allow " command))
               (find (lambda ()
                       (seq-find (lambda (params) (string-search "wants to run" (or (plist-get params :text) "")))
                                 agent-workspace-telegram-test-bot-sent))))
          (cl-letf (((symbol-function 'agent-workspace-telegram-crew-thread-open-p) (lambda (_) (eq place 'topic))))
            (setq agent-workspace-telegram-test-bot-sent nil)
            (agent-workspace-telegram-test-crews--raise-long command :options (list "Yes (y)" always))
            (let* ((request (agent-workspace-telegram-test-wait find "the request"))
                   (short (cadr (agent-workspace-telegram-test-crews--buttons request)))
                   (listed (concat "\n\n• <b>" (agent-workspace-telegram-bot--escape short) "</b>: "
                                   (agent-workspace-telegram-bot--escape always)))
                   (handle (plist-get (car (gethash (agent-workspace-telegram-test-crew-agent "ada")
                                                    agent-workspace-telegram--hands))
                                      :handle)))
              (should (agent-workspace-telegram-test-crews--shows-p request command))
              (should (string-search listed (plist-get request :text)))
              (agent-workspace-telegram-test-wait
               (lambda () (agent-workspace-telegram-bot-message-id handle)) "its id")
              (setq agent-workspace-telegram-test-bot-sent nil)
              (agent-workspace-telegram-bot-resend handle)
              (let ((again (agent-workspace-telegram-test-wait find "sent again")))
                (should (agent-workspace-telegram-test-crews--shows-p again command))
                (should (string-search listed (plist-get again :text)))
                (agent-workspace-telegram-test-wait
                 (lambda () (string-search "(asked again below)" (or (agent-workspace-telegram-test-crews--edited) "")))
                 "the first one gone")
                (should (string-search (agent-workspace-telegram-bot--escape command)
                                       (agent-workspace-telegram-test-crews--edited)))
                (agent-workspace-telegram-test-crews--press again short)
                (should (member (list 'answer "ada" always) agent-workspace-telegram-test-crew-done))
                (agent-workspace-telegram-test-wait
                 (lambda () (string-search "✓" (or (agent-workspace-telegram-test-crews--edited) ""))) "answered")
                (let ((edit (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageText")))))
                  (should (agent-workspace-telegram-test-crews--shows-p edit command))
                  (should (string-search (concat "✓ " (agent-workspace-telegram-bot--escape always))
                                         (plist-get edit :text))))))))))))

(ert-deftest agent-workspace-telegram-crews/a-command-as-it-is-moved-and-answered-in-emacs ()
  "Its message moved to General: its command as it is; answered in Emacs
too."
  (agent-workspace-telegram-test-crews
    (let ((command (car agent-workspace-telegram-test-crews--marked))
          (ada (agent-workspace-telegram-test-crew-agent "ada")))
      (agent-workspace-telegram-test-crews--raise-long command)
      (agent-workspace-telegram-test-crews--hand "ada")
      (agent-workspace-telegram-test-settle 0.1)
      (setq agent-workspace-telegram-test-bot-sent nil)
      (agent-workspace-telegram-bot-move (plist-get (car (gethash ada agent-workspace-telegram--hands)) :handle)
                                         nil "ada (builder)")
      (let ((moved (agent-workspace-telegram-test-wait (lambda () (car agent-workspace-telegram-test-bot-sent)) "moved")))
        (should-not (plist-get moved :message_thread_id))
        (should (agent-workspace-telegram-test-crews--shows-p moved command)))
      (plist-put ada :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ada 'hand 'working)
      (agent-workspace-telegram-test-wait
       (lambda () (string-search "answered in Emacs" (or (agent-workspace-telegram-test-crews--edited) ""))) "said")
      (should (agent-workspace-telegram-test-crews--shows-p
               (list :text (agent-workspace-telegram-test-crews--edited)) command)))))

(ert-deftest agent-workspace-telegram-crews/a-permission-s-words-around-its-command ()
  "What its state adds after its command on a line under it; its command
not in its words, all of them as they are; no command, its words alone."
  (agent-workspace-telegram-test-crew
    (let ((shown (lambda (title asked)
                   (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'hand)
                   (plist-put (agent-workspace-telegram-test-crew-agent "ada") :ask
                              (list :key "k" :kind 'permission :title title :text asked))
                   (agent-workspace-telegram-bot-html
                    (agent-workspace-telegram--hand-shown (agent-workspace-telegram-test-crew-agent "ada") "k" asked)))))
      (should (equal (funcall shown "run" "wants to run run, being given proj-2")
                     "wants to run\n<pre>run</pre>\nbeing given proj-2"))
      (should (equal (funcall shown "x" "wants `y`") "\n<pre>wants `y`</pre>"))
      (should (equal (funcall shown nil "wants your permission") "wants your permission"))
      (should (equal (funcall shown "" "wants to run ") "wants to run ")))))

(ert-deftest agent-workspace-telegram-crews/a-question-keeps-its-markdown ()
  "A question is prose: its Markdown shows, its long options' too."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crew-raise
     "ada" "req-1" "asks: Run `make` or **wait**?" :kind 'question :title "Run `make` or **wait**?"
     :options '("Wait" "Run `make` now, then the tests of the whole library"))
    (let ((text (plist-get (agent-workspace-telegram-test-crews--hand "ada") :text)))
      (should (string-prefix-p "ada (builder) asks: Run <code>make</code> or <b>wait</b>?" text))
      (should (string-search ": Run <code>make</code> now, then the tests of the whole library" text)))))

(ert-deftest agent-workspace-telegram-crews/a-long-command-s-file-refused ()
  "Its file refused: said under it, to read it in Emacs; that deleted too
once it's answered.  Answered before its file goes: no file."
  (agent-workspace-telegram-test-crews
    (let ((agent-workspace-telegram-test-bot-replies
           '(("sendDocument" :ok nil :error_code 400 :description "Bad Request: no files here"))))
      (agent-workspace-telegram-test-crews--raise-long (agent-workspace-telegram-test-crews--command 5000))
      (let* ((request (agent-workspace-telegram-test-crews--hand "ada"))
             (said (agent-workspace-telegram-test-wait
                    (lambda () (seq-find (lambda (params) (string-search "Telegram didn't take the file" (or (plist-get params :text) "")))
                                         agent-workspace-telegram-test-bot-sent))
                    "said")))
        (should (string-search "read the whole of it in Emacs before you answer" (plist-get said :text)))
        (should (eq (plist-get said :disable_notification) t))
        (should (equal (plist-get (plist-get said :reply_parameters) :message_id) (plist-get request :message_id)))
        (agent-workspace-telegram-test-crews--press request "Allow")
        (agent-workspace-telegram-test-wait
         (lambda () (agent-workspace-telegram-test-crews--gone-p (plist-get said :message_id))) "deleted"))))
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crews--raise-long (agent-workspace-telegram-test-crews--command 5000))
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada")))
      (plist-put ada :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ada 'hand 'working))
    (agent-workspace-telegram-test-wait (lambda () (string-search "answered in Emacs" (or (agent-workspace-telegram-test-crews--edited) ""))) "said")
    (agent-workspace-telegram-test-settle 0.1)
    (should-not (agent-workspace-telegram-test-bot-calls-of "sendDocument"))))

(ert-deftest agent-workspace-telegram-crews/a-long-command-s-file-out-of-reach ()
  "No answer from Telegram to its file: sent once it answers, its folder
kept till then.  Answered meanwhile: not sent, its folder gone."
  (dolist (answered '(nil t))
    (agent-workspace-telegram-test-crews
      (let* ((agent-workspace-telegram-bot-retries '(0.05)) (reach nil) (files nil)
             (command (agent-workspace-telegram-test-crews--command 5000))
             (agent-workspace-telegram-test-bot-replies
              (list (cons "sendDocument"
                          (lambda (params)
                            (push (cadr (plist-get params :document)) files)
                            (should (file-exists-p (car files)))
                            (if (not reach) 'network-error
                              (let ((agent-workspace-telegram-test-bot-replies nil))
                                (agent-workspace-telegram-test-bot--answer "sendDocument" params))))))))
        (agent-workspace-telegram-test-crews--raise-long command)
        (agent-workspace-telegram-test-wait (lambda () (cdr files)) "tried again")
        (when answered
          (agent-workspace-telegram-test-crews--press (agent-workspace-telegram-test-crews--hand "ada") "Allow"))
        (setq reach t)
        (agent-workspace-telegram-test-wait (lambda () (not (file-exists-p (file-name-directory (car files))))) "its folder gone")
        (should (eq (and (seq-find (lambda (params) (plist-get params :document)) agent-workspace-telegram-test-bot-sent) t)
                    (not answered)))))))

(ert-deftest agent-workspace-telegram-crews/a-long-command-refused-in-short ()
  "Its message refused for good: the short one, no file under it; answered
in Emacs, that one says so, not the text Telegram refused."
  (agent-workspace-telegram-test-crews
    (let* ((short "ada (builder) asks something Telegram didn't take: answer in Emacs.")
           (agent-workspace-telegram-test-bot-replies
            (list (cons "sendMessage"
                        (lambda (params)
                          (if (string-search "wants to run" (plist-get params :text))
                              '(:ok nil :error_code 400 :description "Bad Request: message is too long")
                            (let ((agent-workspace-telegram-test-bot-replies nil))
                              (agent-workspace-telegram-test-bot--answer "sendMessage" params))))))))
      (agent-workspace-telegram-test-crews--raise-long (agent-workspace-telegram-test-crews--command 5000))
      (agent-workspace-telegram-test-wait
       (lambda () (seq-find (lambda (params) (equal (plist-get params :text) short)) agent-workspace-telegram-test-bot-sent))
       "in short")
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-test-bot-calls-of "sendDocument"))
      (let ((ada (agent-workspace-telegram-test-crew-agent "ada")))
        (plist-put ada :state 'working)
        (run-hook-with-args 'agent-workspace-state-change-functions ada 'hand 'working))
      (agent-workspace-telegram-test-wait
       (lambda () (equal (agent-workspace-telegram-test-crews--edited) (concat short "\n\n— answered in Emacs"))) "said"))))

(ert-deftest agent-workspace-telegram-crews/a-text-cut ()
  "Cut at a line's end, or within a long one, never within an emoji of
several characters; what's left out said; whole, nothing said."
  (should (equal (agent-workspace-telegram-bot-units "a🙂") 3))
  (should (equal (agent-workspace-telegram-bot-cut "one\ntwo\nthree" 13) '("one\ntwo\nthree")))
  (should (equal (agent-workspace-telegram-bot-cut "one\ntwo\nthree" 9) '("one\ntwo" . "1 more line")))
  (should (equal (agent-workspace-telegram-bot-cut "one\ntwo\nthree" 7) '("one\ntwo" . "1 more line")))
  (should (equal (agent-workspace-telegram-bot-cut "one\ntwo\n\nthree" 7) '("one\ntwo" . "2 more lines")))
  (should (equal (agent-workspace-telegram-bot-cut "abcdefgh" 5) '("abcde" . "3 more characters")))
  (should (equal (agent-workspace-telegram-bot-cut "ab🙂🙂" 5) '("ab🙂" . "1 more character")))
  (should (equal (agent-workspace-telegram-bot-cut "ab👩‍💻c" 5) '("ab" . "4 more characters"))))

(ert-deftest agent-workspace-telegram-crews/long-options-a-short-command ()
  "A command of one letter, its options too long for one message: the
command whole, each option cut, whole in the file."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crews-attached file content
      (agent-workspace-telegram-test-crews--raise-long "w" :options (list "Yes (y)" (make-string 5000 ?o)))
      (agent-workspace-telegram-test-wait (lambda () file) "the file")
      (let ((text (plist-get (agent-workspace-telegram-test-crews--hand "ada") :text)))
        (should (string-prefix-p "ada (builder) wants to run:\n\n<pre>w</pre>\n\nThe whole command" text))
        (should (string-search "… (4700 more characters)" text)))
      (should (string-prefix-p "w\n\nIts options:" content))
      (should (string-search (make-string 5000 ?o) content)))))

;; RAISED BEFORE YOU WENT AWAY
(defmacro agent-workspace-telegram-test-crews-told (&rest body)
  "BODY as `agent-workspace-telegram-test-crews', you here, the package told
of each change of your presence."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crews
     (agent-workspace-telegram-test-presence-set 'here)
     (let ((agent-workspace-telegram-test-presence-change-functions
            (list #'agent-workspace-telegram-presence-changed)))
       ,@body)))

(defun agent-workspace-telegram-test-crews--hands (name)
  "The hands sent to agent NAME's topic by now, their texts, the oldest first."
  (agent-workspace-telegram-test-settle 0.1)
  (seq-filter (lambda (text) (string-match-p " \\(wants\\|asks:\\) " text))
              (mapcar (lambda (params) (plist-get params :text))
                      (agent-workspace-telegram-test-bot-sent-to
                       agent-workspace-telegram-test-crews--group (agent-workspace-telegram-test-crew-thread name)))))

(ert-deftest agent-workspace-telegram-crews/raised-here-sent-once-away ()
  "A permission asked while you're here: nothing; you away: sent, its
options as buttons, a press answering it."
  (agent-workspace-telegram-test-crews-told
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (should-not (agent-workspace-telegram-test-crews--hands "ada"))
    (agent-workspace-telegram-test-presence-set 'away)
    (let ((hand (agent-workspace-telegram-test-crews--hand "ada")))
      (should (equal (plist-get hand :text) "ada (builder) wants to run npm install"))
      (should (equal (agent-workspace-telegram-test-crews--buttons hand) '("Allow" "Reject")))
      (agent-workspace-telegram-test-crews--press hand "Allow"))
    (should (member '(answer "ada" "Allow") agent-workspace-telegram-test-crew-done))
    (agent-workspace-telegram-test-wait (lambda () (string-search "✓ Allow" (or (agent-workspace-telegram-test-crews--edited) ""))) "settled")))

(ert-deftest agent-workspace-telegram-crews/raised-before-away-answered-in-emacs ()
  "Raised here, sent as you go away, then answered in Emacs: said there."
  (agent-workspace-telegram-test-crews-told
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-crews--hand "ada")
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada")))
      (plist-put ada :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ada 'hand 'working))
    (agent-workspace-telegram-test-wait (lambda () (string-search "answered in Emacs" (or (agent-workspace-telegram-test-crews--edited) ""))) "said")))

(ert-deftest agent-workspace-telegram-crews/raised-in-quiet-sent-once-it-ends ()
  "Raised here or in quiet: nothing while it's quiet; quiet over, you away:
both sent."
  (agent-workspace-telegram-test-crews-told
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-presence-set 'quiet)
    (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
    (should-not (agent-workspace-telegram-test-crews--hands "ada"))
    (should-not (agent-workspace-telegram-test-crews--hands "ken"))
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-crews--hand "ada")
    (agent-workspace-telegram-test-crews--hand "ken")))

(ert-deftest agent-workspace-telegram-crews/raised-sent-once-over-away-here-away ()
  "In Telegram already, sent as raised or as you went away: not again, you
back, quiet, then away again."
  (agent-workspace-telegram-test-crews-told
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
    (agent-workspace-telegram-test-crews--hand "ada")
    (agent-workspace-telegram-test-crews--hand "ken")
    (dolist (state '(here away quiet away))
      (agent-workspace-telegram-test-presence-set state))
    (should (= (length (agent-workspace-telegram-test-crews--hands "ada")) 1))
    (should (= (length (agent-workspace-telegram-test-crews--hands "ken")) 1))))

(ert-deftest agent-workspace-telegram-crews/answered-before-away-not-sent ()
  "Raised here and answered in Emacs before you go away: nothing sent."
  (agent-workspace-telegram-test-crews-told
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada")))
      (plist-put ada :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ada 'hand 'working))
    (agent-workspace-telegram-test-presence-set 'away)
    (should-not (agent-workspace-telegram-test-crews--hands "ada"))))

(ert-deftest agent-workspace-telegram-crews/asking-something-else-by-then ()
  "Its hand in Telegram, then up for something else while you're here (its
state still hand): as you go away, the new one sent, the old one's
message settled."
  (agent-workspace-telegram-test-crews-told
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-crews--hand "ada")
    (agent-workspace-telegram-test-presence-set 'here)
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :ask (list :key "req-2" :text "wants to run npm test"))
    (agent-workspace-telegram-test-presence-set 'away)
    (should (equal (agent-workspace-telegram-test-crews--hands "ada")
                   '("ada (builder) wants to run npm install" "ada (builder) wants to run npm test")))
    (agent-workspace-telegram-test-wait
     (lambda () (string-search "not answered: ada asks something else now" (or (agent-workspace-telegram-test-crews--edited) "")))
     "the old one settled")))

;; SEVERAL QUESTIONS (agent-workspace-telegram-crew-questions.el)
(defconst agent-workspace-telegram-test-crews--questions
  (list (list :key "question_0" :title "Next" :question "Restore or rebuild?" :type 'single-select
              :options (list (list :label "Restore" :value "Restore" :description "From the backup")
                             (list :label "Rebuild (Recommended)" :value "Rebuild (Recommended)"
                                   :description "From scratch" :recommended t))
              :multiple nil :free t)
        (list :key "question_1" :title "Branches" :question "Which branches?" :type 'multi-select
              :options (list (list :label "main" :value "main") (list :label "next" :value "next"))
              :multiple t :free nil))
  "Two questions, as `agent-workspace-hand-questions' gives them: one
taking your words, its second option recommended; one picking several.")

(defun agent-workspace-telegram-test-crews--raise-questions (name key)
  "Agent NAME asks the two questions (its ask KEY) in its session."
  (agent-workspace-telegram-test-crew-raise name key "asks: Two things" :kind 'question :options '("Go to it")
                             :questions agent-workspace-telegram-test-crews--questions))

(defun agent-workspace-telegram-test-crews--questions (name)
  "The messages of agent NAME's questions in its topic: their params,
waited for."
  (agent-workspace-telegram-test-wait
   (lambda ()
     (let ((sent (seq-filter (lambda (params) (string-prefix-p "❓" (plist-get params :text)))
                             (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crews--group (agent-workspace-telegram-test-crew-thread name)))))
       (and (= (length sent) 2) sent)))
   "its questions"))

(defun agent-workspace-telegram-test-crews--edit (params)
  "The last edit of the message PARAMS sent: its params, or nil."
  (car (last (seq-filter (lambda (edit) (equal (plist-get edit :message_id) (plist-get params :message_id)))
                         (agent-workspace-telegram-test-bot-calls-of "editMessageText")))))

(defun agent-workspace-telegram-test-crews--said (text)
  "Wait for the bot to say TEXT in the group."
  (agent-workspace-telegram-test-wait (lambda () (member text (mapcar (lambda (params) (plist-get params :text))
                                                       (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crews--group))))
                       text))

(ert-deftest agent-workspace-telegram-crews/several-questions-answered-from-telegram ()
  "Two questions: under the hand's message, each its own, its options as
buttons (the recommended ⭐), Submit and Decline under the last. Picks
kept, not sent, ✓ on them; Submit with one unanswered: said, nothing
sent. A reply to a question: your words for it. Submit: both sent at
once, with the hand's key, each message saying its answer, the hand's
what was sent, not \"answered in Emacs\"."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crews--raise-questions "ada" "q-1")
    (let* ((hand (agent-workspace-telegram-test-crews--hand "ada"))
           (questions (agent-workspace-telegram-test-crews--questions "ada"))
           (first (car questions))
           (second (cadr questions)))
      (should (equal (plist-get hand :text)
                     (concat "ada (builder) asks: Two things\n\n2 questions below: pick an answer under each"
                             " (or reply to one with your own words), then Submit.")))
      (should-not (plist-get hand :reply_markup))
      (should (string-prefix-p (agent-workspace-telegram-bot-html "❓ **1/2 · Next**\nRestore or rebuild?") (plist-get first :text)))
      (should (string-search "From scratch" (plist-get first :text)))
      (should (string-search "Pick one, or reply to this with your own answer." (plist-get first :text)))
      (should (equal (agent-workspace-telegram-test-crews--buttons first) '("Restore" "⭐ Rebuild")))
      (should (string-search "Pick one or more." (plist-get second :text)))
      (should (equal (agent-workspace-telegram-test-crews--buttons second) '("main" "next" "Submit" "Decline")))
      ;; A pick kept, not sent; Submit with the second unanswered: said.
      (agent-workspace-telegram-test-crews--press first "⭐ Rebuild")
      (agent-workspace-telegram-test-wait (lambda () (equal (agent-workspace-telegram-test-crews--buttons (agent-workspace-telegram-test-crews--edit first))
                                             '("Restore" "✓ ⭐ Rebuild")))
                           "its pick shown")
      (agent-workspace-telegram-test-crews--press second "Submit")
      (agent-workspace-telegram-test-crews--said "Not sent yet: \"Branches\" has no answer. Pick one, then Submit.")
      (should-not (assq 'answer-questions agent-workspace-telegram-test-crew-done))
      ;; Several picked, one unpicked again.
      (agent-workspace-telegram-test-crews--press second "main")
      (agent-workspace-telegram-test-crews--press second "next")
      (agent-workspace-telegram-test-crews--press second "main")
      (agent-workspace-telegram-test-crews--press second "main")
      (agent-workspace-telegram-test-wait (lambda () (equal (agent-workspace-telegram-test-crews--buttons (agent-workspace-telegram-test-crews--edit second))
                                             '("✓ main" "✓ next" "Submit" "Decline")))
                           "its picks shown")
      ;; Your words for the first: its pick replaced.
      (agent-workspace-telegram-test-bot-message "Rebase it first" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-thread "ada")
                                  :reply-to (plist-get first :message_id))
      (agent-workspace-telegram-test-wait (lambda () (equal (agent-workspace-telegram-test-crews--buttons (agent-workspace-telegram-test-crews--edit first))
                                             '("Restore" "⭐ Rebuild")))
                           "its pick replaced")
      (should (string-search "Rebase it first" (plist-get (agent-workspace-telegram-test-crews--edit first) :text)))
      (should (member "✍" (mapcar (lambda (params) (plist-get (car (plist-get params :reaction)) :emoji))
                                  (agent-workspace-telegram-test-bot-calls-of "setMessageReaction"))))
      (should-not (assq 'answer-text agent-workspace-telegram-test-crew-done))
      (agent-workspace-telegram-test-crews--press second "Submit")
      (should (member '(answer-questions "ada" (("question_0" . "Rebase it first") ("question_1" "next" "main")))
                      agent-workspace-telegram-test-crew-done))
      (agent-workspace-telegram-test-wait (lambda () (string-search "✓ Next: Rebase it first; Branches: next, main"
                                                     (or (plist-get (agent-workspace-telegram-test-crews--edit hand) :text) "")))
                           "the hand settled")
      (let ((first (agent-workspace-telegram-test-crews--edit first))
            (second (agent-workspace-telegram-test-crews--edit second)))
        (should (string-suffix-p "\n\n✓ Rebase it first" (plist-get first :text)))
        (should (string-suffix-p "\n\n✓ next, main" (plist-get second :text)))
        (should-not (plist-get first :reply_markup))
        (should-not (plist-get second :reply_markup)))
      (should-not (seq-some (lambda (edit) (string-search "answered in Emacs" (plist-get edit :text)))
                            (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
      (should-not (agent-workspace-telegram-bot-waiting)))))

(ert-deftest agent-workspace-telegram-crews/several-questions-in-words-without-a-reply ()
  "Written in the agent's topic, not a reply to a question: said how,
nothing sent. A reply to a question taking no words: said, not kept."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crews--raise-questions "ada" "q-1")
    (let ((second (cadr (agent-workspace-telegram-test-crews--questions "ada")))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (agent-workspace-telegram-test-bot-message "rebuild it" :chat agent-workspace-telegram-test-group :thread thread)
      (agent-workspace-telegram-test-crews--said (concat "Not sent: ada asks 2 questions here: pick an answer under each"
                                          " (or reply to one with your own words), then Submit."))
      (agent-workspace-telegram-test-bot-message "all of them" :chat agent-workspace-telegram-test-group :thread thread
                                  :reply-to (plist-get second :message_id))
      (agent-workspace-telegram-test-crews--said "Not kept: \"Branches\" takes one of its options: pick it.")
      (should-not (seq-some (lambda (done) (memq (car done) '(send answer-text answer-questions)))
                            agent-workspace-telegram-test-crew-done)))))

(ert-deftest agent-workspace-telegram-crews/several-questions-declined ()
  "Decline: none answered, with the hand's key; each message says so, the
hand's too."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crews--raise-questions "ada" "q-1")
    (let* ((hand (agent-workspace-telegram-test-crews--hand "ada"))
           (questions (agent-workspace-telegram-test-crews--questions "ada")))
      (agent-workspace-telegram-test-crews--press (cadr questions) "Decline")
      (should (member '(decline-questions "ada") agent-workspace-telegram-test-crew-done))
      (agent-workspace-telegram-test-wait (lambda () (string-suffix-p "✓ declined" (or (plist-get (agent-workspace-telegram-test-crews--edit hand) :text) "")))
                           "the hand settled")
      (dolist (question questions)
        (agent-workspace-telegram-test-wait (lambda () (string-suffix-p "\n\n— declined" (or (plist-get (agent-workspace-telegram-test-crews--edit question) :text) "")))
                             "declined")))))

(ert-deftest agent-workspace-telegram-crews/several-questions-answered-in-emacs-or-changed ()
  "Answered in Emacs first: each question's message says so, its buttons
gone, a press then answering nothing. Its hand changed before Submit:
nothing sent, each says why."
  (agent-workspace-telegram-test-crews
    (agent-workspace-telegram-test-crews--raise-questions "ada" "q-1")
    (let ((questions (agent-workspace-telegram-test-crews--questions "ada"))
          (ada (agent-workspace-telegram-test-crew-agent "ada")))
      (plist-put ada :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ada 'hand 'working)
      (dolist (question questions)
        (let ((edit (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crews--edit question)) "its message edited")))
          (should (string-suffix-p "\n\n— answered in Emacs" (plist-get edit :text)))
          (should-not (plist-get edit :reply_markup))))
      (agent-workspace-telegram-test-crews--press (car questions) "Restore")
      (agent-workspace-telegram-test-crews--press (cadr questions) "Submit")
      (should-not (assq 'answer-questions agent-workspace-telegram-test-crew-done)))
    (agent-workspace-telegram-test-crews--raise-questions "ken" "q-2")
    (let ((questions (agent-workspace-telegram-test-crews--questions "ken")))
      (agent-workspace-telegram-test-crews--press (car questions) "Restore")
      (agent-workspace-telegram-test-crews--press (cadr questions) "main")
      (plist-put (plist-get (agent-workspace-telegram-test-crew-agent "ken") :ask) :key "q-3")
      (agent-workspace-telegram-test-crews--press (cadr questions) "Submit")
      (should-not (assq 'answer-questions agent-workspace-telegram-test-crew-done))
      (dolist (question questions)
        (agent-workspace-telegram-test-wait (lambda () (string-suffix-p "\n\n— not answered: ken no longer asks that: nothing answered"
                                                         (or (plist-get (agent-workspace-telegram-test-crews--edit question) :text) "")))
                             "said why")))))

(ert-deftest agent-workspace-telegram-crews/several-questions-raised-before-away ()
  "Two questions asked while you're here: as you go away, each its own
message under the hand's, answered with Submit."
  (agent-workspace-telegram-test-crews-told
    (agent-workspace-telegram-test-crews--raise-questions "ada" "q-1")
    (should-not (agent-workspace-telegram-test-crews--hands "ada"))
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-crews--hand "ada")
    (let ((questions (agent-workspace-telegram-test-crews--questions "ada")))
      (agent-workspace-telegram-test-crews--press (car questions) "Restore")
      (agent-workspace-telegram-test-crews--press (cadr questions) "main")
      (agent-workspace-telegram-test-crews--press (cadr questions) "Submit"))
    (should (member '(answer-questions "ada" (("question_0" . "Restore") ("question_1" "main")))
                    agent-workspace-telegram-test-crew-done))))

;;; agent-workspace-telegram-crews-tests.el ends here
