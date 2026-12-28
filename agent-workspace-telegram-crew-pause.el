;;; agent-workspace-telegram-crew-pause.el --- A crew paused and resumed from its group  -*- lexical-binding: t; -*-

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

;; The crew's own message in the Agents topic
;; (agent-workspace-telegram-crew-agents.el, which has it as the first of its
;; items): whether the crew runs, is pausing or paused, and since when, with
;; the buttons that pause and resume it.  Loaded by
;; agent-workspace-telegram-parts.el, before
;; agent-workspace-telegram-crew-agents.el.
;;
;;   👥 Crew · ⏸ pausing since 14:32
;;   3 agents: 1 lead, 1 builder, 1 reviewer
;;   Still finishing: ken, ada
;;
;;   [▶️ Resume] [⏹ Pause now]
;;
;; Running: Pause and Pause now; pausing: Resume and Pause now; paused: Resume.
;; What they do is Agent workspace's (`agent-workspace-crew-pause',
;; `agent-workspace-crew-resume'), said in the press's popup.  An Agent
;; workspace without them: no such message.
;;
;; RESUME DOESN'T HOLD EMACS: Agent workspace asks its tracker in the
;; background about the issues of those interrupted, the crew paused until
;; then.  The popup comes once it goes on; too late for one, a message in the
;; topic.
;;
;; PAUSE NOW ASKS FIRST, on the message itself: whom it interrupts, with Pause
;; now and Cancel.  Its Pause now names those it asked about (its data): one
;; more at work since, or another question asked since, and it asks again.
;; Pause now is on the right, and on the left as it asks: pressed twice by
;; mistake, the second press is Cancel's.
;;
;; WHEN IT CHANGES, from here, the app or the shell: each pause and resume, and
;; the last agent finishing, posts in the crew's room
;; (`agent-workspace-room-post-functions').  Its message edited then at Emacs
;; too, unlike an agent's.
;;
;; HOW MANY AGENTS, in all and in each role, in its roles' order: one joining,
;; leaving or given another role edits the message, at Emacs too.  Kept with the
;; link as last seen, for once the crew is closed.
;;
;; SINCE WHEN: a pause knows; a crew running, since its last Resume, noted here
;; and kept with the link; none noted yet, not said.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-listing)

(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-role-text "agent-workspace-core")
(declare-function agent-workspace-agents-by-role "agent-workspace-app")
(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-crew-pause "agent-workspace-pause")
(declare-function agent-workspace-crew-pause-interrupts "agent-workspace-pause")
(declare-function agent-workspace-crew-pause-state "agent-workspace-pause")
(declare-function agent-workspace-crew-resume "agent-workspace-pause")

(defconst agent-workspace-telegram-crew-pause-key "(crew)"
  "The key of the crew's message among its agents', which go by their names.
No agent's name has parentheses.")

(defvar agent-workspace-telegram-crew-pause--handles (make-hash-table :test #'equal)
  "Each project's crew's handle in the Agents topic: (crew PROJECT).
The same object each time, as the topic's handles are compared with `eq'.")

(defvar agent-workspace-telegram-crew-pause--asking nil
  "The crews whose message asks whether to pause now: (PROJECT . INTERRUPTS)...
INTERRUPTS as `agent-workspace-crew-pause-interrupts' gave it then.")

;; ITS HANDLE
(defun agent-workspace-telegram-crew-pause-handle (project)
  "PROJECT's crew's handle in the Agents topic."
  (or (gethash project agent-workspace-telegram-crew-pause--handles)
      (puthash project (list 'crew project) agent-workspace-telegram-crew-pause--handles)))

(defun agent-workspace-telegram-crew-pause-project (handle)
  "The project of HANDLE if it's a crew's; nil if it's an agent."
  (and (eq (car-safe handle) 'crew) (cadr handle)))

(defun agent-workspace-telegram-crew-pause-there-p (project)
  "Non-nil if PROJECT's crew has a message of its own:
it's open in Emacs, and its Agent workspace pauses a crew."
  (and (fboundp 'agent-workspace-crew-pause-interrupts)
       (agent-workspace-agents project)
       t))

;; ITS STATE
(defun agent-workspace-telegram-crew-pause--kept (project)
  "PROJECT's crew's state as last seen, kept with its link: (STATE . SINCE).
STATE running, pausing or paused; SINCE a `float-time', nil if not known."
  (or (plist-get (agent-workspace-telegram-crew-listing-kept 'agents project) :crew)
      '(running)))

(defun agent-workspace-telegram-crew-pause--note (project)
  "PROJECT's crew's state now, kept: non-nil if it's another than before.
See `agent-workspace-telegram-crew-pause--kept'.  Another: what Pause now
asked is no longer asked.  No topic yet: not kept, as it's made anew."
  (let* ((was (agent-workspace-telegram-crew-pause--kept project))
         (pause (agent-workspace-crew-pause-state project))
         (now (cond (pause (cons (plist-get pause :state) (plist-get pause :since)))
                    ((eq (car was) 'running) was)
                    (t (cons 'running (float-time))))))
    (when (and (not (equal was now))
               (plist-get (agent-workspace-telegram-crew-listing-kept 'agents project) :thread))
      (agent-workspace-telegram-crew-listing--keep 'agents project :crew now)
      (agent-workspace-telegram-crew-pause--asked project nil)
      t)))

(defun agent-workspace-telegram-crew-pause--numbers (project)
  "How many agents PROJECT's crew has in each role, as last seen.
\((ROLE . COUNT)...), in its roles' order, the workers with no issue last,
their ROLE \"worker\"; kept with its link."
  (plist-get (agent-workspace-telegram-crew-listing-kept 'agents project) :numbers))

(defun agent-workspace-telegram-crew-pause--count (project)
  "PROJECT's crew's numbers now, kept: non-nil if they're others than before.
See `agent-workspace-telegram-crew-pause--numbers'.  No topic yet: not
kept, as it's made anew."
  (let* ((roles (mapcar (lambda (agent)
                          (let ((role (agent-workspace-role-text agent)))
                            (unless (equal role "") role)))
                        (agent-workspace-agents-by-role project)))
         (now (mapcar (lambda (role) (cons role (seq-count (lambda (each) (equal each role)) roles)))
                      (seq-uniq roles))))
    (when (and (not (equal now (agent-workspace-telegram-crew-pause--numbers project)))
               (plist-get (agent-workspace-telegram-crew-listing-kept 'agents project) :thread))
      (agent-workspace-telegram-crew-listing--keep 'agents project :numbers now)
      t)))

(defun agent-workspace-telegram-crew-pause--asked (project interrupts)
  "PROJECT's crew's message asks whether to interrupt INTERRUPTS.
nil: it asks nothing."
  (setf (alist-get project agent-workspace-telegram-crew-pause--asking nil t #'equal) interrupts))

(defun agent-workspace-telegram-crew-pause--asks (project)
  "Whom PROJECT's crew's message asks about: `none' for nobody; nil: not asking."
  (alist-get project agent-workspace-telegram-crew-pause--asking nil nil #'equal))

;; ITS TEXT
(defun agent-workspace-telegram-crew-pause--names (names)
  "NAMES in a sentence, for Telegram's HTML: \"ken, ada and eve\"."
  (agent-workspace-telegram-bot--escape
   (if (cdr names)
       (concat (string-join (butlast names) ", ") " and " (car (last names)))
     (or (car names) ""))))

(defun agent-workspace-telegram-crew-pause--question (interrupts)
  "What Pause now asks (Telegram's HTML), INTERRUPTS those at work or `none'."
  (if (eq interrupts 'none)
      "<b>Pause now?</b> Nobody is working: nobody is interrupted."
    (concat (format "<b>Pause now?</b> It interrupts %s, with the commands they run. Issues, branches and files are kept."
                    (agent-workspace-telegram-crew-pause--names (plist-get interrupts :names)))
            (if-let* ((typed (plist-get interrupts :typed)))
                (format "\n⚠ The text typed in Emacs at %s's prompt, not sent, is lost."
                        (agent-workspace-telegram-crew-pause--names typed))
              ""))))

(defun agent-workspace-telegram-crew-pause--numbers-text (numbers)
  "NUMBERS of agents in a line, for Telegram's HTML:
\"3 agents: 2 builder, 1 worker\".  See
`agent-workspace-telegram-crew-pause--numbers'."
  (let ((total (apply #'+ (mapcar #'cdr numbers))))
    (format "%d agent%s: %s" total (if (= total 1) "" "s")
            (mapconcat (pcase-lambda (`(,role . ,count))
                         (format "%d %s" count (agent-workspace-telegram-bot--escape (or role "no role"))))
                       numbers ", "))))

(defun agent-workspace-telegram-crew-pause-text (project)
  "PROJECT's crew's message (Telegram's HTML):
running, pausing or paused, and since when; how many agents, in all and in
each role; who still finishes; what Pause now asks.  Its crew closed: as it
was last seen, its pause no longer read."
  (let ((open (agent-workspace-telegram-crew-pause-there-p project)))
    (when open
      (agent-workspace-telegram-crew-pause--note project)
      (agent-workspace-telegram-crew-pause--count project))
    (pcase-let* ((`(,state . ,since) (agent-workspace-telegram-crew-pause--kept project))
                 (numbers (agent-workspace-telegram-crew-pause--numbers project))
                 (finishing (and open (plist-get (agent-workspace-crew-pause-state project) :finishing)))
                 (asks (and open (agent-workspace-telegram-crew-pause--asks project))))
      (concat (format "👥 <b>Crew</b> · %s %s" (if (eq state 'running) "▶️" "⏸") state)
              (if since (concat " since " (agent-workspace-telegram-crew-listing--time since)) "")
              (if numbers (concat "\n" (agent-workspace-telegram-crew-pause--numbers-text numbers)) "")
              (if finishing
                  (concat "\nStill finishing: " (agent-workspace-telegram-crew-pause--names finishing))
                "")
              (if asks (concat "\n\n" (agent-workspace-telegram-crew-pause--question asks)) "")))))

;; ITS BUTTONS
(defun agent-workspace-telegram-crew-pause--token (interrupts)
  "A short word for INTERRUPTS: the same names, the same word."
  (substring (md5 (format "%S" interrupts) nil nil 'utf-8) 0 8))

(defun agent-workspace-telegram-crew-pause-keyboard (project)
  "PROJECT's crew's message's buttons, an inline keyboard."
  (let ((asks (agent-workspace-telegram-crew-pause--asks project)))
    (list :inline_keyboard
          (list (mapcar (lambda (button)
                          (list :text (car button) :callback_data (concat "crew:" (cdr button))))
                        (cond (asks (list (cons "⏹ Pause now"
                                                (concat "confirm:" (agent-workspace-telegram-crew-pause--token asks)))
                                          '("Cancel" . "cancel")))
                              ((eq (car (agent-workspace-telegram-crew-pause--kept project)) 'running)
                               '(("⏸ Pause" . "pause") ("⏹ Pause now" . "now")))
                              ((eq (car (agent-workspace-telegram-crew-pause--kept project)) 'pausing)
                               '(("▶️ Resume" . "resume") ("⏹ Pause now" . "now")))
                              (t '(("▶️ Resume" . "resume")))))))))

;; WHAT THEY DO
(defun agent-workspace-telegram-crew-pause--say (state)
  "STATE, a crew's pause (`agent-workspace-crew-pause-state'), said."
  (agent-workspace-telegram-bot-say
   (if-let* ((finishing (plist-get state :finishing)))
       (format "Pausing: %s still finishing." (string-join finishing ", "))
     "The crew is paused.")))

(defun agent-workspace-telegram-crew-pause--ask (project)
  "Pause now pressed on PROJECT's crew's message: it asks, naming whom."
  (if (eq (plist-get (agent-workspace-crew-pause-state project) :state) 'paused)
      (agent-workspace-telegram-bot-say "The crew is paused already.")
    (agent-workspace-telegram-crew-pause--asked
     project (or (agent-workspace-crew-pause-interrupts project) 'none))))

(defun agent-workspace-telegram-crew-pause--confirm (project token)
  "PROJECT's crew paused now, as its question of TOKEN was answered.
Not the question asked now, or one it doesn't name at work since: asked
again, nobody interrupted."
  (let ((asked (agent-workspace-telegram-crew-pause--asks project))
        (now (agent-workspace-crew-pause-interrupts project)))
    (if (and asked
             (equal token (agent-workspace-telegram-crew-pause--token asked))
             (seq-every-p (lambda (key)
                            (null (seq-difference (plist-get now key)
                                                  (and (consp asked) (plist-get asked key)))))
                          '(:names :typed)))
        (progn (agent-workspace-telegram-crew-pause--asked project nil)
               (agent-workspace-telegram-crew-pause--say
                (agent-workspace-crew-pause project :now t :by "Telegram")))
      (agent-workspace-telegram-crew-pause--ask project)
      (when (agent-workspace-telegram-crew-pause--asks project)
        (agent-workspace-telegram-bot-say "Who is working has changed: look at the names, then press again.")))))

(defun agent-workspace-telegram-crew-pause--resume (project)
  "Resume pressed on PROJECT's crew's message: the press's popup.
Emacs not waiting: said once the crew goes on, or why it doesn't, its
message then as it is."
  (agent-workspace-telegram-bot-popup-later
   (lambda (say)
     (let ((done (lambda (text)
                   (agent-workspace-telegram-crew-pause-update project t)
                   (funcall say text))))
       (condition-case err
           (agent-workspace-crew-resume
            project "Telegram"
            (lambda (woken why)
              (funcall done (cond (why (format "Not resumed: %s." (string-remove-suffix "." why)))
                                  (woken (format "The crew goes on: woke %s." (string-join woken ", ")))
                                  (t "The crew goes on.")))))
         (user-error (funcall done (format "Not done: %s." (error-message-string err)))))))
   "The crew is still being resumed: a message here says when it goes on."))

(defun agent-workspace-telegram-crew-pause--act (project action)
  "ACTION (a button's of PROJECT's crew's message) done, what it did said.
Not Resume: `agent-workspace-telegram-crew-pause--resume'."
  (condition-case err
      (pcase action
        ("pause" (if (agent-workspace-crew-pause-state project)
                     (agent-workspace-telegram-bot-say "The crew is paused already.")
                   (agent-workspace-telegram-crew-pause--say (agent-workspace-crew-pause project :by "Telegram"))))
        ("now" (agent-workspace-telegram-crew-pause--ask project))
        ("cancel" (agent-workspace-telegram-crew-pause--asked project nil)
                  (agent-workspace-telegram-bot-say "Nobody was interrupted."))
        ((rx bos "confirm:" (let token (+ anything)))
         (agent-workspace-telegram-crew-pause--confirm project token)))
    (user-error (agent-workspace-telegram-bot-say (concat "Not done: " (error-message-string err) ".")))))

(defun agent-workspace-telegram-crew-pause--button-h (data chat _message)
  "A button of a crew's message pressed: DATA crew:ACTION, in group CHAT.
In `agent-workspace-telegram-bot-button-functions': done to the group's
crew, said in the press's popup, its message edited at once (Resume: once
the crew goes on).  Non-nil if it was a crew's (the popup's text, if any,
or `agent-workspace-telegram-bot-popup-later''s)."
  (when (string-prefix-p "crew:" data)
    (let ((project (agent-workspace-telegram-group-crew chat))
          (action (string-remove-prefix "crew:" data)))
      (cond ((not project) "This group isn't linked to a crew any more.")
            ((not (and (featurep 'agent-workspace-core) (member project (agent-workspace-crews))
                       (agent-workspace-telegram-crew-pause-there-p project)))
             (format "%s isn't open in Emacs: open it (M-x agent-workspace-open in its project) first."
                     (agent-workspace-telegram-crew-name project)))
            ((equal action "resume") (agent-workspace-telegram-crew-pause--resume project))
            (t (agent-workspace-telegram-bot-popup
                (lambda ()
                  (agent-workspace-telegram-crew-pause--act project action)
                  (agent-workspace-telegram-crew-pause-update project t))))))))

;; WHEN IT CHANGES
(defun agent-workspace-telegram-crew-pause-update (project &optional now)
  "PROJECT's crew's message brought up to date.
Its state or its numbers others than last seen, or NOW non-nil: at once, at
Emacs too; else as an agent's message is (who still finishes)."
  (when (and (agent-workspace-telegram-crew-listing-on-p 'agents)
             (agent-workspace-telegram-group project)
             (agent-workspace-telegram-crew-pause-there-p project))
    (let* ((state (agent-workspace-telegram-crew-pause--note project))
           (numbers (agent-workspace-telegram-crew-pause--count project))
           (at-once (or state numbers now)))
      (agent-workspace-telegram-crew-listing-update
       'agents (agent-workspace-telegram-crew-pause-handle project) at-once at-once))))

(defun agent-workspace-telegram-crew-pause--post-h (project _entry)
  "PROJECT's room was posted in: its crew paused or resumed, maybe.
In `agent-workspace-room-post-functions': its message edited if so."
  (when (and (agent-workspace-telegram-crew-listing-on-p 'agents)
             (agent-workspace-telegram-group project)
             (agent-workspace-telegram-crew-pause-there-p project)
             (agent-workspace-telegram-crew-pause--note project))
    (agent-workspace-telegram-crew-pause-update project t)))

(defun agent-workspace-telegram-crew-pause-changed (project what)
  "An agent of PROJECT's crew changed, WHAT as `agent-workspace-change-functions'.
The crew's message follows: posted with its first agent, gone with its
last, said to be closed with its crew; how many agents, who still finishes."
  (let ((handle (agent-workspace-telegram-crew-pause-handle project)))
    (pcase what
      ('created (agent-workspace-telegram-crew-pause-update project t))
      ((or 'state 'role) (agent-workspace-telegram-crew-pause-update project))
      ('forgotten (if (agent-workspace-agents project)
                      (agent-workspace-telegram-crew-pause-update project)
                    (agent-workspace-telegram-crew-listing-remove 'agents handle)))
      ;; Said for each of its agents: once here.
      ('closed (agent-workspace-telegram-crew-pause--asked project nil)
               (unless (eq (plist-get (agent-workspace-telegram-crew-listing-message
                                       'agents project agent-workspace-telegram-crew-pause-key)
                                      :footer)
                           'closed)
                 (agent-workspace-telegram-crew-listing-closed 'agents handle))))))

(provide 'agent-workspace-telegram-crew-pause)

;;; agent-workspace-telegram-crew-pause.el ends here
