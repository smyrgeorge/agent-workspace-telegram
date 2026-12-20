;;; package-lint-batch.el --- package-lint, Agent workspace and Agent UI taken as installable  -*- lexical-binding: t -*-
;; Agent workspace (github.com/smyrgeorge/agent-workspace), which Agent
;; workspace Telegram is built on, and Agent UI under it, aren't on MELPA
;; yet: package-lint would say they're "not installable".  Its other checks
;; of the dependencies (their versions) still run; the rest of
;; Package-Requires is checked against MELPA's index.  Gone once both are on
;; MELPA.
(require 'package-lint)
(advice-add 'package-lint--check-packages-installable :filter-args
            (lambda (args)
              (list (seq-remove (lambda (dep) (memq (car dep) '(agent-workspace agent-ui)))
                                (car args)))))
