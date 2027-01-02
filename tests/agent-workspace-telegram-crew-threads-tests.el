;;; agent-workspace-telegram-crew-threads-tests.el --- Tests for Agent workspace Telegram: crew-threads  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-threads.el, and the laying out of
;; agent-workspace-telegram-crew-topics.el, on the stand-in Telegram and crew
;; (the test helper), ken its lead.  Linked, a topic for its lead alone, the
;; others' cards with 💬 Chat, whatever a crew.json still says; pressed, its
;; thread made (named and coloured, what it's for with Close chat, marked), its
;; card linking it, what you write there to it, asked again the same; Close chat
;; on its card or in it, or /close there: deleted, forgotten, its card's Chat
;; back, a hand waiting there asked again in Requests, the agent command's
;; question in General, labelled.  Meanwhile a turn you start in General answers
;; there, its live message too, any other on its card, its hand in Requests, no
;; topic made.  Topics made when each agent had one: deleted as the bot starts or
;; the crew opens, but where something waits (then threads).  Its crew closed and
;; back: a thread reopened.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-threads--group (plist-get agent-workspace-telegram-test-group :id))

(defmacro agent-workspace-telegram-test-threads--crew (&rest body)
  "BODY on the stand-in crew, ken its lead, the Agents and Requests topics on,
you away, the bot's rate no limit; its group not linked yet
\(`agent-workspace-telegram-test-threads--link')."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil)
           (agent-workspace-telegram-crew-agents t)
           (agent-workspace-telegram-crew-requests t)
           (agent-workspace-telegram-crew-agents-interval 0.1)
           (agent-workspace-telegram-bot-rate 1000))
       (plist-put (agent-workspace-telegram-test-crew-agent "ken") :role "lead")
       (agent-workspace-telegram-test-presence-set 'away)
       (unwind-protect (progn ,@body)
         (agent-workspace-telegram-test-presence-set 'here)
         (clrhash agent-workspace-telegram--hands)))))

(defun agent-workspace-telegram-test-threads--marked-p (name)
  "Non-nil if agent NAME's topic is kept as its thread."
  (plist-get (cdr (assoc name (agent-workspace-telegram-group-topics "/proj/"))) :chat))

(defun agent-workspace-telegram-test-threads--before (name)
  "Agent NAME's topic as one made when each agent had its own: its thread."
  (agent-workspace-telegram-crew-topic (agent-workspace-telegram-test-crew-agent name) #'ignore)
  (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread name)) (format "%s's topic" name))
  (agent-workspace-telegram-crew-topics--set "/proj/" name :chat nil)
  (agent-workspace-telegram-test-crew-thread name))

(defun agent-workspace-telegram-test-threads--card (name)
  "Agent NAME's message in the Agents topic, as kept: (:id :text :buttons)."
  (agent-workspace-telegram-crew-listing-message 'agents "/proj/" name))

(defun agent-workspace-telegram-test-threads--rows (markup)
  "MARKUP's buttons: rows of (LABEL . DATA)."
  (mapcar (lambda (row) (mapcar (lambda (b) (cons (plist-get b :text) (plist-get b :callback_data))) row))
          (plist-get markup :inline_keyboard)))

(defun agent-workspace-telegram-test-threads--card-rows (name)
  "Agent NAME's card's buttons in the Agents topic, as kept."
  (agent-workspace-telegram-test-threads--rows (plist-get (agent-workspace-telegram-test-threads--card name) :buttons)))

(defun agent-workspace-telegram-test-threads--card-shows (name row)
  "Wait until agent NAME's card's first row of buttons is ROW."
  (agent-workspace-telegram-test-wait (lambda () (equal (car (agent-workspace-telegram-test-threads--card-rows name)) row))
                       (format "%s's card's %S" name row)))

(defun agent-workspace-telegram-test-threads--link ()
  "The stand-in crew linked: each agent's message in the Agents topic."
  (agent-workspace-telegram-groups--link "/proj/" agent-workspace-telegram-test-group nil)
  (dolist (agent agent-workspace-telegram-test-crew-agents)
    (agent-workspace-telegram-test-wait (lambda () (plist-get (agent-workspace-telegram-test-threads--card (plist-get agent :name)) :id))
                         (format "%s's card" (plist-get agent :name)))))

(defun agent-workspace-telegram-test-threads--made ()
  "The agents' topics made (createForumTopic): (NAME ICON-COLOR) each."
  (mapcar (lambda (params) (list (plist-get params :name) (plist-get params :icon_color)))
          (seq-filter (lambda (params) (string-search " · " (plist-get params :name)))
                      (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))))

(defun agent-workspace-telegram-test-threads--calls (method thread)
  "The calls of METHOD (closeForumTopic...) on topic THREAD: how many."
  (seq-count (lambda (params) (equal (plist-get params :message_thread_id) thread))
             (agent-workspace-telegram-test-bot-calls-of method)))

(defun agent-workspace-telegram-test-threads--deleted ()
  "The topics deleted (deleteForumTopic): their threads."
  (mapcar (lambda (params) (plist-get params :message_thread_id)) (agent-workspace-telegram-test-bot-calls-of "deleteForumTopic")))

(defun agent-workspace-telegram-test-threads--said (regexp &optional thread)
  "Wait until the bot says something matching REGEXP in the crew's group
\(in topic THREAD; nil: anywhere): its params."
  (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (string-match-p regexp (or (plist-get params :text) "")))
                                            (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-threads--group thread)))
                       regexp))

(defun agent-workspace-telegram-test-threads--press (data message-id)
  "Press DATA on the bot's message MESSAGE-ID in the crew's group: the
popup the press was answered with (nil: none)."
  (agent-workspace-telegram-test-bot-press data message-id :chat agent-workspace-telegram-test-group)
  (let* ((id (format "cb%d" agent-workspace-telegram-test-bot--update-id))
         (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                      (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")))))
    (agent-workspace-telegram-test-wait answer "the press answered")
    (plist-get (funcall answer) :text)))

(defun agent-workspace-telegram-test-threads--write (text &optional thread)
  "TEXT from you in the crew's group (topic THREAD), handled."
  (agent-workspace-telegram-test-bot-message text :chat agent-workspace-telegram-test-group :thread thread)
  (agent-workspace-telegram-test-bot-handled))

;; ====== ITS THREAD ======

(ert-deftest agent-workspace-telegram-crew-threads/opened-with-chat ()
  "Linked: a topic for its lead alone, the others' cards with
💬 Chat. Pressed: its thread made, its name and colour, what it's for
with Close chat, marked; its card links it, Close chat its button; what
you write there goes to it; /chat again, the same one. Close chat on its
card: deleted, forgotten, said in the popup, Chat back."
  (agent-workspace-telegram-test-threads--crew
    (agent-workspace-telegram-test-threads--link)
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "ken")) "ken's topic")
    (agent-workspace-telegram-test-settle 0.1)
    (should (equal (agent-workspace-telegram-test-threads--made) '(("ken · lead" 13338331))))
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada")))
      (should-not (agent-workspace-telegram-crew-thread-open-p ada))
      (should (agent-workspace-telegram-crew-thread-open-p (agent-workspace-telegram-test-crew-agent "ken")))
      (agent-workspace-telegram-test-threads--card-shows "ada" '(("💬 Chat" . "card:chat:ada")))
      (should-not (assoc "💬 Chat" (car (agent-workspace-telegram-test-threads--card-rows "ken"))))
      (agent-workspace-telegram-test-threads--write "/close ken")
      (agent-workspace-telegram-test-threads--said "\\`ken has a topic of its own: it stays\\.")
      (should (equal (agent-workspace-telegram-test-threads--press "card:chat:ada" (plist-get (agent-workspace-telegram-test-threads--card "ada") :id))
                     "Opening ada's chat: its topic, ada · builder."))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "ada")) "ada's thread")
      (let* ((thread (agent-workspace-telegram-test-crew-thread "ada"))
             (intro (agent-workspace-telegram-test-threads--said "\\`Write here to talk to ada (builder)\\. Close the chat" thread)))
        (should (equal (car (last (agent-workspace-telegram-test-threads--made))) '("ada · builder" 7322096)))
        (should (agent-workspace-telegram-test-threads--marked-p "ada"))
        (should (equal (agent-workspace-telegram-test-threads--rows (plist-get intro :reply_markup)) '((("✕ Close chat" . "card:close:ada")))))
        (should (= (length (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-threads--group thread)) 1))
        (should (agent-workspace-telegram-crew-thread-open-p ada))
        (agent-workspace-telegram-test-threads--card-shows "ada" '(("✕ Close chat" . "card:close:ada")))
        (should (string-search (format "💬 <a href=\"https://t.me/c/1500/%d\">its chat</a> is open" thread)
                               (plist-get (agent-workspace-telegram-test-threads--card "ada") :text)))
        ;; Written there: to ada.
        (agent-workspace-telegram-test-threads--write "how far?" thread)
        (should (seq-find (lambda (done) (equal (seq-take done 3) '(send "ada" "[Telegram] how far?")))
                          agent-workspace-telegram-test-crew-done))
        ;; /chat again: the same one.
        (agent-workspace-telegram-test-threads--write "/chat ada")
        (agent-workspace-telegram-test-threads--said "\\`ada's chat is open: its topic, ada · builder\\.")
        (should (= (length (agent-workspace-telegram-test-threads--made)) 2))
        ;; Close chat on its card.
        (should (equal (agent-workspace-telegram-test-threads--press "card:close:ada" (plist-get (agent-workspace-telegram-test-threads--card "ada") :id))
                       "Closed ada's chat: it's back on its card in Agents."))
        (agent-workspace-telegram-test-wait (lambda () (member thread (agent-workspace-telegram-test-threads--deleted))) "its topic deleted")
        (should-not (assoc "ada" (agent-workspace-telegram-group-topics "/proj/")))
        (should-not (agent-workspace-telegram-crew-thread-open-p ada))
        (agent-workspace-telegram-test-threads--card-shows "ada" '(("💬 Chat" . "card:chat:ada")))
        (should-not (string-search "its chat" (plist-get (agent-workspace-telegram-test-threads--card "ada") :text)))
        ;; Its lead's: its own.
        (agent-workspace-telegram-test-threads--write "/chat ken")
        (agent-workspace-telegram-test-threads--said "\\`ken has a topic of its own: ken · lead\\.")
        (agent-workspace-telegram-test-threads--write "/chat")
        (agent-workspace-telegram-test-threads--said "\\`Say which: .* (/chat ada)\\.")))))

(ert-deftest agent-workspace-telegram-crew-threads/a-crew-json-saying-per-agent-ignored ()
  "A crew.json that still says \"threads\": \"per-agent\": linked, then read
again, a topic for its lead alone, nothing deleted, nothing said of it."
  (agent-workspace-telegram-test-threads--crew
    (cl-letf (((symbol-function 'agent-workspace-crew-setting)
               (lambda (_project package key &optional default)
                 (if (and (eq package 'telegram) (eq key 'threads)) "per-agent" default))))
      (agent-workspace-telegram-test-threads--link)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "ken")) "ken's topic")
      (run-hook-with-args 'agent-workspace-crew-setting-functions "/proj/" 'telegram 'threads)
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
      (agent-workspace-telegram-test-settle 0.2)
      (should (equal (agent-workspace-telegram-test-threads--made) '(("ken · lead" 13338331))))
      (should-not (agent-workspace-telegram-crew-thread-open-p (agent-workspace-telegram-test-crew-agent "ada")))
      (agent-workspace-telegram-test-threads--card-shows "ada" '(("💬 Chat" . "card:chat:ada")))
      (should-not (agent-workspace-telegram-test-threads--deleted))
      (should (seq-every-p (lambda (params) (or (plist-get params :message_thread_id)
                                                (string-prefix-p "Linked to " (plist-get params :text))))
                           (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-threads--group))))))

(ert-deftest agent-workspace-telegram-crew-threads/closed-what-waits-asked-again ()
  "Ada's thread open: its hand comes there. /close there: its
topic deleted, nothing said in it; its hand asked again in Requests (a
press there answers it), the agent command's question waiting there again in
General, labelled (its buttons still answering it)."
  (agent-workspace-telegram-test-threads--crew
    (agent-workspace-telegram-test-threads--link)
    (agent-workspace-telegram-test-threads--write "/chat ada")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "ada")) "ada's thread")
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada"))
          pressed)
      (agent-workspace-telegram-test-threads--said "\\`Write here" thread)
      (agent-workspace-telegram-test-crew-raise "ada" "k1" "wants to run npm install")
      (agent-workspace-telegram-test-threads--said "wants to run npm install" thread)
      (agent-workspace-telegram-bot-send "Which branch?" :chat agent-workspace-telegram-test-threads--group :thread thread
                             :buttons '((("main" . main))) :callback (lambda (value _about) (setq pressed value)))
      (agent-workspace-telegram-test-threads--said "\\`Which branch\\?" thread)
      (agent-workspace-telegram-test-threads--write "/close" thread)
      (agent-workspace-telegram-test-wait (lambda () (member thread (agent-workspace-telegram-test-threads--deleted))) "its topic deleted")
      (let* ((requests (plist-get (agent-workspace-telegram-crew-listing-kept 'requests "/proj/") :thread))
             (request (agent-workspace-telegram-test-threads--said "✋ wants to run npm install" requests))
             (general (agent-workspace-telegram-test-wait
                       (lambda () (seq-find (lambda (params) (and (not (plist-get params :message_thread_id))
                                                                  (string-search "Which branch?" (plist-get params :text))))
                                            (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-threads--group)))
                       "the question in General")))
        (should (string-search "ada (builder)" (plist-get general :text)))
        (should-not (seq-find (lambda (params) (string-search "Closed" (plist-get params :text)))
                              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-threads--group)))
        (agent-workspace-telegram-test-bot-press (cdar (car (agent-workspace-telegram-test-threads--rows (plist-get request :reply_markup))))
                                  (plist-get request :message_id) :chat agent-workspace-telegram-test-group)
        (agent-workspace-telegram-test-wait (lambda () (member '(answer "ada" "Allow") agent-workspace-telegram-test-crew-done)) "its hand answered")
        (agent-workspace-telegram-test-bot-press (cdar (car (agent-workspace-telegram-test-threads--rows (plist-get general :reply_markup))))
                                  (plist-get general :message_id) :chat agent-workspace-telegram-test-group)
        (agent-workspace-telegram-test-wait (lambda () (eq pressed 'main)) "its question answered")))))

(ert-deftest agent-workspace-telegram-crew-threads/without-its-thread-where-you-wrote ()
  "Ada without a thread: a turn you start in General (#ada) answers there,
labelled, its live message there too; another's answer goes on its card,
its hand to Requests; no topic made. Its Sleep asked first from its card:
in General, the popup saying so."
  (agent-workspace-telegram-test-crew-sessions
    (let ((agent-workspace-telegram-crew-live t)
          (agent-workspace-telegram-crew-agents t)
          (agent-workspace-telegram-crew-agents-interval 0.1)
          (agent-workspace-telegram-crew-requests t)
          (agent-workspace-telegram-bot-rate 1000))
      (agent-workspace-telegram-crew-listing-catch-up 'agents)
      (agent-workspace-telegram-test-wait (lambda () (plist-get (agent-workspace-telegram-test-threads--card "ada") :id)) "ada's card")
      (agent-workspace-telegram-test-threads--write "/close ada")
      (agent-workspace-telegram-test-wait (lambda () (not (agent-workspace-telegram-test-crew-thread "ada"))) "ada's thread closed")
      (let ((made (length (agent-workspace-telegram-test-threads--made))))
        (agent-workspace-telegram-test-threads--write "#ada how far?")
        (agent-workspace-telegram-test-wait
         (lambda () (seq-find (lambda (params) (and (not (plist-get params :message_thread_id)) (plist-get params :disable_notification)
                                                    (string-search "<b>ada (builder)</b>" (plist-get params :text))))
                              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-threads--group)))
         "its live message in General")
        (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "Halfway.")
        (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "end_turn")
        (agent-workspace-telegram-test-wait
         (lambda () (seq-find (lambda (params) (and (not (plist-get params :message_thread_id))
                                                    (string-search "ada (builder)" (plist-get params :text))
                                                    (string-search "Halfway." (plist-get params :text))))
                              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-threads--group)))
         "its answer in General")
        ;; A turn not yours from Telegram: on its card.
        (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "proj-1")
        (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "Lexer done.")
        (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "end_turn")
        (agent-workspace-telegram-test-wait
         (lambda () (string-search "💬 Lexer done." (plist-get (agent-workspace-telegram-test-threads--card "ada") :text)))
         "its answer on its card")
        ;; Its hand: in Requests.
        (agent-workspace-telegram-test-crew-raise "ada" "k1" "wants to run npm install")
        (let ((request (agent-workspace-telegram-test-threads--said "✋ wants to run npm install")))
          (should (equal (plist-get request :message_thread_id)
                         (plist-get (agent-workspace-telegram-crew-listing-kept 'requests "/proj/") :thread))))
        (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'working)
        (should (equal (agent-workspace-telegram-test-threads--press "card:sleep:ada" (plist-get (agent-workspace-telegram-test-threads--card "ada") :id))
                       "Asked in General."))
        (agent-workspace-telegram-test-threads--said "\\`ada is working: put it to sleep anyway\\?")
        (should (= (length (agent-workspace-telegram-test-threads--made)) made))
        (should-not (agent-workspace-telegram-test-crew-thread "ada"))))))

(ert-deftest agent-workspace-telegram-crew-threads/a-lead-no-longer ()
  "Its lead no longer one: its topic stays, its thread now
\(marked, Close chat on its card); a lead now: its own topic made."
  (agent-workspace-telegram-test-threads--crew
    (agent-workspace-telegram-test-threads--link)
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "ken")) "ken's topic")
    (let ((ken (agent-workspace-telegram-test-crew-agent "ken"))
          (ada (agent-workspace-telegram-test-crew-agent "ada"))
          (thread (agent-workspace-telegram-test-crew-thread "ken")))
      (plist-put ken :role "tester")
      (run-hook-with-args 'agent-workspace-change-functions ken 'role)
      (should (equal (agent-workspace-telegram-test-crew-thread "ken") thread))
      (should (agent-workspace-telegram-test-threads--marked-p "ken"))
      (should (agent-workspace-telegram-crew-thread-open-p ken))
      (plist-put ada :role "lead")
      (run-hook-with-args 'agent-workspace-change-functions ada 'role)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "ada")) "ada's own topic")
      (should-not (agent-workspace-telegram-test-threads--marked-p "ada"))
      (agent-workspace-telegram-test-threads--said "\\`Write here to talk to ada (lead)\\.\\'" (agent-workspace-telegram-test-crew-thread "ada"))
      (agent-workspace-telegram-test-threads--card-shows "ken" '(("✕ Close chat" . "card:close:ken"))))))

(ert-deftest agent-workspace-telegram-crew-threads/a-worker-s ()
  "A worker: no topic made for it, with an issue or none; its
thread, opened, is \"bob · worker\", says what bob is now, and stays bob's
from one issue to the next, its name kept."
  (agent-workspace-telegram-test-threads--crew
    (agent-workspace-telegram-test-threads--link)
    (let ((bob (agent-workspace-telegram-test-crew-worker "bob")))
      (run-hook-with-args 'agent-workspace-change-functions bob 'created)
      (agent-workspace-telegram-test-crew-takes bob "builder" "proj-1")
      (agent-workspace-telegram-test-settle 0.2)
      (should-not (agent-workspace-telegram-test-crew-thread "bob"))
      (agent-workspace-telegram-test-crew-takes bob nil nil)
      (agent-workspace-telegram-crew-topic bob #'ignore)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "bob")) "bob's thread")
      (let ((thread (agent-workspace-telegram-test-crew-thread "bob")))
        (should (equal (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))) :name) "bob · worker"))
        (agent-workspace-telegram-test-threads--said "\\`Write here to talk to bob (worker)\\." thread)
        (agent-workspace-telegram-test-crew-takes bob "reviewer" "proj-2")
        (agent-workspace-telegram-test-settle 0.2)
        (should (equal (agent-workspace-telegram-test-crew-thread "bob") thread))
        (should (agent-workspace-telegram-crew-thread bob))
        (should-not (agent-workspace-telegram-test-bot-calls-of "editForumTopic"))))))

;; ====== TOPICS OF BEFORE ======

(ert-deftest agent-workspace-telegram-crew-threads/topics-of-before-as-the-bot-starts ()
  "A group from when each agent had a topic of its own, the bot starting:
each but its lead's deleted, its card's Chat back; one where something
waits for you stays, its thread until you close it."
  (agent-workspace-telegram-test-threads--crew
    (setq agent-workspace-telegram-test-crew-agents
          (append agent-workspace-telegram-test-crew-agents
                  (list (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'desk))))
    (agent-workspace-telegram-test-threads--link)
    (let ((ada (agent-workspace-telegram-test-threads--before "ada"))
          (eve (agent-workspace-telegram-test-threads--before "eve"))
          (ken (agent-workspace-telegram-test-threads--before "ken")))
      (agent-workspace-telegram-test-crew-raise "ada" "k1" "wants to run npm install")
      (agent-workspace-telegram-test-threads--said "wants to run npm install" ada)
      (run-hooks 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-wait (lambda () (member eve (agent-workspace-telegram-test-threads--deleted))) "eve's topic deleted")
      (agent-workspace-telegram-test-threads--card-shows "eve" '(("💬 Chat" . "card:chat:eve")))
      (agent-workspace-telegram-test-threads--card-shows "ada" '(("✕ Close chat" . "card:close:ada")))
      (should-not (agent-workspace-telegram-test-crew-thread "eve"))
      (should (equal (agent-workspace-telegram-test-crew-thread "ada") ada))
      (should (agent-workspace-telegram-test-threads--marked-p "ada"))
      (should (equal (agent-workspace-telegram-test-crew-thread "ken") ken))
      (should-not (agent-workspace-telegram-test-threads--marked-p "ken"))
      (should (equal (agent-workspace-telegram-test-threads--deleted) (list eve)))
      (agent-workspace-telegram-test-threads--write "/close ada")
      (agent-workspace-telegram-test-wait (lambda () (member ada (agent-workspace-telegram-test-threads--deleted))) "ada's closed"))))

(ert-deftest agent-workspace-telegram-crew-threads/its-crew-closed-and-back ()
  "Its crew closed: its topics closed; back, its lead's reopened, a topic of
before (each agent had one) deleted, a thread reopened (still one); gone
from the crew, its thread deleted."
  (agent-workspace-telegram-test-threads--crew
    (agent-workspace-telegram-test-threads--link)
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (ken (agent-workspace-telegram-test-crew-agent "ken"))
          (before (agent-workspace-telegram-test-threads--before "ada"))
          (lead (agent-workspace-telegram-test-threads--before "ken")))
      (dolist (agent (list ada ken))
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (agent-workspace-telegram-test-wait (lambda () (and (= (agent-workspace-telegram-test-threads--calls "closeForumTopic" before) 1)
                                           (= (agent-workspace-telegram-test-threads--calls "closeForumTopic" lead) 1)))
                           "both closed")
      (dolist (agent (list ada ken))
        (run-hook-with-args 'agent-workspace-change-functions agent 'created))
      (agent-workspace-telegram-test-wait (lambda () (member before (agent-workspace-telegram-test-threads--deleted))) "ada's topic of before deleted")
      (agent-workspace-telegram-test-wait (lambda () (= (agent-workspace-telegram-test-threads--calls "reopenForumTopic" lead) 1)) "ken's reopened")
      (should (= (agent-workspace-telegram-test-threads--calls "reopenForumTopic" before) 0))
      (should-not (agent-workspace-telegram-test-crew-thread "ada"))
      ;; Its thread opened, closed with its crew, back.
      (agent-workspace-telegram-test-threads--write "/chat ada")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "ada")) "ada's thread")
      (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
        (run-hook-with-args 'agent-workspace-change-functions ada 'closed)
        (agent-workspace-telegram-test-wait (lambda () (= (agent-workspace-telegram-test-threads--calls "closeForumTopic" thread) 1)) "closed")
        (run-hook-with-args 'agent-workspace-change-functions ada 'created)
        (agent-workspace-telegram-test-wait (lambda () (= (agent-workspace-telegram-test-threads--calls "reopenForumTopic" thread) 1)) "reopened")
        (agent-workspace-telegram-test-wait (lambda () (not (plist-get (cdr (assoc "ada" (agent-workspace-telegram-group-topics "/proj/"))) :closed)))
                             "open")
        (should (equal (agent-workspace-telegram-test-crew-thread "ada") thread))
        (should (agent-workspace-telegram-test-threads--marked-p "ada"))
        ;; Gone from the crew: deleted.
        (run-hook-with-args 'agent-workspace-change-functions ada 'forgotten)
        (agent-workspace-telegram-test-wait (lambda () (member thread (agent-workspace-telegram-test-threads--deleted))) "deleted")
        (should-not (agent-workspace-telegram-test-crew-thread "ada"))))))

;;; agent-workspace-telegram-crew-threads-tests.el ends here
