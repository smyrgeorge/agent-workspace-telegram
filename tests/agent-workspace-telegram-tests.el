;;; agent-workspace-telegram-tests.el --- Tests for Agent workspace Telegram: the package  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram.el: the package loads, Agent workspace with
;; it, and its header names what it's built on; its mode ties it to
;; Agent workspace and runs the bot, and off, unties it and stops it.

;;; Code:

(require 'agent-workspace-telegram-test-helper)
(require 'lisp-mnt)

(ert-deftest agent-workspace-telegram/loads-with-agent-workspace ()
  "The package loads, and Agent workspace with it: it's built on it."
  (should (featurep 'agent-workspace-telegram))
  (should (featurep 'agent-workspace)))

(ert-deftest agent-workspace-telegram/package-requires ()
  "Its Package-Requires: Emacs 29.1 and Agent workspace, nothing else.
Agent UI and agent-shell come with Agent workspace."
  (let ((requires (with-temp-buffer
                    (insert-file-contents
                     (expand-file-name "agent-workspace-telegram.el" agent-workspace-telegram-test-root))
                    (car (read-from-string (lm-header "Package-Requires"))))))
    (should (equal (mapcar #'car requires) '(emacs agent-workspace)))
    (should (equal (cadr (assq 'emacs requires)) "29.1"))))

;; ====== THE MODE ======

(ert-deftest agent-workspace-telegram/mode-ties-and-unties ()
  "On (as the helper has it): each of its hooks on what isn't its own
added, in its order.  Off: each removed, the bot stopped, its start
waiting cancelled.  On again: added again, the bot's start waiting for
Emacs to be idle."
  (agent-workspace-telegram-test-with
    (pcase-dolist (`(,hook ,function) agent-workspace-telegram--mode-hooks)
      (should (memq function (default-value hook))))
    (agent-workspace-telegram-test-bot-paired)
    (should (agent-workspace-telegram-bot-polling-p))
    (unwind-protect
        (progn
          (agent-workspace-telegram-mode -1)
          (should-not (agent-workspace-telegram-bot-polling-p))
          (pcase-dolist (`(,hook ,function) agent-workspace-telegram--mode-hooks)
            (should-not (memq function (default-value hook))))
          (let ((timer-idle-list nil))
            (agent-workspace-telegram-mode 1)
            (should (timerp agent-workspace-telegram--start-timer))
            (pcase-dolist (`(,hook ,function) agent-workspace-telegram--mode-hooks)
              (should (memq function (default-value hook))))
            (should (memq agent-workspace-telegram--start-timer timer-idle-list))
            (timer-event-handler agent-workspace-telegram--start-timer)
            (should (agent-workspace-telegram-bot-polling-p))))
      (agent-workspace-telegram-mode 1)
      (when (timerp agent-workspace-telegram--start-timer)
        (cancel-timer agent-workspace-telegram--start-timer)))))

(defvar agent-workspace-hand-functions)

(ert-deftest agent-workspace-telegram/loaded-again-its-new-hooks-added ()
  "Loaded again with its mode on, a hook of it not there yet (a newer
version's) is added, each once; its mode off, none."
  (let ((agent-workspace-hand-functions nil)
        (loaded (lambda ()
                  (load "agent-workspace-telegram" nil t)
                  (seq-count (lambda (function) (eq function 'agent-workspace-telegram--crew-hand-h))
                             agent-workspace-hand-functions))))
    (should (= (funcall loaded) 1))
    (should (= (funcall loaded) 1))
    (setq agent-workspace-hand-functions nil)
    (let ((agent-workspace-telegram-mode nil))
      (should (= (funcall loaded) 0)))))

(ert-deftest agent-workspace-telegram/mode-watches-sessions-once ()
  "A session open as the mode starts is watched, as a new one is: once,
however often the mode starts; what it says reaches Telegram only while
the mode is on."
  (let ((subscribed 0))
    (cl-letf (((symbol-function 'agent-shell-subscribe-to)
               (cl-function (lambda (&rest _) (setq subscribed (1+ subscribed))))))
      (with-temp-buffer
        (setq major-mode 'agent-shell-mode)
        (agent-workspace-telegram-crew-talk--watch-sessions)
        (let ((once subscribed))
          (should (> once 0))
          (agent-workspace-telegram-crew-talk--watch-sessions)
          (agent-workspace-telegram-crew-talk--watch-h)
          (should (= subscribed once)))))))

;;; agent-workspace-telegram-tests.el ends here
