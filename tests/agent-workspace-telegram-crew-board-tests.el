;;; agent-workspace-telegram-crew-board-tests.el --- Tests for Agent workspace Telegram: crew-board  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-board.el, on the stand-in Telegram and crew
;; (the test helper): a linked crew's board, sent by /status in
;; its group's General as a new message (each agent's state and time,
;; issue, step, changed files, loop; a raised hand, stuck; the ready
;; issues), never posted by itself, pinned or edited; the issues' full
;; titles, cut past a message's limit, past it still each agent brief; the
;; crew not open, none ready; /status in the bot's chat.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-board--group (plist-get agent-workspace-telegram-test-group :id))

(defvar agent-workspace-telegram-test-crew-board--ready 'none
  "The stand-in crew's ready issues, as `agent-workspace-issues-ready' gives
them.")

(defmacro agent-workspace-telegram-test-crew-board (&rest body)
  "BODY on the stand-in crew, its group linked; a working agent's state
said as agent-workspace says it (\"working on proj-7\")."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-crew-board--ready 'none)
           (stand-in-said (symbol-function 'agent-workspace-state-text)))
       (cl-letf (((symbol-function 'agent-workspace-state-text)
                  (lambda (agent)
                    (if (eq (plist-get agent :state) 'working)
                        (if-let* ((issue (plist-get agent :issue))) (format "working on %s" issue) "working")
                      (funcall stand-in-said agent))))
                 ((symbol-function 'agent-workspace-activity) (lambda (agent) (plist-get agent :activity)))
                 ((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where)))
                 ((symbol-function 'agent-workspace-issues-ready) (lambda (_) agent-workspace-telegram-test-crew-board--ready)))
         (agent-workspace-telegram-test-crew-link)
         ,@body))))

(defun agent-workspace-telegram-test-crew-board--posts ()
  "The boards sent to the group's General (their sendMessage's params),
oldest first."
  (seq-filter (lambda (params) (and (not (plist-get params :message_thread_id))
                                    (string-prefix-p "<b>crew · proj</b>" (plist-get params :text))))
              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-board--group)))

(defun agent-workspace-telegram-test-crew-board--status ()
  "/status in the group's General: the board it sent, its params."
  (let ((before (length (agent-workspace-telegram-test-crew-board--posts))))
    (agent-workspace-telegram-test-bot-message "/status" :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-wait (lambda () (> (length (agent-workspace-telegram-test-crew-board--posts)) before)) "the board sent")
    (car (last (agent-workspace-telegram-test-crew-board--posts)))))

(defun agent-workspace-telegram-test-crew-board--set (name &rest props)
  "Agent NAME's PROPS set, as agent-workspace does: its state changed
told, then the change."
  (let* ((agent (agent-workspace-telegram-test-crew-agent name))
         (old (plist-get agent :state)))
    (while props
      (plist-put agent (pop props) (pop props)))
    (unless (eq old (plist-get agent :state))
      (run-hook-with-args 'agent-workspace-state-change-functions agent old (plist-get agent :state)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

;; ====== /STATUS ======

(ert-deftest agent-workspace-telegram-crew-board/status-a-new-message-never-pinned-nor-edited ()
  "Linked: no board posted, nothing pinned; the crew changing edits
nothing. /status in General: the board as it is now, a new message there,
each /status another."
  (agent-workspace-telegram-test-crew-board
    (agent-workspace-telegram-test-crew-board--set "ada" :state 'working :since (float-time))
    (agent-workspace-telegram-test-settle 0.3)
    (should-not (agent-workspace-telegram-test-crew-board--posts))
    (should-not (agent-workspace-telegram-test-bot-calls-of "pinChatMessage"))
    (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
    (let ((post (agent-workspace-telegram-test-crew-board--status)))
      (should (equal (plist-get post :parse_mode) "HTML"))
      (should-not (plist-get post :message_thread_id))
      (should (string-match-p "\\`<b>crew · proj</b> · updated [0-9][0-9]:[0-9][0-9]\n\n" (plist-get post :text)))
      (should (string-search "🔵 <b>ada</b> · builder\n⚙️ working · just now" (plist-get post :text)))
      (should (string-search "🟣 <b>ken</b> · reviewer\n🪑 at the desk · " (plist-get post :text))))
    (agent-workspace-telegram-test-crew-board--set "ada" :state 'working :since (- (float-time) 750)
                           :issue "proj-7" :issue-title "Fix the lexer's last token at the end of the file, and its tests"
                           :where '("src/lexer.rs" . 120) :activity '(:changed ("src/lexer.rs" "tests/lexer.rs"))
                           :worker t :loop t)
    (agent-workspace-telegram-test-settle 0.2)
    (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
    (let ((post (agent-workspace-telegram-test-crew-board--status)))
      (should (= (length (agent-workspace-telegram-test-crew-board--posts)) 2))
      (should (string-search
               (concat "🔵 <b>ada</b> · builder\n⚙️ working · 12m\n"
                       "📋 proj-7 Fix the lexer's last token at the end of the file, and its tests\n"
                       "📍 src/lexer.rs:120\n"
                       "📝 2 files changed · 🔁 loop on\n\n"
                       "🟣 <b>ken</b> · reviewer\n🪑 at the desk · ")
               (plist-get post :text)))
      ;; ken has a role of his own, so no loop; a worker's may be off.
      (should-not (string-search "loop off" (plist-get post :text))))
    (agent-workspace-telegram-test-crew-board--set "ada" :loop nil)
    (should (string-search "📝 2 files changed · loop off\n\n" (plist-get (agent-workspace-telegram-test-crew-board--status) :text)))
    (should-not (agent-workspace-telegram-test-bot-calls-of "pinChatMessage"))))

(ert-deftest agent-workspace-telegram-crew-board/hand-stuck-ready ()
  "A raised hand: ✋, what it asks, its topic's link; stuck: ⛔ and why;
under them the ready issues for the crew's roles, not the others' nor one
given to an agent meanwhile."
  (agent-workspace-telegram-test-crew-board
    (setq agent-workspace-telegram-test-crew-board--ready
          (list (list :id "proj-1" :title "Lexer & <parser>" :role "builder")
                (list :id "proj-2" :title "Review the lexer's last token at the end of the file, and its tests"
                      :role "reviewer")
                (list :id "proj-3" :title "Profile it" :role "profiler")
                (list :id "proj-4" :title "Given to ada" :role "builder" :given "ada")))
    (agent-workspace-telegram-test-crew-board--set "ken" :state 'hand :ask '(:key 1 :text "wants to run npm install"))
    (agent-workspace-telegram-test-crew-board--set "ada" :state 'stuck :issue "proj-7" :error "API Error: 500\nretrying")
    (let ((text (plist-get (agent-workspace-telegram-test-crew-board--status) :text)))
      (should (string-search "⛔ stuck: API Error: 500 · " text))
      (should (string-search (format "✋ wants to run npm install · just now · <a href=\"https://t.me/c/1500/%s\">its topic</a>"
                                     (agent-workspace-telegram-test-crew-thread "ken"))
                             text))
      (should (string-suffix-p "<b>Ready</b> (2)\n• proj-1 · builder: Lexer &amp; &lt;parser&gt;\n• proj-2 · reviewer: Review the lexer's last token at the end of the file, and its tests"
                               text)))))

(ert-deftest agent-workspace-telegram-crew-board/a-worker ()
  "A worker: worker with no issue, its role with one; with it in the crew,
the ready issues of every role a worker can take, not a lead's, nor those
of a role without labels, nor those with no role."
  (agent-workspace-telegram-test-crew-board
    (let ((bob (agent-workspace-telegram-test-crew-worker "bob")))
      (setq agent-workspace-telegram-test-crew-board--ready
            (list (list :id "proj-1" :title "Build it" :role "builder")
                  (list :id "proj-2" :title "Profile it" :role "profiler")
                  (list :id "proj-3" :title "Lead it" :role "lead")
                  (list :id "proj-4" :title "Write it" :role "scribe")
                  (list :id "proj-5" :title "Untriaged" :role nil)))
      (let ((text (plist-get (agent-workspace-telegram-test-crew-board--status) :text)))
        (should (string-search "🟢 <b>bob</b> · worker\n" text))
        (should (string-suffix-p "<b>Ready</b> (2)\n• proj-1 · builder: Build it\n• proj-2 · profiler: Profile it" text)))
      (agent-workspace-telegram-test-crew-takes bob "profiler" "proj-2")
      (let ((text (plist-get (agent-workspace-telegram-test-crew-board--status) :text)))
        (should (string-search "🟢 <b>bob</b> · profiler\n" text))
        (should (string-search "<b>Ready</b> (2)\n" text))))))

(ert-deftest agent-workspace-telegram-crew-board/the-crew-not-open-none-ready ()
  "The crew closed: said; none ready for its roles: said."
  (agent-workspace-telegram-test-crew-board
    (setq agent-workspace-telegram-test-crew-board--ready (list (list :id "proj-3" :title "Profile it" :role "profiler")))
    (should (string-suffix-p "\n\nReady: nothing for the crew's roles."
                             (plist-get (agent-workspace-telegram-test-crew-board--status) :text)))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (should (string-suffix-p "\n\nThe crew isn't open in Emacs." (agent-workspace-telegram-crew-board-text "/proj/"))))))

(ert-deftest agent-workspace-telegram-crew-board/too-long-the-titles-cut ()
  "A board too long for a message with the issues' full titles: their
titles cut, an agent's and a ready one's."
  (agent-workspace-telegram-test-crew-board
    (let ((title (concat "Fix the lexer's last token at the end of the file" (make-string 400 ?x))))
      (setq agent-workspace-telegram-test-crew-board--ready (list (list :id "proj-1" :title title :role "builder")))
      (dotimes (i 10)
        (setq agent-workspace-telegram-test-crew-agents
              (append agent-workspace-telegram-test-crew-agents
                      (list (list :name (format "a%d" i) :role "builder" :colour "green" :project "/proj/"
                                  :state 'desk :issue (format "proj-%d" i) :issue-title title)))))
      (should (>= (length (agent-workspace-telegram-crew-board--text "/proj/" (agent-workspace-telegram-crew-board--body "/proj/"))) 4000))
      (let ((text (agent-workspace-telegram-crew-board-text "/proj/")))
        (should (< (length text) 4000))
        (should-not (string-search title text))
        (should (string-search "🟢 <b>a9</b> · builder\n🪑 at the desk · just now\n📋 proj-9 Fix the lexer's last token at the end of the fi…\n"
                               text))
        (should (string-suffix-p "• proj-1 · builder: Fix the lexer's last token at the end of the fi…" text))))))

(ert-deftest agent-workspace-telegram-crew-board/too-long-still-each-agent-brief ()
  "A board too long for a message with the titles cut too: each agent's
name and state only."
  (agent-workspace-telegram-test-crew-board
    (let ((title (make-string 40 ?x)))
      (dotimes (i 60)
        (setq agent-workspace-telegram-test-crew-agents
              (append agent-workspace-telegram-test-crew-agents
                      (list (list :name (format "a%d" i) :role "builder" :colour "green" :project "/proj/"
                                  :state 'desk :issue (format "proj-%d" i) :issue-title title))))))
    (let ((text (agent-workspace-telegram-crew-board-text "/proj/")))
      (should (< (length text) 4000))
      (should (string-search "🟢 <b>a59</b> · builder\n🪑 at the desk · " text))
      (should-not (string-search "📋 proj-" text)))))

(ert-deftest agent-workspace-telegram-crew-board/status-in-the-bot-s-chat ()
  "/status in your chat with the bot: the status, then each linked crew's
board, a message of its own."
  (agent-workspace-telegram-test-crew-board
    (let ((you (plist-get agent-workspace-telegram-test-you :id)))
      (agent-workspace-telegram-test-bot-message "/status")
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-sent-to you)) 2)) "the status and the board")
      (pcase-let ((`(,status ,board) (agent-workspace-telegram-test-bot-sent-to you)))
        (should (string-search "crew · proj (Crew proj): its board below." (plist-get status :text)))
        (should (string-prefix-p "<b>crew · proj</b> · updated " (plist-get board :text)))
        (should (equal (plist-get board :parse_mode) "HTML"))))))

;;; agent-workspace-telegram-crew-board-tests.el ends here
