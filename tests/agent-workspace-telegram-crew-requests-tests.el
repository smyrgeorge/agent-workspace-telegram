;;; agent-workspace-telegram-crew-requests-tests.el --- Tests for Agent workspace Telegram: crew-requests  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-requests.el (and
;; agent-workspace-telegram-crews.el's hands), on the stand-in Telegram and crew
;; (the test helper), its group linked, you away: a Requests topic, its icon ❓,
;; made as the group is linked, left open when the crew closes (what still
;; waits saying so), made again when deleted in Telegram.  An agent
;; without a thread open asks there: its colour, name, role and issue, what it
;; asks, its options as buttons; a press answers it, a reply in your words too
;; (anything else written there, said how); answered from Telegram, in Emacs, or
;; the agent gone on: its message says what and by whom, its buttons and its
;; hint gone.  Its topic refused by Telegram: there too.  With its thread open,
;; in its topic, as before; the topic off: in General, labelled.  Several
;; questions: each its own message under its request, there too.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defvar agent-workspace-telegram-bot-retries)

(defconst agent-workspace-telegram-test-crew-requests--group (plist-get agent-workspace-telegram-test-group :id))

(defvar agent-workspace-telegram-test-crew-requests-threads nil
  "The agents with a thread open (`agent-workspace-telegram-crew-thread-open-p'),
by name: the others ask in the Requests topic.")

(defmacro agent-workspace-telegram-test-crew-requests (&rest body)
  "BODY with the stand-in crew linked, its Requests topic on, ada's issue
proj-7, you away; no agent with its thread open, unless
`agent-workspace-telegram-test-crew-requests-threads' says; answered
requests kept, unless
`agent-workspace-telegram-crew-requests-answered-shown' says."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil)
           (agent-workspace-telegram-crew-requests t)
           (agent-workspace-telegram-crew-requests-answered-shown nil)
           (agent-workspace-telegram-test-crew-requests-threads nil))
       (cl-letf (((symbol-function 'agent-workspace-telegram-crew-thread-open-p)
                  (lambda (agent) (member (plist-get agent :name) agent-workspace-telegram-test-crew-requests-threads))))
         (plist-put (agent-workspace-telegram-test-crew-agent "ada") :issue "proj-7")
         (plist-put (agent-workspace-telegram-test-crew-agent "ada") :issue-title "Fix the parser's last token")
         (agent-workspace-telegram-test-crew-link)
         (agent-workspace-telegram-test-crew-requests--thread)
         (agent-workspace-telegram-test-presence-set 'away)
         (unwind-protect (progn ,@body)
           (agent-workspace-telegram-test-presence-set 'here)
           (clrhash agent-workspace-telegram--hands))))))

(defun agent-workspace-telegram-test-crew-requests--thread ()
  "The crew's Requests topic, waited for."
  (agent-workspace-telegram-test-wait (lambda () (plist-get (agent-workspace-telegram-group-listing "/proj/" :requests) :thread))
                       "the Requests topic"))

(defun agent-workspace-telegram-test-crew-requests--request (name)
  "The request agent NAME made in the Requests topic: its params, waited
for."
  (agent-workspace-telegram-test-wait (lambda ()
                         (seq-find (lambda (params) (string-search (format "<b>%s</b>" name) (plist-get params :text)))
                                   (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group (agent-workspace-telegram-test-crew-requests--thread))))
                       (format "%s's request" name)))

(defun agent-workspace-telegram-test-crew-requests--buttons (params)
  (mapcar (lambda (b) (plist-get b :text)) (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun agent-workspace-telegram-test-crew-requests--press (params label)
  (let ((button (seq-find (lambda (b) (equal (plist-get b :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-settle 0.1)))

(defun agent-workspace-telegram-test-crew-requests--edit (params)
  "The last edit of the message PARAMS sent, waited for: its params."
  (agent-workspace-telegram-test-wait (lambda ()
                         (car (last (seq-filter (lambda (edit) (equal (plist-get edit :message_id) (plist-get params :message_id)))
                                                (agent-workspace-telegram-test-bot-calls-of "editMessageText")))))
                       "its message edited"))

(defun agent-workspace-telegram-test-crew-requests--lower (name new)
  "Agent NAME's hand lowered, its state NEW, the hooks told."
  (let ((agent (agent-workspace-telegram-test-crew-agent name)))
    (plist-put agent :state new)
    (run-hook-with-args 'agent-workspace-state-change-functions agent 'hand new)))

(defun agent-workspace-telegram-test-crew-requests--deleted-p (id)
  "Non-nil if message ID was deleted."
  (seq-some (lambda (params) (equal (plist-get params :message_id) id))
            (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))

(defun agent-workspace-telegram-test-crew-requests--kept (id)
  "Message ID as the Requests topic keeps it with the link (:id ID :ending
WHEN), or nil."
  (agent-workspace-telegram-crew-listing-message 'requests "/proj/" id))

(defun agent-workspace-telegram-test-crew-requests--deleted-at (params text)
  "The last edit of the message PARAMS sent, waited for: TEXT (Markdown),
then when it's deleted, its buttons gone."
  (let* ((edit (agent-workspace-telegram-test-crew-requests--edit params))
         (said (plist-get edit :text))
         (time (and (string-match "deleted at \\([0-9][0-9]:[0-9][0-9]\\)\\'" said) (match-string 1 said))))
    (should time)
    (should (equal said (agent-workspace-telegram-bot-html (format "%s\n\nthis message is deleted at %s" text time))))
    (should-not (plist-get edit :reply_markup))))

(defun agent-workspace-telegram-test-crew-requests--restart ()
  "Emacs started again, as the Requests topic knows it: its timers gone,
the links read again from their file."
  (agent-workspace-telegram-crew-listing-forget 'requests)
  (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil))

(defun agent-workspace-telegram-test-crew-requests--past (id)
  "Message ID kept to be deleted a second ago (its time come while Emacs
wasn't running)."
  (agent-workspace-telegram-crew-listing-put 'requests "/proj/" id
                                 (plist-put (copy-sequence (agent-workspace-telegram-test-crew-requests--kept id))
                                            :ending (- (float-time) 1))))

(ert-deftest agent-workspace-telegram-crew-requests/its-topic ()
  "Linked: a topic named Requests, its icon ❓, kept with the link. The
crew closing: left open; back (an agent created): the same one, nothing
reopened."
  (agent-workspace-telegram-test-crew-requests
    (let ((made (seq-find (lambda (params) (equal (plist-get params :name) "Requests"))
                          (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))
          (thread (agent-workspace-telegram-test-crew-requests--thread)))
      (should (equal (plist-get made :icon_custom_emoji_id) "5377316857231450742"))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (plist-get (agent-workspace-telegram-crew-listing-kept 'requests "/proj/") :closed))
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-test-bot-calls-on "closeForumTopic" thread))
      (should-not (agent-workspace-telegram-test-bot-calls-on "reopenForumTopic" thread))
      (should (equal (agent-workspace-telegram-test-crew-requests--thread) thread))
      (should (= (length (seq-filter (lambda (params) (equal (plist-get params :name) "Requests"))
                                     (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))
                 1)))))

(ert-deftest agent-workspace-telegram-crew-requests/raised-before-you-went-away ()
  "Raised while you're here, no thread open: in Requests as you go away."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((agent-workspace-telegram-test-presence-change-functions
           (list #'agent-workspace-telegram-presence-changed)))
      (agent-workspace-telegram-test-presence-set 'away))
    (should (equal (agent-workspace-telegram-test-crew-requests--buttons
                    (agent-workspace-telegram-test-crew-requests--request "ada"))
                   '("Allow" "Reject")))))

(ert-deftest agent-workspace-telegram-crew-requests/a-question-without-a-thread ()
  "ada, no thread open, asks a question: in the Requests topic, its colour,
name, role and issue, then what it asks, its options as buttons, how to
answer in your words; nothing in its own topic. A press answers it: its
message says what you chose, from Telegram, its buttons and its hint
gone; no longer waiting."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                               :kind 'question :options '("Restore" "Rebuild") :takes-text t)
    (let ((request (agent-workspace-telegram-test-crew-requests--request "ada")))
      (should (equal (plist-get request :text)
                     (agent-workspace-telegram-bot-html
                      "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Restore or rebuild?\n\nOr reply to this with your own answer.")))
      (should (equal (agent-workspace-telegram-test-crew-requests--buttons request) '("Restore" "Rebuild")))
      (should-not (seq-some (lambda (params) (string-search "Restore or rebuild" (plist-get params :text)))
                            (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group (agent-workspace-telegram-test-crew-thread "ada"))))
      (should (equal (agent-workspace-telegram-crew-requests-waiting "/proj/") (agent-workspace-telegram-bot-waiting)))
      (agent-workspace-telegram-test-crew-requests--press request "Rebuild")
      (should (equal (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery"))) :text)
                     "Answered: Rebuild"))
      (should (member '(answer "ada" "Rebuild") agent-workspace-telegram-test-crew-done))
      (let ((edit (agent-workspace-telegram-test-crew-requests--edit request)))
        (should (equal (plist-get edit :text)
                       (agent-workspace-telegram-bot-html
                        "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Restore or rebuild?\n\n✓ Rebuild · you, from Telegram")))
        (should-not (plist-get edit :reply_markup)))
      (should-not (agent-workspace-telegram-crew-requests-waiting "/proj/"))
      (should-not (agent-workspace-telegram-bot-waiting)))))

(ert-deftest agent-workspace-telegram-crew-requests/a-worker-s ()
  "A worker's request: worker with no issue, its role with one."
  (agent-workspace-telegram-test-crew
    (let ((bob (agent-workspace-telegram-test-crew-worker "bob")))
      (should (string-prefix-p "🟢 **bob** · worker\n\n"
                               (agent-workspace-telegram-crew-request-text 'hand bob "asks")))
      (should (equal (agent-workspace-telegram--agent-name bob) "bob (worker)"))
      (agent-workspace-telegram-test-crew-takes bob "builder" "proj-1")
      (should (string-prefix-p "🟢 **bob** · builder\n📋 proj-1\n\n"
                               (agent-workspace-telegram-crew-request-text 'hand bob "asks")))
      (should (equal (agent-workspace-telegram--agent-name bob) "bob (builder)")))))

(ert-deftest agent-workspace-telegram-crew-requests/several-questions-without-a-thread ()
  "ada, no thread open, asks two questions: its request, then each question
its own message there, its options as buttons, Submit under the last;
nothing in its own topic. Picked and submitted: both sent, its request
saying what, from Telegram; no longer waiting."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise
     "ada" "q-1" "asks: Two things" :kind 'question :options '("Go to it")
     :questions (list (list :key "question_0" :title "Next" :question "Restore or rebuild?" :type 'single-select
                            :options (list (list :label "Restore" :value "Restore") (list :label "Rebuild" :value "Rebuild"))
                            :free t)
                      (list :key "question_1" :title "Branches" :question "Which branches?" :type 'multi-select
                            :options (list (list :label "main" :value "main") (list :label "next" :value "next"))
                            :multiple t)))
    (let* ((request (agent-workspace-telegram-test-crew-requests--request "ada"))
           (thread (agent-workspace-telegram-test-crew-requests--thread))
           (questions (agent-workspace-telegram-test-wait
                       (lambda ()
                         (let ((sent (seq-filter (lambda (params) (string-prefix-p "❓" (plist-get params :text)))
                                                 (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group thread))))
                           (and (= (length sent) 2) sent)))
                       "its questions")))
      (should (equal (plist-get request :text)
                     (agent-workspace-telegram-bot-html
                      (concat "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Two things"
                              "\n\n2 questions below: pick an answer under each (or reply to one with your own words),"
                              " then Submit."))))
      (should-not (plist-get request :reply_markup))
      (should (equal (agent-workspace-telegram-test-crew-requests--buttons (car questions)) '("Restore" "Rebuild")))
      (should (equal (agent-workspace-telegram-test-crew-requests--buttons (cadr questions)) '("main" "next" "Submit" "Decline")))
      (should-not (seq-some (lambda (params) (string-prefix-p "❓" (plist-get params :text)))
                            (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group (agent-workspace-telegram-test-crew-thread "ada"))))
      (agent-workspace-telegram-test-crew-requests--press (car questions) "Restore")
      (agent-workspace-telegram-test-crew-requests--press (cadr questions) "main")
      (agent-workspace-telegram-test-crew-requests--press (cadr questions) "Submit")
      (should (member '(answer-questions "ada" (("question_0" . "Restore") ("question_1" "main")))
                      agent-workspace-telegram-test-crew-done))
      (agent-workspace-telegram-test-wait (lambda () (string-suffix-p (agent-workspace-telegram-bot-html "\n\n✓ Next: Restore; Branches: main · you, from Telegram")
                                                       (or (plist-get (agent-workspace-telegram-test-crew-requests--edit request) :text) "")))
                           "its request settled")
      (should-not (agent-workspace-telegram-crew-requests-waiting "/proj/"))
      (should-not (agent-workspace-telegram-bot-waiting)))))

(ert-deftest agent-workspace-telegram-crew-requests/answered-in-your-words-as-a-reply ()
  "A reply to ada's request answers it in your words, that hand alone: its
message says so, from Telegram. Written there, not a reply: said how,
nothing answered; #name still reaches that agent."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                               :kind 'question :options '("Restore" "Rebuild") :takes-text t)
    (let ((request (agent-workspace-telegram-test-crew-requests--request "ada"))
          (thread (agent-workspace-telegram-test-crew-requests--thread)))
      (agent-workspace-telegram-test-bot-message "neither" :chat agent-workspace-telegram-test-group :thread thread)
      (agent-workspace-telegram-test-wait (lambda () (member "To answer a request, reply to it. To reach an agent, start with #name, #role or #all."
                                              (mapcar (lambda (params) (plist-get params :text))
                                                      (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group thread))))
                           "said how")
      (should-not (assq 'answer-text agent-workspace-telegram-test-crew-done))
      (agent-workspace-telegram-test-bot-message "#ken look at it" :chat agent-workspace-telegram-test-group :thread thread)
      (agent-workspace-telegram-test-wait (lambda () (assq 'send agent-workspace-telegram-test-crew-done)) "sent to ken")
      (should (equal (cdr (assq 'send agent-workspace-telegram-test-crew-done)) '("ken" "[Telegram] look at it" :submit t)))
      (agent-workspace-telegram-test-bot-message "Rebase it first" :chat agent-workspace-telegram-test-group :thread thread
                                  :reply-to (plist-get request :message_id))
      (agent-workspace-telegram-test-wait (lambda () (member '(answer-text "ada" "Rebase it first") agent-workspace-telegram-test-crew-done)) "answered")
      (should (string-suffix-p (agent-workspace-telegram-bot-html "\n\n✓ answered: Rebase it first · you, from Telegram")
                               (plist-get (agent-workspace-telegram-test-crew-requests--edit request) :text))))))

(ert-deftest agent-workspace-telegram-crew-requests/answered-in-emacs-or-gone-on ()
  "A request answered in Emacs (its agent working again): its message says
so. Its agent gone on without it (at the desk, its turn over): said, by
whom. Either: its buttons gone, no longer waiting."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run rm -rf build")
    (let ((ada (agent-workspace-telegram-test-crew-requests--request "ada"))
          (ken (agent-workspace-telegram-test-crew-requests--request "ken")))
      (should (equal (plist-get ken :text) (agent-workspace-telegram-bot-html "🟣 **ken** · reviewer\n\n✋ wants to run rm -rf build")))
      (should (equal (agent-workspace-telegram-test-crew-requests--buttons ken) '("Allow" "Reject")))
      (agent-workspace-telegram-test-crew-requests--lower "ada" 'working)
      (agent-workspace-telegram-test-crew-requests--lower "ken" 'desk)
      (let ((edit (agent-workspace-telegram-test-crew-requests--edit ada)))
        (should (string-suffix-p "\n\n✓ answered in Emacs" (plist-get edit :text)))
        (should-not (plist-get edit :reply_markup)))
      (should (equal (plist-get (agent-workspace-telegram-test-crew-requests--edit ken) :text)
                     (agent-workspace-telegram-bot-html
                      "🟣 **ken** · reviewer\n\n✋ wants to run rm -rf build\n\n— no longer asked: ken is at the desk now")))
      (should-not (agent-workspace-telegram-crew-requests-waiting "/proj/")))))

(ert-deftest agent-workspace-telegram-crew-requests/its-card-links-its-request ()
  "ada's hand a request: its card (the board's, the Agents topic's) links
its request's message, not its topic; ken's, in its topic, its topic."
  (agent-workspace-telegram-test-crew-requests
    (setq agent-workspace-telegram-test-crew-requests-threads '("ken"))
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
    (let ((request (agent-workspace-telegram-test-crew-requests--request "ada"))
          (chat agent-workspace-telegram-test-crew-requests--group))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram--hand-request (agent-workspace-telegram-test-crew-agent "ada"))) "its id")
      (should (string-search (format "<a href=\"https://t.me/c/1500/%s/%s\">its request</a>"
                                     (agent-workspace-telegram-test-crew-requests--thread) (plist-get request :message_id))
                             (agent-workspace-telegram-crew-cards--body (agent-workspace-telegram-test-crew-agent "ada") chat)))
      (should (string-search (format "<a href=\"https://t.me/c/1500/%s\">its topic</a>" (agent-workspace-telegram-test-crew-thread "ken"))
                             (agent-workspace-telegram-crew-cards--body (agent-workspace-telegram-test-crew-agent "ken") chat))))))

(ert-deftest agent-workspace-telegram-crew-requests/a-press-on-a-hand-since-changed ()
  "Pressed after its agent's hand changed: nothing answered, its message
says so."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((request (agent-workspace-telegram-test-crew-requests--request "ada")))
      (plist-put (plist-get (agent-workspace-telegram-test-crew-agent "ada") :ask) :key "req-2")
      (agent-workspace-telegram-test-crew-requests--press request "Allow")
      (should-not (assq 'answer agent-workspace-telegram-test-crew-done))
      (should (string-suffix-p (agent-workspace-telegram-bot-html "\n\n— not answered: ada no longer asks that: nothing answered")
                               (plist-get (agent-workspace-telegram-test-crew-requests--edit request) :text))))))

(ert-deftest agent-workspace-telegram-crew-requests/a-press-on-a-closed-request ()
  "Its buttons left on the phone, a request answered in Emacs is pressed:
the popup says it's closed, its buttons are removed, nothing's answered,
and what its agent asks since still waits, its own buttons answering it."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((old (agent-workspace-telegram-test-crew-requests--request "ada")))
      (agent-workspace-telegram-test-crew-requests--lower "ada" 'working)
      (agent-workspace-telegram-test-crew-requests--edit old)
      (agent-workspace-telegram-test-crew-raise "ada" "req-2" "wants to run npm test")
      (let ((new (agent-workspace-telegram-test-wait
                  (lambda () (seq-find (lambda (params) (string-search "npm test" (plist-get params :text)))
                                       (agent-workspace-telegram-test-bot-sent-to
                                        agent-workspace-telegram-test-crew-requests--group
                                        (agent-workspace-telegram-test-crew-requests--thread))))
                  "its new request")))
        (agent-workspace-telegram-test-settle 0.1)
        (agent-workspace-telegram-test-crew-requests--press old "Allow")
        (should (string-search "closed" (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")))
                                                   :text)))
        (should (equal (mapcar (lambda (call) (plist-get call :message_id))
                               (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup"))
                       (list (plist-get old :message_id))))
        (should-not (assq 'answer agent-workspace-telegram-test-crew-done))
        (agent-workspace-telegram-test-crew-requests--press new "Allow")
        (should (assq 'answer agent-workspace-telegram-test-crew-done))))))

(ert-deftest agent-workspace-telegram-crew-requests/a-long-command-settled ()
  "A permission for a command of 8,000 characters: one message, with its
buttons.  Answered: that message says so, within Telegram's limit, its buttons
gone."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" (concat "wants to run " (make-string 8000 ?x)))
    (let ((asked (agent-workspace-telegram-test-crew-requests--request "ada")))
      (agent-workspace-telegram-test-wait
       (lambda () (equal (plist-get asked :message_id)
                         (agent-workspace-telegram-bot-message-id
                          (car (agent-workspace-telegram-crew-requests-waiting "/proj/")))))
       "its id")
      (should (= (length (seq-filter (lambda (params) (string-search "xxx" (or (plist-get params :text) "")))
                                     agent-workspace-telegram-test-bot-sent))
                 1))
      (should (member "Allow" (agent-workspace-telegram-test-crew-requests--buttons asked)))
      (agent-workspace-telegram-test-crew-requests--press asked "Allow")
      (should (assq 'answer agent-workspace-telegram-test-crew-done))
      (let ((edit (agent-workspace-telegram-test-crew-requests--edit asked)))
        (should (<= (agent-workspace-telegram-bot-units (plist-get edit :text)) 4096))
        (should (string-search "xxx" (plist-get edit :text)))
        (should (string-suffix-p "✓ Allow · you, from Telegram" (plist-get edit :text)))
        (should-not (plist-get edit :reply_markup))))))

(ert-deftest agent-workspace-telegram-crew-requests/the-crew-closing ()
  "The crew closing, a request still waiting: its message says so, its
buttons gone; then the topic closes."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((request (agent-workspace-telegram-test-crew-requests--request "ada")))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-bot-message-id (car (agent-workspace-telegram-crew-requests-waiting "/proj/"))))
                           "sent")
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (let ((edit (agent-workspace-telegram-test-crew-requests--edit request)))
        (should (string-suffix-p "\n\n— no longer asked: its crew closed in Emacs" (plist-get edit :text)))
        (should-not (plist-get edit :reply_markup)))
      (should-not (agent-workspace-telegram-crew-requests-waiting "/proj/"))
      ;; Its hand lowered as the crew closes: not said again.
      (agent-workspace-telegram-test-crew-requests--lower "ada" 'home)
      (agent-workspace-telegram-test-settle 0.1)
      (should (= (length (seq-filter (lambda (edit) (equal (plist-get edit :message_id) (plist-get request :message_id)))
                                     (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
                 1)))))

(ert-deftest agent-workspace-telegram-crew-requests/long-options-fit-a-phone ()
  "ada asks a permission with Claude Code's options, one too long for a
row of its own: its buttons as many a row as a phone shows uncut, that
one cut, whole in its request above them; answered, its request says
what was chosen, whole, its list gone. In General (the topic off): the
same."
  (agent-workspace-telegram-test-crew-requests
    (let ((options '("Yes (y)" "No (C-c C-c)" "Yes, and always allow access to tests/ from this project (!)"))
          (listed "\n\n• **Yes, and always allow access…**: Yes, and always allow access to tests/ from this project (!)"))
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run ls tests" :options options)
      (let ((request (agent-workspace-telegram-test-crew-requests--request "ada")))
        (should (equal (agent-workspace-telegram-test-fits-a-phone (plist-get request :reply_markup))
                       '(("Yes (y)") ("No (C-c C-c)") ("Yes, and always allow access…"))))
        (should (equal (plist-get request :text)
                       (agent-workspace-telegram-bot-html
                        (concat "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ wants to run ls tests"
                                listed))))
        (agent-workspace-telegram-test-crew-requests--press request "Yes, and always allow access…")
        (should (member (list 'answer "ada" (nth 2 options)) agent-workspace-telegram-test-crew-done))
        (should (equal (plist-get (agent-workspace-telegram-test-crew-requests--edit request) :text)
                       (agent-workspace-telegram-bot-html
                        (concat "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ wants to run ls tests"
                                "\n\n✓ " (nth 2 options) " · you, from Telegram")))))
      (agent-workspace-telegram-test-crew-requests--lower "ada" 'working)
      (setq agent-workspace-telegram-crew-requests nil)
      (agent-workspace-telegram-test-crew-raise "ada" "req-2" "wants to run ls docs" :options options)
      (let ((general (agent-workspace-telegram-test-wait
                      (lambda () (seq-find (lambda (params) (and (null (plist-get params :message_thread_id))
                                                                 (string-search "ls docs" (plist-get params :text))))
                                           (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group)))
                      "in General")))
        (should (equal (plist-get general :text)
                       (agent-workspace-telegram-bot-html (concat "ada (builder) wants to run ls docs" listed) "ada (builder)")))
        (should (equal (agent-workspace-telegram-test-fits-a-phone (plist-get general :reply_markup))
                       '(("Yes (y)") ("No (C-c C-c)") ("Yes, and always allow access…"))))))))

(ert-deftest agent-workspace-telegram-crew-requests/its-thread-open-in-its-topic ()
  "ada's thread open: its hand in its own topic, as before; nothing in the
Requests topic."
  (agent-workspace-telegram-test-crew-requests
    (setq agent-workspace-telegram-test-crew-requests-threads '("ada"))
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :text) "ada (builder) wants to run npm install"))
                                              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group (agent-workspace-telegram-test-crew-thread "ada"))))
                         "in its topic")
    (should-not (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group (agent-workspace-telegram-test-crew-requests--thread)))))

(ert-deftest agent-workspace-telegram-crew-requests/its-topic-refused-a-request-still ()
  "ada's thread open, but Telegram refused it a topic: its hand in the
Requests topic, not in General."
  (agent-workspace-telegram-test-crew-requests
    (setq agent-workspace-telegram-test-crew-requests-threads '("ada"))
    (agent-workspace-telegram-crew-topics--put "/proj/" "ada" nil)
    (push (cons "createForumTopic"
                (lambda (params) (if (equal (plist-get params :name) "Requests")
                                     (agent-workspace-telegram-test-bot--answer "createForumTopic" params)
                                   '(:ok nil :error_code 400 :description "Bad Request: not enough rights to create a topic"))))
          agent-workspace-telegram-test-bot-replies)
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (should (equal (plist-get (agent-workspace-telegram-test-crew-requests--request "ada") :text)
                   (agent-workspace-telegram-bot-html
                    "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ wants to run npm install")))
    (should-not (seq-some (lambda (params) (string-search "npm install" (plist-get params :text)))
                          (seq-remove (lambda (params) (plist-get params :message_thread_id))
                                      (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group))))))

(ert-deftest agent-workspace-telegram-crew-requests/deleted-in-telegram-made-again ()
  "The Requests topic deleted in Telegram: the request refused there goes
to General; the topic made again, the next request there."
  (agent-workspace-telegram-test-crew-requests
    (let ((thread (agent-workspace-telegram-test-crew-requests--thread)))
      (push (cons "sendMessage"
                  (lambda (params) (if (equal (plist-get params :message_thread_id) thread)
                                       '(:ok nil :error_code 400 :description "Bad Request: message thread not found")
                                     (agent-workspace-telegram-test-bot--answer "sendMessage" params))))
            agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
      (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (and (null (plist-get params :message_thread_id))
                                                                      (string-search "npm install" (plist-get params :text))))
                                                (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group)))
                           "in General")
      (agent-workspace-telegram-test-wait (lambda () (let ((new (plist-get (agent-workspace-telegram-group-listing "/proj/" :requests) :thread)))
                                        (and new (not (equal new thread)))))
                           "made again")
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (should (agent-workspace-telegram-test-crew-requests--request "ken")))))

(ert-deftest agent-workspace-telegram-crew-requests/off-in-general ()
  "No Requests topic: an agent without a thread asks in General, labelled."
  (agent-workspace-telegram-test-crew-requests
    (setq agent-workspace-telegram-crew-requests nil)
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
    (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (and (null (plist-get params :message_thread_id))
                                                                    (equal (plist-get params :text)
                                                                           (agent-workspace-telegram-bot-html "ada (builder) wants to run npm install"
                                                                                                  "ada (builder)"))))
                                              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group)))
                         "in General, labelled")))

(ert-deftest agent-workspace-telegram-crew-requests/answered-deleted-then ()
  "An answered request: its message says what was chosen and when it's
deleted, kept with the link till then (through its crew opening),
deleted then, forgotten. One still waiting stays."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 1.5))
      (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                                 :kind 'question :options '("Restore" "Rebuild") :takes-text t)
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (let* ((request (agent-workspace-telegram-test-crew-requests--request "ada"))
             (waiting (agent-workspace-telegram-test-crew-requests--request "ken"))
             (id (plist-get request :message_id)))
        (agent-workspace-telegram-test-crew-requests--press request "Rebuild")
        (agent-workspace-telegram-test-crew-requests--deleted-at
         request (concat "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Restore or rebuild?"
                         "\n\n✓ Rebuild · you, from Telegram"))
        (should (> (plist-get (agent-workspace-telegram-test-crew-requests--kept id) :ending) (float-time)))
        (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
        (agent-workspace-telegram-test-settle 0.3)
        (should-not (agent-workspace-telegram-test-crew-requests--deleted-p id))
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--deleted-p id)) "its message deleted" 3)
        (should-not (agent-workspace-telegram-test-crew-requests--kept id))
        (agent-workspace-telegram-test-settle 0.3)
        (should-not (agent-workspace-telegram-test-crew-requests--deleted-p (plist-get waiting :message_id)))
        (should (= (length (agent-workspace-telegram-crew-requests-waiting "/proj/")) 1))
        (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 1))))))

(ert-deftest agent-workspace-telegram-crew-requests/answered-kept-when-off ()
  "`agent-workspace-telegram-crew-requests-answered-shown' nil: an answered
request's message says what was chosen, not when it's deleted, and
stays."
  (agent-workspace-telegram-test-crew-requests
    (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
    (let ((request (agent-workspace-telegram-test-crew-requests--request "ken")))
      (agent-workspace-telegram-test-crew-requests--press request "Allow")
      (should (equal (plist-get (agent-workspace-telegram-test-crew-requests--edit request) :text)
                     (agent-workspace-telegram-bot-html
                      "🟣 **ken** · reviewer\n\n✋ wants to run npm test\n\n✓ Allow · you, from Telegram")))
      (agent-workspace-telegram-test-settle 0.3)
      (should-not (plist-get (agent-workspace-telegram-group-listing "/proj/" :requests) :messages))
      (should-not (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))))

(ert-deftest agent-workspace-telegram-crew-requests/answered-before-telegram-had-it ()
  "A request answered before Telegram had it (no id yet): edited once
sent, saying when it's deleted; kept then, deleted then."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 1))
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (should-not (agent-workspace-telegram-bot-message-id (car (agent-workspace-telegram-crew-requests-waiting "/proj/"))))
      (agent-workspace-telegram-test-crew-requests--lower "ken" 'working)
      (let* ((request (agent-workspace-telegram-test-crew-requests--request "ken"))
             (id (plist-get request :message_id)))
        (agent-workspace-telegram-test-crew-requests--deleted-at
         request "🟣 **ken** · reviewer\n\n✋ wants to run npm test\n\n✓ answered in Emacs")
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--kept id)) "kept")
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--deleted-p id)) "its message deleted" 3)))))

(ert-deftest agent-workspace-telegram-crew-requests/a-long-request-deleted-with-its-file ()
  "A request too long for one message: one all the same, all of it in a
file under it.  Answered: both kept till the time its message says, then
both deleted."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 1)
          (plan (mapconcat (lambda (i) (format "step %d of the plan" i)) (number-sequence 1 400) "\n")))
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" (concat "wants to go ahead with\n" plan))
      (let* ((request (agent-workspace-telegram-test-crew-requests--request "ken"))
             (attached (agent-workspace-telegram-test-wait
                        (lambda () (seq-find (lambda (params) (plist-get params :document)) agent-workspace-telegram-test-bot-sent))
                        "its file"))
             (ids (list (plist-get request :message_id) (plist-get attached :message_id))))
        (agent-workspace-telegram-test-settle 0.1)
        (should (equal (file-name-nondirectory (cadr (plist-get attached :document))) "request.txt"))
        (should (= (length (seq-filter (lambda (params) (string-search "of the plan" (or (plist-get params :text) "")))
                                       agent-workspace-telegram-test-bot-sent))
                   1))
        (agent-workspace-telegram-test-crew-requests--lower "ken" 'working)
        (agent-workspace-telegram-test-wait
         (lambda () (seq-every-p #'agent-workspace-telegram-test-crew-requests--kept ids)) "both kept till then")
        (should-not (seq-some #'agent-workspace-telegram-test-crew-requests--deleted-p ids))
        (agent-workspace-telegram-test-wait
         (lambda () (seq-every-p #'agent-workspace-telegram-test-crew-requests--deleted-p ids)) "both deleted" 3)))))

(ert-deftest agent-workspace-telegram-crew-requests/its-questions-deleted-with-it ()
  "A request with two questions, the crew closing while it waits: it says
so and when it's deleted; its topic closed; then it and its questions'
messages deleted."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 1))
      (agent-workspace-telegram-test-crew-raise
       "ada" "q-1" "asks: Two things" :kind 'question :options '("Go to it")
       :questions (list (list :key "question_0" :title "Next" :question "Restore or rebuild?" :type 'single-select
                              :options (list (list :label "Restore" :value "Restore") (list :label "Rebuild" :value "Rebuild")))
                        (list :key "question_1" :title "Branches" :question "Which branches?" :type 'multi-select
                              :options (list (list :label "main" :value "main") (list :label "next" :value "next"))
                              :multiple t)))
      (let* ((request (agent-workspace-telegram-test-crew-requests--request "ada"))
             (thread (agent-workspace-telegram-test-crew-requests--thread))
             (questions (agent-workspace-telegram-test-wait
                         (lambda ()
                           (let ((sent (seq-filter (lambda (params) (string-prefix-p "❓" (plist-get params :text)))
                                                   (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-requests--group thread))))
                             (and (= (length sent) 2) sent)))
                         "its questions")))
        (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
        (agent-workspace-telegram-test-crew-requests--deleted-at
         request (concat "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Two things"
                         "\n\n— no longer asked: its crew closed in Emacs"))
        (dolist (message (cons request questions))
          (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--deleted-p (plist-get message :message_id)))
                               "it and its questions deleted" 3))
        (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 3))))))

(ert-deftest agent-workspace-telegram-crew-requests/answered-deleted-after-emacs-restarts ()
  "Emacs started again while answered requests show (nothing in memory
but the link): one whose time came meanwhile deleted as the bot starts,
one whose time hasn't come kept till then."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 1.5))
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (let ((ada (plist-get (agent-workspace-telegram-test-crew-requests--request "ada") :message_id))
            (ken (plist-get (agent-workspace-telegram-test-crew-requests--request "ken") :message_id)))
        (agent-workspace-telegram-test-crew-requests--lower "ada" 'working)
        (agent-workspace-telegram-test-crew-requests--lower "ken" 'working)
        (agent-workspace-telegram-test-wait (lambda () (and (agent-workspace-telegram-test-crew-requests--kept ada)
                                                 (agent-workspace-telegram-test-crew-requests--kept ken)))
                             "both kept")
        (agent-workspace-telegram-test-crew-requests--past ada)
        (agent-workspace-telegram-test-crew-requests--restart)
        (should (agent-workspace-telegram-test-crew-requests--kept ken))
        (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--deleted-p ada)) "ada's deleted at once")
        (agent-workspace-telegram-test-settle 0.3)
        (should-not (agent-workspace-telegram-test-crew-requests--deleted-p ken))
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--deleted-p ken)) "ken's deleted then" 3)
        (should-not (plist-get (agent-workspace-telegram-group-listing "/proj/" :requests) :messages))
        (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 2))))))

(ert-deftest agent-workspace-telegram-crew-requests/answered-deleted-as-its-crew-opens ()
  "Emacs started again, its crew opened after the bot started: an answered
request whose time came meanwhile deleted as its crew opens."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 30))
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (let ((id (plist-get (agent-workspace-telegram-test-crew-requests--request "ken") :message_id)))
        (agent-workspace-telegram-test-crew-requests--lower "ken" 'working)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--kept id)) "kept")
        (agent-workspace-telegram-test-crew-requests--past id)
        (agent-workspace-telegram-test-crew-requests--restart)
        (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ken") 'created)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--deleted-p id)) "deleted")
        (should-not (agent-workspace-telegram-test-crew-requests--kept id))))))

(ert-deftest agent-workspace-telegram-crew-requests/answered-deleted-by-hand-first ()
  "An answered request's message deleted by hand in Telegram before its
time: its time come, nothing said, forgotten."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 0.5)
          (said nil))
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (let ((id (plist-get (agent-workspace-telegram-test-crew-requests--request "ken") :message_id)))
        (agent-workspace-telegram-test-crew-requests--lower "ken" 'working)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--kept id)) "kept")
        (push (cons "deleteMessage" (lambda (_params) '(:ok nil :error_code 400 :description "Bad Request: message to delete not found")))
              agent-workspace-telegram-test-bot-replies)
        (cl-letf (((symbol-function 'message) (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
          (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--deleted-p id)) "its deletion asked" 3)
          (agent-workspace-telegram-test-settle 0.1))
        (should-not (seq-some (lambda (line) (string-search "deleteMessage" line)) said))
        (should-not (agent-workspace-telegram-test-crew-requests--kept id))))))

(ert-deftest agent-workspace-telegram-crew-requests/answered-too-old-to-delete ()
  "An answered request's message too old to delete once its time is seen to
\(Emacs not running for days): edited to say what it was, not its id."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 60))
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (let ((id (plist-get (agent-workspace-telegram-test-crew-requests--request "ken") :message_id)))
        (agent-workspace-telegram-test-crew-requests--lower "ken" 'working)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-requests--kept id)) "kept")
        (agent-workspace-telegram-test-crew-requests--past id)
        (push (cons "deleteMessage" (lambda (_params) '(:ok nil :error_code 400 :description "Bad Request: message can't be deleted")))
              agent-workspace-telegram-test-bot-replies)
        (agent-workspace-telegram-crew-listing-prune 'requests "/proj/")
        (agent-workspace-telegram-test-wait
         (lambda () (seq-some (lambda (params) (and (equal (plist-get params :message_id) id)
                                                    (equal (plist-get params :text) "An answered request: removed")))
                              (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
         "said gone")
        (should-not (agent-workspace-telegram-test-crew-requests--kept id))))))

(ert-deftest agent-workspace-telegram-crew-requests/out-of-reach-asked-once-it-answers ()
  "No answer from Telegram twice: ada's request there once it answers, once,
a press answering it.  ken's, answered in Emacs meanwhile: never there."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-bot-retries '(0.05)) (reach nil))
      (push (cons "sendMessage" (lambda (params)
                                  (if reach (agent-workspace-telegram-test-bot--answer "sendMessage" params) 'network-error)))
            agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm install")
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (agent-workspace-telegram-test-wait
       (lambda () (>= (length (seq-filter (lambda (params) (string-search "npm install" (plist-get params :text)))
                                          (agent-workspace-telegram-test-bot-calls-of "sendMessage")))
                      2))
       "tried again")
      (agent-workspace-telegram-test-crew-requests--lower "ken" 'working)
      (setq reach t)
      (let ((request (agent-workspace-telegram-test-crew-requests--request "ada")))
        (agent-workspace-telegram-test-settle 0.2)
        (should (= (length (seq-filter (lambda (params) (string-search "npm install" (plist-get params :text)))
                                       agent-workspace-telegram-test-bot-sent))
                   1))
        (should-not (seq-some (lambda (params) (string-search "npm test" (plist-get params :text)))
                              agent-workspace-telegram-test-bot-sent))
        (agent-workspace-telegram-test-crew-requests--press request "Allow")
        (should (member '(answer "ada" "Allow") agent-workspace-telegram-test-crew-done))))))

(ert-deftest agent-workspace-telegram-crew-requests/refused-in-short ()
  "ken's request refused for good: a short one names it and says to answer
in Emacs; answered there, it says so, and is deleted."
  (agent-workspace-telegram-test-crew-requests
    (let ((agent-workspace-telegram-crew-requests-answered-shown 0.5)
          (short "ken (reviewer) asks something Telegram didn't take: answer in Emacs."))
      (push (cons "sendMessage" (lambda (params)
                                  (if (string-search "npm test" (plist-get params :text))
                                      '(:ok nil :error_code 400 :description "Bad Request: message is too long")
                                    (agent-workspace-telegram-test-bot--answer "sendMessage" params))))
            agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-test-crew-raise "ken" "req-2" "wants to run npm test")
      (let ((sent (agent-workspace-telegram-test-wait
                   (lambda () (seq-find (lambda (params) (equal (plist-get params :text) short))
                                        (agent-workspace-telegram-test-bot-sent-to
                                         agent-workspace-telegram-test-crew-requests--group
                                         (agent-workspace-telegram-test-crew-requests--thread))))
                   "in short")))
        (agent-workspace-telegram-test-settle)
        (agent-workspace-telegram-test-crew-requests--lower "ken" 'working)
        (agent-workspace-telegram-test-crew-requests--deleted-at sent (concat short "\n\n✓ answered in Emacs"))
        (agent-workspace-telegram-test-wait
         (lambda () (agent-workspace-telegram-test-crew-requests--deleted-p (plist-get sent :message_id)))
         "deleted" 3)))))

(ert-deftest agent-workspace-telegram-crew-requests/a-question-refused-in-short ()
  "One of ada's two questions refused for good: a short one in its place;
answered in Emacs, it says so."
  (agent-workspace-telegram-test-crew-requests
    (let ((short "Question 1 of 2 from ada (builder) wasn't taken by Telegram: answer them in Emacs."))
      (push (cons "sendMessage" (lambda (params)
                                  (if (string-search "Restore or rebuild" (plist-get params :text))
                                      '(:ok nil :error_code 400 :description "Bad Request: message is too long")
                                    (agent-workspace-telegram-test-bot--answer "sendMessage" params))))
            agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-test-crew-raise
       "ada" "q-1" "asks: Two things" :kind 'question :options '("Go to it")
       :questions (list (list :key "question_0" :title "Next" :question "Restore or rebuild?" :type 'single-select
                              :options (list (list :label "Restore" :value "Restore")))
                        (list :key "question_1" :title "Branch" :question "Which branch?" :type 'single-select
                              :options (list (list :label "main" :value "main")))))
      (let ((sent (agent-workspace-telegram-test-wait
                   (lambda () (seq-find (lambda (params) (equal (plist-get params :text) short))
                                        agent-workspace-telegram-test-bot-sent))
                   "in short")))
        (agent-workspace-telegram-test-settle)
        (agent-workspace-telegram-test-crew-requests--lower "ada" 'working)
        (should (equal (plist-get (agent-workspace-telegram-test-crew-requests--edit sent) :text)
                       (agent-workspace-telegram-bot-html (concat short "\n\n— answered in Emacs"))))))))

;;; agent-workspace-telegram-crew-requests-tests.el ends here
