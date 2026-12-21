;;; agent-workspace-telegram-crew-monitors.el --- The Monitors topic in a crew's group  -*- lexical-binding: t; -*-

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

;; The Monitors topic in a crew's group (agent-workspace-telegram.el, THE
;; MONITORS TOPIC): a listing topic (agent-workspace-telegram-crew-listing.el:
;; made, kept, edited while you're away, closed with the crew).  Loaded by
;; agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-listing.el and
;; agent-workspace-telegram-crew-board.el (its escaping).
;;
;; A crew's monitors are agent-workspace's (agent-workspace-monitors.el: files
;; in .agent-workspace/monitors/, `agent-workspace-monitors' their statuses,
;; `agent-workspace-monitor-functions' each change).  In a linked group
;; (agent-workspace-telegram-groups.el), a topic named Monitors, its icon 👀,
;; made with the first monitor's message: none while the crew has no monitor.
;; In it, a message per monitor, in the crew's order, with its buttons:
;;
;;   ⏲ unstick · on
;;   When: an agent stalled 20m · Do: message it (3 tries)
;;   Last: 08:52 → linus, try 1 of 3: linus moved ✓
;;   Next: 09:10
;;
;;   no change since 08:53
;;   [⏸ Pause] [⚡ Run now]
;;   [🕘 Firings]
;;
;; Its name and status (on, off, paused, not trusted or refused, and why), when
;; it fires and what it does, where it comes from when it isn't the project's
;; own file (From: starter, :when changed by project), its last firing with its
;; outcome (once known: an agent moved or not within its cooldown), when it
;; fires next.  An off one (a file of its name turned it off):
;;
;;   🔕 restart-long-running · off
;;   turned off by .agent-workspace/monitors/restart-long-running.el
;;   When: idle 10m (#lead, #scribe) · Do: start it again, fresh
;;   From: starter, turned off by project
;;
;; Each change of a monitor (fired, its outcome known, paused, resumed, its file
;; changed) edits its message while you're away; a monitor added gets one, at
;; the end, at Emacs too; one removed has its message deleted.  Messages of
;; monitors removed while Emacs wasn't running: deleted as their crew opens (or
;; the bot starts).
;;
;; A TEMPORARY MONITOR (made with agent-workspace monitor add, ending by
;; itself): ⏳ and how it ends on its head line, and who made it:
;;
;;   ⏲ wait-barbara · on · ⏳ once, until 18:30 · made by ada
;;
;; Ended (it fired once, its time up, or removed): its message edited at once,
;; at Emacs too, to say why, its buttons gone, Next dropped, then deleted
;; `agent-workspace-telegram-crew-monitors-ended-shown' seconds later
;; (agent-workspace-telegram-crew-listing.el, AN ITEM ENDED):
;;
;;   ⌛ wait-barbara · ended: it fired once · made by ada
;;   When: barbara at rest · Do: message ada
;;   Last: 18:02 → ada: sent ada: barbara is at rest.  ✓
;;
;;   this message is deleted at 18:32
;;
;; ITS BUTTONS (`agent-workspace-telegram-bot-button-functions'), their data
;; naming the monitor (mon:ACTION:NAME), its crew the group's: they work after
;; Emacs restarts too.  Nothing posted in the topic but the monitors' messages:
;; what a button did, and an error, said in the press's popup on your phone
;; (`agent-workspace-telegram-bot-popup').  PAUSE (RESUME, paused): as p in the
;; app (crew.json keeps it); its message edited at once, at Emacs too.  RUN NOW:
;; asks first, its message's buttons Run and Cancel, then its own back; Run
;; fires it once, as x in the app, what it did in the popup; Cancel, nothing.
;; Not on (paused, off, not trusted, refused): why said, nothing asked.
;; FIRINGS: its recent firings (when, to whom, what it did, its outcome) under
;; its status in its message, its button Hide firings then; hidden by it, or by
;; the message's first update
;; `agent-workspace-telegram-crew-monitors--firings-shown' seconds on.  Each
;; action in the crew's room as yours, from Telegram.  A monitor gone, or its
;; crew closed: said.  Trusting one stays in Emacs, where its file can be read.
;;
;; THE CREW CLOSED (`agent-workspace-closing-functions'): each message says so,
;; its buttons gone, the topic closed; back, its monitors read again bring
;; theirs up to date, the topic reopened.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-agents)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(declare-function agent-workspace-monitors "agent-workspace-monitors")
(declare-function agent-workspace-monitor-pause "agent-workspace-monitors")
(declare-function agent-workspace-monitor-resume "agent-workspace-monitors")
(declare-function agent-workspace-monitor-fire "agent-workspace-monitors")
(declare-function agent-workspace-log-entries "agent-workspace-log")
(declare-function agent-workspace-room-post "agent-workspace-room")
;; Its firings waiting for their outcome, used when they're there.
(declare-function agent-workspace-monitor-pending "agent-workspace-monitors-pane")

(defconst agent-workspace-telegram-crew-monitors--firings 10
  "The recent firings Firings shows at most.")

(defconst agent-workspace-telegram-crew-monitors--firings-shown (* 10 60)
  "Seconds a monitor's message shows its recent firings (Firings pressed)
at most: its first update after that hides them.")

(defvar agent-workspace-telegram-crew-monitors--asking nil
  "The monitors whose message asks Run or Cancel now (Run now pressed):
\(PROJECT . NAME) each.")

(defvar agent-workspace-telegram-crew-monitors--showing nil
  "The monitors whose message shows their recent firings (Firings pressed):
\((PROJECT . NAME) . SINCE) each, SINCE a `float-time'.")

(defconst agent-workspace-telegram-crew-monitors--looks
  '((on "⏲" "on") (off "🔕" "off") (paused "⏸" "paused") (untrusted "🔒" "not trusted")
    (refused "⛔" "refused"))
  "Each status of a monitor: its icon and its word.")

;; ITS MONITORS
(defun agent-workspace-telegram-crew-monitors--statuses (project)
  "PROJECT's monitors' statuses (`agent-workspace-monitors')
its crew open in Emacs; else nil."
  (and (fboundp 'agent-workspace-monitors) (member project (agent-workspace-crews))
       (agent-workspace-monitors project)))

(defun agent-workspace-telegram-crew-monitors--handles (project)
  "PROJECT's monitors as the Monitors topic knows them: (PROJECT . NAME)
each, in order."
  (mapcar (lambda (status) (cons project (plist-get status :name)))
          (agent-workspace-telegram-crew-monitors--statuses project)))

(defun agent-workspace-telegram-crew-monitors--status (handle)
  "The status of HANDLE's monitor, (PROJECT . NAME)
or nil if it's gone (or its crew closed)."
  (seq-find (lambda (status) (equal (plist-get status :name) (cdr handle)))
            (agent-workspace-telegram-crew-monitors--statuses (car handle))))

;; ITS TEXT
(defun agent-workspace-telegram-crew-monitors--time (time)
  "TIME (a `float-time') as a monitor's message says it:
08:52 today, else 18 Dec 08:52."
  (format-time-string (if (equal (format-time-string "%F" time) (format-time-string "%F"))
                          "%H:%M"
                        "%-d %b %H:%M")
                      time))

(defun agent-workspace-telegram-crew-monitors--cut (text &optional width)
  "TEXT's first line, cut to WIDTH characters (120)."
  (truncate-string-to-width (car (split-string (string-trim text) "\n")) (or width 120) nil nil "…"))

(defun agent-workspace-telegram-crew-monitors--when (status)
  "When STATUS's monitor fires, in words: \"an agent stalled 20m\"."
  (let ((text (or (plist-get status :when-text) "")))
    (pcase (car-safe (plist-get status :when))
      ((or :stalled :stuck) (concat "an agent " text))
      (_ text))))

(defun agent-workspace-telegram-crew-monitors--do (status)
  "What STATUS's monitor does, in words: \"message it\"."
  (pcase (plist-get status :do)
    (`(:send ,_ . ,keys) (if-let* ((to (plist-get keys :to))) (format "message %s" to) "message it"))
    (`(:workflow . ,_) (concat "run " (plist-get status :do-text)))
    (`(:tell-user . ,_) "tell you")
    ('function "run its function")
    (_ (or (plist-get status :do-text) ""))))

(defun agent-workspace-telegram-crew-monitors--head (firing tries)
  "FIRING (a monitor's, as its status's :last) in words (HTML):
when, its agent, its try of TRIES.  \"08:52 → linus, try 1 of 3\"."
  (let ((agent (plist-get firing :agent))
        (try (plist-get firing :try))
        (time (plist-get firing :time)))
    (concat (if time (agent-workspace-telegram-crew-monitors--time time) "?")
            (if agent (concat " → " (agent-workspace-telegram-crew-board--escape agent)) "")
            (if (and (numberp try) (numberp tries) (> tries 1)) (format ", try %d of %d" try tries) ""))))

(defun agent-workspace-telegram-crew-monitors--outcome (firing)
  "FIRING's outcome in words (HTML):
its agent moved or not, it failed (why), you told; else what it did, done."
  (let ((escape #'agent-workspace-telegram-crew-board--escape)
        (agent (plist-get firing :agent)))
    (pcase (plist-get firing :outcome)
      ('moved (format "%s moved ✓" (funcall escape (or agent "it"))))
      ('still (format "%s didn't move ✗" (funcall escape (or agent "it"))))
      ('gone (format "%s left the crew" (funcall escape (or agent "it"))))
      ('failed (format "failed%s ✗" (if-let* ((why (plist-get firing :error)))
                                         (concat ": " (funcall escape (agent-workspace-telegram-crew-monitors--cut why)))
                                       "")))
      ('told "told you")
      ('unknown "not known, its crew closed first")
      (_ (concat (funcall escape (agent-workspace-telegram-crew-monitors--cut (or (plist-get firing :did) "done"))) " ✓")))))

(defun agent-workspace-telegram-crew-monitors--last (last tries)
  "LAST, a monitor's last firing (its status's :last), in a line (HTML):
when, its agent, its try of TRIES, its outcome."
  (concat "Last: " (agent-workspace-telegram-crew-monitors--head last tries) ": " (agent-workspace-telegram-crew-monitors--outcome last)))

(defun agent-workspace-telegram-crew-monitors--firing (firing tries)
  "FIRING, of a monitor of TRIES, a line of its Firings (HTML):
when, its agent, its try, by you or not, what it did and its outcome (one
waiting for it: so).  Failed, done or told: its outcome alone says what it did."
  (let ((outcome (plist-get firing :outcome))
        (agent (plist-get firing :agent)))
    (concat (agent-workspace-telegram-crew-monitors--head firing tries)
            (if (plist-get firing :by-you) " (by you)" "")
            ": "
            (if (memq outcome '(moved still gone unknown nil))
                (concat (agent-workspace-telegram-crew-board--escape
                         (agent-workspace-telegram-crew-monitors--cut (or (plist-get firing :did) "…") 80))
                        " · "
                        (cond (outcome (agent-workspace-telegram-crew-monitors--outcome firing))
                              (agent (format "⏳ waiting for %s to move" (agent-workspace-telegram-crew-board--escape agent)))
                              (t "⏳ waiting")))
              (agent-workspace-telegram-crew-monitors--outcome firing)))))

(defun agent-workspace-telegram-crew-monitors-firings-text (firings tries)
  "A monitor's FIRINGS (the newest first)
of a monitor of TRIES, as Firings shows them under its status (Telegram's HTML):
a line each; none, so."
  (if (not firings)
      "🕘 It hasn't fired yet."
    (concat (if (cdr firings)
                (format "🕘 Its last %d firings, the newest first:\n" (length firings))
              "🕘 Its last firing:\n")
            (mapconcat (lambda (firing) (agent-workspace-telegram-crew-monitors--firing firing tries)) firings "\n"))))

(defun agent-workspace-telegram-crew-monitors--ends (status)
  "How STATUS's monitor, a temporary one, ends, in words:
\"once\", \"until 18:30\", \"once, until 18 Dec 18:30\"; its :ends-text if it
says neither; nil if it isn't temporary."
  (when (plist-get status :temporary)
    (let* ((until (plist-get status :until))
           (ends (string-join (delq nil (list (and (plist-get status :once) "once")
                                              (and (numberp until)
                                                   (concat "until " (agent-workspace-telegram-crew-monitors--time until)))))
                              ", ")))
      (if (string-empty-p ends) (or (plist-get status :ends-text) "") ends))))

(defun agent-workspace-telegram-crew-monitors--heading (status)
  "STATUS's monitor's head line (HTML): its icon, name and status;
a temporary one's ⏳ and how it ends, and who made it.  Ended (its :ended): ⌛,
why it ended."
  (let* ((escape #'agent-workspace-telegram-crew-board--escape)
         (ended (plist-get status :ended))
         (look (if ended '("⌛" nil) (alist-get (plist-get status :status) agent-workspace-telegram-crew-monitors--looks)))
         (ends (and (not ended) (agent-workspace-telegram-crew-monitors--ends status))))
    (concat (format "%s <b>%s</b> · %s" (or (car look) "⏲") (funcall escape (plist-get status :name))
                    (funcall escape (or ended (cadr look) (format "%s" (plist-get status :status)))))
            (cond ((not ends) "")
                  ((string-empty-p ends) " · ⏳")
                  (t (concat " · ⏳ " (funcall escape ends))))
            (if (plist-get status :temporary)
                (format " · made by %s" (funcall escape (or (plist-get status :made-by) "the shell")))
              ""))))

(defun agent-workspace-telegram-crew-monitors--from (status)
  "Where STATUS's monitor comes from, when it isn't the project's own file:
its :origin-text, \"starter\", \"starter, :when changed by project\"; nil
for the project's own, a temporary one's, or an Agent workspace that
doesn't say."
  (when-let* ((from (plist-get status :origin-text))
              ((not (member from '("" "project" "temporary")))))
    from))

(defun agent-workspace-telegram-crew-monitors-text (status)
  "A monitor's message (Telegram's HTML)
from its STATUS (as `agent-workspace-monitors' gives it): its head line (its
name and status, a temporary one's end and maker), and why; when and what it
does; where it comes from, when it isn't the project's own file; its last
firing; when it fires next.  Ended (a temporary one's, its :ended): why, on
its head line; no why nor next."
  (let* ((escape #'agent-workspace-telegram-crew-board--escape)
         (ended (plist-get status :ended))
         (tries (plist-get status :tries))
         (when (agent-workspace-telegram-crew-monitors--when status))
         (do (agent-workspace-telegram-crew-monitors--do status))
         (why (and (not ended) (plist-get status :why)))
         (from (agent-workspace-telegram-crew-monitors--from status))
         (last (plist-get status :last))
         (next (and (not ended) (plist-get status :next))))
    (string-join
     (delq nil
           (list (agent-workspace-telegram-crew-monitors--heading status)
                 (and why (format "<i>%s</i>" (funcall escape (agent-workspace-telegram-crew-monitors--cut why))))
                 (and (not (and (string-empty-p when) (string-empty-p do)))
                      (format "When: %s · Do: %s%s" (funcall escape when) (funcall escape do)
                              (if (and (numberp tries) (> tries 1)) (format " (%d tries)" tries) "")))
                 (and from (concat "From: " (funcall escape from)))
                 (and last (agent-workspace-telegram-crew-monitors--last last tries))
                 (and next (format "Next: %s" (agent-workspace-telegram-crew-monitors--time next)))))
     "\n")))

(defun agent-workspace-telegram-crew-monitors--showing-p (handle)
  "Non-nil if HANDLE's monitor's message shows its recent firings:
Firings pressed, not hidden since, at most
`agent-workspace-telegram-crew-monitors--firings-shown' seconds ago."
  (when-let* ((since (alist-get handle agent-workspace-telegram-crew-monitors--showing nil nil #'equal)))
    (< (- (float-time) since) agent-workspace-telegram-crew-monitors--firings-shown)))

(defun agent-workspace-telegram-crew-monitors--body (handle _chat)
  "HANDLE's monitor's message, or nil if it's gone:
its recent firings under its status while it shows them."
  (when-let* ((status (agent-workspace-telegram-crew-monitors--status handle)))
    (concat (agent-workspace-telegram-crew-monitors-text status)
            (if (agent-workspace-telegram-crew-monitors--showing-p handle)
                (concat "\n\n" (agent-workspace-telegram-crew-monitors-firings-text
                                (agent-workspace-telegram-crew-monitors-firings (car handle) (cdr handle))
                                (plist-get status :tries)))
              ""))))

;; ITS BUTTONS
(defun agent-workspace-telegram-crew-monitors--buttons (handle)
  "HANDLE's monitor's buttons:
rows of (LABEL . ACTION), two in a row at most (more, and a phone cuts their
labels).  Asking (Run now pressed): Run and Cancel; else Pause (Resume, paused)
and Run now, then Firings (Hide firings, its message showing them)."
  (if (member handle agent-workspace-telegram-crew-monitors--asking)
      '((("⚡ Run" . "run") ("Cancel" . "cancel")))
    (list (list (if (plist-get (agent-workspace-telegram-crew-monitors--status handle) :paused)
                    '("▶️ Resume" . "resume")
                  '("⏸ Pause" . "pause"))
                '("⚡ Run now" . "fire"))
          (list (if (agent-workspace-telegram-crew-monitors--showing-p handle)
                    '("🕘 Hide firings" . "hide")
                  '("🕘 Firings" . "firings"))))))

(defun agent-workspace-telegram-crew-monitors--keyboard (handle)
  "HANDLE's monitor's buttons as an inline keyboard, or nil.
Each one's data mon:ACTION:NAME; nil (none) if that's longer than
Telegram takes (64 bytes: a monitor's name of 50 or so)."
  (let ((rows (mapcar (lambda (row)
                        (mapcar (lambda (button)
                                  (list :text (car button)
                                        :callback_data (format "mon:%s:%s" (cdr button) (cdr handle))))
                                row))
                      (agent-workspace-telegram-crew-monitors--buttons handle))))
    (unless (seq-some (lambda (button) (> (string-bytes (plist-get button :callback_data)) 64))
                      (apply #'append rows))
      (list :inline_keyboard rows))))

(agent-workspace-telegram-crew-listing-define
 'monitors
 :title "Monitors"
 :icon "5357121491508928442"            ; 👀
 :prop :monitors
 :on (lambda () (and agent-workspace-telegram-crew-monitors (fboundp 'agent-workspace-monitors)))
 :interval (lambda () agent-workspace-telegram-crew-monitors-interval)
 :test #'equal
 :handles #'agent-workspace-telegram-crew-monitors--handles
 :key #'cdr
 :project #'car
 :member-p #'agent-workspace-telegram-crew-monitors--status
 :body #'agent-workspace-telegram-crew-monitors--body
 :keyboard #'agent-workspace-telegram-crew-monitors--keyboard
 :stamp t
 :prune t)

;; ITS FIRINGS
(defun agent-workspace-telegram-crew-monitors--logged (entry)
  "ENTRY, a monitor's in its crew's log (agent-workspace's), as its firing:
a plist as a status's :last, its outcome a symbol (as read back from the log's
file too)."
  (let ((outcome (plist-get entry :outcome)))
    (list :time (plist-get entry :fired) :agent (plist-get entry :agent) :try (plist-get entry :try)
          :did (plist-get entry :did) :outcome (and outcome (intern (format "%s" outcome)))
          :error (plist-get entry :error) :by-you (and (plist-get entry :by-you) t))))

(defun agent-workspace-telegram-crew-monitors-firings (project name)
  "PROJECT's monitor NAME's recent firings, the newest first.
At most `agent-workspace-telegram-crew-monitors--firings': those waiting
for their outcome (its :outcome nil), and those of its crew's log."
  (let ((pending (and (fboundp 'agent-workspace-monitor-pending)
                      (agent-workspace-monitor-pending project name)))
        (logged (and (fboundp 'agent-workspace-log-entries)
                     (cl-loop for entry in (agent-workspace-log-entries project)
                              when (and (eq (plist-get entry :kind) 'monitor)
                                        (equal (plist-get entry :monitor) name))
                              collect (agent-workspace-telegram-crew-monitors--logged entry)))))
    (seq-take (seq-sort-by (lambda (firing) (or (plist-get firing :time) 0)) #'> (append pending logged))
              agent-workspace-telegram-crew-monitors--firings)))

;; WHAT ITS BUTTONS DO
(defun agent-workspace-telegram-crew-monitors--say (format-string &rest args)
  "FORMAT-STRING with ARGS said in the press's popup, a sentence."
  (agent-workspace-telegram-bot-say (concat (apply #'format format-string args) ".")))

(defun agent-workspace-telegram-crew-monitors--plain (html)
  "HTML (Telegram's, its entities but no tags: a firing's line)
as plain text, for a popup."
  (replace-regexp-in-string "&\\(lt\\|gt\\|amp\\);"
                            (lambda (entity) (pcase entity ("&lt;" "<") ("&gt;" ">") (_ "&")))
                            html t t))

(defun agent-workspace-telegram-crew-monitors--did (project name what)
  "WHAT done to PROJECT's monitor NAME from Telegram:
in its crew's room, as yours."
  (agent-workspace-room-post project :kind 'you :to (format "monitor %s" name)
                             :text (format "%s  (from Telegram)" what)))

(defun agent-workspace-telegram-crew-monitors--refresh (handle)
  "HANDLE's monitor's message edited at once to show it as it is now.
At Emacs too."
  (agent-workspace-telegram-crew-listing-update 'monitors handle t t))

(defun agent-workspace-telegram-crew-monitors--markup (handle chat message)
  "HANDLE's monitor's MESSAGE (its id) in CHAT:
its buttons as they are now, its text as it is (kept: its next look doesn't send
them again)."
  (agent-workspace-telegram-crew-listing-set-buttons 'monitors handle chat message))

(defun agent-workspace-telegram-crew-monitors--pause (handle pause chat message)
  "HANDLE's monitor paused (PAUSE non-nil) or resumed, as p in the app:
said, and in the crew's room.  Already so (its message as it was before):
said.  Its MESSAGE in CHAT edited at once either way: its buttons (Resume
or Pause, its text maybe the same: a refused monitor's), its text."
  (let ((project (car handle))
        (name (cdr handle)))
    (if (eq (and (plist-get (agent-workspace-telegram-crew-monitors--status handle) :paused) t) (and pause t))
        (agent-workspace-telegram-crew-monitors--say (if pause "Monitor %s is paused already" "Monitor %s isn't paused") name)
      (condition-case err
          (progn (if pause
                     (agent-workspace-monitor-pause project name)
                   (agent-workspace-monitor-resume project name))
                 (agent-workspace-telegram-crew-monitors--did project name (if pause "paused" "resumed"))
                 (agent-workspace-telegram-crew-monitors--say (if pause "Monitor %s paused" "Monitor %s resumed") name))
        (user-error (agent-workspace-telegram-crew-monitors--say "Not %s: %s" (if pause "paused" "resumed")
                                                     (error-message-string err)))))
    (agent-workspace-telegram-crew-monitors--markup handle chat message)
    (agent-workspace-telegram-crew-monitors--refresh handle)))

(defun agent-workspace-telegram-crew-monitors--not-run (status)
  "Why STATUS's monitor doesn't run now, a sentence; nil if it's on."
  (let ((name (plist-get status :name)))
    (pcase (plist-get status :status)
      ('on nil)
      ('paused (format "Monitor %s is paused: resume it first" name))
      ('off (format "Monitor %s is off: %s" name (or (plist-get status :why) "a file of its name turned it off")))
      (_ (format "Monitor %s doesn't run: %s" name (or (plist-get status :why) (plist-get status :status)))))))

(defun agent-workspace-telegram-crew-monitors--ask (handle chat message)
  "Run now pressed on HANDLE's monitor's MESSAGE in CHAT:
its buttons Run and Cancel.  Not on: why said, nothing asked."
  (if-let* ((why (agent-workspace-telegram-crew-monitors--not-run (agent-workspace-telegram-crew-monitors--status handle))))
      (progn (agent-workspace-telegram-crew-monitors--say "%s" why)
             (agent-workspace-telegram-crew-monitors--refresh handle))
    (cl-pushnew handle agent-workspace-telegram-crew-monitors--asking :test #'equal)
    (agent-workspace-telegram-crew-monitors--markup handle chat message)))

(defun agent-workspace-telegram-crew-monitors--answered (handle chat message)
  "Run or Cancel pressed on HANDLE's monitor's MESSAGE in CHAT:
its buttons as before."
  (setq agent-workspace-telegram-crew-monitors--asking (remove handle agent-workspace-telegram-crew-monitors--asking))
  (agent-workspace-telegram-crew-monitors--markup handle chat message))

(defun agent-workspace-telegram-crew-monitors--run (handle)
  "HANDLE's monitor fired once now, as x in the app: said in the crew's room;
what it did said (its firings by you since); not run, why.  Its message edited
at once."
  (let ((project (car handle))
        (name (cdr handle))
        (since (floor (float-time))))
    (condition-case err
        (progn
          (agent-workspace-monitor-fire project name)
          (agent-workspace-telegram-crew-monitors--did project name "fired now")
          (let ((firings (seq-filter (lambda (firing) (and (plist-get firing :by-you)
                                                           (>= (or (plist-get firing :time) 0) since)))
                                     (agent-workspace-telegram-crew-monitors-firings project name)))
                (tries (plist-get (agent-workspace-telegram-crew-monitors--status handle) :tries)))
            (agent-workspace-telegram-bot-say
             (concat (format "⚡ Ran %s now" name)
                     (if firings
                         (concat ": " (mapconcat (lambda (firing)
                                                   (agent-workspace-telegram-crew-monitors--plain
                                                    (agent-workspace-telegram-crew-monitors--firing
                                                     (plist-put (copy-sequence firing) :by-you nil) tries)))
                                                 firings "; "))
                       ".")))))
      (user-error (agent-workspace-telegram-crew-monitors--say "Not run: %s" (error-message-string err))))
    (agent-workspace-telegram-crew-monitors--refresh handle)))

(defun agent-workspace-telegram-crew-monitors--show-firings (handle show)
  "HANDLE's monitor's message showing its recent firings, or no longer.
Under its status, SHOW non-nil: edited at once, at Emacs too."
  (setf (alist-get handle agent-workspace-telegram-crew-monitors--showing nil t #'equal) (and show (float-time)))
  (agent-workspace-telegram-crew-monitors--refresh handle))

(defun agent-workspace-telegram-crew-monitors-act (handle action chat message)
  "ACTION (a monitor's button's: pause, resume, fire, run, cancel, firings, hide)
done to HANDLE's monitor, pressed on MESSAGE (its id) in CHAT."
  (pcase action
    ("pause" (agent-workspace-telegram-crew-monitors--pause handle t chat message))
    ("resume" (agent-workspace-telegram-crew-monitors--pause handle nil chat message))
    ("fire" (agent-workspace-telegram-crew-monitors--ask handle chat message))
    ("run" (agent-workspace-telegram-crew-monitors--answered handle chat message)
           (agent-workspace-telegram-crew-monitors--run handle))
    ("cancel" (agent-workspace-telegram-crew-monitors--answered handle chat message)
              (agent-workspace-telegram-crew-monitors--say "Monitor %s not run" (cdr handle)))
    ("firings" (agent-workspace-telegram-crew-monitors--show-firings handle t))
    ("hide" (agent-workspace-telegram-crew-monitors--show-firings handle nil))))

(defun agent-workspace-telegram-crew-monitors--button-h (data chat message)
  "A monitor's button pressed: ACTION done to the crew's monitor NAME.
DATA mon:ACTION:NAME, on MESSAGE in group CHAT
\(`agent-workspace-telegram-bot-button-functions'); what it did said in
the press's popup: nothing posted in the Monitors topic but the monitors'
messages.  Its crew closed, or it
gone: said there too.  Non-nil if it was a monitor's (the popup's text, if any)."
  (when (string-match "\\`mon:\\([a-z-]+\\):\\(.+\\)\\'" data)
    (let* ((action (match-string 1 data))
           (name (match-string 2 data))
           (project (agent-workspace-telegram-group-crew chat))
           (handle (cons project name)))
      (agent-workspace-telegram-bot-popup
       (lambda ()
         (cond ((not project) (agent-workspace-telegram-crew-monitors--say "This group isn't linked to a crew any more"))
               ((not (and (fboundp 'agent-workspace-crews) (member project (agent-workspace-crews))))
                (agent-workspace-telegram-crew-monitors--say "%s isn't open in Emacs: open it (M-x agent-workspace-open in its project) first"
                                                 (agent-workspace-telegram-crew-name project)))
               ((not (agent-workspace-telegram-crew-monitors--status handle))
                (agent-workspace-telegram-crew-monitors--say "Monitor %s is no longer in %s" name
                                                 (agent-workspace-telegram-crew-name project)))
               (t (agent-workspace-telegram-crew-monitors-act handle action chat message))))))))

;; WHEN IT CHANGES
(defun agent-workspace-telegram-crew-monitors--changed-h (project status)
  "PROJECT's monitor changed, STATUS its status now.
In `agent-workspace-monitor-functions': removed, its message deleted; a
temporary one ended (its :ended), its message edited at once to say why,
its buttons gone, deleted `agent-workspace-telegram-crew-monitors-ended-shown'
seconds later; else brought up to date (posted, if it has none)."
  (when (agent-workspace-telegram-crew-listing-on-p 'monitors)
    (let ((handle (cons project (plist-get status :name))))
      (if (eq (plist-get status :status) 'removed)
          (progn (setq agent-workspace-telegram-crew-monitors--asking (remove handle agent-workspace-telegram-crew-monitors--asking))
                 (setf (alist-get handle agent-workspace-telegram-crew-monitors--showing nil t #'equal) nil)
                 (if (plist-get status :ended)
                     (agent-workspace-telegram-crew-listing-end 'monitors handle (agent-workspace-telegram-crew-monitors-text status)
                                                    agent-workspace-telegram-crew-monitors-ended-shown)
                   (agent-workspace-telegram-crew-listing-remove 'monitors handle)))
        (agent-workspace-telegram-crew-listing-update 'monitors handle)))))

(defun agent-workspace-telegram-crew-monitors--crew-h (agent what)
  "AGENT made, or its crew back: its crew's monitors removed, theirs deleted.
WHAT `created' (`agent-workspace-change-functions'): the messages of its
crew's monitors removed meanwhile (Emacs not running) deleted."
  (when (and (eq what 'created) (agent-workspace-telegram-crew-listing-on-p 'monitors))
    (agent-workspace-telegram-crew-listing-prune 'monitors (agent-workspace-agent-project agent))))

(defun agent-workspace-telegram-crew-monitors--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'):
each monitor's message saying so, its buttons gone (nothing asked nor shown any
more), the topic closed.  An error only said: the crew closes all the same."
  (with-demoted-errors "Telegram's Monitors topic: %S"
    (setq agent-workspace-telegram-crew-monitors--asking
          (seq-remove (lambda (handle) (equal (car handle) project)) agent-workspace-telegram-crew-monitors--asking)
          agent-workspace-telegram-crew-monitors--showing
          (seq-remove (lambda (shown) (equal (caar shown) project)) agent-workspace-telegram-crew-monitors--showing))
    (when (agent-workspace-telegram-crew-listing-on-p 'monitors)
      (dolist (message (plist-get (agent-workspace-telegram-crew-listing-kept 'monitors project) :messages))
        (agent-workspace-telegram-crew-listing-closed 'monitors (cons project (car message)))))))

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh): each
;; linked crew's messages brought up to date now.
(when (agent-workspace-telegram-bot-polling-p)
  (agent-workspace-telegram-crew-listing-catch-up 'monitors))

(provide 'agent-workspace-telegram-crew-monitors)

;;; agent-workspace-telegram-crew-monitors.el ends here
