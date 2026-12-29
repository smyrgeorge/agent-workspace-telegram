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
;; raising its hand (`agent-workspace-hand-functions'), while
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
;; SEVERAL THINGS ASKED AT ONCE (permissions of commands it runs side by side):
;; each its own message, by its key (`agent-workspace-hand-keys'), a press
;; answering that one, the others left waiting; one answered in Emacs, its own
;; message alone says so.  One rejected interrupts its turn, cancelling the
;; others: they say so.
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
;; A PERMISSION'S COMMAND (path, URL), and its options, are shown exactly as Emacs
;; has them, none of it read as Markdown: the command as preformatted text, in
;; each place its message goes, answered too.  A question is prose: its Markdown
;; shows.
;;
;; TOO LONG FOR ONE MESSAGE (a command of thousands of characters): still one
;; message, its buttons under it: what the step does in the agent's own words, if
;; it says, the start of the command and how much is left out.  All of it is a
;; text file in a silent reply to it, there while it waits.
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
(declare-function agent-workspace-telegram-crew-request-text "agent-workspace-telegram-crew-requests")
(declare-function agent-workspace-telegram-crew-request-settle "agent-workspace-telegram-crew-requests")
(declare-function agent-workspace-telegram-crew-request-add-messages "agent-workspace-telegram-crew-requests")
(declare-function agent-workspace-telegram-crew-requests-where "agent-workspace-telegram-crew-requests")

(declare-function agent-workspace-telegram-groups--read "agent-workspace-telegram-groups")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-role-text "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(declare-function agent-workspace-hand-ask "agent-workspace-core")
(declare-function agent-workspace-hand-keys "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core" (agent) t)
(declare-function agent-workspace-hand-options "agent-workspace-hands")
(declare-function agent-workspace-hand-answer "agent-workspace-hands")
(declare-function agent-workspace-hand-answer-text "agent-workspace-hands")
(declare-function agent-workspace-hand-takes-text-p "agent-workspace-hands")
(declare-function agent-workspace-hand-description "agent-workspace-hands")
(declare-function agent-workspace-hand-key "agent-workspace-hands")
(declare-function agent-workspace-hand-text "agent-workspace-hands")

(defvar agent-workspace-telegram--hands (make-hash-table :test #'eq)
  "What raised hands asked, sent: AGENT → a list, an entry each thing it asks.
An entry: (:handle :key), its message and its key (`agent-workspace-hand-keys').
One too long for a message also has :body, its message without how to answer it,
and :attached, the handles of what's attached to it; a question on its agent's
canvas has :canvas.")

(defun agent-workspace-telegram--hand-entry (agent key)
  "The entry of what AGENT's raised hand KEY names asked, or nil if not sent."
  (seq-find (lambda (entry) (equal (plist-get entry :key) key))
            (gethash agent agent-workspace-telegram--hands)))

(defun agent-workspace-telegram--hand-keep (agent entry)
  "ENTRY, what AGENT's raised hand asks, kept as sent."
  (puthash agent (cons entry (remq entry (gethash agent agent-workspace-telegram--hands)))
           agent-workspace-telegram--hands))

(defun agent-workspace-telegram--hand-forget (agent entry)
  "ENTRY, what AGENT's raised hand asked, no longer kept as sent."
  (if-let* ((left (remq entry (gethash agent agent-workspace-telegram--hands))))
      (puthash agent left agent-workspace-telegram--hands)
    (remhash agent agent-workspace-telegram--hands)))

(defun agent-workspace-telegram--agent-name (agent)
  "AGENT as Telegram names it: \"ada (builder)\", \"bob (worker)\"."
  (format "%s (%s)" (agent-workspace-agent-name agent) (agent-workspace-role-text agent)))

(defun agent-workspace-telegram--crew-say (format-string &rest args)
  "FORMAT-STRING with ARGS said where you asked, or in the press's popup.
A sentence."
  (agent-workspace-telegram-bot-say (concat (apply #'format format-string args) ".")))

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
(defun agent-workspace-telegram--hand-question-p (agent &optional key)
  "Non-nil if AGENT's hand is raised for a question in its session.
Agent-shell's form (Claude Code's AskUserQuestion's), not one on its
canvas (whose answer is a prompt): your words go to it as its answer.
KEY: what its hand KEY names is one."
  (when-let* ((ask (agent-workspace-hand-ask agent key)))
    (and (eq (plist-get ask :kind) 'question) (not (plist-member ask :canvas)))))

(defun agent-workspace-telegram--hand-question-key (agent &optional key)
  "The key of the question in AGENT's session your words answer, or nil.
The latest it asks, a permission asked since or not; KEY, given (a reply to its
message): that one, if it's a question.  KEY no longer waiting, but another
question is: KEY all the same, as your words aren't for that one."
  (let* ((keys (agent-workspace-hand-keys agent))
         (latest (seq-find (lambda (key) (agent-workspace-telegram--hand-question-p agent key)) (reverse keys))))
    (cond ((not key) latest)
          ((member key keys) (and (agent-workspace-telegram--hand-question-p agent key) key))
          (t (and latest key)))))

(defun agent-workspace-telegram--hand-takes-text-p (agent &optional key)
  "Non-nil if AGENT's question in its session (KEY's) takes your own words:
one question with a free answer (its \"Other\"), a text field alone, or one
question asked as a permission (Qwen Code's)."
  (and (agent-workspace-telegram--hand-question-p agent key)
       (agent-workspace-hand-takes-text-p agent key)
       t))

(defun agent-workspace-telegram--hand-buttons-p (agent &optional key)
  "Non-nil if AGENT's raised hand has options to press, not just \"Go to it\".
KEY: what its hand KEY names has."
  (seq-some (lambda (option) (not (equal (car option) "Go to it")))
            (agent-workspace-hand-options agent key)))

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

(defun agent-workspace-telegram--hand-options-text (labels &optional max literal)
  "A raised hand's options LABELS too long for a button, whole.
As its message lists them above its buttons: \"• **BUTTON**: OPTION\"
each, a paragraph; \"\" for none.  MAX: each in that many units at most,
what's left out said.  LITERAL (a permission's): none of an option read as
Markdown."
  (let ((cut (seq-remove (lambda (option) (equal (car option) (cdr option)))
                         (cl-mapcar #'cons (agent-workspace-telegram-bot-short-labels labels) labels))))
    (if cut
        (concat "\n\n" (mapconcat (lambda (option)
                                   (pcase-let ((`(,start . ,left) (if max
                                                                      (agent-workspace-telegram-bot-cut (cdr option) max)
                                                                    (list (cdr option)))))
                                     (concat "• "
                                             (if literal
                                                 (agent-workspace-telegram-bot-literal (car option) t)
                                               (format "**%s**" (car option)))
                                             ": "
                                             (if literal (agent-workspace-telegram-bot-literal start) start)
                                             (if left (format "… (%s)" left) ""))))
                                 cut "\n"))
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

;; A PERMISSION, AS IT IS
(defun agent-workspace-telegram--hand-permission-p (agent &optional key)
  "Non-nil if AGENT's hand is raised for a permission.
KEY: what its hand KEY names is one."
  (eq (plist-get (agent-workspace-hand-ask agent key) :kind) 'permission))

(defun agent-workspace-telegram--hand-split (title asked)
  "ASKED, a raised hand's words, split around its TITLE: (LEAD TITLE REST).
\"wants to run ls, being given x-1\" is (\"wants to run \" \"ls\" \", being
given x-1\").  Nil if TITLE is nil, blank or not in it."
  (when-let* ((title)
              ((not (string-blank-p title)))
              (verb (if (string-match "\\`\\(?:wants to [^ \n]+\\|asks:\\) " asked) (match-end 0) 0))
              ;; After its verb: "run" is in "wants to run run" twice.
              (at (string-search title asked verb)))
    (list (substring asked 0 at) title (substring asked (+ at (length title))))))

(defun agent-workspace-telegram--hand-shown (agent key asked)
  "ASKED, what AGENT's hand KEY asks, as its message shows it.
A permission's command (path, URL) on lines of its own, as preformatted text,
exactly as it is; all of ASKED so if it isn't found there.  A question's words,
and a permission without a title, as they are: Markdown."
  (let ((title (plist-get (agent-workspace-hand-ask agent key) :title)))
    (if (or (not (agent-workspace-telegram--hand-permission-p agent key))
            (not title)
            (string-blank-p title))
        asked
      (pcase-let ((`(,lead ,command ,rest) (or (agent-workspace-telegram--hand-split title asked) (list "" asked ""))))
        (concat (string-trim-right lead) "\n" (agent-workspace-telegram-bot-verbatim command)
                (if (string-blank-p rest) "" (concat "\n" (string-trim rest "[ ,:\n]+"))))))))

;; TOO LONG FOR ONE MESSAGE
(defconst agent-workspace-telegram--hand-max 3600
  "The units of a cut hand's message at most, its label and hint with it.
Below Telegram's limit: how it was answered goes under it.")

(defun agent-workspace-telegram--shorten (text max)
  "TEXT on one line, in MAX units at most, \"…\" at its end if it's cut."
  (pcase-let ((`(,start . ,left) (agent-workspace-telegram-bot-cut
                                  (string-join (split-string text) " ") max)))
    (concat start (if left "…" ""))))

(defun agent-workspace-telegram--hand-long (agent key asked labels room)
  "AGENT's hand KEY ASKED (\"wants to run COMMAND\"), cut to ROOM units.
LABELS its options'.  A plist: :text what its message asks, the step in the
agent's own words if it says (`agent-workspace-hand-description'), the start of
the command and how much is left out; :listed its options too long for a button;
:note where the whole is; :file and :whole its file's name and content."
  (let* ((ask (agent-workspace-hand-ask agent key))
         (title (plist-get ask :title))
         ;; Without what the state's text adds ("being given...").
         (split (agent-workspace-telegram--hand-split title asked))
         (whole (if split title asked))
         (lead (string-trim (or (car split) "")))
         (literal (agent-workspace-telegram--hand-permission-p agent key))
         (words (agent-workspace-hand-description agent key))
         (command (and split (equal (plist-get ask :tool-kind) "execute")))
         (listed (agent-workspace-telegram--hand-options-text
                  labels (min 300 (/ 1000 (max 1 (length labels)))) literal))
         (all-listed (agent-workspace-telegram--hand-options-text labels nil literal))
         (note (format "\n\nThe whole %s is in the file below." (if command "command" "request")))
         (head (concat lead (if (or (string-empty-p lead) (string-suffix-p ":" lead)) "" ":")
                       (if words
                           (format "\nIn %s's own words: “%s”" (agent-workspace-agent-name agent)
                                   (agent-workspace-telegram--shorten words 300))
                         "")
                       "\n\n"))
         (cut (agent-workspace-telegram-bot-cut
               (string-trim-right whole)
               ;; 40: the line saying how much is left out.
               (- room 40 (agent-workspace-telegram-bot-units (concat head listed note))))))
    (list :text (concat head (agent-workspace-telegram-bot-verbatim (car cut))
                        (if (cdr cut) (format "\n… %s" (cdr cut)) ""))
          :listed listed
          :note note
          :file (if command "command.txt" "request.txt")
          :whole (if (equal listed all-listed) whole
                   (concat whole "\n\nIts options:" all-listed "\n")))))

(defun agent-workspace-telegram--hand-attach (agent entry long)
  "LONG's whole text attached to AGENT's hand ENTRY, once that one's sent.
LONG: `agent-workspace-telegram--hand-long''s.  A file in a reply to it, where
it went, without a notification: tried again while the hand waits, as the hand
is; answered meanwhile, not sent.  Refused: said there, the same way, as you
can't read all of it on your phone.  The hand itself refused, sent in short
\(to answer in Emacs): nothing."
  (let ((handle (plist-get entry :handle))
        (waits (lambda () (memq entry (gethash agent agent-workspace-telegram--hands)))))
    (agent-workspace-telegram-bot--when-sent
     handle
     (lambda (_ids)
       (when (and (funcall waits) (not (agent-workspace-telegram-bot-short-text handle)))
         ;; A folder of its own: the file's name is what your phone shows.
         (let* ((folder (make-temp-file "telegram-hand-" t))
                (file (expand-file-name (plist-get long :file) folder))
                (coding-system-for-write 'utf-8-unix))
           (write-region (plist-get long :whole) nil file nil 'silent)
           (let ((attached (agent-workspace-telegram-bot-send
                            "" :file file
                            :chat (agent-workspace-telegram-group (agent-workspace-agent-project agent))
                            :thread (agent-workspace-telegram-bot-handle-thread handle)
                            :reply-to (agent-workspace-telegram-bot-message-id handle)
                            :about (list :agent agent :hand (plist-get entry :key))
                            :silent t :still waits
                            :short "Telegram didn't take the file: read the whole of it in Emacs before you answer."
                            :sent (lambda (_why) (delete-directory folder t)))))
             (plist-put entry :attached (list attached))
             (when (plist-get entry :request)
               (agent-workspace-telegram-crew-request-add-messages handle (list attached))))))))))

(defun agent-workspace-telegram--hand-send (agent key)
  "What AGENT's raised hand KEY names asks, to Telegram, with its options.
In its topic, else the Requests topic."
  (let* ((questions (agent-workspace-telegram--hand-questions agent key))
         (labels (unless questions
                   (seq-remove (lambda (label) (equal label "Go to it"))
                               (mapcar #'car (agent-workspace-hand-options agent key)))))
         (words (and (not questions) (agent-workspace-telegram--hand-takes-text-p agent key)))
         (asked (agent-workspace-hand-text agent key))
         ;; As many a row as a phone shows uncut; those cut whole above.
         (buttons (agent-workspace-telegram--hand-buttons labels))
         (literal (agent-workspace-telegram--hand-permission-p agent key))
         (listed (agent-workspace-telegram--hand-options-text labels nil literal))
         (shown (agent-workspace-telegram--hand-shown agent key asked))
         ;; Its key: a reply to it answers this hand alone.
         (about (list :agent agent :hand key))
         (still (lambda () (and (agent-workspace-hand-ask agent key) t)))
         (short (format "%s asks something Telegram didn't take: answer in Emacs."
                        (agent-workspace-telegram--agent-name agent)))
         (sent (list :key key
                     :literal literal
                     :canvas (and (plist-get (agent-workspace-hand-ask agent key) :canvas) t)))
         ;; This hand's own: a press on it once closed isn't the next one's.
         (callback (lambda (label _about) (agent-workspace-telegram--hand-press agent sent label))))
    ;; Kept at once (its handle once sent): lowered meanwhile, not sent.
    (agent-workspace-telegram--hand-keep agent sent)
    (agent-workspace-telegram--crew-asks-where
     agent
     (lambda (where)
       (when-let* ((entry (agent-workspace-telegram--hand-entry agent key)))
         (let* ((request (plist-get where :request))
                (label (plist-get where :label))
                (hint (if questions
                          (agent-workspace-telegram--questions-hint questions)
                        (agent-workspace-telegram--hand-hint labels words (and (not request)
                                                                   (plist-get where :thread)))))
                (body (lambda (asked)
                        (if request
                            (agent-workspace-telegram-crew-request-text 'hand agent asked)
                          (concat (agent-workspace-telegram--agent-name agent) " " asked))))
                (long (unless (agent-workspace-telegram-bot-fits-p (concat (funcall body shown) listed hint) label)
                        (agent-workspace-telegram--hand-long
                         agent key asked labels
                         (- agent-workspace-telegram--hand-max
                            (agent-workspace-telegram-bot-units (concat (funcall body "") hint label "\n"))))))
                (asked (if long (plist-get long :text) shown))
                (hint (concat (plist-get long :note) (if long (plist-get long :listed) listed) hint)))
           (plist-put entry :request request)
           (plist-put entry :handle
                      (if request
                          (agent-workspace-telegram-crew-request-send
                           'hand agent asked where :hint hint
                           :buttons buttons :about about :still still :short short :callback callback :popup t)
                        (apply #'agent-workspace-telegram-bot-send
                               (concat (funcall body asked) hint)
                               :buttons buttons :about about :still still :short short :callback callback :popup t
                               where)))
           (when long
             (plist-put entry :body (funcall body asked))
             (agent-workspace-telegram--hand-attach agent entry long))
           ;; Under it, each question its own message
           ;; (agent-workspace-telegram-crew-questions.el): a request's,
           ;; deleted with it.
           (when questions
             (agent-workspace-telegram--questions-send agent entry questions where still)
             (when request
               (agent-workspace-telegram-crew-request-add-messages
                (plist-get entry :handle)
                (mapcar (lambda (question) (plist-get question :handle)) (plist-get entry :questions)))))))))))

(defun agent-workspace-telegram--crew-hand-h (agent)
  "AGENT raised its hand (`agent-workspace-hand-functions'):
what it asks to Telegram, a message of its own, another thing it asked before
still waiting or not."
  (when-let* (((agent-workspace-telegram--crew-answering-p agent))
              (key (agent-workspace-hand-key agent))
              ((not (agent-workspace-telegram--hand-entry agent key))))
    (agent-workspace-telegram--hand-send agent key)))

(defvar agent-workspace-telegram--answering nil
  "Non-nil while a raised hand is answered from Telegram.
What its agent asks besides, gone within it, was cancelled by that answer
\(a permission rejected: `agent-shell' interrupts the turn).")

(defun agent-workspace-telegram--hands-gone (agent keys how &optional what)
  "What AGENT asks that's in Telegram, but KEYS, no longer waits: said there.
HOW and WHAT as `agent-workspace-telegram--hand-settle' takes them."
  (dolist (entry (gethash agent agent-workspace-telegram--hands))
    (unless (member (plist-get entry :key) keys)
      (agent-workspace-telegram--hand-forget agent entry)
      (cond (agent-workspace-telegram--answering
             (agent-workspace-telegram--hand-settle
              entry 'not (format "your other answer stopped %s's turn" (agent-workspace-agent-name agent))))
            ;; A question on its canvas, asked again once its turn is over.
            ((and (plist-get entry :canvas) keys)
             (agent-workspace-telegram--hand-settle
              entry 'not (format "%s asks something else now" (agent-workspace-agent-name agent))))
            (t (agent-workspace-telegram--hand-settle entry how what))))))

(defun agent-workspace-telegram--crew-change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'):
its hand still raised, what it asked that was answered in Emacs is said so, the
others left waiting."
  (when (and (eq what 'state)
             (gethash agent agent-workspace-telegram--hands)
             (eq (agent-workspace-agent-state agent) 'hand))
    (agent-workspace-telegram--hands-gone agent (agent-workspace-hand-keys agent) 'emacs)))

(defun agent-workspace-telegram--crew-state-h (agent old new)
  "AGENT's state changed from OLD to NEW:
In `agent-workspace-state-change-functions': its hand lowered (answered in
Emacs, or the agent gone on), said of all it asked."
  (when (and (eq old 'hand) (not (eq new 'hand)))
    (if (eq new 'working)
        (agent-workspace-telegram--hands-gone agent nil 'emacs)
      (agent-workspace-telegram--hands-gone
       agent nil 'on (format "%s is %s now" (agent-workspace-agent-name agent)
                             (or (nth 2 (assq new agent-workspace-telegram-crew-board--states)) new))))))

(defun agent-workspace-telegram--crew-hands-presence-h (_old new)
  "You away now: all each linked crew's raised hands ask goes to Telegram.
As if raised now, your presence NEW away
\(`agent-workspace-telegram-presence-change-functions').  One sent already
isn't again; one no longer asked, its message settled."
  (when (and (eq new 'away) (featurep 'agent-workspace-core))
    (dolist (link (agent-workspace-telegram-groups--read))
      (dolist (agent (agent-workspace-agents (car link)))
        (when-let* ((keys (agent-workspace-hand-keys agent)))
          (agent-workspace-telegram--hands-gone
           agent keys 'not (format "%s asks something else now" (agent-workspace-agent-name agent)))
          (agent-workspace-telegram--hands-send agent keys))))))

(defun agent-workspace-telegram--hands-send (agent keys)
  "What AGENT's raised hand asks of KEYS, to Telegram, if hands go there now.
One there already isn't sent again."
  (when (agent-workspace-telegram--crew-answering-p agent)
    (dolist (key keys)
      (unless (agent-workspace-telegram--hand-entry agent key)
        (agent-workspace-telegram--hand-send agent key)))))

(defun agent-workspace-telegram--hand-settle (entry how &optional what)
  "ENTRY's hand no longer waits: its message (once sent) says so.
ENTRY: `agent-workspace-telegram--hands''s.  Its message its buttons gone, and
each of its questions' (agent-workspace-telegram-crew-questions.el).  HOW:
`you', you chose WHAT from Telegram; `declined', you declined its questions
there; `emacs', answered in Emacs; `on', its agent went on without it (WHAT:
where it is now); `not', not answered \(WHAT: why).  In its agent's topic, as it
always did (\"answered in Emacs\" for `on' too); in the Requests topic, by whom
too.  What's attached to one too long for a message: deleted with a request's
message, else now."
  (dolist (question (plist-get entry :questions))
    (agent-workspace-telegram--question-settle question how what))
  (when-let* ((handle (plist-get entry :handle))
              ;; Its message has room for this much more.
              (what (if (and what (plist-get entry :body)) (agent-workspace-telegram--shorten what 200) (or what "")))
              ;; A permission's option can have the command in it.
              (what (if (plist-get entry :literal) (agent-workspace-telegram-bot-literal what) what)))
    (unless (plist-get entry :request)
      (mapc #'agent-workspace-telegram-bot-delete (plist-get entry :attached))
      ;; What it says of how to answer it, and of the file, no longer so.
      ;; Refused, sent in short: that stays, or its edit is refused too.
      (when-let* ((body (plist-get entry :body))
                  ((not (agent-workspace-telegram-bot-short-text handle))))
        (agent-workspace-telegram-bot-set-text handle body)))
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
\(THREAD . MESSAGE), the topic's and its message's ids; else nil.  Of several,
the latest sent."
  (when-let* ((entry (seq-find (lambda (entry) (plist-get entry :request))
                               (gethash agent agent-workspace-telegram--hands)))
              (handle (plist-get entry :handle))
              (message (agent-workspace-telegram-bot-message-id handle))
              (thread (agent-workspace-telegram-bot-handle-thread handle)))
    (cons thread message)))

(defun agent-workspace-telegram--hand-move (agent)
  "What AGENT's raised hand asks, sent to its thread now closed, asked again.
Its thread closed (agent-workspace-telegram-crew-threads.el): its topic
deleted, its messages with it; asked again where it goes now, its
crew's Requests topic; its first messages no longer waiting.  Non-nil if it was
there."
  (when-let* ((entries (seq-filter (lambda (entry) (and (plist-get entry :handle) (not (plist-get entry :request))))
                                   (gethash agent agent-workspace-telegram--hands))))
    (dolist (entry entries)
      (agent-workspace-telegram--hand-forget agent entry)
      (dolist (handle (cons (plist-get entry :handle)
                            (mapcar (lambda (question) (plist-get question :handle)) (plist-get entry :questions))))
        (when handle
          (agent-workspace-telegram-bot-mark-answered handle 'emacs))))
    (agent-workspace-telegram--hands-send
     agent (seq-filter (lambda (key) (seq-some (lambda (entry) (equal (plist-get entry :key) key)) entries))
                       (agent-workspace-hand-keys agent)))
    t))

(defun agent-workspace-telegram--hand-press (agent sent label)
  "LABEL pressed on the message of AGENT's hand SENT, what happened said.
SENT: its entry in `agent-workspace-telegram--hands' as it was sent.  Still
that hand: answered.  Failed: its agent still asking it, kept, to press again;
else its message says why.  Closed (another hand since, or none, or LABEL nil:
its message edited, its buttons left on your phone): nothing answered, its
buttons removed again, the hand raised now left alone.  Whatever else its agent
asks waits on."
  (let* ((key (plist-get sent :key))
         (entry (agent-workspace-telegram--hand-entry agent key)))
    (if (not (and label entry))
        (progn
          (agent-workspace-telegram-bot-say
           (format "It's closed: %s no longer asks that" (agent-workspace-agent-name agent)))
          (agent-workspace-telegram-bot-clear-buttons (plist-get sent :handle)))
      ;; Forgotten first: its hand lowered within the answer isn't "answered in
      ;; Emacs".
      (agent-workspace-telegram--hand-forget agent entry)
      (condition-case err
          (let ((agent-workspace-telegram--answering t))
            (agent-workspace-hand-answer agent label key))
        (:success
         (agent-workspace-telegram-bot-say (format "Answered: %s" label))
         (agent-workspace-telegram--hand-settle entry 'you label))
        (error
         (let ((why (error-message-string err)))
           (agent-workspace-telegram-bot-say (format "Not answered: %s" why))
           (if (agent-workspace-telegram--questions-still-p agent key)
               (agent-workspace-telegram--hand-keep agent entry)
             (agent-workspace-telegram--hand-settle entry 'not why))))))))

(defun agent-workspace-telegram--hand-answer-text (agent text &optional key)
  "Answer AGENT's question in its session with TEXT, your own words.
By `agent-workspace-hand-answer-text', only while it's its hand KEY's if
given: its message here settled, \"answered\".  Else a user error, nothing
answered, its message as it was."
  (let ((entry (agent-workspace-telegram--hand-entry agent (or key (agent-workspace-hand-key agent))))
        (lines (split-string (string-trim text) "\n")))
    ;; Forgotten first: its hand lowered within the answer isn't "answered in
    ;; Emacs". Kept again if it wasn't answered.
    (when entry (agent-workspace-telegram--hand-forget agent entry))
    (condition-case err
        (agent-workspace-hand-answer-text agent text key)
      (user-error
       (when entry (agent-workspace-telegram--hand-keep agent entry))
       (signal (car err) (cdr err))))
    (when entry
      (agent-workspace-telegram--hand-settle
       entry 'you (format "answered: %s%s" (truncate-string-to-width (car lines) 60 nil nil "…")
                          (if (cdr lines) " …" ""))))))

(provide 'agent-workspace-telegram-crews)

;;; agent-workspace-telegram-crews.el ends here
