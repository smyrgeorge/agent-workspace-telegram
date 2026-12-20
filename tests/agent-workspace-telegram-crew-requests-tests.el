;;; agent-workspace-telegram-crew-requests-tests.el --- Tests for Agent workspace Telegram: crew-requests  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-requests.el (and
;; agent-workspace-telegram-crews.el's hands), on the stand-in Telegram and crew
;; (the test helper), its group linked, you away: a Requests topic, its icon ❓,
;; made as the group is linked, closed with the crew (what still waits saying
;; so), reopened when it's back, made again when deleted in Telegram.  An agent
;; without a thread open asks there: its colour, name, role and issue, what it
;; asks, its options as buttons; a press answers it, a reply in your words too
;; (anything else written there, said how); answered from Telegram, in Emacs, or
;; the agent gone on: its message says what and by whom, its buttons and its
;; hint gone.  Its topic refused by Telegram: there too.  With its thread open,
;; in its topic, as before; the topic off: in General, labelled.  Several
;; questions: each its own message under its request, there too.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-requests--group (plist-get agent-workspace-telegram-test-group :id))

(defvar agent-workspace-telegram-test-crew-requests-threads nil
  "The agents with a thread open (`agent-workspace-telegram-crew-thread-open-p'),
by name: the others ask in the Requests topic.")

(defmacro agent-workspace-telegram-test-crew-requests (&rest body)
  "BODY with the stand-in crew linked, its Requests topic on, ada's issue
proj-7, you away; no agent with its thread open, unless
`agent-workspace-telegram-test-crew-requests-threads' says."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil)
           (agent-workspace-telegram-crew-requests t)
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

(ert-deftest agent-workspace-telegram-crew-requests/its-topic ()
  "Linked: a topic named Requests, its icon ❓, kept with the link. The
crew closing: closed; back (an agent created): reopened, the same one."
  (agent-workspace-telegram-test-crew-requests
    (let ((made (seq-find (lambda (params) (equal (plist-get params :name) "Requests"))
                          (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))
          (thread (agent-workspace-telegram-test-crew-requests--thread)))
      (should (equal (plist-get made :icon_custom_emoji_id) "5377316857231450742"))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (agent-workspace-telegram-test-bot-calls-of "closeForumTopic")))
                           "closed")
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
      (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (agent-workspace-telegram-test-bot-calls-of "reopenForumTopic")))
                           "reopened")
      (should (= (length (seq-filter (lambda (params) (equal (plist-get params :name) "Requests"))
                                     (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))
                 1)))))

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
      (should (member '(answer "ada" "Rebuild") agent-workspace-telegram-test-crew-done))
      (let ((edit (agent-workspace-telegram-test-crew-requests--edit request)))
        (should (equal (plist-get edit :text)
                       (agent-workspace-telegram-bot-html
                        "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Restore or rebuild?\n\n✓ Rebuild · you, from Telegram")))
        (should-not (plist-get edit :reply_markup)))
      (should-not (agent-workspace-telegram-crew-requests-waiting "/proj/"))
      (should-not (agent-workspace-telegram-bot-waiting)))))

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

;;; agent-workspace-telegram-crew-requests-tests.el ends here
