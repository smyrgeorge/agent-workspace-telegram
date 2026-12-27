;;; agent-workspace-telegram-crews.el --- A crew's agents' raised hands, answered from its group  -*- lexical-binding: t; -*-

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

;; A crew's agents' raised hands, answered from its group
;; (agent-workspace-telegram.el, A CREW'S GROUP).  Loaded by
;; agent-workspace-telegram-parts.el.
;;
;; An agent of a crew linked to a group (agent-workspace-telegram-groups.el)
;; raising its hand (`agent-workspace-state-change-functions': hand), while
;; you're away or in a turn you started from Telegram (linking the group was the
;; consent): "ada (builder) wants to run npm install" in its topic (else the
;; Requests topic: NO THREAD OPEN below), its options as buttons
;; (`agent-workspace-hand-options'), as many a row as a phone shows uncut, one
;; too long for a button cut there, whole in the message above them
;; (agent-workspace-telegram-bot.el's rule); a press answers it as its app would
;; (`agent-workspace-hand-answer', with the hand's key: changed meanwhile,
;; nothing answered), the press's popup saying what happened: answered, why not
;; (its agent still asking: its message kept as it is, to press again), or
;; closed (an old message whose buttons stayed: removed again, the hand raised
;; since left alone).  One whose only option is "Go to it": in Emacs.  Answered
;; in Emacs first: said there.  A crew not linked: nothing reaches Telegram.
;;
;; RAISED BEFORE YOU WENT AWAY (while you were at Emacs, or quiet): sent, the
;; same way, once you're away, if it still waits
;; (`agent-workspace-telegram--crew-hands-presence-h'); one in Telegram already
;; isn't sent again.
;;
;; A QUESTION IN ITS SESSION (agent-shell's form: Claude Code's
;; AskUserQuestion's): its options as buttons, the same way; one taking your own
;; words (its "Other", or a text field) says so: what you write in its topic, or
;; a reply to it, is its answer (agent-workspace-telegram-crew-talk.el,
;; `agent-workspace-hand-answer-text'), its message settled "answered".
;;
;; SEVERAL QUESTIONS (two or more at once, or one picking several options): each
;; its own message under its hand's, its options as buttons, your picks kept
;; until you Submit them all (agent-workspace-telegram-crew-questions.el).
;;
;; NO THREAD OPEN (`agent-workspace-telegram-crew-thread-open-p'), or Telegram
;; refused it a topic: its hand is a request in its crew's Requests topic
;; (agent-workspace-telegram-crew-requests.el), headed by the agent and its
;; issue, a reply to it answering it in your words; answered, it says what was
;; chosen and by whom (you from Telegram, in Emacs, or the agent gone on without
;; it).  That topic off or refused too: its group's General, labelled.  Its
;; thread closed while its hand waits there
;; (agent-workspace-telegram-crew-threads.el): asked again there
;; (`agent-workspace-telegram--hand-move').

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-bot)

;; Defined by later parts, loaded after this one.
(declare-function agent-workspace-telegram--hand-questions "agent-workspace-telegram-crew-questions")
(declare-function agent-workspace-telegram--question-settle "agent-workspace-telegram-crew-questions")
(declare-function agent-workspace-telegram--questions-hint "agent-workspace-telegram-crew-questions")
(declare-function agent-workspace-telegram--questions-still-p "agent-workspace-telegram-crew-questions")
(declare-function agent-workspace-telegram--questions-send "agent-workspace-telegram-crew-questions")
(declare-function agent-workspace-telegram-group "agent-workspace-telegram-groups")
(declare-function agent-workspace-telegram-crew-thread-open-p "agent-workspace-telegram-crew-topics")
(declare-function agent-workspace-telegram-crew-topic "agent-workspace-telegram-crew-topics")
(declare-function agent-workspace-telegram-crew-from-telegram-p "agent-workspace-telegram-crew-talk")
(defvar agent-workspace-telegram-crew-board--states)
(declare-function agent-workspace-telegram-crew-request-send "agent-workspace-telegram-crew-requests")
(declare-function agent-workspace-telegram-crew-request-settle "agent-workspace-telegram-crew-requests")
(declare-function agent-workspace-telegram-crew-request-add-messages "agent-workspace-telegram-crew-requests")
(declare-function agent-workspace-telegram-crew-requests-where "agent-workspace-telegram-crew-requests")

(declare-function agent-workspace-telegram-groups--read "agent-workspace-telegram-groups")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-role "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-ask "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-state "agent-workspace-core" (agent) t)
(declare-function agent-workspace-state-text "agent-workspace-core")
(declare-function agent-workspace-hand-options "agent-workspace-hands")
(declare-function agent-workspace-hand-answer "agent-workspace-hands")
(declare-function agent-workspace-hand-answer-text "agent-workspace-hands")
(declare-function agent-workspace-hand-takes-text-p "agent-workspace-hands")
(declare-function agent-workspace-hand-key "agent-workspace-hands")

(defvar agent-workspace-telegram--hands (make-hash-table :test #'eq)
  "Each raised hand sent: AGENT → (:handle :key).")

(defun agent-workspace-telegram--agent-name (agent)
  "AGENT as Telegram names it: \"ada (builder)\"."
  (format "%s (%s)" (agent-workspace-agent-name agent) (agent-workspace-agent-role agent)))

;; WHERE AN AGENT'S MESSAGES GO
(defun agent-workspace-telegram--crew-linked-p (agent)
  "Non-nil if AGENT's crew is linked to a group.
See agent-workspace-telegram-groups.el."
  (agent-workspace-telegram-group (agent-workspace-agent-project agent)))

(defun agent-workspace-telegram--crew-where (agent then)
  "Where AGENT's messages go, its crew linked, to THEN.
As `agent-workspace-telegram-bot-send' arguments: its topic in its crew's group,
its thread open (`agent-workspace-telegram-crew-thread-open-p'); else, or when
Telegram refused it a topic, its group's General, labelled."
  (let ((general (lambda (chat)
                   (funcall then (list :chat chat :thread nil :label (agent-workspace-telegram--agent-name agent))))))
    (cond ((not (agent-workspace-telegram--crew-linked-p agent)))
          ((agent-workspace-telegram-crew-thread-open-p agent)
           (agent-workspace-telegram-crew-topic agent (lambda (chat thread)
                                            (if thread
                                                (funcall then (list :chat chat :thread thread))
                                              (funcall general chat)))))
          (t (funcall general (agent-workspace-telegram-group (agent-workspace-agent-project agent)))))))

(defun agent-workspace-telegram--crew-asks-where (agent then)
  "Where AGENT's raised hand goes, its crew linked, to THEN.
As `agent-workspace-telegram-bot-send' arguments: its topic, its thread open
\(`agent-workspace-telegram-crew-thread-open-p'); else, or Telegram refused it a
topic, its crew's Requests topic (:request t among them,
`agent-workspace-telegram-crew-requests-where'), or that refused too, its
group's General, labelled."
  (if (agent-workspace-telegram-crew-thread-open-p agent)
      (agent-workspace-telegram-crew-topic agent (lambda (chat thread)
                                       (if thread
                                           (funcall then (list :chat chat :thread thread))
                                         (agent-workspace-telegram-crew-requests-where agent then))))
    (agent-workspace-telegram-crew-requests-where agent then)))

;; A RAISED HAND
(defun agent-workspace-telegram--hand-question-p (agent)
  "Non-nil if AGENT's hand is raised for a question in its session.
Agent-shell's form (Claude Code's AskUserQuestion's), not one on its
canvas (whose answer is a prompt): your words go to it as its answer."
  (and (eq (agent-workspace-agent-state agent) 'hand)
       (let ((ask (agent-workspace-agent-ask agent)))
         (and (eq (plist-get ask :kind) 'question) (not (plist-member ask :canvas))))))

(defun agent-workspace-telegram--hand-takes-text-p (agent)
  "Non-nil if AGENT's question in its session takes your own words:
one question with a free answer (its \"Other\"), a text field alone, or one
question asked as a permission (Qwen Code's)."
  (and (agent-workspace-telegram--hand-question-p agent)
       (agent-workspace-hand-takes-text-p agent)
       t))

(defun agent-workspace-telegram--hand-buttons-p (agent)
  "Non-nil if AGENT's raised hand has options to press, not just \"Go to it\"."
  (seq-some (lambda (option) (not (equal (car option) "Go to it")))
            (agent-workspace-hand-options agent)))

(defun agent-workspace-telegram--crew-answering-p (agent)
  "Non-nil if AGENT's raised hands go to Telegram now (see above)."
  (and (agent-workspace-telegram-bot-paired-p)
       (agent-workspace-telegram--crew-linked-p agent)
       (or (eq (agent-workspace-telegram-presence) 'away)
           (agent-workspace-telegram-crew-from-telegram-p agent))))

(defun agent-workspace-telegram--hand-buttons (labels)
  "A raised hand's buttons, its options LABELS:
as many a row as a phone shows uncut (`agent-workspace-telegram-bot-per-row'),
each as its button shows it (`agent-workspace-telegram-bot-short-labels'), its
value its whole label; nil for none."
  (when labels
    (let ((shorts (agent-workspace-telegram-bot-short-labels labels)))
      (seq-split (cl-mapcar #'cons shorts labels) (agent-workspace-telegram-bot-per-row shorts)))))

(defun agent-workspace-telegram--hand-options-text (labels)
  "A raised hand's options LABELS too long for a button, whole.
As its message lists them above its buttons: \"• **BUTTON**: OPTION\"
each, a paragraph; \"\" for none."
  (let ((cut (seq-remove (lambda (option) (equal (car option) (cdr option)))
                         (cl-mapcar #'cons (agent-workspace-telegram-bot-short-labels labels) labels))))
    (if cut
        (concat "\n\n" (mapconcat (lambda (option) (format "• **%s**: %s" (car option) (cdr option))) cut "\n"))
      "")))

(defun agent-workspace-telegram--hand-hint (labels words topic)
  "How to answer a raised hand, under it:
LABELS its options' (buttons), WORDS non-nil if your own words answer it, TOPIC
non-nil in its agent's topic (what you write there answers it; elsewhere, a
reply to it)."
  (cond ((not words) (if labels "" "\n\nAnswer it in Emacs."))
        (topic (if labels "\n\nOr write your own answer here." "\n\nWrite your answer here."))
        (labels "\n\nOr reply to this with your own answer.")
        (t "\n\nReply to this with your answer.")))

(defun agent-workspace-telegram--crew-state-h (agent old new)
  "AGENT's state changed from OLD to NEW:
In `agent-workspace-state-change-functions': its hand raised, to Telegram with
its options (its topic, else the Requests topic); lowered (answered in Emacs, or
the agent gone on), said."
  (cond
   ((and (eq new 'hand) (not (eq old 'hand)) (agent-workspace-telegram--crew-answering-p agent))
    (let* ((questions (agent-workspace-telegram--hand-questions agent))
           (labels (unless questions
                     (seq-remove (lambda (label) (equal label "Go to it"))
                                 (mapcar #'car (agent-workspace-hand-options agent)))))
           (key (agent-workspace-hand-key agent))
           (words (and (not questions) (agent-workspace-telegram--hand-takes-text-p agent)))
           (asked (agent-workspace-state-text agent))
           ;; As many a row as a phone shows uncut; those cut whole above.
           (buttons (agent-workspace-telegram--hand-buttons labels))
           (listed (agent-workspace-telegram--hand-options-text labels))
           ;; Its key: a reply to it answers this hand alone.
           (about (list :agent agent :hand key))
           (still (lambda () (and (eq (agent-workspace-agent-state agent) 'hand)
                                  (equal (agent-workspace-hand-key agent) key))))
           (short (format "%s asks something Telegram didn't take: answer in Emacs."
                          (agent-workspace-telegram--agent-name agent)))
           (sent (list :key key))
           ;; This hand's own: a press on it once closed isn't the next one's.
           (callback (lambda (label _about) (agent-workspace-telegram--hand-press agent sent label))))
      ;; Kept at once (its handle once sent): lowered meanwhile, not sent.
      (puthash agent sent agent-workspace-telegram--hands)
      (agent-workspace-telegram--crew-asks-where
       agent
       (lambda (where)
         (when-let* ((entry (gethash agent agent-workspace-telegram--hands))
                     ((equal (plist-get entry :key) key)))
           (let ((request (plist-get where :request))
                 (hint (lambda (topic) (if questions
                                           (agent-workspace-telegram--questions-hint questions)
                                         (concat listed (agent-workspace-telegram--hand-hint labels words topic))))))
             (plist-put entry :request request)
             (plist-put entry :handle
                        (if request
                            (agent-workspace-telegram-crew-request-send
                             'hand agent asked where :hint (funcall hint nil)
                             :buttons buttons :about about :still still :short short :callback callback :popup t)
                          (apply #'agent-workspace-telegram-bot-send
                                 (concat (format "%s %s" (agent-workspace-telegram--agent-name agent) asked)
                                         (funcall hint (plist-get where :thread)))
                                 :buttons buttons :about about :still still :short short :callback callback :popup t
                                 where)))
             ;; Under it, each question its own message
             ;; (agent-workspace-telegram-crew-questions.el): a request's,
             ;; deleted with it.
             (when questions
               (agent-workspace-telegram--questions-send agent entry questions where still)
               (when request
                 (agent-workspace-telegram-crew-request-add-messages
                  (plist-get entry :handle)
                  (mapcar (lambda (question) (plist-get question :handle)) (plist-get entry :questions)))))))))))
   ((and (eq old 'hand) (not (eq new 'hand)))
    (when-let* ((entry (gethash agent agent-workspace-telegram--hands)))
      (remhash agent agent-workspace-telegram--hands)
      (if (eq new 'working)
          (agent-workspace-telegram--hand-settle entry 'emacs)
        (agent-workspace-telegram--hand-settle
         entry 'on (format "%s is %s now" (agent-workspace-agent-name agent)
                           (or (nth 2 (assq new agent-workspace-telegram-crew-board--states)) new))))))))

(defun agent-workspace-telegram--crew-hands-presence-h (_old new)
  "You away now: each linked crew's hand still raised goes to Telegram.
As if raised now, your presence NEW away
\(`agent-workspace-telegram-presence-change-functions').  One sent already
isn't again; its agent asking something else since, the new one is, the
old one's message settled."
  (when (and (eq new 'away) (featurep 'agent-workspace-core))
    (dolist (link (agent-workspace-telegram-groups--read))
      (dolist (agent (agent-workspace-agents (car link)))
        (let ((key (agent-workspace-hand-key agent))
              (entry (gethash agent agent-workspace-telegram--hands)))
          (when (and key (not (equal (plist-get entry :key) key)))
            (when entry
              (remhash agent agent-workspace-telegram--hands)
              (agent-workspace-telegram--hand-settle
               entry 'not (format "%s asks something else now" (agent-workspace-agent-name agent))))
            (agent-workspace-telegram--crew-state-h agent nil 'hand)))))))

(defun agent-workspace-telegram--hand-settle (entry how &optional what)
  "ENTRY's hand no longer waits: its message (once sent) says so.
ENTRY: `agent-workspace-telegram--hands''s.  Its message its buttons gone, and
each of its questions' (agent-workspace-telegram-crew-questions.el).  HOW:
`you', you chose WHAT from Telegram; `declined', you declined its questions
there; `emacs', answered in Emacs; `on', its agent went on without it (WHAT:
where it is now); `not', not answered \(WHAT: why).  In its agent's topic, as it
always did (\"answered in Emacs\" for `on' too); in the Requests topic, by whom
too."
  (dolist (question (plist-get entry :questions))
    (agent-workspace-telegram--question-settle question how what))
  (when-let* ((handle (plist-get entry :handle)))
    (if (plist-get entry :request)
        (agent-workspace-telegram-crew-request-settle handle
                                          (pcase how
                                            ('you (format "✓ %s · you, from Telegram" what))
                                            ('declined "✓ declined · you, from Telegram")
                                            ('emacs "✓ answered in Emacs")
                                            ('on (format "— no longer asked: %s" what))
                                            (_ (format "— not answered: %s" what)))
                                          (and (memq how '(you declined)) 'telegram))
      (pcase how
        ('you (agent-workspace-telegram-bot-settled handle what))
        ('declined (agent-workspace-telegram-bot-settled handle "declined"))
        ('not (agent-workspace-telegram-bot-answered handle (format "not answered: %s" what)))
        (_ (agent-workspace-telegram-bot-answered handle "answered in Emacs"))))))

(defun agent-workspace-telegram--hand-request (agent)
  "AGENT's raised hand, if it's a request in its crew's Requests topic there now:
\(THREAD . MESSAGE), the topic's and its message's ids; else nil."
  (when-let* ((entry (gethash agent agent-workspace-telegram--hands))
              ((plist-get entry :request))
              (handle (plist-get entry :handle))
              (message (agent-workspace-telegram-bot-message-id handle))
              (thread (agent-workspace-telegram-bot-handle-thread handle)))
    (cons thread message)))

(defun agent-workspace-telegram--hand-move (agent)
  "AGENT's raised hand, sent to its thread now closed, asked again elsewhere.
Its thread closed (agent-workspace-telegram-crew-threads.el): its topic
deleted, its messages with it; asked again where it goes now, its
crew's Requests topic; its first messages no longer waiting.  Non-nil if it was
there."
  (when-let* ((entry (gethash agent agent-workspace-telegram--hands))
              ((plist-get entry :handle))
              ((not (plist-get entry :request))))
    (remhash agent agent-workspace-telegram--hands)
    (dolist (handle (cons (plist-get entry :handle)
                          (mapcar (lambda (question) (plist-get question :handle)) (plist-get entry :questions))))
      (when handle
        (agent-workspace-telegram-bot-mark-answered handle 'emacs)))
    (agent-workspace-telegram--crew-state-h agent nil 'hand)
    t))

(defun agent-workspace-telegram--hand-press (agent sent label)
  "LABEL pressed on the message of AGENT's hand SENT, what happened said.
SENT: its entry in `agent-workspace-telegram--hands' as it was sent.  Still
that hand: answered.  Failed: its agent still asking it, kept, to press again;
else its message says why.  Closed (another hand since, or none, or LABEL nil:
its message edited, its buttons left on your phone): nothing answered, its
buttons removed again, the hand raised now left alone."
  (let ((entry (gethash agent agent-workspace-telegram--hands))
        (key (plist-get sent :key)))
    (if (not (and label entry (equal (plist-get entry :key) key)))
        (progn
          (agent-workspace-telegram-bot-say
           (format "It's closed: %s no longer asks that" (agent-workspace-agent-name agent)))
          (agent-workspace-telegram-bot-clear-buttons (plist-get sent :handle)))
      ;; Forgotten first: its hand lowered within the answer isn't "answered in
      ;; Emacs".
      (remhash agent agent-workspace-telegram--hands)
      (condition-case err
          (agent-workspace-hand-answer agent label key)
        (:success
         (agent-workspace-telegram-bot-say (format "Answered: %s" label))
         (agent-workspace-telegram--hand-settle entry 'you label))
        (error
         (let ((why (error-message-string err)))
           (agent-workspace-telegram-bot-say (format "Not answered: %s" why))
           (if (agent-workspace-telegram--questions-still-p agent key)
               (puthash agent entry agent-workspace-telegram--hands)
             (agent-workspace-telegram--hand-settle entry 'not why))))))))

(defun agent-workspace-telegram--hand-answer-text (agent text &optional key)
  "Answer AGENT's question in its session with TEXT, your own words.
By `agent-workspace-hand-answer-text', only while it's its hand KEY's if
given: its message here settled, \"answered\".  Else a user error, nothing
answered, its message as it was."
  (let ((entry (gethash agent agent-workspace-telegram--hands))
        (lines (split-string (string-trim text) "\n")))
    ;; Forgotten first: its hand lowered within the answer isn't "answered in
    ;; Emacs". Kept again if it wasn't answered.
    (remhash agent agent-workspace-telegram--hands)
    (condition-case err
        (agent-workspace-hand-answer-text agent text key)
      (user-error
       (when entry (puthash agent entry agent-workspace-telegram--hands))
       (signal (car err) (cdr err))))
    (when entry
      (agent-workspace-telegram--hand-settle
       entry 'you (format "answered: %s%s" (truncate-string-to-width (car lines) 60 nil nil "…")
                          (if (cdr lines) " …" ""))))))

(provide 'agent-workspace-telegram-crews)

;;; agent-workspace-telegram-crews.el ends here
