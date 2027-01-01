;;; agent-workspace-telegram-agent.el --- The agent command: a crew's agent reaching you in Telegram  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Yorgos S.

;; Author: Yorgos S.  <https://github.com/smyrgeorge>
;; Assisted-by: Claude:claude-opus-5-5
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

;; The agent command, answered here (agent-workspace-telegram.el, FOR YOUR
;; AGENTS: `agent-workspace-telegram-agent-command').  Loaded by
;; agent-workspace-telegram-parts.el.
;;
;; The agent command writes a folder: request (its lines: the operation, its
;; folder, --file, --photo, --multiple, --timeout, the agent's session), text
;; (the message or the question), options (one a line), and asks Emacs
;; (emacsclient --eval "(agent-workspace-telegram-agent-request DIR)", nothing
;; quoted but the folder).  Emacs answers at once (presence), once Telegram has
;; the message (send), or once you answered (ask): out (what it prints), err
;; (why not), then status (last: the agent command waits for it).  send needs no
;; bot running; ask runs it until it's answered, out of time or given up (its
;; folder gone), and is refused while another Emacs runs it: your answer would
;; go there.  The bot's token never leaves Emacs.  Only a crew's agent sends or
;; asks, its crew linked to a group (agent-workspace-telegram-groups.el): in its
;; topic there, your reply to it as yours there; it's told about it then
;; (`agent-workspace-context-functions').  Anyone else (another session, a
;; script): refused; presence for all.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-commands)

(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)

(defvar agent-workspace-telegram--agent-sent nil
  "When the agent command sent its last messages (`float-time'), the latest first.")

(defun agent-workspace-telegram--agent-read (file)
  "FILE's text, read as UTF-8, or nil if it can't be read."
  (when (file-readable-p file)
    (with-temp-buffer
      (let ((coding-system-for-read 'utf-8))
        (insert-file-contents file))
      (buffer-string))))

(defun agent-workspace-telegram--agent-done (dir status &optional out err)
  "The request in DIR answered:
OUT, ERR (the token redacted), then STATUS (last: the agent command waits for
it).  Its folder gone (the agent command stopped waiting): nothing."
  (when (file-directory-p dir)
    (let ((coding-system-for-write 'utf-8))
      (write-region (or out "") nil (expand-file-name "out" dir) nil 'silent)
      (write-region (agent-workspace-telegram-bot-redact (or err "")) nil (expand-file-name "err" dir) nil 'silent)
      (write-region (number-to-string status) nil (expand-file-name "status.tmp" dir) nil 'silent))
    (rename-file (expand-file-name "status.tmp" dir) (expand-file-name "status" dir) t)))

(defun agent-workspace-telegram--agent-file-allowed-p (file cwd)
  "Non-nil if FILE (from the agent command run in CWD) may be sent:
a file of its project's folder (its git root, else CWD), of the temp folder
\(the variable `temporary-file-directory', $TMPDIR) or of
`agent-workspace-telegram-agent-folders'."
  (let ((file (file-truename (expand-file-name file cwd)))
        (roots (mapcar #'file-truename
                       (append (list (or (locate-dominating-file cwd ".git") cwd)
                                     temporary-file-directory)
                               (and (getenv "TMPDIR") (list (getenv "TMPDIR")))
                               agent-workspace-telegram-agent-folders))))
    (and (file-regular-p file)
         (seq-some (lambda (root) (file-in-directory-p file root)) roots)
         file)))

(defun agent-workspace-telegram--agent-session (name)
  "The session the agent command was run from:
the one Agent UI names NAME (its AGENT_UI_SESSION), or nil.  Never guessed (by
folder): a reply would go to another agent."
  (and (stringp name) (not (string-empty-p name))
       (seq-find (lambda (buffer)
                   (and (provided-mode-derived-p (buffer-local-value 'major-mode buffer) 'agent-shell-mode)
                        (local-variable-p 'agent-ui-session buffer)
                        (equal (buffer-local-value 'agent-ui-session buffer) name)))
                 (buffer-list))))

(defun agent-workspace-telegram--agent-where (agent then)
  "Where the agent command's message from AGENT (a crew's, linked)
goes, to THEN as (FROM ABOUT): FROM `agent-workspace-telegram-bot-send''s
arguments, its topic in its crew's group; ABOUT what a reply to it is about, its
agent."
  (agent-workspace-telegram--crew-where agent (lambda (where) (funcall then where (list :agent agent)))))

(defun agent-workspace-telegram--agent-refusal (op agent)
  "Why the agent command's OP isn't done now, from AGENT, or nil.
AGENT nil: not a linked crew's agent."
  (cond ((not (agent-workspace-telegram-bot-paired-p))
         "The user's Telegram bot isn't set up (M-x agent-workspace-telegram-bot-setup)")
        ((and (memq op '(send ask)) (not agent))
         "Only a crew's agents reach the user on Telegram, in their crew's group: this isn't one, or its crew has no group")
        ((and (eq (agent-workspace-telegram-presence) 'quiet) (memq op '(send ask)))
         (format "The user is quiet until %s: nothing reaches them till then"
                 (format-time-string "%H:%M" (plist-get (agent-workspace-telegram-presence-info) :until))))
        ((and (eq op 'ask) (eq (agent-workspace-telegram-presence) 'here))
         "The user is at Emacs: ask them the usual way (AskUserQuestion, or a question on your canvas)")
        ((and (eq op 'ask) (agent-workspace-telegram-bot-elsewhere))
         (format "Another Emacs (pid %d) runs the user's Telegram bot, and would get their answer: ask them the usual way"
                 (agent-workspace-telegram-bot-elsewhere)))
        ((and (memq op '(send ask))
              (>= (length (seq-filter (lambda (time) (> time (- (float-time) 60))) agent-workspace-telegram--agent-sent))
                  agent-workspace-telegram-agent-rate))
         (format "Too many messages: at most %d a minute" agent-workspace-telegram-agent-rate))))

(defun agent-workspace-telegram-agent-request (dir)
  "The agent command's request in DIR (see above):
answered, or waiting for the user's answer.  Returns at once."
  (condition-case err
      (pcase-let* ((`(,op ,cwd ,file ,photo ,multiple ,timeout ,session)
                    (split-string (or (agent-workspace-telegram--agent-read (expand-file-name "request" dir)) "") "\n"))
                   (op (intern op))
                   (text (or (agent-workspace-telegram--agent-read (expand-file-name "text" dir)) ""))
                   (options (split-string (or (agent-workspace-telegram--agent-read (expand-file-name "options" dir)) "") "\n" t))
                   (agent (let ((buffer (agent-workspace-telegram--agent-session session)))
                            (and buffer (agent-workspace-telegram-crew--agent-of buffer))))
                   (refusal (agent-workspace-telegram--agent-refusal op agent)))
        (cond
         ((eq op 'presence)
          (let ((info (agent-workspace-telegram-presence-info)))
            (agent-workspace-telegram--agent-done
             dir 0 (concat (symbol-name (or (plist-get info :state) 'here))
                           (if (plist-get info :note) (format " (%s)" (plist-get info :note)) "")
                           (if (plist-get info :until) (format " (until %s)" (format-time-string "%H:%M" (plist-get info :until))) "")
                           "\n"))))
         (refusal (agent-workspace-telegram--agent-done dir 1 nil refusal))
         ((eq op 'send)
          (let* ((path (if (string-empty-p file) photo file))
                 (allowed (and (not (string-empty-p path)) (agent-workspace-telegram--agent-file-allowed-p path cwd))))
            (if (and (not (string-empty-p path)) (not allowed))
                (agent-workspace-telegram--agent-done dir 1 nil (format "%s: only a file of this project or of the temp folder" path))
              (push (float-time) agent-workspace-telegram--agent-sent)
              ;; Answered once Telegram has it (the file read by then): a
              ;; refusal said.
              (agent-workspace-telegram--agent-where
               agent
               (lambda (from about)
                 (apply #'agent-workspace-telegram-bot-send text
                        :about about
                        :file (and allowed (string-empty-p photo) allowed)
                        :photo (and allowed (not (string-empty-p photo)) allowed)
                        :sent (lambda (why)
                                (if why
                                    (agent-workspace-telegram--agent-done dir 1 nil (format "Telegram didn't take it: %s" why))
                                  (agent-workspace-telegram--agent-done dir 0 "sent\n")))
                        from))))))
         ((eq op 'ask)
          (push (float-time) agent-workspace-telegram--agent-sent)
          (agent-workspace-telegram--agent-where
           agent
           (lambda (from _about)
             (agent-workspace-telegram--agent-ask dir text options (equal multiple "multiple") (string-to-number timeout) from))))
         (t (agent-workspace-telegram--agent-done dir 2 nil (format "No command %s" op)))))
    (error (agent-workspace-telegram--agent-done dir 1 nil (error-message-string err))))
  t)

;; ASK
(defconst agent-workspace-telegram--agent-ask-look 5
  "Seconds between two looks at whether a question's asker still waits.")

(defun agent-workspace-telegram--agent-ask (dir question options multiple timeout from)
  "Ask QUESTION with OPTIONS (several with MULTIPLE)
or for your reply's text, FROM who asks
\(`agent-workspace-telegram--agent-where'): the answer into DIR once given; none
in TIMEOUT seconds, or DIR gone (given up), the message says so.  The bot runs
until then."
  (let* ((picked nil)
         (answered nil)
         (handle nil)
         (timers nil)
         (over (lambda ()
                 (setq answered t)
                 (mapc #'cancel-timer timers)
                 (agent-workspace-telegram-bot-release (cons 'ask dir))))
         (unanswered (lambda (how)
                       (unless answered
                         (funcall over)
                         (agent-workspace-telegram-bot-answered handle how))))
         (answer (lambda (lines shown)
                   (unless answered
                     (funcall over)
                     (agent-workspace-telegram-bot-settled handle shown)
                     (agent-workspace-telegram--agent-done dir 0 (concat (string-join lines "\n") "\n"))))))
    (if (not (agent-workspace-telegram-bot-need (cons 'ask dir)))
        (progn
          (funcall over)
          (agent-workspace-telegram--agent-done dir 1 nil "The Telegram bot didn't start: ask the user the usual way"))
      (condition-case err
          (progn
            (setq handle
                  (apply
                   #'agent-workspace-telegram-bot-send
                   (concat question
                           (cond ((not options) "\n\nReply to this message with your answer.")
                                 (multiple "\n\nPick, then Done.")
                                 (t "")))
                   :buttons (and options (append (mapcar (lambda (option) (list (cons option option))) options)
                                                 (and multiple (list (list (cons "Done" :done))))))
                   :about (list :agent-ask (lambda (text) (funcall answer (list text) text)))
                   :takes-text (not options)
                   :still (lambda () (not answered))
                   :callback (lambda (value _about)
                               (cond ((not multiple) (funcall answer (list value) value))
                                     ((eq value :done)
                                      (if picked (funcall answer picked (string-join picked ", "))
                                        (agent-workspace-telegram-bot-say "Pick one first.")))
                                     (t (setq picked (if (member value picked) (delete value picked)
                                                       (append picked (list value)))))))
                   from))
            (setq timers
                  (list (run-at-time timeout nil unanswered "not answered in time")
                        (run-at-time agent-workspace-telegram--agent-ask-look agent-workspace-telegram--agent-ask-look
                                     (lambda ()
                                       (unless (file-directory-p dir)
                                         (funcall unanswered "no longer asked")))))))
        (error (funcall over)
               (agent-workspace-telegram--agent-done dir 1 nil (error-message-string err)))))))

(defun agent-workspace-telegram--agent-reply-h (message about)
  "Your MESSAGE replying to the agent command's question: its answer.
ABOUT its :agent-ask.  Non-nil if taken
\(`agent-workspace-telegram-bot-message-functions')."
  (when-let* ((answer (plist-get about :agent-ask)))
    (let ((text (string-trim (or (plist-get message :text) ""))))
      (unless (string-empty-p text)
        (funcall answer text))
      t)))

;; WHAT A CREW'S AGENT IS TOLD
(defun agent-workspace-telegram-agent-context (agent)
  "With the bot set up and AGENT's crew linked to a group:
how to answer a message from Telegram, and the agent command
\(`agent-workspace-telegram-agent-command'), for AGENT's session
\(`agent-workspace-context-functions'), else nil."
  (when (and (agent-workspace-telegram-bot-paired-p) (agent-workspace-telegram-group (agent-workspace-agent-project agent)))
    (concat
     (format "Your crew has a Telegram group, a topic of yours in it: what the user writes there comes to you as \
their prompt. A message that starts with %s came from there, and your reply goes there too: the user reads it on a \
phone. Lead with the answer in a sentence or two, keep the whole reply to about five short lines, and use no tables, \
diagrams or canvas. While they're away, your answers and raised hands reach them there by themselves: ask the usual way."
             (string-trim agent-workspace-telegram-crew-talk-mark))
     (when-let* ((cmd (and agent-workspace-telegram-agent-command (abbreviate-file-name agent-workspace-telegram-agent-command))))
       (format " To reach them there on purpose, when they asked you to, or with a file worth their seeing (a \
screenshot, a chart, a log): %s send TEXT [--file PATH | --photo PATH]; %s ask QUESTION [--option A]... [--multiple] \
[--timeout SECONDS] while they're away (it waits, then prints their answer); %s presence."
               cmd cmd cmd)))))

(provide 'agent-workspace-telegram-agent)

;;; agent-workspace-telegram-agent.el ends here
