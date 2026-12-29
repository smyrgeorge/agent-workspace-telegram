;;; agent-workspace-telegram-commands-tests.el --- Tests for Agent workspace Telegram: commands  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-commands.el, on the stand-in Telegram and crew (the
;; test helper), the bot paired: /status (what waits for you, sent again with
;; its buttons; each crew, its group, its agents; your presence), /away, /quiet,
;; /here, /help, an unknown command; the commands registered with Telegram.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defmacro agent-workspace-telegram-test-commands (&rest body)
  "BODY on the stand-in Telegram, the bot paired, from here."
  (declare (indent 0))
  `(agent-workspace-telegram-test-with
     (agent-workspace-telegram-test-bot-paired)
     (let ((agent-workspace-telegram-test-presence-change-functions nil))
       (agent-workspace-telegram-test-presence-set 'here)
       (unwind-protect (progn ,@body)
         (agent-workspace-telegram-test-presence-set 'here)))))

(defun agent-workspace-telegram-test-commands--say (command)
  "Send COMMAND to the bot; what it answers (its last message's text)."
  (let ((before (length agent-workspace-telegram-test-bot-sent)))
    (agent-workspace-telegram-test-bot-message command)
    (agent-workspace-telegram-test-wait (lambda () (> (length agent-workspace-telegram-test-bot-sent) before)) command)
    (agent-workspace-telegram-test-settle 0.05)
    (plist-get (nth (- (length agent-workspace-telegram-test-bot-sent) before 1) agent-workspace-telegram-test-bot-sent) :text)))

;; ====== YOUR PRESENCE ======

(ert-deftest agent-workspace-telegram-commands/away-quiet-here ()
  (agent-workspace-telegram-test-commands
    (should (equal (agent-workspace-telegram-test-commands--say "/away back at 15:00") "Away (back at 15:00): what needs you comes here."))
    (should (eq (agent-workspace-telegram-test-presence) 'away))
    (should (equal (plist-get (agent-workspace-telegram-test-presence-info) :note) "back at 15:00"))
    (should (eq (plist-get (agent-workspace-telegram-test-presence-info) :by) 'telegram))
    (should (string-prefix-p "Quiet until 08:00" (agent-workspace-telegram-test-commands--say "/quiet 08:00")))
    (should (eq (agent-workspace-telegram-test-presence) 'quiet))
    (should (string-prefix-p "Until when?" (agent-workspace-telegram-test-commands--say "/quiet someday")))
    (should (string-prefix-p "Here:" (agent-workspace-telegram-test-commands--say "/here")))
    (should (eq (agent-workspace-telegram-test-presence) 'here))))

(ert-deftest agent-workspace-telegram-commands/presence-not-kept ()
  "Your presence not kept here (`agent-workspace-telegram-presence-function' and
`agent-workspace-telegram-presence-set-function' nil, their defaults): /away,
/quiet and /here say so, nothing set; /status says nothing of you."
  (agent-workspace-telegram-test-commands
    (let ((agent-workspace-telegram-presence-function nil)
          (agent-workspace-telegram-presence-set-function nil))
      (dolist (command '("/away back at 15:00" "/quiet 2h" "/here"))
        (should (equal (agent-workspace-telegram-test-commands--say command) "Your presence isn't kept in this Emacs.")))
      (should (eq (agent-workspace-telegram-test-presence) 'here))
      (should-not (string-search "You:" (agent-workspace-telegram-status-text nil))))))

(ert-deftest agent-workspace-telegram-commands/presence-changes-told ()
  "Whoever keeps your presence tells the crew's side of each change
\(`agent-workspace-telegram-presence-changed'): each of
`agent-workspace-telegram-presence-change-functions' called with (OLD NEW),
one failing said, the others told still."
  (let ((told nil))
    (agent-workspace-telegram-test-commands
      (let ((agent-workspace-telegram-test-presence-change-functions (list #'agent-workspace-telegram-presence-changed))
            (agent-workspace-telegram-presence-change-functions
             (list (lambda (_old _new) (error "Broken"))
                   (lambda (old new) (push (list old new) told))))
            (inhibit-message t))
        (agent-workspace-telegram-test-presence-set 'away)
        (agent-workspace-telegram-test-presence-set 'quiet :until (time-add nil 3600))
        (agent-workspace-telegram-test-presence-set 'here)))
    (should (equal (reverse told) '((here away) (away quiet) (quiet here))))))

(ert-deftest agent-workspace-telegram-commands/quiet-until ()
  "/quiet's end: a while (2h, 30m) from now, or a time's next (08:00);
anything else, none."
  (let ((now (float-time)))
    (should (< (abs (- (float-time (agent-workspace-telegram--quiet-until "2h")) (+ now 7200))) 5))
    (should (< (abs (- (float-time (agent-workspace-telegram--quiet-until " 30m ")) (+ now 1800))) 5))
    (let ((then (agent-workspace-telegram--quiet-until "08:00")))
      (should (equal (format-time-string "%H:%M" then) "08:00"))
      (should (< now (float-time then) (+ now 86401))))
    (should-not (agent-workspace-telegram--quiet-until "someday"))))

;; ====== /STATUS ======

(ert-deftest agent-workspace-telegram-commands/status ()
  "What waits for you, sent again below with its buttons (the earlier
one's gone); each crew open, its group, its agents; your presence."
  (agent-workspace-telegram-test-crew
    (let ((agent-workspace-telegram-test-presence-change-functions nil)
          (waits t))
      (agent-workspace-telegram-test-presence-set 'here)
      (cl-letf (((symbol-function 'agent-workspace-state-text)
                 (lambda (agent) (if (equal (plist-get agent :name) "ada") "working" "at the desk"))))
        (agent-workspace-telegram-bot-send "Allow npm install?" :buttons '(("Allow")) :still (lambda () waits))
        (agent-workspace-telegram-bot-send "Answered already" :buttons '(("Yes")) :still (lambda () nil))
        (agent-workspace-telegram-test-wait (lambda () (= (length agent-workspace-telegram-test-bot-sent) 2)) "both sent")
        (let ((first-id (plist-get (car (last agent-workspace-telegram-test-bot-sent)) :message_id))
              (text (agent-workspace-telegram-test-commands--say "/status")))
          (should (string-prefix-p "Waiting on you: 1 (sent again below)." text))
          (should (string-search "crew · proj (no group: /link in one):\n• ada (builder): working\n• ken (reviewer): at the desk" text))
          (should (string-suffix-p "You: here." text))
          (agent-workspace-telegram-test-wait (lambda () (equal (plist-get (agent-workspace-telegram-test-bot-last-sent) :text) "Allow npm install?"))
                               "sent again")
          (should (plist-get (agent-workspace-telegram-test-bot-last-sent) :reply_markup))
          (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageText")) "the first one's gone")
          (should (equal (plist-get (car (agent-workspace-telegram-test-bot-calls-of "editMessageText")) :message_id) first-id)))
        (agent-workspace-telegram-test-crew-link)
        (should (string-search "crew · proj (Crew proj):" (agent-workspace-telegram-status-text nil)))))))

(ert-deftest agent-workspace-telegram-commands/status-a-worker ()
  "A worker in /status: worker with no issue, its role with one."
  (agent-workspace-telegram-test-crew
    (let ((bob (agent-workspace-telegram-test-crew-worker "bob")))
      (cl-letf (((symbol-function 'agent-workspace-state-text) (lambda (_agent) "at the desk")))
        (should (string-search "• bob (worker): at the desk" (agent-workspace-telegram-status-text nil)))
        (plist-put bob :role "builder")
        (should (string-search "• bob (builder): at the desk" (agent-workspace-telegram-status-text nil)))))))

(ert-deftest agent-workspace-telegram-commands/status-a-permission-as-it-is ()
  "A permission waiting in a crew with no group: its command as it is."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run ls **/*.el `x` **y**"
                                              :kind 'permission :title "ls **/*.el `x` **y**")
    (should (string-search "• ada (builder): wants to run\n<pre>ls **/*.el `x` **y**</pre>\n• ken"
                           (agent-workspace-telegram-bot-html (agent-workspace-telegram-status-text nil))))))

(ert-deftest agent-workspace-telegram-commands/status-no-crew ()
  (agent-workspace-telegram-test-commands
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (should (string-prefix-p "No crew is open in Emacs." (agent-workspace-telegram-status-text nil))))))

;; ====== /HELP, UNKNOWN, REGISTERED ======

(ert-deftest agent-workspace-telegram-commands/help-unknown-registered ()
  "/help lists them; an unknown one: said; registered with Telegram when the
bot starts."
  (agent-workspace-telegram-test-commands
    (let ((help (agent-workspace-telegram-test-commands--say "/help")))
      (dolist (command '("/status" "/pulse" "/away" "/quiet" "/here" "/help"))
        (should (string-search command help))))
    (should (equal (agent-workspace-telegram-test-commands--say "/launch") "Emacs doesn't know that command."))
    (let ((registered (car (agent-workspace-telegram-test-bot-calls-of "setMyCommands"))))
      (should registered)
      (should (equal (mapcar (lambda (c) (plist-get c :command)) (plist-get registered :commands))
                     '("status" "pulse" "away" "quiet" "here" "help"))))))

;;; agent-workspace-telegram-commands-tests.el ends here
