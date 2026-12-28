;;; agent-workspace-telegram-crew-coordinator.el --- The coordinator's questions, answered in Telegram  -*- lexical-binding: t; -*-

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

;; What a crew's coordinator asks you (Agent workspace's
;; `agent-workspace-questions': what to do of an issue whose agent reported no
;; outcome, say), answered from its group.  Loaded by
;; agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-requests.el (whose requests they are).
;;
;; No agent's: one goes to the crew's Requests topic, whatever threads are open
;; (that topic off, or refused by Telegram: General), as it opens while you're
;; away, or as you go away, if it's still open.  Here or quiet: not sent, as a
;; raised hand isn't.  Its message: the coordinator asks, about which agent, the
;; issue and its title, what it asks, then what each answer does (your phone
;; has no tooltips) and a button for each.
;;
;; PRESSED: answered as in the room (`agent-workspace-question-answer').  Done
;; at once: the press's popup says so.  Else (bd is asked) the popup says it's
;; being done, and the message what you answered once it is; it failing is said
;; under it, its buttons left, to press again.
;;
;; CLOSED (answered here or in Emacs, or by itself: the issue moved on, the
;; agent left): its message says which, its buttons gone, and is deleted later,
;; as any request's.  A press on one closed answers nothing, and says so.
;;
;; An Agent workspace without questions: nothing here is called.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-requests)

(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-issue "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-issue-title "agent-workspace-core" (agent) t)
(declare-function agent-workspace-question "agent-workspace-coordinator-questions")
(declare-function agent-workspace-question-answer "agent-workspace-coordinator-questions")
(declare-function agent-workspace-questions "agent-workspace-coordinator-questions")

(defvar agent-workspace-telegram-crew-coordinator--sent (make-hash-table :test #'equal)
  "The open questions sent: a question's :id → its entry.
An entry: (:id ID :project PROJECT :handle HANDLE :pressed LABEL), HANDLE its
message's (nil until its topic is known), LABEL the answer pressed in Telegram
and being carried out, or nil.")

;; ITS MESSAGE
(defun agent-workspace-telegram-crew-coordinator--issue (question)
  "The issue QUESTION is about, (ID . TITLE), or nil.
TITLE as the crew last fetched it, else as its agent has it; nil if neither."
  (when-let* ((issue (agent-workspace-telegram-crew-room--issue (plist-get question :project) question nil)))
    (if (cdr issue)
        issue
      (let ((agent (and (plist-get question :agent)
                        (agent-workspace-agent (plist-get question :agent) (plist-get question :project)))))
        (cons (car issue) (and agent
                               (equal (agent-workspace-agent-issue agent) (car issue))
                               (agent-workspace-agent-issue-title agent)))))))

(defun agent-workspace-telegram-crew-coordinator--body (question)
  "QUESTION's message (Markdown), above its answers."
  (let ((agent (plist-get question :agent))
        (issue (agent-workspace-telegram-crew-coordinator--issue question)))
    (agent-workspace-telegram-crew-request-body
     'question
     (concat "🧭 **The coordinator**"
             (if agent
                 (format " · about %s %s" (agent-workspace-telegram-crew-room--colour (plist-get question :project) agent) agent)
               ""))
     (car issue) (cdr issue) (plist-get question :text))))

(defun agent-workspace-telegram-crew-coordinator--answers-text (answers)
  "What each of ANSWERS (a question's) does, a line each, above their buttons.
\"• **Leave it**: Nothing more said of it\"; one too long for its button, whole
first.  One whole on its button that says no more: not listed."
  (let* ((labels (mapcar (lambda (answer) (plist-get answer :label)) answers))
         (lines (cl-loop for answer in answers
                         for label in labels
                         for short in (agent-workspace-telegram-bot-short-labels labels)
                         for help = (plist-get answer :help)
                         for whole = (unless (equal short label) label)
                         when (or whole help)
                         collect (format "• **%s**: %s" short
                                         (if (and whole help) (format "%s (%s)" whole help) (or whole help))))))
    (if lines (concat "\n\n" (string-join lines "\n")) "")))

;; SENT
(defun agent-workspace-telegram-crew-coordinator--live-p (project)
  "Non-nil if PROJECT's crew's questions go to its group now."
  (and (eq (agent-workspace-telegram-presence) 'away)
       (agent-workspace-telegram-bot-paired-p)
       (agent-workspace-telegram-group project)))

(defun agent-workspace-telegram-crew-coordinator--send (question)
  "QUESTION to its crew's Requests topic, a button for each answer.
Sent already: nothing."
  (let* ((id (plist-get question :id))
         (project (plist-get question :project))
         (answers (plist-get question :answers))
         (entry (list :id id :project project :handle nil :pressed nil)))
    (unless (gethash id agent-workspace-telegram-crew-coordinator--sent)
      ;; Kept at once: closed before its topic is made, not sent.
      (puthash id entry agent-workspace-telegram-crew-coordinator--sent)
      (agent-workspace-telegram-crew-requests-where-of
       project nil
       (lambda (where)
         (when (eq entry (gethash id agent-workspace-telegram-crew-coordinator--sent))
           (plist-put entry :handle
                      (agent-workspace-telegram-crew-request-send-body
                       'question project nil (agent-workspace-telegram-crew-coordinator--body question) where
                       :hint (agent-workspace-telegram-crew-coordinator--answers-text answers)
                       :buttons (agent-workspace-telegram--hand-buttons
                                 (mapcar (lambda (answer) (plist-get answer :label)) answers))
                       :callback (lambda (label _about) (agent-workspace-telegram-crew-coordinator--press entry label))
                       :popup t
                       :still (lambda () (and (agent-workspace-question id) t))
                       :short "The coordinator asks something Telegram didn't take: answer in Emacs."
                       :about (list :coordinator id)))))))))

;; CLOSED
(defun agent-workspace-telegram-crew-coordinator--settle (entry outcome &optional where)
  "ENTRY's question is closed: its message says OUTCOME, its buttons gone.
WHERE: `telegram' if you answered it there."
  (remhash (plist-get entry :id) agent-workspace-telegram-crew-coordinator--sent)
  (when-let* ((handle (plist-get entry :handle)))
    (agent-workspace-telegram-crew-request-settle handle outcome where)))

(defun agent-workspace-telegram-crew-coordinator--closed (entry question)
  "ENTRY's QUESTION closed: said, with your answer, or why if by itself."
  (let ((answered (plist-get question :answered))
        (agent (plist-get question :agent)))
    (cond ((not answered)
           (agent-workspace-telegram-crew-coordinator--settle
            entry (format "— no longer asked: %s"
                          (cond ((and agent (not (agent-workspace-agent agent (plist-get question :project))))
                                 (format "%s left the crew" agent))
                                ((plist-get question :issue) (format "%s moved on" (plist-get question :issue)))
                                (t "it no longer holds")))))
          ((equal answered (plist-get entry :pressed))
           (agent-workspace-telegram-crew-coordinator--settle entry (format "✓ %s · you, from Telegram" answered) 'telegram))
          (t (agent-workspace-telegram-crew-coordinator--settle entry (format "✓ %s · you, in Emacs" answered))))))

;; PRESSED
(defun agent-workspace-telegram-crew-coordinator--press (entry label)
  "LABEL pressed under ENTRY's question: answered, what happened said.
Closed meanwhile: nothing answered, its buttons removed."
  (let ((id (plist-get entry :id))
        (pressed (plist-get entry :pressed))
        returned result)
    (if (not (and label (agent-workspace-question id)))
        (progn
          (agent-workspace-telegram-bot-say "It's closed: the coordinator no longer asks that")
          (unless (agent-workspace-telegram-crew-coordinator--settle entry "— no longer asked")
            (agent-workspace-telegram-bot-clear-buttons (plist-get entry :handle))))
      ;; Before it's answered: the question may close within the call.
      (plist-put entry :pressed label)
      (condition-case err
          (progn
            (agent-workspace-question-answer
             id label
             (lambda (why)
               (when why (plist-put entry :pressed nil))
               (cond ((not returned) (setq result (list why)))
                     (why (agent-workspace-telegram-crew-coordinator--failed entry label why)))))
            (setq returned t)
            (agent-workspace-telegram-bot-say
             (cond ((not result) (format "Being done: %s" label))
                   ((car result) (format "Not answered: %s" (car result)))
                   (t (format "Answered: %s" label)))))
        (error
         ;; Another answer may be on its way: that one stays the one pressed.
         (plist-put entry :pressed pressed)
         (agent-workspace-telegram-bot-say (format "Not answered: %s" (error-message-string err))))))))

(defun agent-workspace-telegram-crew-coordinator--failed (entry label why)
  "LABEL, pressed under ENTRY's question, wasn't done: WHY, a reply to it."
  (when-let* ((handle (plist-get entry :handle)))
    (agent-workspace-telegram-bot-send
     (format "\"%s\" not done: %s" label why)
     :chat (agent-workspace-telegram-group (plist-get entry :project))
     :thread (agent-workspace-telegram-bot-handle-thread handle)
     :reply-to (agent-workspace-telegram-bot-message-id handle))))

;; TOLD
(defun agent-workspace-telegram-crew-coordinator--question-h (question what)
  "QUESTION of a crew's `opened' or `closed' (WHAT).
In `agent-workspace-question-functions': sent, you away; its message settled."
  (pcase what
    ('opened (when (agent-workspace-telegram-crew-coordinator--live-p (plist-get question :project))
               (agent-workspace-telegram-crew-coordinator--send question)))
    ('closed (when-let* ((entry (gethash (plist-get question :id) agent-workspace-telegram-crew-coordinator--sent)))
               (agent-workspace-telegram-crew-coordinator--closed entry question)))))

(defun agent-workspace-telegram-crew-coordinator--presence-h (_old new)
  "You away now (NEW): each linked crew's open questions sent, once.
In `agent-workspace-telegram-presence-change-functions'."
  (when (and (eq new 'away) (fboundp 'agent-workspace-questions))
    (dolist (link (agent-workspace-telegram-groups--read))
      (when (agent-workspace-telegram-crew-coordinator--live-p (car link))
        (mapc #'agent-workspace-telegram-crew-coordinator--send (agent-workspace-questions (car link)))))))

(defun agent-workspace-telegram-crew-coordinator--closing-h (project)
  "PROJECT's crew closing: its questions here settled.
In `agent-workspace-closing-functions'.  One still open in Emacs is sent
again once you're away with the crew back."
  (dolist (entry (hash-table-values agent-workspace-telegram-crew-coordinator--sent))
    (when (equal (plist-get entry :project) project)
      (agent-workspace-telegram-crew-coordinator--settle entry "— no longer asked: its crew closed in Emacs"))))

(defun agent-workspace-telegram-crew-coordinator--forget ()
  "The questions sent forgotten here (the bot forgotten)."
  (clrhash agent-workspace-telegram-crew-coordinator--sent))

(provide 'agent-workspace-telegram-crew-coordinator)

;;; agent-workspace-telegram-crew-coordinator.el ends here
