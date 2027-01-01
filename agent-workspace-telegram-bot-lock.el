;;; agent-workspace-telegram-bot-lock.el --- The bot in one Emacs at a time  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Yorgos S.

;; Author: Yorgos S.  <https://github.com/smyrgeorge>
;; Assisted-by: Claude:claude-opus-5-6
;; URL: https://github.com/smyrgeorge/agent-workspace-telegram

;; This file is not part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Telegram gives a bot's updates to one caller: two Emacsen polling with the
;; same token interrupt each other ("Conflict: terminated by other getUpdates
;; request"), and a message goes to either.  So the Emacs that polls has the
;; lock, a file beside `agent-workspace-telegram-bot-file' with its pid (never
;; the token), taken before its first poll and released as the bot stops or
;; Emacs quits (agent-workspace-telegram-bot.el).
;;
;; A lock is held while its pid is a live process named as an Emacs is ("Emacs",
;; "emacs-31.1", "neomacs": "macs" is in each).  Any other, left by an Emacs
;; gone, is taken over; its pid may be another program's by now.
;;
;; Two Emacsen starting together can't both take it: it's made elsewhere, its
;; pid in it, then linked at its place, which fails if one is there.  One left
;; behind is removed by one Emacs at a time, looked at again first: another may
;; have taken it over meanwhile.

;;; Code:

(require 'agent-workspace-telegram)

(defvar agent-workspace-telegram-bot--lock nil
  "The lock this Emacs has (its file), or nil.")

(defun agent-workspace-telegram-bot--lock-file ()
  "The bot's lock: beside `agent-workspace-telegram-bot-file', its name's .lock."
  (concat (file-name-sans-extension (expand-file-name agent-workspace-telegram-bot-file)) ".lock"))

(defun agent-workspace-telegram-bot--lock-pid (file)
  "The pid in FILE, a lock: 0 if it says none, nil if there's no FILE."
  (condition-case nil
      (with-temp-buffer
        (insert-file-contents file)
        (string-to-number (buffer-string)))
    (file-missing nil)))

(defun agent-workspace-telegram-bot--lock-held-p (pid)
  "Non-nil if PID, a lock's, is another Emacs, alive."
  (when-let* (((> pid 0))
              ((/= pid (emacs-pid)))
              (attributes (process-attributes pid)))
    (and (not (member (alist-get 'state attributes) '("Z" "X")))
         (string-search "macs" (downcase (or (alist-get 'comm attributes) "")))
         t)))

(defun agent-workspace-telegram-bot--lock-holder (file)
  "The pid of another Emacs, alive, that has FILE, a lock; else nil."
  (when-let* ((pid (agent-workspace-telegram-bot--lock-pid file))
              ((agent-workspace-telegram-bot--lock-held-p pid)))
    pid))

(defun agent-workspace-telegram-bot--lock-make (file)
  "FILE, the lock, made with this Emacs's pid: non-nil, unless one is there."
  (let ((made (make-temp-file (concat file ".") nil nil (format "%d\n" (emacs-pid)))))
    (unwind-protect
        (condition-case nil
            (progn (add-name-to-file made file) t)
          (file-already-exists nil))
      (delete-file made))))

(defun agent-workspace-telegram-bot--lock-clear (file)
  "FILE, a lock left behind, removed, by one Emacs at a time.
Looked at again once it's this one's turn: not removed if another Emacs
took it over since.  Another's turn: a moment waited."
  (let ((turn (concat file ".clearing")))
    (if (agent-workspace-telegram-bot--lock-make turn)
        (unwind-protect
            ;; Gone already, it's left alone: one made since would go.
            (when-let* ((pid (agent-workspace-telegram-bot--lock-pid file))
                        ((not (agent-workspace-telegram-bot--lock-held-p pid))))
              (delete-file file))
          (delete-file turn))
      (sleep-for 0.02)
      ;; Left by an Emacs that died in its turn, which takes no time.
      (when-let* ((made (file-attribute-modification-time (file-attributes turn)))
                  ((> (float-time (time-since made)) 2)))
        (delete-file turn)))))

(defun agent-workspace-telegram-bot--lock-take ()
  "The bot's lock taken for this Emacs: nil, or the pid of the Emacs that has it."
  (let ((file (agent-workspace-telegram-bot--lock-file))
        (holder nil))
    (make-directory (file-name-directory file) t)
    (while (not (or holder
                    (eql (agent-workspace-telegram-bot--lock-pid file) (emacs-pid))
                    (agent-workspace-telegram-bot--lock-make file)))
      (unless (setq holder (agent-workspace-telegram-bot--lock-holder file))
        (agent-workspace-telegram-bot--lock-clear file)))
    (setq agent-workspace-telegram-bot--lock (unless holder file))
    holder))

(defun agent-workspace-telegram-bot--lock-release ()
  "The bot's lock released, if this Emacs has it."
  (when-let* ((file agent-workspace-telegram-bot--lock))
    (setq agent-workspace-telegram-bot--lock nil)
    (when (eql (agent-workspace-telegram-bot--lock-pid file) (emacs-pid))
      (delete-file file))))

(provide 'agent-workspace-telegram-bot-lock)

;;; agent-workspace-telegram-bot-lock.el ends here
