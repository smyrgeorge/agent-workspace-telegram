;;; agent-workspace-telegram-crew-cards-tests.el --- Tests for Agent workspace Telegram: crew-cards  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-cards.el, on the stand-in Telegram and crew
;; (the test helper): an agent's card, sent by /status in its
;; topic as a new message (its state and time, issue and its full title,
;; branch, step, changed files, loop, events; a raised hand, waiting), its
;; buttons as its state says; never posted by itself, pinned or edited.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-cards--group (plist-get agent-workspace-telegram-test-group :id))

(defmacro agent-workspace-telegram-test-crew-cards (&rest body)
  "BODY on the stand-in crew, its group linked; you here."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil))
       (agent-workspace-telegram-test-presence-set 'here)
       (cl-letf (((symbol-function 'agent-workspace-activity) (lambda (agent) (plist-get agent :activity)))
                 ((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where))))
         (agent-workspace-telegram-test-crew-link)
         ,@body))))

(defun agent-workspace-telegram-test-crew-cards--posts (name)
  "The cards sent to agent NAME's topic (their sendMessage's params),
oldest first."
  (seq-filter (lambda (params) (string-search "<i>updated " (plist-get params :text)))
              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-cards--group (agent-workspace-telegram-test-crew-thread name))))

(defun agent-workspace-telegram-test-crew-cards--status (name)
  "/status in agent NAME's topic: the card it sent, its params."
  (let ((before (length (agent-workspace-telegram-test-crew-cards--posts name))))
    (agent-workspace-telegram-test-bot-message "/status" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-thread name))
    (agent-workspace-telegram-test-wait (lambda () (> (length (agent-workspace-telegram-test-crew-cards--posts name)) before)) (format "%s's card sent" name))
    (car (last (agent-workspace-telegram-test-crew-cards--posts name)))))

(defun agent-workspace-telegram-test-crew-cards--buttons (params)
  "The buttons PARAMS' message carries: rows of (LABEL . DATA)."
  (mapcar (lambda (row) (mapcar (lambda (b) (cons (plist-get b :text) (plist-get b :callback_data))) row))
          (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun agent-workspace-telegram-test-crew-cards--set (name &rest props)
  "Agent NAME's PROPS set, as agent-workspace does: its state changed
told, then the change."
  (let* ((agent (agent-workspace-telegram-test-crew-agent name))
         (old (plist-get agent :state)))
    (while props
      (plist-put agent (pop props) (pop props)))
    (unless (eq old (plist-get agent :state))
      (run-hook-with-args 'agent-workspace-state-change-functions agent old (plist-get agent :state)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

;; ====== /STATUS IN ITS TOPIC ======

(ert-deftest agent-workspace-telegram-crew-cards/status-a-new-message-never-pinned-nor-edited ()
  "Linked: no card posted, nothing pinned; the agent changing edits
nothing. /status in its topic: its card as it is now, a new message
there with its buttons for it, each /status another.  A worker's says its
loop, with its button; another agent has none."
  (agent-workspace-telegram-test-crew-cards
    (agent-workspace-telegram-test-crew-cards--set "ada" :state 'working :since (float-time))
    (run-hook-with-args 'agent-workspace-room-post-functions "/proj/" '(:kind event :agent "ci" :to "ada" :text "build failed"))
    (agent-workspace-telegram-test-settle 0.3)
    (should-not (agent-workspace-telegram-test-crew-cards--posts "ada"))
    (should-not (agent-workspace-telegram-test-crew-cards--posts "ken"))
    (should-not (agent-workspace-telegram-test-bot-calls-of "pinChatMessage"))
    (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
    (let ((ken (agent-workspace-telegram-test-crew-cards--status "ken")))
      (should (equal (plist-get ken :parse_mode) "HTML"))
      (should (string-match-p "\\`🪑 at the desk · just now\n\n<i>updated [0-9][0-9]:[0-9][0-9]</i>\\'"
                              (plist-get ken :text)))
      (should (equal (agent-workspace-telegram-test-crew-cards--buttons ken)
                     '((("✕ Close chat" . "card:close:ken"))
                       (("💤 Sleep" . "card:sleep:ken"))
                       (("↺ Reset" . "card:reset:ken"))))))
    (agent-workspace-telegram-test-crew-cards--set "ada" :state 'working :since (- (float-time) 750)
                           :issue "proj-7" :issue-title "Fix the lexer's last token & its <tests> at the end of the file, in every mode"
                           :branch "feat/proj-7-lexer" :where '("src/lexer.rs" . 120)
                           :activity '(:changed ("src/lexer.rs" "tests/lexer_test.rs" "README.md" "docs/a.md" "docs/b.md"))
                           :worker t :loop t :events 2)
    (let ((ada (agent-workspace-telegram-test-crew-cards--status "ada")))
      (should (string-prefix-p
               (concat "⚙️ working · 12m\n"
                       "📋 proj-7 Fix the lexer's last token &amp; its &lt;tests&gt; at the end of the file, in every mode\n"
                       "⑂ feat/proj-7-lexer\n"
                       "📍 src/lexer.rs:120\n"
                       "📝 lexer.rs, lexer_test.rs, README.md and 2 more\n"
                       "🔁 loop on\n"
                       "✉ 2 events waiting\n\n<i>updated ")
               (plist-get ada :text)))
      (should (equal (agent-workspace-telegram-test-crew-cards--buttons ada)
                     '((("✕ Close chat" . "card:close:ada"))
                       (("💤 Sleep" . "card:sleep:ada") ("⏸ Loop off" . "card:loop-off:ada"))
                       (("↺ Reset" . "card:reset:ada") ("⏹ Stop" . "card:stop:ada"))))))
    (agent-workspace-telegram-test-crew-cards--set "ada" :state 'done)
    (agent-workspace-telegram-test-settle 0.2)
    (should (string-prefix-p "✅ done · " (plist-get (agent-workspace-telegram-test-crew-cards--status "ada") :text)))
    (should (= (length (agent-workspace-telegram-test-crew-cards--posts "ada")) 2))
    (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
    (should-not (agent-workspace-telegram-test-bot-calls-of "pinChatMessage"))))

(ert-deftest agent-workspace-telegram-crew-cards/hand-waiting-asleep ()
  "A raised hand: ✋, what it asks, Stop; waiting on its background work:
⏳ on what; asleep: Wake instead of Sleep, no Stop."
  (agent-workspace-telegram-test-crew-cards
    (agent-workspace-telegram-test-crew-cards--set "ada" :state 'hand :ask '(:key 1 :text "wants to run npm install"))
    (let ((card (agent-workspace-telegram-test-crew-cards--status "ada")))
      (should (string-prefix-p "✋ wants to run npm install · just now\n" (plist-get card :text)))
      (should (assoc "⏹ Stop" (nth 2 (agent-workspace-telegram-test-crew-cards--buttons card)))))
    (agent-workspace-telegram-test-crew-cards--set "ada" :state 'waiting :ask '(:text "waiting on 2 commands"))
    (let ((card (agent-workspace-telegram-test-crew-cards--status "ada")))
      (should (string-prefix-p "⏳ waiting on 2 commands · just now\n" (plist-get card :text)))
      (should-not (assoc "⏹ Stop" (nth 2 (agent-workspace-telegram-test-crew-cards--buttons card)))))
    (agent-workspace-telegram-test-crew-cards--set "ada" :state 'asleep :ask nil)
    (let ((card (agent-workspace-telegram-test-crew-cards--status "ada")))
      (should (string-prefix-p "🌙 asleep · just now\n" (plist-get card :text)))
      (should (equal (caadr (agent-workspace-telegram-test-crew-cards--buttons card)) '("🌅 Wake" . "card:wake:ada"))))))

;;; agent-workspace-telegram-crew-cards-tests.el ends here
