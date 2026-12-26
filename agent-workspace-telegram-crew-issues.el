;;; agent-workspace-telegram-crew-issues.el --- The Issues topic in a crew's group  -*- lexical-binding: t; -*-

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

;; The Issues topic in a crew's group (agent-workspace-telegram.el, THE ISSUES
;; TOPIC): a listing topic (agent-workspace-telegram-crew-listing.el: made,
;; kept, edited while you're away, saying when the crew closes).  Loaded by
;; agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-listing.el and
;; agent-workspace-telegram-crew-board.el (its escaping, the agents' colours,
;; how long).
;;
;; A crew whose project tracks its issues with Beads (its .beads), linked to a
;; group (agent-workspace-telegram-groups.el): a topic named Issues, its icon 📝,
;; made as the group is linked.  In it, two messages, never pinned, posted
;; without a notification:
;;
;;   🛠 In progress · 2
;;
;;   • raf2.9.5 Telegram crew: an Issues topic
;;   🔵 linus (builder) · 25m
;;   • pbk.240 Agent workspace: its pulse
;;   🟣 ken (reviewer) · 1h 5m
;;   [raf2.9.5] [pbk.240]
;;
;;   ⏭ Next up · 14
;;
;;   1. raf2.9.6 · builder: Telegram crew: on demand
;;   2. pbk.241 · reviewer: Review the pulse
;;   … and 4 more
;;
;;   ✅ 5 closed today · ⛔ 3 blocked
;;   [raf2.9.6] [pbk.241]
;;   ...
;;
;; IN PROGRESS: each issue in progress, its id (without the project's prefix, as
;; the app's issue list shows it) and title, the agent holding it (its assignee,
;; else the agent on it: its colour, name and role; one not in the crew, its
;; name) and for how long (bd's started_at, asked of bd once for each issue as
;; it's first seen in progress).  NEXT UP: the ready issues (bd ready, epics
;; aside) in the order the roles' loops take them, the highest priority first,
;; each with the role its labels go to; the first
;; `agent-workspace-telegram-crew-issues--most', how many more said.  One given
;; to an agent meanwhile isn't next any more.  Then a line: how many were closed
;; today, how many are blocked.
;;
;; WHERE IT COMES FROM: the issues as the crew's app fetches them
;; (agent-workspace-issues.el: as it opens, after an agent's bd command, at the
;; end of each turn, as .beads changes), each fetch told
;; (`agent-workspace-issues-fetched-functions'): the messages brought up to date
;; as each crew's listing is, while you're away (an edit never notifies), every
;; `agent-workspace-telegram-crew-issues-interval' seconds at most, nothing
;; changed no edit, none while the bot's queue is long; back at Emacs, each
;; saying it's not updated since.  An agent renamed, or of another colour or
;; role, its line follows.  While you're away, looked at again every
;; `agent-workspace-telegram-crew-issues--tick' seconds (for how long).
;;
;; SHOW: each issue a message lists has a button, its id as the message shows
;; it, as many in a row as a phone shows uncut (three of up to 7 columns, two of
;; 14, else one); pressed, the issue in full (bd show: its title, type,
;; priority, status, who has it, its labels, its epic, its description, design,
;; acceptance criteria and notes) a reply to that message.  /show ID, anywhere
;; in the group, the same, a reply to it (its id as shown: bd finds the rest).
;; After Emacs restarts too, and with the crew closed: the button names the
;; issue, bd runs in the group's project.  No such issue, or bd failing: said
;; there.
;;
;; THE CREW CLOSED: each message says so
;; (agent-workspace-telegram-crew-listing.el), the topic left open; back, each
;; brought up to date.  A project without .beads: no Issues topic.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-requests)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-role "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-colour "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-issue "agent-workspace-core" (agent) t)
;; The issues as the app last fetched them, used when there (this file loaded
;; after a fetch: config-reload.sh).
(declare-function agent-workspace-issues-data "agent-workspace-issues")

(defconst agent-workspace-telegram-crew-issues--most 10
  "The ready issues Next up lists at most (the rest counted).")

(defconst agent-workspace-telegram-crew-issues--tick 300
  "Seconds between two looks at the messages while you're away, nothing fetched:
for how long each issue's been in progress.")

(defconst agent-workspace-telegram-crew-issues--bd-timeout 30
  "Seconds bd may take to answer (a lock, a prompt): longer, stopped.")

(defvar agent-workspace-telegram-crew-issues--data (make-hash-table :test #'equal)
  "Each crew's issues as last fetched: PROJECT → them.
Agent workspace's: :doing :ready :blocked :done :prefix...  A fetch that
failed: kept as it was.")

(defvar agent-workspace-telegram-crew-issues--started (make-hash-table :test #'equal)
  "When each crew's issues in progress started, as bd says:
PROJECT → ((ID . TIME)...), TIME a `float-time', or `unknown' (bd didn't say).")

(defvar agent-workspace-telegram-crew-issues--asking nil
  "The projects whose issues in progress bd is asked when they started.
Its answer to come.")

;; ITS ISSUES
(defun agent-workspace-telegram-crew-issues--beads-p (project)
  "Non-nil if PROJECT tracks its issues with Beads."
  (file-directory-p (expand-file-name ".beads" project)))

(defun agent-workspace-telegram-crew-issues--handles (project)
  "PROJECT's messages in its Issues topic, in order:
\(PROJECT . doing), (PROJECT . next); none if its crew isn't open in Emacs, or
it has no Beads."
  (and (member project (agent-workspace-crews))
       (agent-workspace-telegram-crew-issues--beads-p project)
       (list (cons project 'doing) (cons project 'next))))

(defun agent-workspace-telegram-crew-issues--member-p (handle)
  "Non-nil if HANDLE's message is still one of its crew's."
  (member handle (agent-workspace-telegram-crew-issues--handles (car handle))))

(defun agent-workspace-telegram-crew-issues--of (project)
  "PROJECT's issues as last fetched, or nil if none were."
  (or (gethash project agent-workspace-telegram-crew-issues--data)
      (when-let* (((fboundp 'agent-workspace-issues-data))
                  (data (agent-workspace-issues-data project))
                  ((not (plist-get data :error))))
        data)))

(defun agent-workspace-telegram-crew-issues--ready (data)
  "DATA's ready issues next up, in order: none given to an agent meanwhile."
  (seq-remove (lambda (issue) (plist-get issue :given)) (plist-get data :ready)))

(defun agent-workspace-telegram-crew-issues--listed (handle data)
  "The issues HANDLE's message lists, from DATA, in order."
  (pcase (cdr handle)
    ('doing (plist-get data :doing))
    ('next (seq-take (agent-workspace-telegram-crew-issues--ready data) agent-workspace-telegram-crew-issues--most))))

;; RUNNING BD
(defun agent-workspace-telegram-crew-issues--bd (project args callback)
  "Run bd with ARGS in PROJECT, in the background:
CALLBACK with its JSON (a list of alists), or the symbol `error' (bd failing,
not there, or no answer in `agent-workspace-telegram-crew-issues--bd-timeout'
seconds): later, never within this call."
  (let* ((output (generate-new-buffer " *telegram bd*"))
         (default-directory (file-name-as-directory project))
         (process
          (condition-case nil
              (make-process
               :name "telegram-bd" :buffer output :command (cons "bd" args)
               :connection-type 'pipe :noquery t
               :stderr (get-buffer-create " *telegram bd errors*")
               :sentinel (lambda (process _event)
                           (unless (process-live-p process)
                             (when (timerp (process-get process 'timer)) (cancel-timer (process-get process 'timer)))
                             (let ((text (with-current-buffer output (buffer-string))))
                               (kill-buffer output)
                               (funcall callback
                                        (or (and (eq (process-status process) 'exit)
                                                 (eql (process-exit-status process) 0)
                                                 (condition-case nil
                                                     (json-parse-string text :object-type 'alist :array-type 'list
                                                                        :null-object nil :false-object nil)
                                                   (json-error nil)))
                                            'error))))))
            ;; No bd, or the project gone.
            (error (kill-buffer output)
                   (run-at-time 0 nil (lambda () (funcall callback 'error)))
                   nil))))
    (when process
      (process-put process 'timer (run-at-time agent-workspace-telegram-crew-issues--bd-timeout nil #'delete-process process)))
    process))

;; FOR HOW LONG
(defun agent-workspace-telegram-crew-issues--time (text)
  "TEXT, a time as bd writes it (ISO 8601), as a `float-time';
nil if it isn't one."
  ;; date-to-time signals a plain error for a text it can't read.
  (and (stringp text)
       (condition-case nil (float-time (date-to-time text)) (error nil))))

(defun agent-workspace-telegram-crew-issues--since (project id)
  "When PROJECT's issue ID started, as bd said:
a `float-time', `unknown', or nil if bd wasn't asked yet."
  (alist-get id (gethash project agent-workspace-telegram-crew-issues--started) nil nil #'equal))

(defun agent-workspace-telegram-crew-issues--ask-started (project data)
  "Ask bd when PROJECT's issues in progress started, if one isn't known.
One of DATA's, not asked already: then its In progress message brought
up to date.  Those no longer in progress forgotten.  bd failing:
those it was asked for `unknown' (not asked again)."
  (let* ((doing (mapcar (lambda (issue) (plist-get issue :id)) (plist-get data :doing)))
         (known (seq-filter (lambda (entry) (member (car entry) doing))
                            (gethash project agent-workspace-telegram-crew-issues--started))))
    (puthash project known agent-workspace-telegram-crew-issues--started)
    (when (and (seq-some (lambda (id) (not (assoc id known))) doing)
               (not (member project agent-workspace-telegram-crew-issues--asking)))
      (push project agent-workspace-telegram-crew-issues--asking)
      (agent-workspace-telegram-crew-issues--bd
       project '("list" "--status" "in_progress" "--json" "--limit" "0")
       (lambda (json)
         (setq agent-workspace-telegram-crew-issues--asking (delete project agent-workspace-telegram-crew-issues--asking))
         (let ((started (gethash project agent-workspace-telegram-crew-issues--started)))
           (dolist (id doing)
             (unless (assoc id started)
               (let ((issue (and (listp json)
                                 (seq-find (lambda (alist) (equal (alist-get 'id alist) id)) json))))
                 (push (cons id (or (agent-workspace-telegram-crew-issues--time (alist-get 'started_at issue)) 'unknown))
                       started))))
           (puthash project started agent-workspace-telegram-crew-issues--started))
         (agent-workspace-telegram-crew-listing-update 'issues (cons project 'doing)))))))

;; ITS TEXT
(defun agent-workspace-telegram-crew-issues--short (id prefix)
  "ID as the topic shows it:
without PREFIX, the project's issue prefix (a1b for proj-a1b, PREFIX
proj-)."
  (if (and (stringp prefix) (not (string-empty-p prefix))
           (string-prefix-p prefix id) (> (length id) (length prefix)))
      (substring id (length prefix))
    id))

(defun agent-workspace-telegram-crew-issues--title (issue cut)
  "ISSUE's title (HTML), CUT to that many columns if non-nil."
  (agent-workspace-telegram-crew-board--escape (agent-workspace-telegram-crew-board--cut (plist-get issue :title) cut)))

(defun agent-workspace-telegram-crew-issues--holder (project issue)
  "Who holds PROJECT's ISSUE, in words (HTML):
the agent of its crew it's assigned to, else the one on it, its colour, name and
role (\"🟣 ken (reviewer)\"; no role, its name alone); else its assignee; else
nobody."
  (let* ((assignee (plist-get issue :assignee))
         (agent (or (and assignee (agent-workspace-agent assignee project))
                    (seq-find (lambda (agent) (equal (agent-workspace-agent-issue agent) (plist-get issue :id)))
                              (agent-workspace-agents project)))))
    (cond (agent (format "%s %s%s"
                         (or (cdr (assoc (agent-workspace-agent-colour agent) agent-workspace-telegram-crew-board--colours)) "⚪")
                         (agent-workspace-telegram-crew-board--escape (agent-workspace-agent-name agent))
                         (if-let* ((role (agent-workspace-agent-role agent))
                                   ((not (string-empty-p role))))
                             (format " (%s)" (agent-workspace-telegram-crew-board--escape role))
                           "")))
          (assignee (format "👤 %s" (agent-workspace-telegram-crew-board--escape assignee)))
          (t "nobody"))))

(defun agent-workspace-telegram-crew-issues--doing-text (project data cut)
  "PROJECT's In progress message from DATA (Telegram's HTML)
its titles CUT to that many columns (nil: whole)."
  (let ((doing (plist-get data :doing))
        (prefix (plist-get data :prefix)))
    (concat (format "🛠 <b>In progress</b> · %d\n\n" (length doing))
            (if (not doing)
                "Nothing in progress."
              (mapconcat (lambda (issue)
                           (let ((since (agent-workspace-telegram-crew-issues--since project (plist-get issue :id))))
                             (format "• <b>%s</b> %s\n%s%s"
                                     (agent-workspace-telegram-crew-board--escape
                                      (agent-workspace-telegram-crew-issues--short (plist-get issue :id) prefix))
                                     (agent-workspace-telegram-crew-issues--title issue cut)
                                     (agent-workspace-telegram-crew-issues--holder project issue)
                                     (if (numberp since)
                                         (concat " · " (agent-workspace-telegram-crew-board--duration (- (float-time) since)))
                                       ""))))
                         doing "\n")))))

(defun agent-workspace-telegram-crew-issues--next-text (data cut)
  "The Next up message from DATA (Telegram's HTML)
its titles CUT to that many columns (nil: whole): the ready issues, in order,
then how many were closed today and how many are blocked."
  (let* ((ready (agent-workspace-telegram-crew-issues--ready data))
         (shown (seq-take ready agent-workspace-telegram-crew-issues--most))
         (prefix (plist-get data :prefix))
         (index 0))
    (concat (format "⏭ <b>Next up</b> · %d\n\n" (length ready))
            (if (not ready)
                "Nothing ready."
              (concat (mapconcat (lambda (issue)
                                   (format "%d. <b>%s</b> · %s: %s"
                                           (cl-incf index)
                                           (agent-workspace-telegram-crew-board--escape
                                            (agent-workspace-telegram-crew-issues--short (plist-get issue :id) prefix))
                                           (agent-workspace-telegram-crew-board--escape (or (plist-get issue :role) "no role"))
                                           (agent-workspace-telegram-crew-issues--title issue cut)))
                                 shown "\n")
                      (if (> (length ready) (length shown))
                          (format "\n… and %d more" (- (length ready) (length shown)))
                        "")))
            (format "\n\n✅ %d closed today · ⛔ %d blocked"
                    (length (plist-get data :done)) (length (plist-get data :blocked))))))

(defun agent-workspace-telegram-crew-issues--body (handle _chat)
  "HANDLE's message (Telegram's HTML)
or nil while its crew's issues aren't fetched yet: its titles whole, cut where
too long for a message.  An issue in progress not known since when: bd asked."
  (when-let* ((project (car handle))
              (data (agent-workspace-telegram-crew-issues--of project)))
    (when (and (eq (cdr handle) 'doing) (agent-workspace-telegram-crew-issues--member-p handle))
      (agent-workspace-telegram-crew-issues--ask-started project data))
    (cl-loop for cut in '(nil 72 36)
             for text = (if (eq (cdr handle) 'doing)
                            (agent-workspace-telegram-crew-issues--doing-text project data cut)
                          (agent-workspace-telegram-crew-issues--next-text data cut))
             when (or (eql cut 36) (< (length text) 3800))
             return text)))

;; ITS BUTTONS
(defun agent-workspace-telegram-crew-issues--keyboard (handle)
  "HANDLE's message's buttons:
Show for each issue it lists, its id as the message shows it, as many in a row
as a phone shows uncut (`agent-workspace-telegram-bot-per-row'), each one's data
iss:show:ID (an id too long for Telegram's 64 bytes: none); nil for none."
  (when-let* ((data (agent-workspace-telegram-crew-issues--of (car handle)))
              (buttons (seq-keep (lambda (issue)
                                   (let ((callback (format "iss:show:%s" (plist-get issue :id))))
                                     (and (<= (string-bytes callback) 64)
                                          (list :text (agent-workspace-telegram-crew-issues--short
                                                       (plist-get issue :id) (plist-get data :prefix))
                                                :callback_data callback))))
                                 (agent-workspace-telegram-crew-issues--listed handle data))))
    (list :inline_keyboard
          (seq-split buttons (agent-workspace-telegram-bot-per-row
                              (mapcar (lambda (button) (plist-get button :text)) buttons))))))

(agent-workspace-telegram-crew-listing-define
 'issues
 :title "Issues"
 :icon "5373251851074415873"            ; 📝
 :prop :issues
 :on (lambda () agent-workspace-telegram-crew-issues)
 :interval (lambda () agent-workspace-telegram-crew-issues-interval)
 :tick agent-workspace-telegram-crew-issues--tick
 :test #'equal
 :handles #'agent-workspace-telegram-crew-issues--handles
 :key (lambda (handle) (symbol-name (cdr handle)))
 :project #'car
 :member-p #'agent-workspace-telegram-crew-issues--member-p
 :body #'agent-workspace-telegram-crew-issues--body
 :keyboard #'agent-workspace-telegram-crew-issues--keyboard)

;; SHOW
(defun agent-workspace-telegram-crew-issues--field (issue key)
  "ISSUE's (bd's alist) KEY, a string not blank, or nil."
  (let ((value (alist-get key issue)))
    (and (stringp value) (not (string-blank-p value)) (string-trim value))))

(defun agent-workspace-telegram-crew-issues-text (issue)
  "ISSUE (bd show's, an alist)
in full, as Show sends it (Markdown, as `agent-workspace-telegram-bot-send'
takes it): its id and title; its type, priority, status and assignee; its
labels; its epic; its description, design, acceptance criteria, notes, and why
it was closed."
  (let* ((parent (alist-get 'parent issue))
         (epic (and parent (seq-find (lambda (dep) (equal (alist-get 'id dep) parent))
                                     (alist-get 'dependencies issue))))
         (status (alist-get 'status issue))
         (priority (alist-get 'priority issue))
         (labels (alist-get 'labels issue))
         (about (delq nil (list (agent-workspace-telegram-crew-issues--field issue 'issue_type)
                                (and (numberp priority) (format "P%d" priority))
                                (and (stringp status) (string-replace "_" " " status))
                                (agent-workspace-telegram-crew-issues--field issue 'assignee)))))
    (string-join
     (delq nil
           (list (format "**%s** %s" (alist-get 'id issue) (or (alist-get 'title issue) ""))
                 (and about (string-join about " · "))
                 (and labels (concat "Labels: " (string-join labels ", ")))
                 (and parent (format "Part of %s%s" parent
                                     (if-let* ((title (alist-get 'title epic))) (concat ": " title) "")))
                 (and (agent-workspace-telegram-crew-issues--field issue 'description)
                      (concat "\n" (agent-workspace-telegram-crew-issues--field issue 'description)))
                 (and (agent-workspace-telegram-crew-issues--field issue 'design)
                      (concat "\n**Design**\n" (agent-workspace-telegram-crew-issues--field issue 'design)))
                 (and (agent-workspace-telegram-crew-issues--field issue 'acceptance_criteria)
                      (concat "\n**Acceptance criteria**\n" (agent-workspace-telegram-crew-issues--field issue 'acceptance_criteria)))
                 (and (agent-workspace-telegram-crew-issues--field issue 'notes)
                      (concat "\n**Notes**\n" (agent-workspace-telegram-crew-issues--field issue 'notes)))
                 (and (agent-workspace-telegram-crew-issues--field issue 'close_reason)
                      (concat "\n**Closed**\n" (agent-workspace-telegram-crew-issues--field issue 'close_reason)))))
     "\n")))

(defun agent-workspace-telegram-crew-issues-show (project id chat thread reply-to)
  "PROJECT's issue ID in full (bd show)
sent to group CHAT's topic THREAD (nil: General), a reply to message REPLY-TO
there.  No such issue, or bd failing: said there."
  (agent-workspace-telegram-crew-issues--bd
   project (list "show" id "--json")
   (lambda (json)
     (let ((issue (and (consp json) (car json))))
       (when (agent-workspace-telegram-bot-paired-p)
         (agent-workspace-telegram-bot-send (if (consp issue)
                                    (agent-workspace-telegram-crew-issues-text issue)
                                  (format "No issue %s in %s (or bd failed: bd show %s, in the project, says why)."
                                          id (agent-workspace-telegram-crew-name project) id))
                                :chat chat :thread thread :reply-to reply-to))))))

(defun agent-workspace-telegram-crew-issues--button-h (data chat message)
  "Show pressed (DATA iss:show:ID, on MESSAGE in group CHAT;
`agent-workspace-telegram-bot-button-functions'): the issue in full, a reply to
MESSAGE.  The group no longer linked: said in the press's popup.  Non-nil
if it was a Show (the popup's text, if any)."
  (when (string-match "\\`iss:show:\\(.+\\)\\'" data)
    (let ((id (match-string 1 data))
          (project (agent-workspace-telegram-group-crew chat)))
      (if (not project)
          (agent-workspace-telegram-bot-popup (lambda () (agent-workspace-telegram-bot-say "This group isn't linked to a crew any more.")))
        (agent-workspace-telegram-crew-issues-show project id chat agent-workspace-telegram-bot--reply-thread message)
        t))))

(defconst agent-workspace-telegram-crew-issues--show-regexp
  "\\`/show\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+\\(.*\\)\\)?\\'"
  "/show and the id after it.")

(defun agent-workspace-telegram-crew-issues--command-h (message &optional _about)
  "Your MESSAGE, /show ID: in a linked group, that issue in full, a reply to it;
else where to send it said.  Non-nil if it was one
\(`agent-workspace-telegram-bot-message-functions')."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match agent-workspace-telegram-crew-issues--show-regexp text)
      (let* ((id (string-trim (or (match-string 1 text) "")))
             (chat (plist-get (plist-get message :chat) :id))
             (project (agent-workspace-telegram-group-crew chat)))
        (cond ((not project)
               (agent-workspace-telegram-bot-say "Send /show ID in a crew's group: its Issues topic shows the ids."))
              ((or (string-empty-p id) (string-match-p "\\s-" id))
               (agent-workspace-telegram-bot-say "Say which: /show ID, an id as the Issues topic shows it."))
              ((not (agent-workspace-telegram-crew-issues--beads-p project))
               (agent-workspace-telegram-bot-say (format "%s doesn't track its issues with Beads." (agent-workspace-telegram-crew-name project))))
              (t (agent-workspace-telegram-crew-issues-show project id chat (plist-get message :message_thread_id)
                                                (plist-get message :message_id))))
        t))))

;; WHEN IT CHANGES
(defun agent-workspace-telegram-crew-issues--update (project &optional now)
  "PROJECT's messages in its Issues topic brought up to date soon (NOW: at once)."
  (dolist (handle (agent-workspace-telegram-crew-issues--handles project))
    (agent-workspace-telegram-crew-listing-update 'issues handle now)))

(defun agent-workspace-telegram-crew-issues--fetched-h (project data)
  "PROJECT's issues just fetched, DATA: kept, its messages brought up to date.
In `agent-workspace-issues-fetched-functions'; kept unless bd failed."
  (unless (plist-get data :error)
    (puthash project data agent-workspace-telegram-crew-issues--data)
    (when (agent-workspace-telegram-crew-listing-on-p 'issues)
      (agent-workspace-telegram-crew-issues--update project))))

(defun agent-workspace-telegram-crew-issues--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'):
its crew back (or it joined), its messages brought up to date at once; another
colour or role, or gone, its line in In progress follows."
  (when (agent-workspace-telegram-crew-listing-on-p 'issues)
    (let ((project (agent-workspace-agent-project agent)))
      (pcase what
        ('created (agent-workspace-telegram-crew-issues--update project t))
        ((or 'colour 'role 'forgotten)
         (when (agent-workspace-telegram-crew-issues--member-p (cons project 'doing))
           (agent-workspace-telegram-crew-listing-update 'issues (cons project 'doing))))))))

(defun agent-workspace-telegram-crew-issues--renamed-h (agent _was)
  "AGENT renamed (`agent-workspace-renamed-functions'):
its line in In progress follows."
  (let ((handle (cons (agent-workspace-agent-project agent) 'doing)))
    (when (and (agent-workspace-telegram-crew-listing-on-p 'issues) (agent-workspace-telegram-crew-issues--member-p handle))
      (agent-workspace-telegram-crew-listing-update 'issues handle))))

(defun agent-workspace-telegram-crew-issues--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'):
each of its messages saying so, its buttons gone, the topic left open.  An
error only said: the crew closes all the same."
  (with-demoted-errors "Telegram's Issues topic: %S"
    (when (agent-workspace-telegram-crew-listing-on-p 'issues)
      (dolist (message (plist-get (agent-workspace-telegram-crew-listing-kept 'issues project) :messages))
        (agent-workspace-telegram-crew-listing-closed 'issues (cons project (intern (car message))))))))

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh): each
;; linked crew's messages brought up to date now (its issues as its app last
;; fetched them).
(when (agent-workspace-telegram-bot-polling-p)
  (agent-workspace-telegram-crew-listing-catch-up 'issues))

(provide 'agent-workspace-telegram-crew-issues)

;;; agent-workspace-telegram-crew-issues.el ends here
