;;; agent-workspace-telegram-crew-questions.el --- A raised hand's several questions, answered in Telegram  -*- lexical-binding: t; -*-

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

;; A raised hand's several questions, answered from a crew's group
;; (agent-workspace-telegram.el, A CREW'S GROUP).  Loaded by
;; agent-workspace-telegram-parts.el, after agent-workspace-telegram-crews.el
;; (whose hands they are).
;;
;; An agent asking two questions or more at once (Claude Code's AskUserQuestion
;; with several, in its session, or Qwen Code's, asked as a permission), or one
;; picking several options (`agent-workspace-hand-questions'): under its hand's
;; message (agent-workspace-telegram-crews.el: its topic, else the Requests
;; topic, else General), each question its own message, its header and text, its
;; options' descriptions, its options as buttons (the recommended one ⭐), one a
;; row.  A press picks one, kept here, not sent: ✓ on its button (a question
;; picking several: each press picks or unpicks one).  A reply to a question's
;; message is your own words for it, if it takes them (its "Other", a text
;; field), kept too, a ✍ on your reply.  What's kept for each shows under it.
;; Under the last, Submit sends them all at once
;; (`agent-workspace-hand-answer-questions', with its hand's key: changed
;; meanwhile, nothing sent), each question's message then saying its answer, its
;; buttons gone, its hand's message what was sent; one left without an answer,
;; said, nothing sent.  Decline: none answered
;; (`agent-workspace-hand-decline-questions').
;;
;; Answered in Emacs first, or the agent gone on: each question's message says
;; so, its buttons gone, as its hand's does
;; (`agent-workspace-telegram--hand-settle').

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crews)

(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-state "agent-workspace-core" (agent) t)
(declare-function agent-workspace-hand-ask "agent-workspace-core")
(declare-function agent-workspace-hand-questions "agent-workspace-hands")
(declare-function agent-workspace-hand-answer-questions "agent-workspace-hands")
(declare-function agent-workspace-hand-decline-questions "agent-workspace-hands")

(defun agent-workspace-telegram--hand-questions (agent &optional key)
  "AGENT's raised hand's (KEY's) questions, if each has its own buttons.
Two or more, or one picking several options
\(`agent-workspace-hand-questions''s plists); else nil (one question: its
options on its hand's message, agent-workspace-telegram-crews.el).  An agent
workspace without `agent-workspace-hand-questions': nil."
  (when-let* (((fboundp 'agent-workspace-hand-questions))
              ((eq (agent-workspace-agent-state agent) 'hand))
              (questions (agent-workspace-hand-questions agent key))
              ((or (cdr questions) (plist-get (car questions) :multiple))))
    questions))

(defun agent-workspace-telegram--hand-questions-sent (agent &optional key)
  "AGENT's raised hand's questions sent here, each its own message:
their entries (`agent-workspace-telegram--questions-send''s); nil if none.
KEY: those of what its hand KEY names asks, if that's here."
  (if-let* ((entry (and key (agent-workspace-telegram--hand-entry agent key))))
      (plist-get entry :questions)
    (seq-some (lambda (entry) (plist-get entry :questions))
              (gethash agent agent-workspace-telegram--hands))))

(defun agent-workspace-telegram--questions-how (count free)
  "How to answer COUNT questions, FREE non-nil if one takes your words."
  (if (> count 1)
      (format "pick an answer under each%s, then Submit" (if free " (or reply to one with your own words)" ""))
    (format "pick your answers under it%s, then Submit" (if free " (or reply to it with your own words)" ""))))

(defun agent-workspace-telegram--questions-hint (questions)
  "How to answer QUESTIONS, under their hand's message.
QUESTIONS: `agent-workspace-telegram--hand-questions''s."
  (format "\n\n%s below: %s."
          (if (cdr questions) (format "%d questions" (length questions)) "Its question")
          (agent-workspace-telegram--questions-how (length questions)
                                       (seq-some (lambda (question) (plist-get question :free)) questions))))

(defun agent-workspace-telegram--questions-not-sent (agent &optional key)
  "Why your words to AGENT, written beside its questions sent here, aren't sent:
how to answer them.  Nil if it asks none here (KEY: if its hand's KEY doesn't)."
  (when-let* ((questions (agent-workspace-telegram--hand-questions-sent agent key)))
    (let ((how (agent-workspace-telegram--questions-how
                (length questions)
                (seq-some (lambda (entry) (plist-get (plist-get entry :question) :free)) questions))))
      (format "Not sent: %s asks %s here: %s."
              (agent-workspace-agent-name agent)
              (if (cdr questions) (format "%d questions" (length questions)) "a question")
              how))))

;; A QUESTION'S MESSAGE
;; Each question kept as an entry: (:question QUESTION :index I :count N :last
;; LAST :picked LABELS :words TEXT :handle HANDLE), QUESTION its plist, I its
;; place of N (LAST: the last, Submit under it), LABELS its options picked, TEXT
;; your own words for it, HANDLE its message's.

(defun agent-workspace-telegram--question-heading (question)
  "QUESTION's (its plist's) name in a line: its header, else its text."
  (or (plist-get question :title) (plist-get question :question) (plist-get question :key)))

(defun agent-workspace-telegram--question-head (entry)
  "ENTRY's question: its place, header and text (Markdown)."
  (let* ((question (plist-get entry :question))
         (title (plist-get question :title))
         (text (plist-get question :question))
         (place (and (> (plist-get entry :count) 1)
                     (format "%d/%d" (plist-get entry :index) (plist-get entry :count)))))
    (concat "❓ " (if (or place title)
                      (format "**%s**" (string-join (delq nil (list place title)) " · "))
                    "")
            (if (and text (not (equal text title)))
                (concat (if (or place title) "\n" "") text)
              ""))))

(defun agent-workspace-telegram--question-shown (entry)
  "What's kept for ENTRY's question, in a line:
its options picked, then your words (their first line, cut); nil if none."
  (let* ((words (plist-get entry :words))
         (lines (and words (split-string words "\n"))))
    (and (or (plist-get entry :picked) words)
         (string-join (append (plist-get entry :picked)
                              (and words (list (concat (truncate-string-to-width (car lines) 60 nil nil "…")
                                                       (if (cdr lines) " …" "")))))
                      ", "))))

(defun agent-workspace-telegram--question-answer (entry)
  "ENTRY's answer for `agent-workspace-hand-answer-questions':
an option's label or your words; a list of them for a question picking several.
Nil if none."
  (let ((picked (plist-get entry :picked))
        (words (plist-get entry :words)))
    (if (plist-get (plist-get entry :question) :multiple)
        (append picked (and words (list words)))
      (or words (car picked)))))

(defun agent-workspace-telegram--question-how (question)
  "How to answer QUESTION (its plist), under it."
  (let ((free (plist-get question :free)))
    (cond ((not (plist-get question :options))
           (if (memq (plist-get question :type) '(number integer))
               "Reply to this with a number."
             "Reply to this with your answer."))
          ((plist-get question :multiple)
           (if free "Pick one or more; a reply to this adds your own words." "Pick one or more."))
          (free "Pick one, or reply to this with your own answer.")
          (t "Pick one."))))

(defun agent-workspace-telegram--question-text (entry)
  "ENTRY's question's message while it waits (Markdown):
its head, its options' descriptions, how to answer it, what's kept for it."
  (let* ((question (plist-get entry :question))
         (options (plist-get question :options))
         (shown (agent-workspace-telegram--question-shown entry)))
    (concat (agent-workspace-telegram--question-head entry)
            (if (seq-some (lambda (option) (and (plist-get option :description)
                                                (not (string-empty-p (plist-get option :description)))))
                          options)
                (concat "\n\n"
                        (mapconcat (lambda (option)
                                     (let ((description (plist-get option :description)))
                                       (format "• **%s**%s" (plist-get option :label)
                                               (if (and description (not (string-empty-p description)))
                                                   (concat ": " description)
                                                 ""))))
                                   options "\n"))
              "")
            "\n\n" (agent-workspace-telegram--question-how question)
            (if shown (format "\n\n**Your answer:** %s" shown) ""))))

(defun agent-workspace-telegram--question-label (option)
  "OPTION's button:
its label, the one recommended ⭐ instead of its \"(Recommended)\"."
  (let ((label (plist-get option :label))
        (case-fold-search t))
    (if (and (plist-get option :recommended)
             (string-match "\\`\\(.*?\\)[[:space:]]*(recommended)[[:space:]]*\\'" label)
             (not (string-empty-p (match-string 1 label))))
        (concat "⭐ " (match-string 1 label))
      label)))

(defun agent-workspace-telegram--question-buttons (entry)
  "ENTRY's question's buttons:
an option a row, ✓ on those picked, each (pick . LABEL); under the last
question, Submit and Decline."
  (let ((picked (plist-get entry :picked)))
    (append (mapcar (lambda (option)
                      (let ((label (plist-get option :label)))
                        (list (cons (concat (if (member label picked) "✓ " "") (agent-workspace-telegram--question-label option))
                                    (cons 'pick label)))))
                    (plist-get (plist-get entry :question) :options))
            (and (plist-get entry :last)
                 (list (list (cons "Submit" 'submit) (cons "Decline" 'decline)))))))

(defun agent-workspace-telegram--question-redraw (entry)
  "ENTRY's question's message as it is now: what's kept for it, its buttons."
  (when-let* ((handle (plist-get entry :handle)))
    (agent-workspace-telegram-bot-edit handle (agent-workspace-telegram--question-text entry)
                           :buttons (agent-workspace-telegram--question-buttons entry))))

(defun agent-workspace-telegram--question-settle (entry how &optional what)
  "ENTRY's question no longer waits:
its message its head and HOW under it, its buttons gone.  HOW as
`agent-workspace-telegram--hand-settle' takes it, with WHAT: `you', its answer
sent from Telegram; `declined', declined there; `emacs', answered in Emacs;
`on', its agent went on (WHAT: where it is now); `not', not answered (WHAT:
why)."
  (when-let* ((handle (plist-get entry :handle)))
    (agent-workspace-telegram-bot-mark-answered handle (if (memq how '(you declined)) 'telegram 'emacs))
    (agent-workspace-telegram-bot-edit handle
                           (concat (or (agent-workspace-telegram-bot-short-text handle)
                                       (agent-workspace-telegram--question-head entry))
                                   "\n\n"
                                   (pcase how
                                     ('you (format "✓ %s" (or (agent-workspace-telegram--question-shown entry) "answered")))
                                     ('declined "— declined")
                                     ('emacs "— answered in Emacs")
                                     ('on (format "— no longer asked: %s" what))
                                     (_ (format "— not answered: %s" what)))))))

;; SENT
(defun agent-workspace-telegram--questions-send (agent entry questions where still)
  "Send AGENT's hand's QUESTIONS, each its own message.
QUESTIONS: `agent-workspace-telegram--hand-questions''s; each to WHERE
\(`agent-workspace-telegram--crew-asks-where''s, after its hand's message),
STILL saying whether its hand still waits; their entries kept in ENTRY
\(`agent-workspace-telegram--hands''s), :questions."
  (let* ((key (plist-get entry :key))
         (count (length questions))
         (entries (seq-map-indexed
                   (lambda (question index)
                     (list :question question :index (1+ index) :count count :last (= index (1- count))
                           :picked nil :words nil :handle nil))
                   questions)))
    (plist-put entry :questions entries)
    (dolist (question entries)
      (plist-put question :handle
                 (agent-workspace-telegram-bot-send
                  (agent-workspace-telegram--question-text question)
                  :buttons (agent-workspace-telegram--question-buttons question)
                  ;; A reply to it: your words for this question alone.
                  :about (list :agent agent :hand key
                               :hand-question (plist-get (plist-get question :question) :key))
                  :still still
                  :short (format "Question %d of %d from %s wasn't taken by Telegram: answer %s in Emacs."
                                 (plist-get question :index) count (agent-workspace-telegram--agent-name agent)
                                 (if (> count 1) "them" "it"))
                  :callback (lambda (value _about) (agent-workspace-telegram--question-press agent key question value))
                  :chat (plist-get where :chat) :thread (plist-get where :thread)
                  :label (plist-get where :label))))))

(defun agent-workspace-telegram--question-current-p (agent key question)
  "Non-nil if QUESTION (an entry) is of AGENT's hand KEY, still waiting here."
  (when-let* ((entry (agent-workspace-telegram--hand-entry agent key)))
    (and (memq question (plist-get entry :questions))
         entry)))

;; PICKED, YOUR WORDS
(defun agent-workspace-telegram--question-press (agent key question value)
  "VALUE pressed under QUESTION's message (an entry of AGENT's hand KEY):
\(pick . LABEL), an option picked, kept; `submit', all sent; `decline',
none answered.  Its hand no longer that one: its message says so."
  (when value
    (if-let* ((entry (agent-workspace-telegram--question-current-p agent key question)))
        (pcase value
          (`(pick . ,label)
           (let ((picked (plist-get question :picked)))
             (if (plist-get (plist-get question :question) :multiple)
                 (plist-put question :picked (if (member label picked)
                                                 (remove label picked)
                                               (append picked (list label))))
               (plist-put question :picked (list label))
               (plist-put question :words nil)))
           (agent-workspace-telegram--question-redraw question))
          ('submit (agent-workspace-telegram--questions-submit agent entry))
          ('decline (agent-workspace-telegram--questions-decline agent entry)))
      (agent-workspace-telegram--question-settle
       question 'not (format "%s no longer asks that" (agent-workspace-agent-name agent))))))

(defun agent-workspace-telegram--question-words (agent about text)
  "TEXT, your reply to AGENT's question, kept as its answer, not sent.
Its message's ABOUT names it (its :hand and :hand-question): your own
words.  Nil if kept, else why not."
  (let* ((key (plist-get about :hand))
         (question (seq-find (lambda (entry)
                               (equal (plist-get (plist-get entry :question) :key) (plist-get about :hand-question)))
                             (agent-workspace-telegram--hand-questions-sent agent key))))
    (cond ((not (and question (agent-workspace-telegram--question-current-p agent key question)))
           (format "Not kept: %s no longer asks that." (agent-workspace-agent-name agent)))
          ((not (plist-get (plist-get question :question) :free))
           (format "Not kept: \"%s\" takes one of its options: pick it."
                   (agent-workspace-telegram--question-heading (plist-get question :question))))
          (t
           (plist-put question :words text)
           (unless (plist-get (plist-get question :question) :multiple)
             (plist-put question :picked nil))
           (agent-workspace-telegram--question-redraw question)
           nil))))

;; SUBMIT, DECLINE
(defun agent-workspace-telegram--questions-summary (entries)
  "ENTRIES' answers, in a line: \"Next: Rebuild; Branches: main, next\"."
  (mapconcat (lambda (entry)
               (format "%s: %s" (agent-workspace-telegram--question-heading (plist-get entry :question))
                       (agent-workspace-telegram--question-shown entry)))
             entries "; "))

(defun agent-workspace-telegram--questions-still-p (agent key)
  "Non-nil if what AGENT's raised hand KEY names asks still waits."
  (and (agent-workspace-hand-ask agent key) t))

(defun agent-workspace-telegram--questions-sent-or-said (agent entry function)
  "FUNCTION called to answer AGENT's hand ENTRY, its entry forgotten meanwhile.
ENTRY: `agent-workspace-telegram--hands''s; forgotten meanwhile (its hand
lowered within the call isn't \"answered in Emacs\").  A user error: its hand
still the same, it's kept and the error said, nothing settled; else its messages
say why.  Non-nil if FUNCTION returned."
  (agent-workspace-telegram--hand-forget agent entry)
  (condition-case err
      (let ((agent-workspace-telegram--answering t)) (funcall function) t)
    (user-error
     (if (agent-workspace-telegram--questions-still-p agent (plist-get entry :key))
         (progn (agent-workspace-telegram--hand-keep agent entry)
                (agent-workspace-telegram-bot-say (format "Not sent: %s." (error-message-string err))))
       (agent-workspace-telegram--hand-settle entry 'not (error-message-string err)))
     nil)))

(defun agent-workspace-telegram--questions-submit (agent entry)
  "Submit pressed for AGENT's hand ENTRY:
each question's answer sent, at once (`agent-workspace-hand-answer-questions',
with its hand's key), its messages settled.  One left without an answer: said,
nothing sent."
  (let* ((questions (plist-get entry :questions))
         (missing (seq-find (lambda (question) (not (agent-workspace-telegram--question-answer question))) questions)))
    (if missing
        (let ((question (plist-get missing :question)))
          (agent-workspace-telegram-bot-say
           (format "Not sent yet: \"%s\" has no answer. %s, then Submit."
                   (agent-workspace-telegram--question-heading question)
                   (cond ((not (plist-get question :options)) "Reply to it with your answer")
                         ((plist-get question :free) "Pick one, or reply to it with your own words")
                         (t "Pick one")))))
      (when (agent-workspace-telegram--questions-sent-or-said
             agent entry
             (lambda ()
               (agent-workspace-hand-answer-questions
                agent
                (mapcar (lambda (question)
                          (cons (plist-get (plist-get question :question) :key)
                                (agent-workspace-telegram--question-answer question)))
                        questions)
                (plist-get entry :key))))
        (agent-workspace-telegram--hand-settle entry 'you (agent-workspace-telegram--questions-summary questions))))))

(defun agent-workspace-telegram--questions-decline (agent entry)
  "Decline pressed for AGENT's hand ENTRY:
none answered (`agent-workspace-hand-decline-questions', with its hand's key),
its messages settled."
  (when (agent-workspace-telegram--questions-sent-or-said
         agent entry (lambda () (agent-workspace-hand-decline-questions agent (plist-get entry :key))))
    (agent-workspace-telegram--hand-settle entry 'declined)))

(provide 'agent-workspace-telegram-crew-questions)

;;; agent-workspace-telegram-crew-questions.el ends here
