;;; agent-workspace-telegram-tests.el --- Tests for Agent workspace Telegram: the package  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram.el: the package loads, Agent workspace with
;; it, and its header names what it's built on.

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

;;; agent-workspace-telegram-tests.el ends here
