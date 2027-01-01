;;; agent-workspace-telegram-bot-lock-tests.el --- Tests for Agent workspace Telegram: bot-lock  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-bot-lock.el: the bot's lock, taken by one Emacs at a
;; time: a live Emacs's (neomacs too) held, any other taken over, one taken
;; meanwhile left, the token not in it; several Emacsen at once, one takes it; then the bot itself: not started
;; while another Emacs has it, started once it's free.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-lock--pid 99999991
  "Another Emacs's pid, over any system's own.")

(defmacro agent-workspace-telegram-test-lock-named (name &rest body)
  "BODY with the other pid a live process named NAME; nil: none has it."
  (declare (indent 1))
  `(let ((attributes (symbol-function 'process-attributes))
         (name ,name))
     (cl-letf (((symbol-function 'process-attributes)
                (lambda (pid)
                  (if (eql pid agent-workspace-telegram-test-lock--pid)
                      (and name (list (cons 'comm name) (cons 'state "S")))
                    (funcall attributes pid)))))
       ,@body)))

(defun agent-workspace-telegram-test-lock-left ()
  "The lock, with the other Emacs's pid: its file."
  (let ((file (agent-workspace-telegram-bot--lock-file)))
    (make-directory (file-name-directory file) t)
    (write-region (format "%d\n" agent-workspace-telegram-test-lock--pid) nil file nil 'silent)
    file))

(defun agent-workspace-telegram-test-lock--beside (file)
  "The files beside FILE, the lock, made from its name."
  (directory-files (file-name-directory file) nil
                   (concat "\\`" (regexp-quote (file-name-nondirectory file)) ".")))

(ert-deftest agent-workspace-telegram-bot-lock/held-by-a-live-emacs-alone ()
  "Held by a live Emacs, whatever its program's name; left by one gone,
or its pid another program's now: taken over."
  (agent-workspace-telegram-test-with
    (let ((file (agent-workspace-telegram-test-lock-left)))
      (dolist (name '("Emacs" "emacs" "emacs-31.1" "neomacs"))
        (agent-workspace-telegram-test-lock-named name
          (should (eql (agent-workspace-telegram-bot--lock-take) agent-workspace-telegram-test-lock--pid))
          (should-not agent-workspace-telegram-bot--lock)))
      (dolist (name '(nil "bash"))
        (agent-workspace-telegram-test-lock-left)
        (agent-workspace-telegram-test-lock-named name
          (should-not (agent-workspace-telegram-bot--lock-take))
          (should (eql (agent-workspace-telegram-bot--lock-pid file) (emacs-pid)))
          ;; Its own already.
          (should-not (agent-workspace-telegram-bot--lock-take))
          (agent-workspace-telegram-bot--lock-release)
          (should-not (file-exists-p file))))
      ;; Cut short, or empty: no one's.
      (write-region "" nil file nil 'silent)
      (should-not (agent-workspace-telegram-bot--lock-take))
      (agent-workspace-telegram-bot--lock-release)
      (should-not (agent-workspace-telegram-test-lock--beside file)))))

(ert-deftest agent-workspace-telegram-bot-lock/taken-by-one-of-two ()
  "Two Emacsen over a lock left behind: the one that saw it so once the
other took it over leaves it; one made meanwhile isn't written over."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-lock-named "emacs"
      (let* ((file (agent-workspace-telegram-test-lock-left))
             (holder (symbol-function 'agent-workspace-telegram-bot--lock-holder))
             (looks 0))
        (should-not (agent-workspace-telegram-bot--lock-make file))
        ;; The first look was at the one left behind, before the other Emacs
        ;; took it over.
        (cl-letf (((symbol-function 'agent-workspace-telegram-bot--lock-holder)
                   (lambda (file) (unless (= (cl-incf looks) 1) (funcall holder file)))))
          (should (eql (agent-workspace-telegram-bot--lock-take) agent-workspace-telegram-test-lock--pid)))
        (should (> looks 1))
        (should (eql (agent-workspace-telegram-bot--lock-pid file) agent-workspace-telegram-test-lock--pid))
        ;; Not its own: left as it's released.
        (agent-workspace-telegram-bot--lock-release)
        (should (file-exists-p file))
        (should-not (agent-workspace-telegram-test-lock--beside file))
        (delete-file file)))))

(ert-deftest agent-workspace-telegram-bot-lock/one-made-meanwhile-left ()
  "The lock left behind already gone at this Emacs's turn to remove it: one
made right after is left."
  (agent-workspace-telegram-test-with
    (let ((file (agent-workspace-telegram-test-lock-left)))
      (cl-letf (((symbol-function 'agent-workspace-telegram-bot--lock-pid) #'ignore))
        (agent-workspace-telegram-bot--lock-clear file))
      (should (file-exists-p file))
      (delete-file file))))

(ert-deftest agent-workspace-telegram-bot-lock/several-at-once-one-takes-it ()
  "Several Emacsen at once over a lock left behind: one takes it, the others
are told its pid."
  (agent-workspace-telegram-test-with
    (let* ((file (agent-workspace-telegram-test-lock-left))
           (go (concat file "-go"))
           (program `(progn
                       (setq load-path ',load-path
                             agent-workspace-telegram-bot-file ,agent-workspace-telegram-bot-file)
                       (require 'agent-workspace-telegram-bot-lock)
                       (message "ready")
                       (while (not (file-exists-p ,go)) (sleep-for 0.001))
                       (message "holder %s" (or (agent-workspace-telegram-bot--lock-take) (emacs-pid)))
                       ;; Alive until all have looked.
                       (sleep-for 60)))
           (buffers (cl-loop repeat 6 collect (generate-new-buffer " *lock*")))
           (processes (mapcar (lambda (buffer)
                                (make-process :name "lock" :buffer buffer :noquery t :connection-type 'pipe
                                              :command (list (expand-file-name invocation-name invocation-directory)
                                                             "-Q" "--batch" "--eval" (prin1-to-string program))))
                              buffers))
           (said (lambda (regexp)
                   (cl-loop for buffer in buffers
                            for found = (with-current-buffer buffer
                                          (goto-char (point-min))
                                          (and (re-search-forward regexp nil t) (match-string 0)))
                            when found collect found))))
      (unwind-protect
          (progn
            (agent-workspace-telegram-test-wait (lambda () (= (length (funcall said "ready")) 6)) "all ready" 60)
            (write-region "" nil go nil 'silent)
            (agent-workspace-telegram-test-wait (lambda () (= (length (funcall said "holder [0-9]+\n")) 6)) "all looked" 30)
            (should (equal (delete-dups (funcall said "holder [0-9]+\n"))
                           (list (format "holder %d\n" (agent-workspace-telegram-bot--lock-pid file))))))
        (mapc #'delete-process processes)
        (mapc #'kill-buffer buffers)
        (when (file-exists-p go) (delete-file go))
        (delete-file file)))))

(ert-deftest agent-workspace-telegram-bot-lock/a-turn-left-behind ()
  "An Emacs died as it removed a lock left behind: another does, later."
  (agent-workspace-telegram-test-with
    (let* ((file (agent-workspace-telegram-test-lock-left))
           (turn (concat file ".clearing")))
      (write-region "" nil turn nil 'silent)
      (set-file-times turn (time-subtract nil 10))
      (should-not (agent-workspace-telegram-bot--lock-take))
      (agent-workspace-telegram-bot--lock-release)
      (should-not (agent-workspace-telegram-test-lock--beside file)))))

(ert-deftest agent-workspace-telegram-bot-lock/the-bot-in-one-emacs ()
  "Another Emacs has the lock: a crew opening here doesn't poll, said once
with its pid, looked at again; it gone: started, the lock this Emacs's,
without the token.  Released as the bot stops."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-bot-stop)
    (let ((file (agent-workspace-telegram-test-lock-left))
          (said nil)
          (polls (length (agent-workspace-telegram-test-bot-calls-of "getUpdates"))))
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (agent-workspace-telegram-test-lock-named "neomacs"
          (agent-workspace-telegram-test-crew-opens)
          (agent-workspace-telegram-test-wait (lambda () agent-workspace-telegram-bot--held-timer) "held")
          ;; As each minute.
          (should (= (timer--repeat-delay agent-workspace-telegram-bot--held-timer) 60))
          (timer-event-handler agent-workspace-telegram-bot--held-timer)
          (timer-event-handler agent-workspace-telegram-bot--held-timer)
          (should-not (agent-workspace-telegram-bot-polling-p))
          (should (eql (agent-workspace-telegram-bot-elsewhere) agent-workspace-telegram-test-lock--pid))
          (should-error (agent-workspace-telegram-bot-setup agent-workspace-telegram-test-bot-token) :type 'user-error)
          (should (agent-workspace-telegram-bot-paired-p)))
        (should (= (length (agent-workspace-telegram-test-bot-calls-of "getUpdates")) polls))
        (should (equal (seq-filter (lambda (line) (string-search "99999991" line)) said)
                       '("Telegram bot: not started, another Emacs (pid 99999991) runs it: it starts here once that one stops it")))
        (should-not (seq-some (lambda (line) (string-search agent-workspace-telegram-test-bot-token line)) said))
        (agent-workspace-telegram-test-lock-named nil
          (timer-event-handler agent-workspace-telegram-bot--held-timer)
          (should (agent-workspace-telegram-bot-polling-p))
          (should-not agent-workspace-telegram-bot--held-timer)
          (should (equal (with-temp-buffer (insert-file-contents file) (buffer-string)) (format "%d\n" (emacs-pid))))))
      ;; As Emacs quits.
      (should (memq #'agent-workspace-telegram-bot--quit-h kill-emacs-hook))
      (agent-workspace-telegram-bot--quit-h)
      (should-not (file-exists-p file)))))

(ert-deftest agent-workspace-telegram-bot-lock/looked-at-no-more-once-not-needed ()
  "The crew closed while another Emacs has the lock: no look left."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-bot-stop)
    (let ((file (agent-workspace-telegram-test-lock-left)))
      (agent-workspace-telegram-test-lock-named "emacs"
        (agent-workspace-telegram-test-crew-opens)
        (agent-workspace-telegram-test-wait (lambda () agent-workspace-telegram-bot--held-timer) "held")
        (agent-workspace-telegram-test-crew-closes)
        (agent-workspace-telegram-test-wait (lambda () (not agent-workspace-telegram-bot--held-timer)) "no look left"))
      (delete-file file))))

;;; agent-workspace-telegram-bot-lock-tests.el ends here
