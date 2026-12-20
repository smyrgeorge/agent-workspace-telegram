;;; agent-workspace-telegram-test-helper.el --- What Agent workspace Telegram's tests share  -*- lexical-binding: t; -*-

;;; Commentary:

;; Loaded first by `make test', in `emacs -Q --batch': Agent workspace
;; Telegram loaded, with Agent workspace, Agent UI and agent-shell under
;; it, every folder they write to in a temp folder of the run's own
;; (nothing written to the user's Emacs directory, nor to their git
;; config).

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'seq)
(require 'subr-x)

;; ====== FOLDERS ======

(defconst agent-workspace-telegram-test-dir
  (file-name-directory (or load-file-name buffer-file-name))
  "The tests' folder.")

(defconst agent-workspace-telegram-test-root (expand-file-name "../" agent-workspace-telegram-test-dir)
  "The package's folder.")

(defconst agent-workspace-telegram-test-tmp
  (file-name-as-directory
   (file-truename (or (getenv "TEST_TMP") (make-temp-file "agent-workspace-telegram-tests-" t))))
  "This run's temp folder (its true name: buffers visit files by theirs).")

(defun agent-workspace-telegram-test-tmp-file (name)
  "NAME in the run's temp folder, its folders made."
  (let ((file (expand-file-name name agent-workspace-telegram-test-tmp)))
    (make-directory (file-name-directory file) t)
    file))

;; Their folders (`locate-user-emacs-file') in the temp folder.
(setq user-emacs-directory (agent-workspace-telegram-test-tmp-file "emacs.d/")
      temporary-file-directory (agent-workspace-telegram-test-tmp-file "tmp/")
      find-file-visit-truename t
      vc-follow-symlinks t)

;; Nothing compiled to native code as it loads (processes of their own).
;; Declared: an Emacs built without native compilation hasn't them.
(defvar native-comp-jit-compilation)
(defvar native-comp-enable-subr-trampolines)
(setq native-comp-jit-compilation nil
      native-comp-enable-subr-trampolines nil)

;; git: none of the user's settings (their hooks, signing), nor the
;; system's; a test's repository says who commits.
(setenv "GIT_CONFIG_GLOBAL" "/dev/null")
(setenv "GIT_CONFIG_NOSYSTEM" "1")

;; ====== LOADED ======

(add-to-list 'load-path agent-workspace-telegram-test-root)
(add-to-list 'load-path agent-workspace-telegram-test-dir)
(require 'agent-workspace-telegram)

(provide 'agent-workspace-telegram-test-helper)

;;; agent-workspace-telegram-test-helper.el ends here
