;;; agent-workspace-telegram-agent-tests.el --- Tests for Agent workspace Telegram: agent  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-agent.el and the agent command, on the stand-in
;; Telegram and crew (the test helper), its group linked, the bot paired, from
;; ada's session: send (to ada's topic, a reply there to ada; a file of the
;; project or the temp folder, not another; nothing while quiet; at most a few a
;; minute), ask (while away: options, several, a text written in the topic, no
;; answer in time; while here: refused), both with no crew open (ask runs the bot
;; while it waits; refused while another Emacs runs it), presence; anyone but a linked crew's
;; agent refused; what a crew's agent is told (how to answer a message from
;; Telegram, marked [Telegram]: short).  The script itself through emacsclient
;; to this test's Emacs: its output, its exit status, a wrong use, no Emacs.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-agent--group (plist-get agent-workspace-telegram-test-group :id))

(defmacro agent-workspace-telegram-test-agent (&rest body)
  "BODY with the stand-in crew linked, ada's session `ada-session' (Agent
UI's \"ada · builder\"), you away."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil)
           (agent-workspace-telegram--agent-sent nil)
           (ada-session (agent-workspace-telegram-test-buffer "ada · builder")))
       (with-current-buffer ada-session
         (setq major-mode 'agent-shell-mode)
         (setq-local agent-ui-session "ada · builder"))
       (plist-put (agent-workspace-telegram-test-crew-agent "ada") :buffer ada-session)
       (agent-workspace-telegram-test-crew-link)
       (agent-workspace-telegram-test-presence-set 'away)
       (unwind-protect (progn ,@body)
         (agent-workspace-telegram-test-presence-set 'here)
         (kill-buffer ada-session)))))

(cl-defun agent-workspace-telegram-test-agent--request (op &key (cwd default-directory) (file "") (photo "") multiple (timeout 600) text options (session "ada · builder"))
  "A request folder as the agent command writes it, from SESSION (Agent UI's
name; \"\": none, a script)."
  (let ((dir (file-name-as-directory (make-temp-file (agent-workspace-telegram-test-tmp-file "telegram/cmd-") t))))
    (with-temp-file (expand-file-name "request" dir)
      (insert (format "%s\n%s\n%s\n%s\n%s\n%s\n%s\n" op cwd file photo (if multiple "multiple" "") timeout session)))
    (with-temp-file (expand-file-name "text" dir) (insert (or text "")))
    (when options
      (with-temp-file (expand-file-name "options" dir) (insert (string-join options "\n") "\n")))
    dir))

(defun agent-workspace-telegram-test-agent--answer (dir)
  "DIR's answer: (STATUS OUT ERR), once its status is there."
  (agent-workspace-telegram-test-wait (lambda () (file-exists-p (expand-file-name "status" dir))) "the answer")
  (cl-flet ((read (name) (with-temp-buffer (insert-file-contents (expand-file-name name dir)) (buffer-string))))
    (list (string-to-number (read "status")) (read "out") (read "err"))))

(defun agent-workspace-telegram-test-agent--last ()
  "The last message the bot sent the crew's group: its params, waited for."
  (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agent--group (agent-workspace-telegram-test-crew-thread "ada")))
                       "sent to ada's topic")
  (car (last (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-agent--group))))

(defun agent-workspace-telegram-test-agent--press (label)
  (let* ((params (agent-workspace-telegram-test-agent--last))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-settle 0.1)))

;; ====== SEND ======

(ert-deftest agent-workspace-telegram-agent/send ()
  "Sent to ada's topic (no label: the topic says who); a reply to it goes
to ada, in ada's topic or out of it."
  (agent-workspace-telegram-test-agent
    (let ((dir (agent-workspace-telegram-test-agent--request "send" :text "The deploy is done")))
      (agent-workspace-telegram-agent-request dir)
      (should (equal (agent-workspace-telegram-test-agent--answer dir) '(0 "sent\n" "")))
      (let ((sent (agent-workspace-telegram-test-agent--last)))
        (should (equal (plist-get sent :text) "The deploy is done"))
        (should (equal (plist-get sent :message_thread_id) (agent-workspace-telegram-test-crew-thread "ada")))
        (agent-workspace-telegram-test-bot-message "thanks" :chat agent-workspace-telegram-test-group :reply-to (plist-get sent :message_id)
                                    :thread (agent-workspace-telegram-test-crew-thread "ada"))
        (agent-workspace-telegram-test-wait (lambda () (assq 'send agent-workspace-telegram-test-crew-done)) "to ada")
        (should (equal (assq 'send agent-workspace-telegram-test-crew-done) '(send "ada" "[Telegram] thanks" :submit t)))
        ;; Out of ada's topic, only the message it replies to says it's for ada.
        (agent-workspace-telegram-test-bot-message "and the docs?" :chat agent-workspace-telegram-test-group :reply-to (plist-get sent :message_id))
        (agent-workspace-telegram-test-wait (lambda () (member '(send "ada" "[Telegram] and the docs?" :submit t) agent-workspace-telegram-test-crew-done))
                                            "to ada, out of ada's topic")))))

(ert-deftest agent-workspace-telegram-agent/only-a-linked-crew-s-agent ()
  "A script, another session, a crew not linked: send and ask refused;
presence answered."
  (agent-workspace-telegram-test-agent
    (let ((other (agent-workspace-telegram-test-buffer "Claude")))
      (with-current-buffer other
        (setq major-mode 'agent-shell-mode)
        (setq-local agent-ui-session "Claude"))
      (unwind-protect
          (dolist (session '("" "Claude"))
            (dolist (op '("send" "ask"))
              (let ((dir (agent-workspace-telegram-test-agent--request op :text "hi" :session session)))
                (agent-workspace-telegram-agent-request dir)
                (pcase-let ((`(,status ,_ ,err) (agent-workspace-telegram-test-agent--answer dir)))
                  (should (= status 1))
                  (should (string-prefix-p "Only a crew's agents reach the user on Telegram" err))))))
        (kill-buffer other)))
    (let ((dir (agent-workspace-telegram-test-agent--request "presence" :session "")))
      (agent-workspace-telegram-agent-request dir)
      (should (equal (car (agent-workspace-telegram-test-agent--answer dir)) 0)))
    (agent-workspace-telegram-groups--unlink "/proj/")
    (let ((dir (agent-workspace-telegram-test-agent--request "send" :text "hi")))
      (agent-workspace-telegram-agent-request dir)
      (should (string-prefix-p "Only a crew's agents" (nth 2 (agent-workspace-telegram-test-agent--answer dir)))))
    (should-not (seq-some (lambda (params) (equal (plist-get params :text) "hi")) agent-workspace-telegram-test-bot-sent))))

(ert-deftest agent-workspace-telegram-agent/send-answered-once-telegram-has-it ()
  "send answers once Telegram took the message (its file read by then);
refused, exit 1 with Telegram's reason."
  (agent-workspace-telegram-test-agent
    (let* ((photo (make-temp-file "shot-" nil ".png"))
           (dir (agent-workspace-telegram-test-agent--request "send" :text "The chart" :photo photo)))
      (setq agent-workspace-telegram-test-bot-replies
            (list (cons "sendPhoto" '(:ok nil :error_code 400 :description "Bad Request: IMAGE_PROCESS_FAILED"))))
      (let ((inhibit-message t))
        (agent-workspace-telegram-agent-request dir))
      (should-not (file-exists-p (expand-file-name "status" dir)))
      (should (equal (agent-workspace-telegram-test-agent--answer dir)
                     '(1 "" "Telegram didn't take it: Bad Request: IMAGE_PROCESS_FAILED"))))))

(ert-deftest agent-workspace-telegram-agent/a-file-of-the-project-or-temp-only ()
  (agent-workspace-telegram-test-agent
    (let* ((project (file-name-as-directory (make-temp-file (agent-workspace-telegram-test-tmp-file "telegram/project-") t)))
           (inside (expand-file-name "shot.png" project))
           (outside (expand-file-name "~/.ssh/id_rsa")))
      (make-directory (expand-file-name ".git" project))
      (write-region "png" nil inside nil 'silent)
      (let ((dir (agent-workspace-telegram-test-agent--request "send" :cwd project :photo inside :text "What I see")))
        (agent-workspace-telegram-agent-request dir)
        (should (= (car (agent-workspace-telegram-test-agent--answer dir)) 0))
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "sendPhoto")) "the photo"))
      (let ((dir (agent-workspace-telegram-test-agent--request "send" :cwd project :file outside :text "x")))
        (agent-workspace-telegram-agent-request dir)
        (pcase-let ((`(,status ,_ ,err) (agent-workspace-telegram-test-agent--answer dir)))
          (should (= status 1))
          (should (string-search "only a file of this project or of the temp folder" err))))
      ;; A folder of `agent-workspace-telegram-agent-folders': its files too.
      (let* ((pictures (file-name-as-directory (make-temp-file (agent-workspace-telegram-test-tmp-file "telegram/pictures-") t)))
             (shot (expand-file-name "shot.png" pictures)))
        (write-region "png" nil shot nil 'silent)
        (let ((dir (agent-workspace-telegram-test-agent--request "send" :cwd project :photo shot :text "x")))
          (agent-workspace-telegram-agent-request dir)
          (should (= (car (agent-workspace-telegram-test-agent--answer dir)) 1)))
        (let ((agent-workspace-telegram-agent-folders (list pictures))
              (dir (agent-workspace-telegram-test-agent--request "send" :cwd project :photo shot :text "x")))
          (agent-workspace-telegram-agent-request dir)
          (should (= (car (agent-workspace-telegram-test-agent--answer dir)) 0)))))))

(ert-deftest agent-workspace-telegram-agent/nothing-while-quiet-nor-too-many ()
  (agent-workspace-telegram-test-agent
    (agent-workspace-telegram-test-presence-set 'quiet :until (agent-workspace-telegram--quiet-until "08:00"))
    (let ((dir (agent-workspace-telegram-test-agent--request "send" :text "hi")))
      (agent-workspace-telegram-agent-request dir)
      (pcase-let ((`(,status ,_ ,err) (agent-workspace-telegram-test-agent--answer dir)))
        (should (= status 1))
        (should (string-search "quiet until 08:00" err))))
    (agent-workspace-telegram-test-presence-set 'away)
    (let ((agent-workspace-telegram-agent-rate 2))
      (dotimes (_ 2) (agent-workspace-telegram-agent-request (agent-workspace-telegram-test-agent--request "send" :text "hi")))
      (let ((dir (agent-workspace-telegram-test-agent--request "send" :text "once more")))
        (agent-workspace-telegram-agent-request dir)
        (should (string-search "at most 2 a minute" (nth 2 (agent-workspace-telegram-test-agent--answer dir))))))))

;; ====== ASK ======

(ert-deftest agent-workspace-telegram-agent/ask-with-options ()
  "Its options as buttons; the one pressed printed; the message settled."
  (agent-workspace-telegram-test-agent
    (let ((dir (agent-workspace-telegram-test-agent--request "ask" :text "Deploy now?" :options '("yes" "later"))))
      (agent-workspace-telegram-agent-request dir)
      (agent-workspace-telegram-test-agent--last)
      (should-not (file-exists-p (expand-file-name "status" dir)))
      (agent-workspace-telegram-test-agent--press "later")
      (should (equal (agent-workspace-telegram-test-agent--answer dir) '(0 "later\n" ""))))))

(ert-deftest agent-workspace-telegram-agent/ask-several-or-free ()
  "--multiple: picks, then Done, a line each; no options: how to answer said,
your reply's text."
  (agent-workspace-telegram-test-agent
    (let ((dir (agent-workspace-telegram-test-agent--request "ask" :text "Which checks?" :options '("lint" "tests" "e2e") :multiple t)))
      (agent-workspace-telegram-agent-request dir)
      (agent-workspace-telegram-test-agent--last)
      (agent-workspace-telegram-test-agent--press "tests")
      (agent-workspace-telegram-test-agent--press "e2e")
      (agent-workspace-telegram-test-agent--press "Done")
      (should (equal (agent-workspace-telegram-test-agent--answer dir) '(0 "tests\ne2e\n" ""))))
    (let ((dir (agent-workspace-telegram-test-agent--request "ask" :text "What should the release be called?")))
      (agent-workspace-telegram-agent-request dir)
      (agent-workspace-telegram-test-wait (lambda () (string-search "release" (or (plist-get (agent-workspace-telegram-test-agent--last) :text) "")))
                           "asked")
      (should (equal (plist-get (agent-workspace-telegram-test-agent--last) :text)
                     "What should the release be called?\n\nReply to this message with your answer."))
      ;; Written in ada's topic, not a reply: the question waiting takes it.
      (agent-workspace-telegram-test-bot-message "Aurora" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-thread "ada"))
      (should (equal (agent-workspace-telegram-test-agent--answer dir) '(0 "Aurora\n" "")))
      (should-not (assq 'send agent-workspace-telegram-test-crew-done)))))

(ert-deftest agent-workspace-telegram-agent/ask-unanswered-in-time ()
  "No answer in its time: the message says so (the agent command stops waiting)."
  (agent-workspace-telegram-test-agent
    (let ((dir (agent-workspace-telegram-test-agent--request "ask" :text "Still there?" :options '("yes") :timeout 0)))
      (agent-workspace-telegram-agent-request dir)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageText")) "said")
      (should (string-search "not answered in time" (plist-get (car (agent-workspace-telegram-test-bot-calls-of "editMessageText")) :text)))
      (should-not (file-exists-p (expand-file-name "status" dir))))))

(ert-deftest agent-workspace-telegram-agent/ask-refused-while-here ()
  (agent-workspace-telegram-test-agent
    (agent-workspace-telegram-test-presence-set 'here)
    (let ((dir (agent-workspace-telegram-test-agent--request "ask" :text "Deploy?")))
      (agent-workspace-telegram-agent-request dir)
      (pcase-let ((`(,status ,_ ,err) (agent-workspace-telegram-test-agent--answer dir)))
        (should (= status 1))
        (should (string-search "ask them the usual way" err))))))

;; ====== WITH NO CREW OPEN ======

(defmacro agent-workspace-telegram-test-agent-alone (&rest body)
  "BODY as `agent-workspace-telegram-test-agent', no crew open, the bot stopped.
Its token not read yet."
  (declare (indent 0))
  `(agent-workspace-telegram-test-agent
     (agent-workspace-telegram-bot-stop)
     (setq agent-workspace-telegram-test-crew-open nil
           agent-workspace-telegram-bot--token nil
           agent-workspace-telegram-test-bot-calls nil)
     ,@body))

(ert-deftest agent-workspace-telegram-agent/send-without-polling ()
  "No crew open: sent, the token read for it, no getUpdates."
  (agent-workspace-telegram-test-agent-alone
    (let ((dir (agent-workspace-telegram-test-agent--request "send" :text "Done")))
      (agent-workspace-telegram-agent-request dir)
      (should (equal (agent-workspace-telegram-test-agent--answer dir) '(0 "sent\n" "")))
      (should (equal agent-workspace-telegram-bot--token agent-workspace-telegram-test-bot-token))
      (should-not (agent-workspace-telegram-bot-polling-p))
      (should-not (agent-workspace-telegram-test-bot-calls-of "getUpdates")))))

(ert-deftest agent-workspace-telegram-agent/ask-runs-the-bot-until-over ()
  "No crew open: the bot runs while the question waits; answered, out of
time or given up (its folder gone), it stops, the answer forgotten by
Telegram; another question still waiting, it goes on."
  (agent-workspace-telegram-test-agent-alone
    (let ((stopped (lambda ()
                     (agent-workspace-telegram-test-wait
                      (lambda () (not (agent-workspace-telegram-bot-polling-p))) "stopped")
                     (should-not agent-workspace-telegram-test-bot-updates)))
          (dir (agent-workspace-telegram-test-agent--request "ask" :text "Deploy now?" :options '("yes" "later"))))
      (agent-workspace-telegram-agent-request dir)
      (should (agent-workspace-telegram-bot-polling-p))
      (agent-workspace-telegram-test-agent--last)
      (agent-workspace-telegram-test-agent--press "later")
      (should (equal (agent-workspace-telegram-test-agent--answer dir) '(0 "later\n" "")))
      (funcall stopped)
      (agent-workspace-telegram-agent-request
       (agent-workspace-telegram-test-agent--request "ask" :text "There?" :timeout 0))
      (funcall stopped)
      (let ((agent-workspace-telegram--agent-ask-look 0.05)
            (one (agent-workspace-telegram-test-agent--request "ask" :text "One?"))
            (two (agent-workspace-telegram-test-agent--request "ask" :text "Two?")))
        (agent-workspace-telegram-agent-request one)
        (agent-workspace-telegram-agent-request two)
        (delete-directory one t)
        (agent-workspace-telegram-test-wait (lambda () (= (length agent-workspace-telegram-bot--needs) 1)) "given up")
        (agent-workspace-telegram-test-settle 0.5)
        (should (agent-workspace-telegram-bot-polling-p))
        (delete-directory two t)
        (funcall stopped)))))

(ert-deftest agent-workspace-telegram-agent/ask-refused-while-another-emacs-runs-it ()
  "Another Emacs runs the bot: ask refused, saying why; send still sent."
  (agent-workspace-telegram-test-agent-alone
    (cl-letf (((symbol-function 'agent-workspace-telegram-bot--lock-holder) (lambda (_file) 4321)))
      (let ((dir (agent-workspace-telegram-test-agent--request "ask" :text "Deploy?")))
        (agent-workspace-telegram-agent-request dir)
        (pcase-let ((`(,status ,_ ,err) (agent-workspace-telegram-test-agent--answer dir)))
          (should (= status 1))
          (should (string-search "Another Emacs (pid 4321) runs" err))))
      (should-not agent-workspace-telegram-bot--needs)
      (let ((dir (agent-workspace-telegram-test-agent--request "send" :text "Done")))
        (agent-workspace-telegram-agent-request dir)
        (should (= (car (agent-workspace-telegram-test-agent--answer dir)) 0))))))

;; ====== PRESENCE, NOT SET UP, CONTEXT ======

(ert-deftest agent-workspace-telegram-agent/presence-not-set-up-told ()
  (agent-workspace-telegram-test-agent
    (agent-workspace-telegram-test-presence-set 'away :note "back at 15:00")
    (let ((dir (agent-workspace-telegram-test-agent--request "presence")))
      (agent-workspace-telegram-agent-request dir)
      (should (equal (agent-workspace-telegram-test-agent--answer dir) '(0 "away (back at 15:00)\n" ""))))
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (agent-workspace-telegram-agent-command "/usr/local/bin/crew-telegram"))
      (should (string-search "/usr/local/bin/crew-telegram send TEXT" (agent-workspace-telegram-agent-context ada)))
      (should (memq #'agent-workspace-telegram-agent-context agent-workspace-context-functions))
      ;; A message from Telegram, marked: its reply written for a phone, the
      ;; rule itself said.
      (let ((context (agent-workspace-telegram-agent-context ada)))
        (should (string-search "A message that starts with [Telegram] came from there" context))
        (should (string-search "keep the whole reply to about five short lines" context))
        (should (string-search "use no tables, diagrams or canvas" context)))
      (cl-letf (((symbol-function 'agent-workspace-telegram-group) #'ignore))
        (should-not (agent-workspace-telegram-agent-context ada))))
    ;; The agent command's path (`agent-workspace-telegram-agent-command'),
    ;; as the agent is told it; none (its default), the agent told only how
    ;; to answer.
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (agent-workspace-telegram-agent-command "/usr/local/bin/crew-telegram"))
      (should (string-search "/usr/local/bin/crew-telegram ask QUESTION" (agent-workspace-telegram-agent-context ada)))
      (let ((agent-workspace-telegram-agent-command nil))
        (let ((context (agent-workspace-telegram-agent-context ada)))
          (should (string-suffix-p "ask the usual way." context))
          (should-not (string-search "crew-telegram" context)))))
    (cl-letf (((symbol-function 'agent-workspace-telegram-bot-paired-p) #'ignore))
      (should-not (agent-workspace-telegram-agent-context (agent-workspace-telegram-test-crew-agent "ada")))
      (let ((dir (agent-workspace-telegram-test-agent--request "send" :text "hi")))
        (agent-workspace-telegram-agent-request dir)
        (should (string-search "isn't set up" (nth 2 (agent-workspace-telegram-test-agent--answer dir))))))))

;;; agent-workspace-telegram-agent-tests.el ends here
