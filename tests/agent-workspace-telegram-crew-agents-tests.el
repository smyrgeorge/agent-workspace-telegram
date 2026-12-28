;;; agent-workspace-telegram-crew-agents-tests.el --- Tests for Agent workspace Telegram: crew-agents  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-agents.el, on the stand-in Telegram and crew
;; (the test helper), its group linked: an Agents topic, its icon 🤖
;; (one made before given it as it's loaded, at Emacs too; refused, asked
;; again as the bot starts), a message per agent (its heading, its card's
;; text and buttons), posted without a notification, never pinned. At Emacs:
;; saying so, not edited. Away: an agent's change edits its message, nothing
;; changed no edit, batched (at most one an interval, none while the bot's
;; queue is long). Back: each edited once, saying you're at Emacs; away
;; again, brought up to date. An agent joining: its message; leaving,
;; deleted; renamed, edited. The buttons: as a card's, said in the press's
;; popup (errors too), a question asked first in the agent's topic; /status
;; unchanged. Emacs restarted: the same messages edited. Loaded into a
;; running Emacs, its bot started: a message per agent at once, the same
;; ones if there. The crew closed: said, its buttons gone, the topic left
;; open; back, brought up to date; kept closed from before, reopened once.
;; Deleted in Telegram: posted again; the topic gone, made
;; again. Written there: a reply to an agent's message, #name, to that
;; agent. Off, or a crew not linked: nothing. An agent without a thread: a
;; turn's answer on its message, in short (why it stopped under it),
;; nothing in its topic, no live message, whatever your presence; one with
;; a thread, in its topic; a turn yours from Telegram, where you wrote, its
;; message as it was; its thread made or reopened, the answer there in
;; full, its message without it.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-agents-topic--group (plist-get agent-workspace-telegram-test-group :id))

(defmacro agent-workspace-telegram-test-agents-topic--crew (&rest body)
  "BODY on the stand-in crew, the Agents topic on (edits a short interval
apart), you here (its presence hook alone); its group not linked yet."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions (list #'agent-workspace-telegram-crew-listing--presence-h))
           (agent-workspace-telegram-crew-agents t)
           (agent-workspace-telegram-crew-agents-interval 0.3))
       (agent-workspace-telegram-test-presence-set 'here)
       (cl-letf (((symbol-function 'agent-workspace-activity) (lambda (agent) (plist-get agent :activity)))
                 ((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where))))
         (unwind-protect (progn ,@body)
           (let ((agent-workspace-telegram-test-presence-change-functions nil))
             (agent-workspace-telegram-test-presence-set 'here)))))))

(defmacro agent-workspace-telegram-test-agents-topic (&rest body)
  "BODY as `agent-workspace-telegram-test-agents-topic--crew', its group linked:
each agent's message posted."
  (declare (indent 0))
  `(agent-workspace-telegram-test-agents-topic--crew
     (agent-workspace-telegram-test-crew-link)
     (agent-workspace-telegram-test-agents-topic--posted "ada" "ken")
     ,@body))

(defun agent-workspace-telegram-test-agents-topic--thread ()
  "The Agents topic's thread, as kept."
  (plist-get (agent-workspace-telegram-group-agents "/proj/") :thread))

(defun agent-workspace-telegram-test-agents-topic--kept (name)
  "Agent NAME's message, as kept: (:id :text :footer)."
  (cdr (assoc name (plist-get (agent-workspace-telegram-group-agents "/proj/") :messages))))

(defun agent-workspace-telegram-test-agents-topic--id (name)
  (plist-get (agent-workspace-telegram-test-agents-topic--kept name) :id))

(defun agent-workspace-telegram-test-agents-topic--posted (&rest names)
  "Wait until each agent of NAMES has its message."
  (dolist (name names)
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-agents-topic--id name)) (format "%s's message" name))))

(defun agent-workspace-telegram-test-agents-topic--posts ()
  "The messages posted in the Agents topic: their params, oldest first."
  (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agents-topic--group (agent-workspace-telegram-test-agents-topic--thread)))

(defun agent-workspace-telegram-test-agents-topic--edits (name)
  "The edits of agent NAME's message: their params, oldest first."
  (let ((id (agent-workspace-telegram-test-agents-topic--id name)))
    (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) agent-workspace-telegram-test-agents-topic--group)
                                      (equal (plist-get params :message_id) id)))
                (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))

(defun agent-workspace-telegram-test-agents-topic--edited (name count)
  "Wait until agent NAME's message has COUNT edits: the last one's params."
  (agent-workspace-telegram-test-wait (lambda () (>= (length (agent-workspace-telegram-test-agents-topic--edits name)) count))
                       (format "%s's message edited %d times" name count))
  (car (last (agent-workspace-telegram-test-agents-topic--edits name))))

(defun agent-workspace-telegram-test-agents-topic--buttons (params)
  "The buttons PARAMS' message carries: rows of (LABEL . DATA)."
  (mapcar (lambda (row) (mapcar (lambda (b) (cons (plist-get b :text) (plist-get b :callback_data))) row))
          (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun agent-workspace-telegram-test-agents-topic--set (name &rest props)
  "Agent NAME's PROPS set, as agent-workspace does: its state changed
told, then the change (WHAT: state)."
  (let* ((agent (agent-workspace-telegram-test-crew-agent name))
         (old (plist-get agent :state)))
    (while props
      (plist-put agent (pop props) (pop props)))
    (unless (eq old (plist-get agent :state))
      (run-hook-with-args 'agent-workspace-state-change-functions agent old (plist-get agent :state)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

(defconst agent-workspace-telegram-test-agents-topic--here
  "\n\n<i>not updated since [0-9][0-9]:[0-9][0-9]: you're at Emacs</i>\\'"
  "How a message ends while you're at Emacs (a regexp).")

;; ====== LINKED ======

(ert-deftest agent-workspace-telegram-crew-agents/linked-a-topic-a-message-per-agent ()
  "Linked, you at Emacs: an Agents topic, kept with the link; in it a
message per agent, in the crew's order: its heading, its card's text,
saying you're at Emacs; its card's buttons; no notification, nothing
pinned. An agent changing meanwhile: no edit."
  (agent-workspace-telegram-test-agents-topic
    (should (member "Agents" (mapcar (lambda (params) (plist-get params :name))
                                     (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))))
    (should (integerp (agent-workspace-telegram-test-agents-topic--thread)))
    (let ((posts (agent-workspace-telegram-test-agents-topic--posts)))
      (should (= (length posts) 2))
      (should (equal (mapcar (lambda (params) (plist-get params :message_id)) posts)
                     (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken"))))
      (let ((ada (car posts)))
        (should (string-match-p (concat "\\`🔵 <b>ada</b> · builder\n🪑 at the desk · just now\nloop off"
                                        agent-workspace-telegram-test-agents-topic--here)
                                (plist-get ada :text)))
        (should (equal (plist-get ada :parse_mode) "HTML"))
        (should (plist-get ada :disable_notification))
        (should (equal (agent-workspace-telegram-test-agents-topic--buttons ada)
                       '((("💤 Sleep" . "card:sleep:ada") ("🔁 Loop on" . "card:loop-on:ada"))
                         (("↺ Reset" . "card:reset:ada")))))
        (should (string-prefix-p (concat (plist-get (agent-workspace-telegram-test-agents-topic--kept "ada") :text) "\n\n<i>not updated since")
                                 (plist-get ada :text))))
      (should (string-prefix-p "🟣 <b>ken</b> · reviewer\n" (plist-get (cadr posts) :text))))
    (should-not (agent-workspace-telegram-test-bot-calls-of "pinChatMessage"))
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working :since (float-time) :issue "proj-7")
    (agent-workspace-telegram-test-settle 0.5)
    (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
    (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2))))

(ert-deftest agent-workspace-telegram-crew-agents/off-or-not-linked-nothing ()
  "Off: no Agents topic. A crew not linked: nothing either."
  (agent-workspace-telegram-test-crew
    (let ((agent-workspace-telegram-crew-agents nil))
      (agent-workspace-telegram-test-crew-link)
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'state)
      (agent-workspace-telegram-test-settle 0.2)
      (should-not (agent-workspace-telegram-group-agents "/proj/"))
      (should-not (member "Agents" (mapcar (lambda (params) (plist-get params :name))
                                           (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))))))
  (agent-workspace-telegram-test-crew
    (let ((agent-workspace-telegram-crew-agents t))
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
      (agent-workspace-telegram-test-settle 0.2)
      (should-not (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))
      (should-not (agent-workspace-telegram-test-bot-calls-of "sendMessage")))))

;; ====== ITS ICON ======

(defconst agent-workspace-telegram-test-agents-topic--icon "5309832892262654231"
  "The Agents topic's icon, 🤖: its custom emoji's id.")

(defun agent-workspace-telegram-test-agents-topic--made ()
  "The Agents topics made (createForumTopic): their params, oldest first."
  (seq-filter (lambda (params) (equal (plist-get params :name) "Agents"))
              (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))

(defun agent-workspace-telegram-test-agents-topic--icons ()
  "The icons the Agents topic was given (editForumTopic on its thread):
their params, oldest first."
  (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) agent-workspace-telegram-test-agents-topic--group)
                                    (equal (plist-get params :message_thread_id) (agent-workspace-telegram-test-agents-topic--thread))))
              (agent-workspace-telegram-test-bot-calls-of "editForumTopic")))

(defun agent-workspace-telegram-test-agents-topic--made-before ()
  "The Agents topic kept as one made before it had an icon: its thread and
messages alone."
  (let ((kept (agent-workspace-telegram-group-agents "/proj/")))
    (agent-workspace-telegram-group-set-listing "/proj/" :agents
                                    (list :thread (plist-get kept :thread) :messages (plist-get kept :messages))))
  (should-not (plist-get (agent-workspace-telegram-group-agents "/proj/") :icon)))

(ert-deftest agent-workspace-telegram-crew-agents/its-topic-made-with-its-icon ()
  "The Agents topic made with its icon, 🤖, kept with the link; not given
it again, away nor as the bot starts. The agents' own topics made with
their colours, no icon."
  (agent-workspace-telegram-test-agents-topic
    (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id)) (agent-workspace-telegram-test-agents-topic--made))
                   (list agent-workspace-telegram-test-agents-topic--icon)))
    (should (equal (plist-get (agent-workspace-telegram-group-agents "/proj/") :icon) agent-workspace-telegram-test-agents-topic--icon))
    (let ((own (seq-remove (lambda (params) (member (plist-get params :name) '("Agents" "Monitors")))
                           (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))))
      (should (equal (mapcar (lambda (params) (plist-get params :name)) own) '("ada · builder" "ken · reviewer")))
      (should (seq-every-p (lambda (params) (and (plist-get params :icon_color)
                                                 (not (plist-member params :icon_custom_emoji_id))))
                           own)))
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-agents-topic--edited "ada" 1)
    (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
    (agent-workspace-telegram-test-settle 0.4)
    (should-not (agent-workspace-telegram-test-bot-calls-of "editForumTopic"))))

(ert-deftest agent-workspace-telegram-crew-agents/a-topic-made-before-given-its-icon ()
  "An Agents topic made before it had an icon, loaded into a running Emacs
\(you at Emacs): given 🤖 alone (its name as it is), the same topic and
messages, none edited, kept. Loaded again, the bot started, away: not
given it again."
  (agent-workspace-telegram-test-agents-topic
    (let ((thread (agent-workspace-telegram-test-agents-topic--thread))
          (ids (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken"))))
      (agent-workspace-telegram-test-agents-topic--made-before)
      (agent-workspace-telegram-test-agents-topic--load)
      (agent-workspace-telegram-test-wait (lambda () (plist-get (agent-workspace-telegram-group-agents "/proj/") :icon)) "its icon kept")
      (should (equal (agent-workspace-telegram-test-agents-topic--icons)
                     (list (list :chat_id agent-workspace-telegram-test-agents-topic--group :message_thread_id thread
                                 :icon_custom_emoji_id agent-workspace-telegram-test-agents-topic--icon))))
      (should (equal (plist-get (agent-workspace-telegram-group-agents "/proj/") :icon) agent-workspace-telegram-test-agents-topic--icon))
      (agent-workspace-telegram-test-settle 0.4)
      (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
      (agent-workspace-telegram-test-agents-topic--load)
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-test-agents-topic--edited "ada" 1)
      (agent-workspace-telegram-test-agents-topic--edited "ken" 1)
      (should (= (length (agent-workspace-telegram-test-agents-topic--icons)) 1))
      (should (equal (agent-workspace-telegram-test-agents-topic--thread) thread))
      (should (equal (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken")) ids))
      (should (= (length (agent-workspace-telegram-test-agents-topic--made)) 1))
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2)))))

(ert-deftest agent-workspace-telegram-crew-agents/its-icon-refused-asked-again-as-the-bot-starts ()
  "A topic made before it had an icon, Telegram refusing it: asked once,
not with each message; unanswered (the network down), asked again with
the next one. The bot started: asked again, given, kept."
  (agent-workspace-telegram-test-agents-topic
    (agent-workspace-telegram-test-agents-topic--made-before)
    (push (cons "editForumTopic" '(:ok nil :error_code 400 :description "Bad Request: not enough rights to manage topics"))
          agent-workspace-telegram-test-bot-replies)
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-agents-topic--edited "ada" 1)
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working)
    (agent-workspace-telegram-test-agents-topic--edited "ada" 2)
    (should (= (length (agent-workspace-telegram-test-agents-topic--icons)) 1))
    (should-not (plist-get (agent-workspace-telegram-group-agents "/proj/") :icon))
    (push '("editForumTopic" . network-error) agent-workspace-telegram-test-bot-replies)
    (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
    (agent-workspace-telegram-test-wait (lambda () (>= (length (agent-workspace-telegram-test-agents-topic--icons)) 2)) "asked again as the bot starts")
    (agent-workspace-telegram-test-settle 0.2)
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'desk)
    (agent-workspace-telegram-test-wait (lambda () (plist-get (agent-workspace-telegram-group-agents "/proj/") :icon)) "given once answered")
    (agent-workspace-telegram-test-settle 0.2)
    (should (= (length (agent-workspace-telegram-test-agents-topic--icons)) 3))
    (should (equal (plist-get (agent-workspace-telegram-group-agents "/proj/") :icon) agent-workspace-telegram-test-agents-topic--icon))))

;; ====== WHILE YOU'RE AWAY ======

(ert-deftest agent-workspace-telegram-crew-agents/away-a-change-edits-its-message ()
  "Away: each message brought up to date at once (no longer saying you're
at Emacs), its buttons with it. An agent's change (state, issue, loop)
edits its own message alone; a change showing nothing new, no edit."
  (agent-workspace-telegram-test-agents-topic
    (agent-workspace-telegram-test-presence-set 'away)
    (let ((ada (agent-workspace-telegram-test-agents-topic--edited "ada" 1)))
      (should (string-match-p "\\`🔵 <b>ada</b> · builder\n🪑 at the desk · just now\nloop off\\'" (plist-get ada :text)))
      (should (equal (agent-workspace-telegram-test-agents-topic--buttons ada)
                     '((("💤 Sleep" . "card:sleep:ada") ("🔁 Loop on" . "card:loop-on:ada"))
                       (("↺ Reset" . "card:reset:ada"))))))
    (agent-workspace-telegram-test-agents-topic--edited "ken" 1)
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working :since (- (float-time) 300)
                            :issue "proj-7" :issue-title "Fix the lexer" :where '("src/lexer.rs" . 120))
    (let ((ada (agent-workspace-telegram-test-agents-topic--edited "ada" 2)))
      (should (string-match-p "\\`🔵 <b>ada</b> · builder\n⚙️ working · 5m\n📋 proj-7 Fix the lexer\n📍 src/lexer.rs:120\nloop off\\'"
                              (plist-get ada :text)))
      (should (equal (agent-workspace-telegram-test-agents-topic--buttons ada)
                     '((("💤 Sleep" . "card:sleep:ada") ("🔁 Loop on" . "card:loop-on:ada"))
                       (("↺ Reset" . "card:reset:ada") ("⏹ Stop" . "card:stop:ada"))))))
    (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'activity)
    (agent-workspace-telegram-test-settle 0.5)
    (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ada")) 2))
    (agent-workspace-telegram-test-agents-topic--set "ada" :loop t)
    (let ((ada (agent-workspace-telegram-test-agents-topic--edited "ada" 3)))
      (should (string-suffix-p "\n🔁 loop on" (plist-get ada :text)))
      (should (equal (cadr (car (agent-workspace-telegram-test-agents-topic--buttons ada))) '("⏸ Loop off" . "card:loop-off:ada"))))
    (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ken")) 1))
    (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2))))

(ert-deftest agent-workspace-telegram-crew-agents/batched ()
  "Away: several changes within an interval, one edit showing the latest.
The bot's queue longer than its backlog: no edit; short again, one, the
latest."
  (agent-workspace-telegram-test-agents-topic
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-agents-topic--edited "ada" 1)
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working :where '("a.el" . 1))
    (agent-workspace-telegram-test-agents-topic--set "ada" :where '("b.el" . 2))
    (agent-workspace-telegram-test-agents-topic--set "ada" :where '("c.el" . 3))
    (agent-workspace-telegram-test-agents-topic--edited "ada" 2)
    (agent-workspace-telegram-test-settle 0.6)
    (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ada")) 2))
    (should (string-match-p "📍 c\\.el:3" (plist-get (car (last (agent-workspace-telegram-test-agents-topic--edits "ada"))) :text)))
    (let ((agent-workspace-telegram-crew-backlog 0))
      (setq agent-workspace-telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (agent-workspace-telegram-test-agents-topic--set "ada" :where '("late.el" . 9))
      (agent-workspace-telegram-test-settle 0.8)
      (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ada")) 2))
      (setq agent-workspace-telegram-bot--queue nil)
      (should (string-match-p "📍 late\\.el:9" (plist-get (agent-workspace-telegram-test-agents-topic--edited "ada" 3) :text))))))

(ert-deftest agent-workspace-telegram-crew-agents/back-at-emacs-then-away-again ()
  "Back at Emacs: each message edited once, as it is then, ending with
\"not updated since HH:MM: you're at Emacs\"; changes after, no edit.
Away again: each brought up to date at once."
  (agent-workspace-telegram-test-agents-topic
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-agents-topic--edited "ada" 1)
    (agent-workspace-telegram-test-agents-topic--edited "ken" 1)
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working)
    (agent-workspace-telegram-test-agents-topic--edited "ada" 2)
    (agent-workspace-telegram-test-presence-set 'here)
    (let ((ada (agent-workspace-telegram-test-agents-topic--edited "ada" 3))
          (ken (agent-workspace-telegram-test-agents-topic--edited "ken" 2)))
      (should (string-match-p (concat "\\`🔵 <b>ada</b> · builder\n⚙️ working · just now\nloop off" agent-workspace-telegram-test-agents-topic--here)
                              (plist-get ada :text)))
      (should (string-match-p agent-workspace-telegram-test-agents-topic--here (plist-get ken :text)))
      (should (agent-workspace-telegram-test-agents-topic--buttons ada)))
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'desk :issue "proj-9")
    (agent-workspace-telegram-test-agents-topic--set "ken" :loop t)
    (agent-workspace-telegram-test-settle 0.6)
    (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ada")) 3))
    (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ken")) 2))
    (agent-workspace-telegram-test-presence-set 'away)
    (should (string-match-p "\\`🔵 <b>ada</b> · builder\n🪑 at the desk · just now\n📋 proj-9\nloop off\\'"
                            (plist-get (agent-workspace-telegram-test-agents-topic--edited "ada" 4) :text)))
    (should (string-suffix-p "\n🔁 loop on" (plist-get (agent-workspace-telegram-test-agents-topic--edited "ken" 3) :text)))
    (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2))))

(ert-deftest agent-workspace-telegram-crew-agents/quiet-kept-up-to-date ()
  "Quiet: kept up to date as while away (an edit never notifies); from
away to quiet, nothing to edit."
  (agent-workspace-telegram-test-agents-topic
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-agents-topic--edited "ada" 1)
    (agent-workspace-telegram-test-presence-set 'quiet :until (time-add nil 3600))
    (agent-workspace-telegram-test-settle 0.5)
    (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ada")) 1))
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working)
    (should (string-match-p "⚙️ working" (plist-get (agent-workspace-telegram-test-agents-topic--edited "ada" 2) :text)))))

;; ====== THE CREW CHANGING ======

(ert-deftest agent-workspace-telegram-crew-agents/an-agent-joining-and-leaving ()
  "An agent joining: its message, at the end (at Emacs: saying so). One
leaving the crew: its message deleted, forgotten."
  (agent-workspace-telegram-test-agents-topic
    (let ((eve (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'waking)))
      (setq agent-workspace-telegram-test-crew-agents (append agent-workspace-telegram-test-crew-agents (list eve)))
      (run-hook-with-args 'agent-workspace-change-functions eve 'created)
      (agent-workspace-telegram-test-agents-topic--posted "eve")
      (let ((post (car (last (agent-workspace-telegram-test-agents-topic--posts)))))
        (should (string-match-p (concat "\\`🟢 <b>eve</b> · tester\n🌅 waking up · just now\nloop off"
                                        agent-workspace-telegram-test-agents-topic--here)
                                (plist-get post :text)))
        (should (plist-get post :disable_notification))))
    (let ((ken (agent-workspace-telegram-test-crew-agent "ken"))
          (id (agent-workspace-telegram-test-agents-topic--id "ken")))
      (setq agent-workspace-telegram-test-crew-agents (remq ken agent-workspace-telegram-test-crew-agents))
      (run-hook-with-args 'agent-workspace-change-functions ken 'forgotten)
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) id))
                                                (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))
                           "ken's message deleted")
      (should-not (agent-workspace-telegram-test-agents-topic--kept "ken"))
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 3)))))

(ert-deftest agent-workspace-telegram-crew-agents/renamed-edited-even-at-emacs ()
  "Renamed (at Emacs too): its message follows it, edited, its heading
and buttons its new name's; a new role: edited."
  (agent-workspace-telegram-test-agents-topic
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (id (agent-workspace-telegram-test-agents-topic--id "ada")))
      (plist-put ada :name "ava")
      (run-hook-with-args 'agent-workspace-renamed-functions ada "ada")
      (should (equal (agent-workspace-telegram-test-agents-topic--id "ava") id))
      (should-not (agent-workspace-telegram-test-agents-topic--kept "ada"))
      (let ((edit (agent-workspace-telegram-test-agents-topic--edited "ava" 1)))
        (should (string-prefix-p "🔵 <b>ava</b> · builder\n" (plist-get edit :text)))
        (should (equal (caar (agent-workspace-telegram-test-agents-topic--buttons edit)) '("💤 Sleep" . "card:sleep:ava"))))
      (plist-put ada :role "lead")
      (run-hook-with-args 'agent-workspace-change-functions ada 'role)
      (should (string-prefix-p "🔵 <b>ava</b> · lead\n" (plist-get (agent-workspace-telegram-test-agents-topic--edited "ava" 2) :text))))))

(ert-deftest agent-workspace-telegram-crew-agents/a-worker-s-role-comes-and-goes ()
  "A worker's message: worker, then its issue's role, then worker again,
edited each time."
  (agent-workspace-telegram-test-agents-topic
    (let ((bob (agent-workspace-telegram-test-crew-worker "bob")))
      (run-hook-with-args 'agent-workspace-change-functions bob 'created)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-agents-topic--kept "bob")) "bob's message")
      (should (string-prefix-p "🟢 <b>bob</b> · worker\n"
                               (plist-get (car (last (agent-workspace-telegram-test-agents-topic--posts))) :text)))
      (agent-workspace-telegram-test-crew-takes bob "builder" "proj-1")
      (agent-workspace-telegram-test-wait
       (lambda () (string-prefix-p "🟢 <b>bob</b> · builder\n" (or (plist-get (car (last (agent-workspace-telegram-test-agents-topic--edits "bob"))) :text) ""))) "its role")
      (agent-workspace-telegram-test-crew-takes bob nil nil)
      (agent-workspace-telegram-test-wait
       (lambda () (string-prefix-p "🟢 <b>bob</b> · worker\n" (or (plist-get (car (last (agent-workspace-telegram-test-agents-topic--edits "bob"))) :text) ""))) "no role"))))

(ert-deftest agent-workspace-telegram-crew-agents/crew-closed-then-back ()
  "The crew closed: each message says so, its buttons gone; the topic
left open. Back: the same messages brought up to date, their buttons
back; nothing reopened."
  (agent-workspace-telegram-test-agents-topic
    (let ((agents agent-workspace-telegram-test-crew-agents)
          (thread (agent-workspace-telegram-test-agents-topic--thread)))
      (setq agent-workspace-telegram-test-crew-agents nil)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (let ((ada (agent-workspace-telegram-test-agents-topic--edited "ada" 1)))
        (should (string-match-p "\n\n<i>not updated since [0-9:]+: its crew is closed in Emacs</i>\\'" (plist-get ada :text)))
        (should-not (plist-get ada :reply_markup)))
      (agent-workspace-telegram-test-agents-topic--edited "ken" 1)
      ;; Its agents' own topics closed, not it.
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "closeForumTopic")) 2))
                           "the agents' topics closed")
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-test-bot-calls-on "closeForumTopic" thread))
      (should-not (plist-get (agent-workspace-telegram-group-agents "/proj/") :closed))
      (setq agent-workspace-telegram-test-crew-agents agents)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'created))
      (let ((ada (agent-workspace-telegram-test-agents-topic--edited "ada" 2)))
        (should (string-match-p agent-workspace-telegram-test-agents-topic--here (plist-get ada :text)))
        (should (agent-workspace-telegram-test-agents-topic--buttons ada)))
      (agent-workspace-telegram-test-agents-topic--edited "ken" 2)
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2))
      (should-not (agent-workspace-telegram-test-bot-calls-on "reopenForumTopic" thread)))))

(ert-deftest agent-workspace-telegram-crew-agents/kept-closed-reopened-once ()
  "The Agents topic kept closed (closed with its crew, as it was before):
reopened as it's next used (the crew back), once; its crew closing and
back again after that, neither closed nor reopened."
  (agent-workspace-telegram-test-agents-topic
    (let ((agents agent-workspace-telegram-test-crew-agents)
          (thread (agent-workspace-telegram-test-agents-topic--thread)))
      (agent-workspace-telegram-crew-listing--keep 'agents "/proj/" :closed t)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'created))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-on "reopenForumTopic" thread)) "reopened")
      (agent-workspace-telegram-test-wait (lambda () (not (plist-get (agent-workspace-telegram-group-agents "/proj/") :closed)))
                           "kept open")
      (let ((edits (length (agent-workspace-telegram-test-agents-topic--edits "ken"))))
        (setq agent-workspace-telegram-test-crew-agents nil)
        (dolist (agent agents)
          (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
        (agent-workspace-telegram-test-agents-topic--edited "ken" (+ edits 1))
        (setq agent-workspace-telegram-test-crew-agents agents)
        (dolist (agent agents)
          (run-hook-with-args 'agent-workspace-change-functions agent 'created))
        (agent-workspace-telegram-test-agents-topic--edited "ken" (+ edits 2)))
      (agent-workspace-telegram-test-settle 0.1)
      (should (= (length (agent-workspace-telegram-test-bot-calls-on "reopenForumTopic" thread)) 1))
      (should-not (agent-workspace-telegram-test-bot-calls-on "closeForumTopic" thread))
      (should-not (plist-get (agent-workspace-telegram-group-agents "/proj/") :closed)))))

(ert-deftest agent-workspace-telegram-crew-agents/emacs-restarted-the-same-messages ()
  "Emacs started again (the links read from their file, nothing in
memory), the crew back: the same messages, edited, none posted; one
unchanged, not edited."
  (agent-workspace-telegram-test-agents-topic
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-agents-topic--edited "ada" 1)
    (agent-workspace-telegram-test-agents-topic--edited "ken" 1)
    (let ((ids (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken"))))
      (agent-workspace-telegram-crew-listing-forget 'agents)
      (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
      (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working)
      (agent-workspace-telegram-test-agents-topic--edited "ada" 2)
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-settle 0.6)
      (should (equal (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken")) ids))
      (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ken")) 1))
      (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ada")) 2))
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2)))))

;; ====== LOADED INTO A RUNNING EMACS ======

(defun agent-workspace-telegram-test-agents-topic--load ()
  "agent-workspace-telegram-crew-agents.el loaded again, as a reload does."
  (load "agent-workspace-telegram-crew-agents" nil t))

(defun agent-workspace-telegram-test-agents-topic--topic-made-p ()
  "Non-nil once the Agents topic was asked for."
  (member "Agents" (mapcar (lambda (params) (plist-get params :name))
                           (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))))

(defun agent-workspace-telegram-test-agents-topic--link-before ()
  "The stand-in crew linked before the Agents topic was there (its file not
loaded yet, as the topic off does): no topic, no message."
  (let ((agent-workspace-telegram-crew-agents nil))
    (agent-workspace-telegram-test-crew-link)
    (agent-workspace-telegram-test-settle 0.2))
  (should-not (agent-workspace-telegram-test-agents-topic--topic-made-p)))

(ert-deftest agent-workspace-telegram-crew-agents/loaded-the-bot-started-a-message-per-agent ()
  "Loaded into an Emacs whose bot runs, its crew linked before: the Agents
topic made, a message per agent at once, in the crew's order, though no
agent changed."
  (agent-workspace-telegram-test-agents-topic--crew
    (agent-workspace-telegram-test-agents-topic--link-before)
    (agent-workspace-telegram-test-agents-topic--load)
    (agent-workspace-telegram-test-agents-topic--posted "ada" "ken")
    (should (agent-workspace-telegram-test-agents-topic--topic-made-p))
    (should (equal (mapcar (lambda (params) (plist-get params :message_id)) (agent-workspace-telegram-test-agents-topic--posts))
                   (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken"))))
    (should (string-match-p agent-workspace-telegram-test-agents-topic--here (plist-get (car (agent-workspace-telegram-test-agents-topic--posts)) :text)))))

(ert-deftest agent-workspace-telegram-crew-agents/loaded-again-the-same-messages ()
  "Loaded again into an Emacs whose bot runs, its messages there: none
posted again; unchanged, not edited; changed (you away meanwhile, its
hook not run), the same ones edited."
  (agent-workspace-telegram-test-agents-topic
    (let ((ids (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken"))))
      (agent-workspace-telegram-test-agents-topic--load)
      (agent-workspace-telegram-test-settle 0.5)
      (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2))
      (let ((agent-workspace-telegram-test-presence-change-functions nil))
        (agent-workspace-telegram-test-presence-set 'away))
      (agent-workspace-telegram-test-agents-topic--load)
      (should-not (string-match-p agent-workspace-telegram-test-agents-topic--here (plist-get (agent-workspace-telegram-test-agents-topic--edited "ada" 1) :text)))
      (agent-workspace-telegram-test-agents-topic--edited "ken" 1)
      (agent-workspace-telegram-test-settle 0.5)
      (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ada")) 1))
      (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ken")) 1))
      (should (equal (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken")) ids))
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2)))))

(ert-deftest agent-workspace-telegram-crew-agents/loaded-the-bot-stopped-nothing-until-it-starts ()
  "Loaded while the bot doesn't run: no topic, no message; once it starts,
a message per agent."
  (agent-workspace-telegram-test-agents-topic--crew
    (agent-workspace-telegram-test-agents-topic--link-before)
    (agent-workspace-telegram-bot-stop)
    (agent-workspace-telegram-test-agents-topic--load)
    (agent-workspace-telegram-test-settle 0.3)
    (should-not (agent-workspace-telegram-test-agents-topic--topic-made-p))
    (agent-workspace-telegram-bot-start)
    (agent-workspace-telegram-test-agents-topic--posted "ada" "ken")
    (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2))))

;; ====== GONE IN TELEGRAM ======

(ert-deftest agent-workspace-telegram-crew-agents/a-message-deleted-in-telegram-posted-again ()
  "A message deleted in Telegram (its edit not found): posted again, kept."
  (agent-workspace-telegram-test-agents-topic
    (let ((id (agent-workspace-telegram-test-agents-topic--id "ada")))
      (push (cons agent-workspace-telegram-test-agents-topic--group id) agent-workspace-telegram-test-bot-deleted)
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-agents-topic--posts)) 3)) "posted again")
      (should-not (equal (agent-workspace-telegram-test-agents-topic--id "ada") id))
      (should (string-prefix-p "🔵 <b>ada</b> · builder\n🪑" (plist-get (car (last (agent-workspace-telegram-test-agents-topic--posts))) :text))))))

(ert-deftest agent-workspace-telegram-crew-agents/the-topic-deleted-made-again ()
  "The Agents topic deleted in Telegram (a message to it refused): made
again with its icon, each agent's message posted there."
  (agent-workspace-telegram-test-agents-topic
    (let ((thread (agent-workspace-telegram-test-agents-topic--thread)))
      ;; Its messages gone with it, a message to it refused.
      (push (cons "sendMessage"
                  (lambda (params)
                    (if (equal (plist-get params :message_thread_id) thread)
                        (list :ok nil :error_code 400 :description "Bad Request: message thread not found")
                      (agent-workspace-telegram-test-bot--answer "sendMessage" params))))
            agent-workspace-telegram-test-bot-replies)
      (dolist (name '("ada" "ken"))
        (push (cons agent-workspace-telegram-test-agents-topic--group (agent-workspace-telegram-test-agents-topic--id name)) agent-workspace-telegram-test-bot-deleted))
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-test-wait (lambda () (and (not (equal (agent-workspace-telegram-test-agents-topic--thread) thread))
                                           (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken")))
                           "a new topic, its messages")
      (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id)) (agent-workspace-telegram-test-agents-topic--made))
                     (list agent-workspace-telegram-test-agents-topic--icon agent-workspace-telegram-test-agents-topic--icon)))
      (should (equal (plist-get (agent-workspace-telegram-group-agents "/proj/") :icon) agent-workspace-telegram-test-agents-topic--icon))
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2)))))

(ert-deftest agent-workspace-telegram-crew-agents/refused-said-once-not-asked-again ()
  "Telegram refusing to make the Agents topic: said once in Emacs, nothing
in General, not asked again with each change. An agent's topic made there
\(the bot may now): asked again, made, each agent's message posted."
  (agent-workspace-telegram-test-crew
    (let ((agent-workspace-telegram-test-presence-change-functions nil)
          (agent-workspace-telegram-crew-agents t)
          (agent-workspace-telegram-crew-agents-interval 0.1)
          (said nil)
          (agents-made (lambda () (seq-count (lambda (params) (equal (plist-get params :name) "Agents"))
                                             (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))))
      (agent-workspace-telegram-test-presence-set 'away)
      (push (cons "createForumTopic"
                  (lambda (params)
                    (if (equal (plist-get params :name) "Agents")
                        (list :ok nil :error_code 400 :description "Bad Request: not enough rights to create a topic")
                      (agent-workspace-telegram-test-bot--answer "createForumTopic" params))))
            agent-workspace-telegram-test-bot-replies)
      (cl-letf (((symbol-function 'message) (lambda (format-string &rest args)
                                              (push (apply #'format format-string args) said))))
        (unwind-protect
            (progn
              (agent-workspace-telegram-test-crew-link)
              (agent-workspace-telegram-test-wait (lambda () (= (funcall agents-made) 1)) "asked once")
              (agent-workspace-telegram-test-settle 0.3)
              (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working)
              (agent-workspace-telegram-test-settle 0.3)
              (agent-workspace-telegram-test-agents-topic--set "ada" :state 'desk)
              (agent-workspace-telegram-test-settle 0.3)
              (should (= (funcall agents-made) 1))
              (should (= (seq-count (lambda (text) (string-prefix-p "Telegram: no Agents topic" text)) said) 1))
              (should-not (agent-workspace-telegram-group-agents "/proj/"))
              (should (seq-every-p (lambda (params) (string-prefix-p "Linked to" (plist-get params :text)))
                                   (seq-remove (lambda (params) (plist-get params :message_thread_id))
                                               (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agents-topic--group))))
              (setq agent-workspace-telegram-test-bot-replies nil)
              (let ((eve (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'waking)))
                (setq agent-workspace-telegram-test-crew-agents (append agent-workspace-telegram-test-crew-agents (list eve)))
                (run-hook-with-args 'agent-workspace-change-functions eve 'created))
              (agent-workspace-telegram-test-agents-topic--posted "ada" "ken" "eve")
              (should (= (funcall agents-made) 2))
              (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 3)))
          (agent-workspace-telegram-test-presence-set 'here))))))

(ert-deftest agent-workspace-telegram-crew-agents/reopened-without-an-answer-the-same-topic ()
  "The crew back, its Agents topic kept closed (as a crew closing left it
before), its reopening unanswered (the network down): the same topic and
messages, none made again."
  (agent-workspace-telegram-test-agents-topic
    (let ((agents agent-workspace-telegram-test-crew-agents)
          (thread (agent-workspace-telegram-test-agents-topic--thread))
          (ids (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken"))))
      (setq agent-workspace-telegram-test-crew-agents nil)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (agent-workspace-telegram-test-agents-topic--edited "ken" 1)
      (agent-workspace-telegram-crew-listing--keep 'agents "/proj/" :closed t)
      (setq agent-workspace-telegram-test-crew-agents agents)
      ;; Its own reopening unanswered, not its agents' topics'.
      (push (cons "reopenForumTopic" (lambda (params)
                                       (if (equal (plist-get params :message_thread_id) thread)
                                           'network-error
                                         '(:ok t :result t))))
            agent-workspace-telegram-test-bot-replies)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'created))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-on "reopenForumTopic" thread)) "reopening")
      (agent-workspace-telegram-test-agents-topic--edited "ada" 2)
      (agent-workspace-telegram-test-agents-topic--edited "ken" 2)
      (should (equal (agent-workspace-telegram-test-agents-topic--thread) thread))
      (should (equal (list (agent-workspace-telegram-test-agents-topic--id "ada") (agent-workspace-telegram-test-agents-topic--id "ken")) ids))
      (should (= (seq-count (lambda (params) (equal (plist-get params :name) "Agents"))
                            (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))
                 1))
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2)))))

;; ====== ITS BUTTONS, AND WRITING THERE ======

(defun agent-workspace-telegram-test-agents-topic--press (name action)
  "Press ACTION's button on agent NAME's message in the Agents topic: the
popup the press was answered with (nil: none)."
  (agent-workspace-telegram-test-bot-press (format "card:%s:%s" action name) (agent-workspace-telegram-test-agents-topic--id name) :chat agent-workspace-telegram-test-group)
  (let* ((id (format "cb%d" agent-workspace-telegram-test-bot--update-id))
         (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                      (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")))))
    (agent-workspace-telegram-test-wait answer "the press answered")
    (plist-get (funcall answer) :text)))

(defun agent-workspace-telegram-test-agents-topic--in-topic (name)
  "The messages sent to agent NAME's topic: their params, oldest first."
  (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agents-topic--group (agent-workspace-telegram-test-crew-thread name)))

(defun agent-workspace-telegram-test-agents-topic--asked (name regexp)
  "Wait until a message matching REGEXP is sent to agent NAME's topic: its
params, and its buttons' row as (LABEL . DATA)."
  (let ((find (lambda () (seq-find (lambda (params) (string-match-p regexp (plist-get params :text)))
                                   (agent-workspace-telegram-test-agents-topic--in-topic name)))))
    (agent-workspace-telegram-test-wait find (format "asked in %s's topic" name))
    (let ((params (funcall find)))
      (list params (car (agent-workspace-telegram-test-agents-topic--buttons params))))))

(ert-deftest agent-workspace-telegram-crew-agents/its-buttons-as-a-card-s-in-a-popup ()
  "A button on an agent's message does what a card's does, the room told;
what it did shows in the press's popup, nothing posted in the Agents
topic nor the agent's. /status in its topic: its card, as before."
  (agent-workspace-telegram-test-agents-topic
    (let ((ada (length (agent-workspace-telegram-test-agents-topic--in-topic "ada")))
          (ken (length (agent-workspace-telegram-test-agents-topic--in-topic "ken"))))
      (should (equal (agent-workspace-telegram-test-agents-topic--press "ken" "sleep") "ken is asleep now."))
      (should (member '(sleep "ken") agent-workspace-telegram-test-crew-done))
      (should (member '(room :kind you :to "ken" :text "put to sleep  (from Telegram)") agent-workspace-telegram-test-crew-done))
      (should (equal (agent-workspace-telegram-test-agents-topic--press "ken" "wake") "ken is waking up."))
      (should (equal (agent-workspace-telegram-test-agents-topic--press "ada" "loop-on")
                     "ada loops now: once free, it takes the next ready issue of its role."))
      (should (equal (agent-workspace-telegram-test-agents-topic--press "ada" "stop") "ada isn't working: nothing to stop."))
      (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working)
      (should (equal (agent-workspace-telegram-test-agents-topic--press "ada" "stop") "Stopped ada's turn: its context is kept."))
      (should (member '(interrupt "ada") agent-workspace-telegram-test-crew-done))
      (agent-workspace-telegram-test-settle 0.2)
      (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2))
      (should (= (length (agent-workspace-telegram-test-agents-topic--in-topic "ada")) ada))
      (should (= (length (agent-workspace-telegram-test-agents-topic--in-topic "ken")) ken)))
    (agent-workspace-telegram-test-bot-message "/status" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-match-p "\n\n<i>updated [0-9:]+</i>\\'" (plist-get params :text)))
                                              (agent-workspace-telegram-test-agents-topic--in-topic "ada")))
                         "ada's card in its topic")))

(ert-deftest agent-workspace-telegram-crew-agents/its-question-asked-in-the-agent-s-topic ()
  "Reset on ada working, Sleep on ken asking you: asked first in the
agent's own topic with its buttons, the popup saying so, nothing done
yet nor posted in the Agents topic; Reset there: started again, said
under it; Cancel: nothing."
  (agent-workspace-telegram-test-agents-topic
    (agent-workspace-telegram-test-agents-topic--set "ada" :state 'working)
    (should (equal (agent-workspace-telegram-test-agents-topic--press "ada" "reset") "Asked in ada's topic."))
    (should-not (member '(restart "ada") agent-workspace-telegram-test-crew-done))
    (pcase-let ((`(,question ,buttons) (agent-workspace-telegram-test-agents-topic--asked "ada" "\\`ada is working: reset it anyway\\? ")))
      (should (equal (mapcar #'car buttons) '("Reset" "Cancel")))
      (agent-workspace-telegram-test-bot-press (cdar buttons) (plist-get question :message_id) :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-wait (lambda () (member '(restart "ada") agent-workspace-telegram-test-crew-done)) "reset")
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params)
                                                  (and (equal (plist-get params :message_id) (plist-get question :message_id))
                                                       (string-suffix-p "✓ ada started again, fresh (its turn cut)"
                                                                        (plist-get params :text))))
                                                (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
                           "said under it"))
    (agent-workspace-telegram-test-agents-topic--set "ken" :state 'hand)
    (should (equal (agent-workspace-telegram-test-agents-topic--press "ken" "sleep") "Asked in ken's topic."))
    (pcase-let ((`(,question ,buttons) (agent-workspace-telegram-test-agents-topic--asked "ken" "\\`ken is asking you something: put it to sleep anyway\\? ")))
      (should (equal (mapcar #'car buttons) '("Sleep" "Cancel")))
      (agent-workspace-telegram-test-bot-press (cdadr buttons) (plist-get question :message_id) :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params)
                                                  (and (equal (plist-get params :message_id) (plist-get question :message_id))
                                                       (string-suffix-p "✓ Not put to sleep" (plist-get params :text))))
                                                (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
                           "cancelled"))
    (should-not (member '(sleep "ken") agent-workspace-telegram-test-crew-done))
    (should (= (length (agent-workspace-telegram-test-agents-topic--posts)) 2))))

(ert-deftest agent-workspace-telegram-crew-agents/its-buttons-errors-in-a-popup ()
  "A button on an agent's message for an agent gone, its crew closed, or in
a group no longer linked: said in the popup, nothing done nor posted."
  (agent-workspace-telegram-test-agents-topic
    (let ((ken (agent-workspace-telegram-test-agents-topic--id "ken"))
          (sent (length (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agents-topic--group))))
      (setq agent-workspace-telegram-test-crew-agents (list (agent-workspace-telegram-test-crew-agent "ada")))
      (should (equal (agent-workspace-telegram-test-agents-topic--press "ken" "reset") "ken is no longer in crew · proj."))
      (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
        (should (equal (agent-workspace-telegram-test-agents-topic--press "ada" "wake")
                       "crew · proj isn't open in Emacs: open it (M-x agent-workspace-open in its project) first.")))
      (let ((thread (agent-workspace-telegram-test-agents-topic--thread)))
        (agent-workspace-telegram-groups--unlink "/proj/")
        (agent-workspace-telegram-test-bot-press "card:sleep:ken" ken :chat agent-workspace-telegram-test-group :thread thread))
      (agent-workspace-telegram-test-wait (lambda () (member "This group isn't linked to a crew any more."
                                              (mapcar (lambda (params) (plist-get params :text))
                                                      (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery"))))
                           "the unlinked group's popup")
      (agent-workspace-telegram-test-settle 0.2)
      (should (= (length (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agents-topic--group)) sent)))
    (should-not (seq-some (lambda (done) (memq (car done) '(sleep wake restart))) agent-workspace-telegram-test-crew-done))))

(ert-deftest agent-workspace-telegram-crew-agents/written-there-to-an-agent ()
  "In the Agents topic: a reply to an agent's message, to that agent; #name
to that agent; anything else, how."
  (agent-workspace-telegram-test-agents-topic
    (agent-workspace-telegram-test-bot-message "fix the lexer" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-agents-topic--thread)
                                :reply-to (agent-workspace-telegram-test-agents-topic--id "ken"))
    (agent-workspace-telegram-test-bot-handled)
    (agent-workspace-telegram-test-bot-message "#ada build it" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-agents-topic--thread))
    (agent-workspace-telegram-test-bot-handled)
    (should (equal (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
                           (reverse (seq-filter (lambda (done) (eq (car done) 'send)) agent-workspace-telegram-test-crew-done)))
                   '(("ken" "[Telegram] fix the lexer") ("ada" "[Telegram] build it"))))
    (agent-workspace-telegram-test-bot-message "hello?" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-agents-topic--thread))
    (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-prefix-p "To reach an agent" (plist-get params :text)))
                                              (agent-workspace-telegram-test-agents-topic--posts)))
                         "how, said")
    (should (= (seq-count (lambda (done) (eq (car done) 'send)) agent-workspace-telegram-test-crew-done) 2))))

;; ====== AN AGENT WITHOUT A THREAD ======

(defmacro agent-workspace-telegram-test-agents-topic--threadless (names &rest body)
  "BODY with the stand-in crew's sessions
\(`agent-workspace-telegram-test-crew-sessions': `ada-session', `ken-session',
you away), the Agents topic on, each agent's message posted there; the agents of
NAMES without a thread of their own."
  (declare (indent 1))
  `(agent-workspace-telegram-test-crew-sessions
     (cl-letf (((symbol-function 'agent-workspace-telegram-crew-thread-open-p)
                (lambda (agent) (not (member (plist-get agent :name) ,names)))))
       (let ((agent-workspace-telegram-crew-agents t))
         (agent-workspace-telegram-crew-listing-catch-up 'agents)
         (agent-workspace-telegram-test-agents-topic--posted "ada" "ken")
         ,@body))))

(defun agent-workspace-telegram-test-agents-topic--turn (session text &optional stop)
  "A turn of SESSION's, not from Telegram: TEXT said, then its end (STOP
its stop reason, default end_turn)."
  (agent-workspace-telegram-test-session-fire session 'input-submitted :prompt "next issue")
  (agent-workspace-telegram-test-session-fire session 'agent-message-chunk :text-chunk text)
  (agent-workspace-telegram-test-session-fire session 'turn-complete :stop-reason (or stop "end_turn")))

(defun agent-workspace-telegram-test-agents-topic--said (thread)
  "What the bot said in THREAD of the crew's group, oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agents-topic--group thread)))

(defun agent-workspace-telegram-test-agents-topic--shows (name regexp)
  "Wait until agent NAME's message was last edited to match REGEXP."
  (agent-workspace-telegram-test-wait (lambda () (when-let* ((last (car (last (agent-workspace-telegram-test-agents-topic--edits name)))))
                                    (string-match-p regexp (plist-get last :text))))
                       (format "%s's message showing %s" name regexp)))

(ert-deftest agent-workspace-telegram-crew-agents/without-a-thread-its-answer-on-its-message ()
  "Away, ada without a thread: a turn's answer on its message, in short,
at its end, at once; nothing in its topic (no live message, no answer).
ken, with one: in its topic, its message without an answer. Cancelled:
said under it. Its thread made (💬 Chat): the answer there in full,
after its first line; its message without it."
  (agent-workspace-telegram-test-agents-topic--threadless '("ada")
    (let* ((ada (agent-workspace-telegram-test-crew-agent "ada"))
           (thread (agent-workspace-telegram-test-crew-thread "ada"))
           (before (agent-workspace-telegram-test-agents-topic--said thread)))
      (agent-workspace-telegram-test-agents-topic--turn ada-session "Fixed the parser test: the lexer dropped its last token.\n\nWhat changed:\n- lexer.rs")
      (agent-workspace-telegram-test-agents-topic--shows "ada" "\nloop off\n\n💬 Fixed the parser test: the lexer dropped its last token\\.\\'")
      (agent-workspace-telegram-test-agents-topic--turn ken-session "Reviewed it.")
      (agent-workspace-telegram-test-wait (lambda () (member "Reviewed it." (agent-workspace-telegram-test-agents-topic--said (agent-workspace-telegram-test-crew-thread "ken"))))
                           "ken's answer in its topic")
      (agent-workspace-telegram-test-settle 0.2)
      (should (equal (agent-workspace-telegram-test-agents-topic--said thread) before))
      (should-not (seq-some (lambda (params) (string-search "💬" (plist-get params :text))) (agent-workspace-telegram-test-agents-topic--edits "ken")))
      (agent-workspace-telegram-test-agents-topic--turn ada-session "Half the suite ran.\n\n200 passed so far." "cancelled")
      (agent-workspace-telegram-test-agents-topic--shows "ada" "\n\n💬 Half the suite ran\\.\n\nCancelled\\.\\'")
      (should (equal (agent-workspace-telegram-test-agents-topic--said thread) before))
      ;; 💬 Chat: its thread made.
      (agent-workspace-telegram-crew-topics--put "/proj/" "ada" nil)
      (agent-workspace-telegram-crew-topic ada #'ignore)
      (agent-workspace-telegram-test-wait (lambda () (let ((new (agent-workspace-telegram-test-crew-thread "ada")))
                                        (and new (member "Half the suite ran.\n\n200 passed so far.\n\nCancelled."
                                                         (agent-workspace-telegram-test-agents-topic--said new)))))
                           "the answer in full in its new thread")
      (should (equal (agent-workspace-telegram-test-agents-topic--said (agent-workspace-telegram-test-crew-thread "ada"))
                     '("Write here to talk to ada (builder)." "Half the suite ran.\n\n200 passed so far.\n\nCancelled.")))
      (agent-workspace-telegram-test-agents-topic--shows "ada" "\nloop off\\'"))))

(ert-deftest agent-workspace-telegram-crew-agents/without-a-thread-whatever-your-presence ()
  "ada without a thread, you at Emacs: a turn's answer kept, its message
not edited; away, it shows. A turn you started from Telegram: answers
where you wrote, its message as it was. Its thread reopened: the answer
kept posted there in full, once."
  (agent-workspace-telegram-test-agents-topic--threadless '("ada")
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (agent-workspace-telegram-test-presence-set 'here)
      (agent-workspace-telegram-crew-listing-catch-up 'agents)
      (agent-workspace-telegram-test-agents-topic--shows "ada" "\nloop off\n\n<i>not updated since [0-9:]+: you're at Emacs</i>\\'")
      (let ((edits (length (agent-workspace-telegram-test-agents-topic--edits "ada"))))
        (agent-workspace-telegram-test-agents-topic--turn ada-session "Merged it.\n\nThe suite passed.")
        (agent-workspace-telegram-test-settle 0.2)
        (should (= (length (agent-workspace-telegram-test-agents-topic--edits "ada")) edits)))
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-crew-listing-catch-up 'agents)
      (agent-workspace-telegram-test-agents-topic--shows "ada" "\n\n💬 Merged it\\.\\'")
      ;; Yours from Telegram: where you wrote (General, labelled: its
      ;; thread isn't open).
      (agent-workspace-telegram-test-bot-message "#ada how far?" :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-bot-handled)
      (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "Halfway.")
      (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "end_turn")
      (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (and (not (plist-get params :message_thread_id))
                                                                     (string-search "ada (builder)" (plist-get params :text))
                                                                     (string-search "Halfway." (plist-get params :text))))
                                                (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agents-topic--group)))
                           "its answer in General")
      (should-not (member "Halfway." (agent-workspace-telegram-test-agents-topic--said thread)))
      (agent-workspace-telegram-test-settle 0.2)
      (should (string-suffix-p "\n\n💬 Merged it." (plist-get (car (last (agent-workspace-telegram-test-agents-topic--edits "ada"))) :text)))
      ;; 💬 Chat: its thread reopened.
      (agent-workspace-telegram-crew-topics--close "/proj/" "ada")
      (agent-workspace-telegram-crew-topic ada #'ignore)
      (agent-workspace-telegram-test-wait (lambda () (member "Merged it.\n\nThe suite passed." (agent-workspace-telegram-test-agents-topic--said thread)))
                           "the answer in full in its thread")
      (agent-workspace-telegram-test-agents-topic--shows "ada" "\nloop off\\'")
      (agent-workspace-telegram-crew-topic ada #'ignore)
      (agent-workspace-telegram-crew-topics--close "/proj/" "ada")
      (agent-workspace-telegram-crew-topic ada #'ignore)
      (agent-workspace-telegram-test-settle 0.2)
      (should (= (seq-count (lambda (text) (equal text "Merged it.\n\nThe suite passed.")) (agent-workspace-telegram-test-agents-topic--said thread))
                 1)))))

;;; agent-workspace-telegram-crew-agents-tests.el ends here
