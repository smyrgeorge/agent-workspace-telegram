;;; agent-workspace-telegram-crew-monitors-tests.el --- Tests for Agent workspace Telegram: crew-monitors  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-monitors.el, on the stand-in Telegram and crew
;; (the test helper), its monitors stood in for, its group linked:
;; a Monitors topic only with monitors, its icon 👀 (one made before given it
;; as the bot starts), a message per monitor (its name and status, when, do,
;; its last firing, next), posted without a notification, its buttons with
;; it, never pinned. Its text for each status and outcome. At Emacs: saying
;; so, not edited. Away: a firing or a pause edits its message, stamped;
;; nothing changed no edit; batched. Back: each edited once, saying you're
;; at Emacs; away again, brought up to date. Its stamp: no change since
;; its text last changed (its day if not today), kept as you come and go
;; and its crew closes and is back. A monitor added: its message;
;; removed, deleted. A temporary one: ⏳, its end and its maker; ended,
;; its message says why, its buttons gone, deleted a while later (kept
;; through its crew opening and closing and Emacs restarting; made again
;; meanwhile, its again). Emacs restarted: the same messages edited, those
;; of monitors gone deleted. The crew closed (an edit on its way too): said,
;; the topic left open; back, brought up to date. Written there: #name
;; to that agent.
;; Its buttons, what each did in the press's popup, nothing posted in the
;; topic: Pause and Resume (its message edited at once, at Emacs too), Run
;; now (Run or Cancel first on its message; not on, why), Firings (in its
;; message: pending and logged, the newest first, at most 10; hidden by a
;; second press, or its first update minutes later); each in the room from
;; Telegram; after Emacs restarted too; a monitor gone, its crew closed or
;; its group unlinked, said.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-monitors--group (plist-get agent-workspace-telegram-test-group :id))

(defvar agent-workspace-telegram-test-crew-monitors nil "The stand-in crew's monitors' statuses, in order.")

(defvar agent-workspace-telegram-test-crew-monitors-log nil
  "The stand-in crew's log's entries, the newest first.")

(defvar agent-workspace-telegram-test-crew-monitors-pending nil
  "The stand-in monitors' firings waiting for their outcome: (NAME
FIRING...) each.")

(defvar agent-workspace-telegram-test-crew-monitors-refuse nil
  "Non-nil: firing a monitor that's on refused with this, as when no agent
is in its event.")

(defun agent-workspace-telegram-test-crew-monitors--status (name &rest props)
  "A monitor NAME's status, as `agent-workspace-monitors' gives it: on,
stalled 20m, sending, 3 tries; PROPS over it."
  (let ((status (list :name name :file (format "/proj/.agent-workspace/monitors/%s.el" name) :project "/proj/"
                      :status 'on :why nil :trusted t :paused nil
                      :when '(:stalled 20) :do '(:send "You've shown no progress: say why.")
                      :tries 3 :cooldown 15 :then '(:tell-user)
                      :when-text "stalled 20m" :do-text "send: You've shown no progress: say why."
                      :last nil :next nil :warnings nil)))
    (while props
      (setq status (plist-put status (pop props) (pop props))))
    status))

(defmacro agent-workspace-telegram-test-crew-monitors--crew (&rest body)
  "BODY on the stand-in crew with two monitors, stuck-on-issue (stalled
20m) and standup (daily at 09:00), the Monitors topic on (edits a short interval
apart), you here (the listings' presence hook alone); its group not
linked yet."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions (list #'agent-workspace-telegram-crew-listing--presence-h))
           (agent-workspace-telegram-crew-monitors t)
           (agent-workspace-telegram-crew-monitors-interval 0.3)
           (agent-workspace-telegram-test-crew-monitors
            (list (agent-workspace-telegram-test-crew-monitors--status "stuck-on-issue")
                  (agent-workspace-telegram-test-crew-monitors--status "standup" :when '(:daily "09:00") :when-text "daily at 09:00"
                                               :do '(:send "Say what you did." :to "#all") :tries 1
                                               :do-text "send to #all: Say what you did."))))
       (agent-workspace-telegram-test-presence-set 'here)
       (cl-letf (((symbol-function 'agent-workspace-monitors)
                  (lambda (&optional project)
                    (and (equal project "/proj/") (mapcar #'copy-sequence agent-workspace-telegram-test-crew-monitors))))
                 ((symbol-function 'agent-workspace-monitor-pause)
                  (lambda (project name) (agent-workspace-telegram-test-crew-monitors--pause project name t)))
                 ((symbol-function 'agent-workspace-monitor-resume)
                  (lambda (project name) (agent-workspace-telegram-test-crew-monitors--pause project name nil)))
                 ((symbol-function 'agent-workspace-monitor-fire) #'agent-workspace-telegram-test-crew-monitors--fire)
                 ((symbol-function 'agent-workspace-log-entries)
                  (lambda (project) (and (equal project "/proj/") agent-workspace-telegram-test-crew-monitors-log)))
                 ((symbol-function 'agent-workspace-monitor-pending)
                  (lambda (project name)
                    (and (equal project "/proj/")
                         (seq-find (lambda (status) (equal (plist-get status :name) name)) agent-workspace-telegram-test-crew-monitors)
                         (cdr (assoc name agent-workspace-telegram-test-crew-monitors-pending))))))
         (setq agent-workspace-telegram-test-crew-monitors-log nil
               agent-workspace-telegram-test-crew-monitors-pending nil
               agent-workspace-telegram-test-crew-monitors-refuse nil
               agent-workspace-telegram-crew-monitors--asking nil
               agent-workspace-telegram-crew-monitors--showing nil)
         (unwind-protect (progn ,@body)
           (let ((agent-workspace-telegram-test-presence-change-functions nil))
             (agent-workspace-telegram-test-presence-set 'here)))))))

(defmacro agent-workspace-telegram-test-crew-monitors (&rest body)
  "BODY as `agent-workspace-telegram-test-crew-monitors--crew', its group linked:
each monitor's message posted."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew-monitors--crew
     (agent-workspace-telegram-test-crew-link)
     (agent-workspace-telegram-test-crew-monitors--posted "stuck-on-issue" "standup")
     ,@body))

(defun agent-workspace-telegram-test-crew-monitors--thread ()
  "The Monitors topic's thread, as kept."
  (plist-get (agent-workspace-telegram-group-monitors "/proj/") :thread))

(defun agent-workspace-telegram-test-crew-monitors--kept (name)
  "Monitor NAME's message, as kept: (:id :text :footer)."
  (cdr (assoc name (plist-get (agent-workspace-telegram-group-monitors "/proj/") :messages))))

(defun agent-workspace-telegram-test-crew-monitors--id (name)
  (plist-get (agent-workspace-telegram-test-crew-monitors--kept name) :id))

(defun agent-workspace-telegram-test-crew-monitors--posted (&rest names)
  "Wait until each monitor of NAMES has its message."
  (dolist (name names)
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-monitors--id name)) (format "%s's message" name))))

(defun agent-workspace-telegram-test-crew-monitors--posts ()
  "The messages posted in the Monitors topic: their params, oldest first."
  (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-monitors--group (agent-workspace-telegram-test-crew-monitors--thread)))

(defun agent-workspace-telegram-test-crew-monitors--edits (name &optional id)
  "The edits of monitor NAME's message (ID, else its kept one's): their
params, oldest first."
  (let ((id (or id (agent-workspace-telegram-test-crew-monitors--id name))))
    (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) agent-workspace-telegram-test-crew-monitors--group)
                                      (equal (plist-get params :message_id) id)))
                (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))

(defun agent-workspace-telegram-test-crew-monitors--edited (name count)
  "Wait until monitor NAME's message has COUNT edits: the last one's params."
  (agent-workspace-telegram-test-wait (lambda () (>= (length (agent-workspace-telegram-test-crew-monitors--edits name)) count))
                       (format "%s's message edited %d times" name count))
  (car (last (agent-workspace-telegram-test-crew-monitors--edits name))))

(defun agent-workspace-telegram-test-crew-monitors--set (name &rest props)
  "Monitor NAME's PROPS set, as agent-workspace does: its change told."
  (let ((status (seq-find (lambda (status) (equal (plist-get status :name) name)) agent-workspace-telegram-test-crew-monitors)))
    (while props
      (plist-put status (pop props) (pop props)))
    (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (copy-sequence status))))

(defun agent-workspace-telegram-test-crew-monitors--pause (project name pause)
  "Monitor NAME of PROJECT paused (PAUSE) or resumed, as agent-workspace
does: kept, its change told. Its file gone: refused."
  (unless (seq-find (lambda (status) (equal (plist-get status :name) name)) agent-workspace-telegram-test-crew-monitors)
    (user-error "No monitor %s in .agent-workspace/monitors/" name))
  (push (list (if pause 'pause 'resume) project name) agent-workspace-telegram-test-crew-done)
  (agent-workspace-telegram-test-crew-monitors--set name :paused (and pause t) :status (if pause 'paused 'on)))

(defun agent-workspace-telegram-test-crew-monitors--fire (project name)
  "Monitor NAME of PROJECT fired now, as agent-workspace does: not on, or
`agent-workspace-telegram-test-crew-monitors-refuse', refused; else ada sent a
message, its outcome waiting, its next try in 15m, its change told.  How many
times."
  (let ((status (seq-find (lambda (status) (equal (plist-get status :name) name)) agent-workspace-telegram-test-crew-monitors)))
    (unless (eq (plist-get status :status) 'on)
      (user-error "Monitor %s doesn't run" name))
    (when agent-workspace-telegram-test-crew-monitors-refuse
      (user-error "%s" agent-workspace-telegram-test-crew-monitors-refuse))
    (push (list 'fire project name) agent-workspace-telegram-test-crew-done)
    (push (list :time (float-time) :agent "ada" :try 1 :did "sent ada: Say why." :outcome nil :by-you t)
          (alist-get name agent-workspace-telegram-test-crew-monitors-pending nil nil #'equal))
    (agent-workspace-telegram-test-crew-monitors--set name :next (+ (float-time) 900))
    1))

(defun agent-workspace-telegram-test-crew-monitors--done (what)
  "What the stand-in crew was asked of its monitors, WHAT (pause, resume,
fire): (PROJECT NAME) each, oldest first."
  (reverse (mapcar #'cdr (seq-filter (lambda (done) (eq (car done) what)) agent-workspace-telegram-test-crew-done))))

(defun agent-workspace-telegram-test-crew-monitors--room ()
  "The entries posted in the stand-in crew's room, oldest first."
  (reverse (mapcar #'cdr (seq-filter (lambda (done) (eq (car done) 'room)) agent-workspace-telegram-test-crew-done))))

(defun agent-workspace-telegram-test-crew-monitors--answer ()
  "Wait until the last button pressed is answered: its popup's text (nil:
none)."
  (let* ((id (format "cb%d" agent-workspace-telegram-test-bot--update-id))
         (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                      (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")))))
    (agent-workspace-telegram-test-wait answer "the press answered")
    (plist-get (funcall answer) :text)))

(defun agent-workspace-telegram-test-crew-monitors--press (name action &optional data)
  "Press ACTION's button (mon:ACTION:NAME, or DATA) on monitor NAME's
message, in the Monitors topic: the popup the press was answered with
\(nil: none)."
  (agent-workspace-telegram-test-bot-press (or data (format "mon:%s:%s" action name)) (agent-workspace-telegram-test-crew-monitors--id name)
                            :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-monitors--thread))
  (agent-workspace-telegram-test-crew-monitors--answer))

(defun agent-workspace-telegram-test-crew-monitors--said ()
  "What the bot said in the Monitors topic besides the monitors' messages:
their texts, oldest first."
  (let ((ids (mapcar (lambda (message) (plist-get (cdr message) :id))
                     (plist-get (agent-workspace-telegram-group-monitors "/proj/") :messages))))
    (mapcar (lambda (params) (plist-get params :text))
            (seq-remove (lambda (params) (member (plist-get params :message_id) ids))
                        (agent-workspace-telegram-test-crew-monitors--posts)))))

(defun agent-workspace-telegram-test-crew-monitors--wait-said (regexp)
  "Wait until the bot said what REGEXP matches in the Monitors topic: its
text."
  (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (said) (string-match-p regexp said)) (agent-workspace-telegram-test-crew-monitors--said)))
                       regexp))

(defun agent-workspace-telegram-test-crew-monitors--labels (markup)
  "MARKUP's buttons, row after row: a list of (LABEL . DATA) each."
  (mapcar (lambda (row)
            (mapcar (lambda (button) (cons (plist-get button :text) (plist-get button :callback_data))) row))
          (plist-get markup :inline_keyboard)))

(defun agent-workspace-telegram-test-crew-monitors--buttons (name &optional paused shown)
  "Monitor NAME's message's buttons, as
`agent-workspace-telegram-test-crew-monitors--labels' says them: PAUSED, Resume;
else Pause; and Run now, in a row, then SHOWN (its firings), Hide firings; else
Firings (two in a row at most: their labels shown in full on a phone)."
  (list (list (if paused
                  (cons "▶️ Resume" (format "mon:resume:%s" name))
                (cons "⏸ Pause" (format "mon:pause:%s" name)))
              (cons "⚡ Run now" (format "mon:fire:%s" name)))
        (list (if shown
                  (cons "🕘 Hide firings" (format "mon:hide:%s" name))
                (cons "🕘 Firings" (format "mon:firings:%s" name))))))

(defun agent-workspace-telegram-test-crew-monitors--asking (name)
  "Monitor NAME's message's buttons while Run now asks, as
`agent-workspace-telegram-test-crew- monitors--labels' says them: Run and
Cancel, in one row."
  (list (list (cons "⚡ Run" (format "mon:run:%s" name))
              (cons "Cancel" (format "mon:cancel:%s" name)))))

(defun agent-workspace-telegram-test-crew-monitors--markups (name count)
  "Wait until monitor NAME's message's buttons were set COUNT times alone
\(editMessageReplyMarkup): the last one's, as
`agent-workspace-telegram-test-crew-monitors-- labels' says them."
  (let ((id (agent-workspace-telegram-test-crew-monitors--id name)))
    (agent-workspace-telegram-test-wait (lambda () (>= (length (agent-workspace-telegram-test-crew-monitors--markup-calls id)) count))
                         (format "%s's buttons set %d times" name count))
    (agent-workspace-telegram-test-crew-monitors--labels (plist-get (car (last (agent-workspace-telegram-test-crew-monitors--markup-calls id))) :reply_markup))))

(defun agent-workspace-telegram-test-crew-monitors--markup-calls (id)
  "The editMessageReplyMarkup calls on message ID: their params, oldest
first."
  (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) agent-workspace-telegram-test-crew-monitors--group)
                                    (equal (plist-get params :message_id) id)))
              (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")))

(defun agent-workspace-telegram-test-crew-monitors--topic-made ()
  "How many times the Monitors topic was asked for."
  (seq-count (lambda (params) (equal (plist-get params :name) "Monitors"))
             (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))

(defun agent-workspace-telegram-test-crew-monitors--at (hours minutes)
  "Today at HOURS:MINUTES, a `float-time'."
  (let ((now (decode-time)))
    (float-time (encode-time (list 0 minutes hours (decoded-time-day now) (decoded-time-month now)
                                   (decoded-time-year now))))))

(defconst agent-workspace-telegram-test-crew-monitors--here
  "\n\n<i>not updated since [0-9][0-9]:[0-9][0-9]: you're at Emacs</i>\\'"
  "How a message ends while you're at Emacs (a regexp).")

(defconst agent-workspace-telegram-test-crew-monitors--stamp
  "\n\n<i>no change since [0-9][0-9]:[0-9][0-9]</i>\\'"
  "How a message ends while you're away (a regexp).")

(defun agent-workspace-telegram-test-crew-monitors--since (time &optional format)
  "How a message ends while you're away, its text last changed at TIME (a
`float-time'), said as FORMAT (`format-time-string''s, %H:%M): a regexp."
  (concat "\n\n<i>no change since " (regexp-quote (format-time-string (or format "%H:%M") time)) "</i>\\'"))

(defun agent-workspace-telegram-test-crew-monitors--changed (name &optional time)
  "When monitor NAME's message's text last changed, as kept. TIME: now
that, as if its text was last sent then."
  (when time
    (agent-workspace-telegram-crew-listing-put 'monitors "/proj/" name
                                   (plist-put (copy-sequence (agent-workspace-telegram-test-crew-monitors--kept name)) :changed time)))
  (plist-get (agent-workspace-telegram-test-crew-monitors--kept name) :changed))

;; ====== ITS TEXT ======

(ert-deftest agent-workspace-telegram-crew-monitors/text ()
  "A monitor's message: its name and status, why it isn't on, when and
what it does (its tries), its last firing with its outcome, next."
  (let ((today (agent-workspace-telegram-test-crew-monitors--at 8 52))
        (system-time-locale "C"))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (agent-workspace-telegram-test-crew-monitors--status
                     "stuck-on-issue" :last (list :time today :agent "linus" :event 'stalled :try 1 :did "sent linus: ..."
                                                  :outcome 'moved)
                     :next (agent-workspace-telegram-test-crew-monitors--at 9 10)))
                   (concat "⏲ <b>stuck-on-issue</b> · on\n"
                           "When: an agent stalled 20m · Do: message it (3 tries)\n"
                           "Last: 08:52 → linus, try 1 of 3: linus moved ✓\n"
                           "Next: 09:10")))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (agent-workspace-telegram-test-crew-monitors--status
                     "nudge" :status 'paused :paused t :when '(:hand 30) :when-text "a hand raised 30m"
                     :do '(:send "Still there?" :to "#lead") :tries 1
                     :last (list :time today :agent "ada" :try 1 :outcome 'still)))
                   (concat "⏸ <b>nudge</b> · paused\n"
                           "When: a hand raised 30m · Do: message #lead\n"
                           "Last: 08:52 → ada: ada didn't move ✗")))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (agent-workspace-telegram-test-crew-monitors--status
                     "review" :status 'untrusted
                     :why "not trusted yet: M-x agent-workspace-trust-monitor lets it run"
                     :when '(:every 60) :when-text "every 1h"
                     :do '(:workflow "review" :issue it) :do-text "workflow review on its issue" :tries 1
                     :last (list :time (float-time (encode-time (list 0 5 14 2 1 2026))) :did "started review-12"
                                 :outcome 'done)))
                   (concat "🔒 <b>review</b> · not trusted\n"
                           "<i>not trusted yet: M-x agent-workspace-trust-monitor lets it run</i>\n"
                           "When: every 1h · Do: run workflow review on its issue\n"
                           "Last: 2 Jan 14:05: started review-12 ✓")))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (agent-workspace-telegram-test-crew-monitors--status
                     "<odd>" :when '(:stuck) :when-text "stuck" :do 'function :do-text "its function"
                     :last (list :time today :agent "ken" :try 3 :outcome 'failed :error "no <such> thing")))
                   (concat "⏲ <b>&lt;odd&gt;</b> · on\n"
                           "When: an agent stuck · Do: run its function (3 tries)\n"
                           "Last: 08:52 → ken, try 3 of 3: failed: no &lt;such&gt; thing ✗")))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (agent-workspace-telegram-test-crew-monitors--status "broken" :status 'refused :why "it calls what waits: sleep-for"
                                                 :when nil :when-text "" :do nil :do-text ""))
                   (concat "⛔ <b>broken</b> · refused\n"
                           "<i>it calls what waits: sleep-for</i>")))))

(ert-deftest agent-workspace-telegram-crew-monitors/off-text ()
  "An off monitor's message (a file of its name turned it off): 🔕 and off
on its head line, not the on monitor's ⏲; under it, the file that turned
it off, as another status's why."
  (should (equal (agent-workspace-telegram-crew-monitors-text
                  (agent-workspace-telegram-test-crew-monitors--status
                   "idle-too-long" :status 'off
                   :off "/proj/.agent-workspace/monitors/idle-too-long.el"
                   :why "turned off by .agent-workspace/monitors/idle-too-long.el"
                   :when '(:idle 10 :agents ("#lead" "#scribe")) :when-text "idle 10m (#lead, #scribe)"
                   :do '(:restart) :do-text "start it again, fresh" :tries 1))
                 (concat "🔕 <b>idle-too-long</b> · off\n"
                         "<i>turned off by .agent-workspace/monitors/idle-too-long.el</i>\n"
                         "When: idle 10m (#lead, #scribe) · Do: start it again, fresh"))))

(ert-deftest agent-workspace-telegram-crew-monitors/from-text ()
  "A monitor that isn't the project's own file says where it comes from,
under when and what it does (its :origin-text): a starter, one a file
changed, replaced or turned off. The project's own, a temporary one, or an
Agent workspace that doesn't say: nothing."
  (let ((system-time-locale "C")
        (status (lambda (&rest props)
                  (apply #'agent-workspace-telegram-test-crew-monitors--status "stuck-on-issue"
                         :origin 'starter :do '(:send "An agent has stalled." :to "#lead") props))))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (funcall status :origin-text "starter"
                             :last (list :time (agent-workspace-telegram-test-crew-monitors--at 8 52) :agent "linus" :try 1
                                         :outcome 'moved)
                             :next (agent-workspace-telegram-test-crew-monitors--at 9 10)))
                   (concat "⏲ <b>stuck-on-issue</b> · on\n"
                           "When: an agent stalled 20m · Do: message #lead (3 tries)\n"
                           "From: starter\n"
                           "Last: 08:52 → linus, try 1 of 3: linus moved ✓\n"
                           "Next: 09:10")))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (funcall status :origin 'local :origin-text "starter, :when changed by project, replaced by local"))
                   (concat "⏲ <b>stuck-on-issue</b> · on\n"
                           "When: an agent stalled 20m · Do: message #lead (3 tries)\n"
                           "From: starter, :when changed by project, replaced by local")))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (funcall status :origin 'project :origin-text "starter, turned off by project" :status 'off
                             :why "turned off by .agent-workspace/monitors/stuck-on-issue.el"))
                   (concat "🔕 <b>stuck-on-issue</b> · off\n"
                           "<i>turned off by .agent-workspace/monitors/stuck-on-issue.el</i>\n"
                           "When: an agent stalled 20m · Do: message #lead (3 tries)\n"
                           "From: starter, turned off by project")))
    (dolist (from '("project" "temporary" nil))
      (should-not (string-match-p "From:" (agent-workspace-telegram-crew-monitors-text
                                           (funcall status :origin 'project :origin-text from)))))))

(defun agent-workspace-telegram-test-crew-monitors--temporary (name &rest props)
  "A temporary monitor NAME's status, as `agent-workspace-monitors' gives
it: on, barbara at rest, messaging ada, once, made by ada; PROPS over it."
  (apply #'agent-workspace-telegram-test-crew-monitors--status name
         :file (format "/proj/.agent-shell/agent-workspace/monitors/%s.el" name)
         :when '(:agent-rest "barbara") :when-text "barbara at rest"
         :do '(:send "barbara is at rest." :to "ada") :do-text "send to ada: barbara is at rest."
         :tries 1 :then nil
         :temporary t :once t :until nil :made-by "ada" :ends-text "once"
         props))

(ert-deftest agent-workspace-telegram-crew-monitors/temporary-text ()
  "A temporary monitor's message: ⏳ and how it ends on its head line (once,
until a time, its day if not today; what agent-workspace says if
neither), who made it (the shell, no agent). Ended: ⌛ and why, its last
firing, no why nor next."
  (let ((system-time-locale "C")
        (last (list :time (agent-workspace-telegram-test-crew-monitors--at 18 2) :agent "ada" :try 1
                    :did "sent ada: barbara is at rest." :outcome 'done)))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (agent-workspace-telegram-test-crew-monitors--temporary "wait-barbara" :until (agent-workspace-telegram-test-crew-monitors--at 18 30)
                                                    :ends-text "once, until 18:30"))
                   (concat "⏲ <b>wait-barbara</b> · on · ⏳ once, until 18:30 · made by ada\n"
                           "When: barbara at rest · Do: message ada")))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (agent-workspace-telegram-test-crew-monitors--temporary "ci" :status 'paused :paused t :once nil
                                                    :until (float-time (encode-time (list 0 5 14 2 1 2026)))
                                                    :made-by nil :when '(:check "make test" :every 5)
                                                    :when-text "check every 5m: make test"
                                                    :do '(:tell-user "CI done.") :do-text "tell you"))
                   (concat "⏸ <b>ci</b> · paused · ⏳ until 2 Jan 14:05 · made by the shell\n"
                           "When: check every 5m: make test · Do: tell you")))
    (should (string-prefix-p "⏲ <b>odd</b> · on · ⏳ once · made by ada\n"
                             (agent-workspace-telegram-crew-monitors-text
                              (agent-workspace-telegram-test-crew-monitors--temporary "odd" :once nil :ends-text "once"))))
    (should (equal (agent-workspace-telegram-crew-monitors-text
                    (agent-workspace-telegram-test-crew-monitors--temporary "wait-barbara" :status 'removed :ended "ended: it fired once"
                                                    :why "a reason" :last last :next (agent-workspace-telegram-test-crew-monitors--at 18 40)))
                   (concat "⌛ <b>wait-barbara</b> · ended: it fired once · made by ada\n"
                           "When: barbara at rest · Do: message ada\n"
                           "Last: 18:02 → ada: sent ada: barbara is at rest. ✓")))
    (should (string-prefix-p "⌛ <b>wait-barbara</b> · removed by the shell · made by ada\n"
                             (agent-workspace-telegram-crew-monitors-text
                              (agent-workspace-telegram-test-crew-monitors--temporary "wait-barbara" :status 'removed
                                                              :ended "removed by the shell"))))
    (should-not (string-match-p "⏳\\|made by" (agent-workspace-telegram-crew-monitors-text (agent-workspace-telegram-test-crew-monitors--status "stuck-on-issue"))))))

;; ====== LINKED ======

(ert-deftest agent-workspace-telegram-crew-monitors/linked-a-topic-a-message-per-monitor ()
  "Linked, you at Emacs: a Monitors topic, kept with the link; in it a
message per monitor, in the crew's order, saying you're at Emacs; its
buttons (Pause, Run now, Firings), no notification, nothing pinned. A
monitor changing meanwhile: no edit."
  (agent-workspace-telegram-test-crew-monitors
    (should (= (agent-workspace-telegram-test-crew-monitors--topic-made) 1))
    (should (integerp (agent-workspace-telegram-test-crew-monitors--thread)))
    (let ((posts (agent-workspace-telegram-test-crew-monitors--posts)))
      (should (= (length posts) 2))
      (should (equal (mapcar (lambda (params) (plist-get params :message_id)) posts)
                     (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup"))))
      (let ((stuck (car posts)))
        (should (string-match-p (concat "\\`⏲ <b>stuck-on-issue</b> · on\n"
                                        "When: an agent stalled 20m · Do: message it (3 tries)"
                                        agent-workspace-telegram-test-crew-monitors--here)
                                (plist-get stuck :text)))
        (should (equal (plist-get stuck :parse_mode) "HTML"))
        (should (plist-get stuck :disable_notification))
        (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get stuck :reply_markup))
                       (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue"))))
      (should (string-prefix-p "⏲ <b>standup</b> · on\nWhen: daily at 09:00 · Do: message #all\n"
                               (plist-get (cadr posts) :text))))
    (should-not (agent-workspace-telegram-test-bot-calls-of "pinChatMessage"))
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :status 'paused :paused t)
    (agent-workspace-telegram-test-settle 0.5)
    (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 2))))

(ert-deftest agent-workspace-telegram-crew-monitors/no-monitors-no-topic ()
  "A crew without monitors: no Monitors topic. Off: none either, monitors
or not."
  (agent-workspace-telegram-test-crew-monitors--crew
    (setq agent-workspace-telegram-test-crew-monitors nil)
    (agent-workspace-telegram-test-crew-link)
    (agent-workspace-telegram-test-settle 0.3)
    (should (= (agent-workspace-telegram-test-crew-monitors--topic-made) 0))
    (should-not (agent-workspace-telegram-group-monitors "/proj/")))
  (agent-workspace-telegram-test-crew-monitors--crew
    (let ((agent-workspace-telegram-crew-monitors nil))
      (agent-workspace-telegram-test-crew-link)
      (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :next (float-time))
      (agent-workspace-telegram-test-settle 0.3)
      (should (= (agent-workspace-telegram-test-crew-monitors--topic-made) 0))
      (should-not (agent-workspace-telegram-group-monitors "/proj/")))))

(ert-deftest agent-workspace-telegram-crew-monitors/its-icon ()
  "The Monitors topic made with its icon, 👀, kept with the link. One made
before it had an icon: given 👀 alone as the bot starts (you at Emacs),
the same topic and messages, none edited, kept; not given it again."
  (agent-workspace-telegram-test-crew-monitors
    (let ((icon "5357121491508928442")
          (thread (agent-workspace-telegram-test-crew-monitors--thread))
          (ids (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup")))
          (icons (lambda () (seq-filter (lambda (params) (equal (plist-get params :message_thread_id)
                                                                (agent-workspace-telegram-test-crew-monitors--thread)))
                                        (agent-workspace-telegram-test-bot-calls-of "editForumTopic")))))
      (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id))
                             (seq-filter (lambda (params) (equal (plist-get params :name) "Monitors"))
                                         (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))
                     (list icon)))
      (should (equal (plist-get (agent-workspace-telegram-group-monitors "/proj/") :icon) icon))
      (should-not (funcall icons))
      (let ((kept (agent-workspace-telegram-group-monitors "/proj/")))
        (agent-workspace-telegram-group-set-listing "/proj/" :monitors
                                        (list :thread thread :messages (plist-get kept :messages))))
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-wait (lambda () (plist-get (agent-workspace-telegram-group-monitors "/proj/") :icon)) "its icon kept")
      (should (equal (funcall icons)
                     (list (list :chat_id agent-workspace-telegram-test-crew-monitors--group :message_thread_id thread
                                 :icon_custom_emoji_id icon))))
      (should (equal (plist-get (agent-workspace-telegram-group-monitors "/proj/") :icon) icon))
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-settle 0.4)
      (should (= (length (funcall icons)) 1))
      (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
      (should (equal (agent-workspace-telegram-test-crew-monitors--thread) thread))
      (should (equal (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup")) ids))
      (should (= (agent-workspace-telegram-test-crew-monitors--topic-made) 1))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 2)))))

;; ====== WHILE YOU'RE AWAY ======

(ert-deftest agent-workspace-telegram-crew-monitors/away-a-firing-or-a-pause-edits-its-message ()
  "Away: each message brought up to date at once, stamped. A firing (its
outcome known, its next try) edits its monitor's message alone; a pause
too; told again unchanged, no edit."
  (agent-workspace-telegram-test-crew-monitors
    (agent-workspace-telegram-test-presence-set 'away)
    (should (string-match-p (concat "\\`⏲ <b>stuck-on-issue</b> · on\nWhen: [^\n]+" agent-workspace-telegram-test-crew-monitors--stamp)
                            (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1) :text)))
    (agent-workspace-telegram-test-crew-monitors--edited "standup" 1)
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue"
                              :last (list :time (agent-workspace-telegram-test-crew-monitors--at 8 52) :agent "linus" :try 1 :outcome 'moved)
                              :next (agent-workspace-telegram-test-crew-monitors--at 9 10))
    (let ((stuck (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2)))
      (should (string-match-p (concat "\nLast: 08:52 → linus, try 1 of 3: linus moved ✓\nNext: 09:10"
                                      agent-workspace-telegram-test-crew-monitors--stamp)
                              (plist-get stuck :text)))
      (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get stuck :reply_markup))
                     (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue")))
      (should-not (plist-get stuck :disable_notification)))
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue")
    (agent-workspace-telegram-test-settle 0.6)
    (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue")) 2))
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :status 'paused :paused t :next nil)
    (let ((paused (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 3)))
      (should (string-prefix-p "⏸ <b>stuck-on-issue</b> · paused\n" (plist-get paused :text)))
      (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get paused :reply_markup))
                     (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue" t))))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "standup")) 1))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 2))))

(ert-deftest agent-workspace-telegram-crew-monitors/no-change-since-its-text-last-changed ()
  "Away: a message ends with when its text last changed. Unchanged, that
time kept as you're back at Emacs and away again (those edits for its
footer alone); a firing, the time of that change."
  (agent-workspace-telegram-test-crew-monitors
    ;; Today's start: today's, and never after the firing below (00:05,
    ;; it was, run before 00:05).
    (let ((posted (agent-workspace-telegram-test-crew-monitors--at 0 0)))
      (agent-workspace-telegram-test-crew-monitors--changed "stuck-on-issue" posted)
      (agent-workspace-telegram-test-presence-set 'away)
      (should (string-match-p (agent-workspace-telegram-test-crew-monitors--since posted)
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1) :text)))
      (agent-workspace-telegram-test-presence-set 'here)
      (should (string-match-p agent-workspace-telegram-test-crew-monitors--here (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2) :text)))
      (agent-workspace-telegram-test-presence-set 'away)
      (should (string-match-p (agent-workspace-telegram-test-crew-monitors--since posted)
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 3) :text)))
      (agent-workspace-telegram-test-wait (lambda () (eq (plist-get (agent-workspace-telegram-test-crew-monitors--kept "stuck-on-issue") :footer) nil))
                           "stuck-on-issue's edit kept")
      (should (= (agent-workspace-telegram-test-crew-monitors--changed "stuck-on-issue") posted))
      (let ((fired (float-time)))
        (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :last (list :time (agent-workspace-telegram-test-crew-monitors--at 8 52) :agent "linus" :try 1
                                                        :outcome 'moved))
        (let ((edit (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 4)))
          (agent-workspace-telegram-test-wait (lambda () (> (agent-workspace-telegram-test-crew-monitors--changed "stuck-on-issue") posted)) "stuck-on-issue's change kept")
          (should (<= fired (agent-workspace-telegram-test-crew-monitors--changed "stuck-on-issue") (float-time)))
          (should (string-match-p (concat "\nLast: 08:52 → linus[^\n]+"
                                          (agent-workspace-telegram-test-crew-monitors--since (agent-workspace-telegram-test-crew-monitors--changed "stuck-on-issue")))
                                  (plist-get edit :text))))))))

(ert-deftest agent-workspace-telegram-crew-monitors/no-change-since-another-day-its-crew-closed-and-back ()
  "Away: its text last changed another day, its day said too. Its crew
closed and back: that time kept."
  (agent-workspace-telegram-test-crew-monitors
    (let ((before (- (float-time) (* 2 24 60 60)))
          (system-time-locale "C"))
      (agent-workspace-telegram-test-crew-monitors--changed "stuck-on-issue" before)
      (agent-workspace-telegram-test-presence-set 'away)
      (should (string-match-p (agent-workspace-telegram-test-crew-monitors--since before "%-d %b %H:%M")
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1) :text)))
      (agent-workspace-telegram-test-wait (lambda () (eq (plist-get (agent-workspace-telegram-test-crew-monitors--kept "stuck-on-issue") :footer) nil))
                           "stuck-on-issue's edit kept")
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (should (string-match-p "its crew is closed in Emacs</i>\\'"
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2) :text)))
      (should (= (agent-workspace-telegram-test-crew-monitors--changed "stuck-on-issue") before))
      (dolist (status agent-workspace-telegram-test-crew-monitors)
        (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (copy-sequence status)))
      (should (string-match-p (agent-workspace-telegram-test-crew-monitors--since before "%-d %b %H:%M")
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 3) :text)))
      (agent-workspace-telegram-test-wait (lambda () (eq (plist-get (agent-workspace-telegram-test-crew-monitors--kept "stuck-on-issue") :footer) nil))
                           "stuck-on-issue's edit kept")
      (should (= (agent-workspace-telegram-test-crew-monitors--changed "stuck-on-issue") before)))))

(ert-deftest agent-workspace-telegram-crew-monitors/batched ()
  "Away: several changes within an interval, one edit showing the latest."
  (agent-workspace-telegram-test-crew-monitors
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1)
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :next (agent-workspace-telegram-test-crew-monitors--at 9 10))
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :next (agent-workspace-telegram-test-crew-monitors--at 9 20))
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :next (agent-workspace-telegram-test-crew-monitors--at 9 30))
    (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2)
    (agent-workspace-telegram-test-settle 0.6)
    (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue")) 2))
    (should (string-match-p "\nNext: 09:30\n" (plist-get (car (last (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue"))) :text)))))

(ert-deftest agent-workspace-telegram-crew-monitors/back-at-emacs-then-away-again ()
  "Back at Emacs: each message edited once, as it is then, ending with
\"not updated since HH:MM: you're at Emacs\"; changes after, no edit.
Away again: each brought up to date at once."
  (agent-workspace-telegram-test-crew-monitors
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1)
    (agent-workspace-telegram-test-crew-monitors--edited "standup" 1)
    (agent-workspace-telegram-test-presence-set 'here)
    (should (string-match-p (concat "\\`⏲ <b>stuck-on-issue</b> · on\nWhen: [^\n]+" agent-workspace-telegram-test-crew-monitors--here)
                            (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2) :text)))
    (agent-workspace-telegram-test-crew-monitors--edited "standup" 2)
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :status 'paused :paused t)
    (agent-workspace-telegram-test-settle 0.6)
    (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue")) 2))
    (agent-workspace-telegram-test-presence-set 'away)
    (should (string-match-p (concat "\\`⏸ <b>stuck-on-issue</b> · paused\n[^\n]+" agent-workspace-telegram-test-crew-monitors--stamp)
                            (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 3) :text)))
    (agent-workspace-telegram-test-crew-monitors--edited "standup" 3)
    (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 2))))

;; ====== THE MONITORS CHANGING ======

(ert-deftest agent-workspace-telegram-crew-monitors/a-monitor-added-and-removed ()
  "A monitor added (at Emacs too): its message, at the end. One removed:
its message deleted, forgotten."
  (agent-workspace-telegram-test-crew-monitors
    (setq agent-workspace-telegram-test-crew-monitors (append agent-workspace-telegram-test-crew-monitors
                                      (list (agent-workspace-telegram-test-crew-monitors--status "hands" :when '(:hand 30)
                                                                         :when-text "a hand raised 30m"))))
    (agent-workspace-telegram-test-crew-monitors--set "hands")
    (agent-workspace-telegram-test-crew-monitors--posted "hands")
    (let ((post (car (last (agent-workspace-telegram-test-crew-monitors--posts)))))
      (should (string-match-p (concat "\\`⏲ <b>hands</b> · on\nWhen: a hand raised 30m · Do: message it (3 tries)"
                                      agent-workspace-telegram-test-crew-monitors--here)
                              (plist-get post :text)))
      (should (plist-get post :disable_notification)))
    (let ((id (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue"))
          (status (car agent-workspace-telegram-test-crew-monitors)))
      (setq agent-workspace-telegram-test-crew-monitors (cdr agent-workspace-telegram-test-crew-monitors))
      (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (plist-put (copy-sequence status) :status 'removed))
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) id))
                                                (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))
                           "stuck-on-issue's message deleted")
      (should-not (agent-workspace-telegram-test-crew-monitors--kept "stuck-on-issue"))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 3)))))

(defun agent-workspace-telegram-test-crew-monitors--end (name ended)
  "Temporary monitor NAME ended, ENDED why (\"ended: it fired once\"), as
agent-workspace does: out of the crew, its change told as removed, with
:ended."
  (let ((status (seq-find (lambda (status) (equal (plist-get status :name) name)) agent-workspace-telegram-test-crew-monitors)))
    (setq agent-workspace-telegram-test-crew-monitors (remq status agent-workspace-telegram-test-crew-monitors))
    (run-hook-with-args 'agent-workspace-monitor-functions "/proj/"
                        (plist-put (plist-put (copy-sequence status) :status 'removed) :ended ended))))

(defun agent-workspace-telegram-test-crew-monitors--deleted-p (id)
  "Non-nil if message ID was deleted."
  (seq-some (lambda (params) (equal (plist-get params :message_id) id)) (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))

(defun agent-workspace-telegram-test-crew-monitors--add-temporary (name)
  "Temporary monitor NAME added to the stand-in crew: its message posted."
  (setq agent-workspace-telegram-test-crew-monitors (append agent-workspace-telegram-test-crew-monitors (list (agent-workspace-telegram-test-crew-monitors--temporary name))))
  (agent-workspace-telegram-test-crew-monitors--set name)
  (agent-workspace-telegram-test-crew-monitors--posted name))

(ert-deftest agent-workspace-telegram-crew-monitors/a-temporary-monitor-ended ()
  "A temporary monitor added: its message marked ⏳, its end and its maker.
Ended (at Emacs too): edited at once to say why and when it's deleted,
its buttons gone; kept meanwhile, through its crew opening (no prune)
and closing (left as it is); deleted then."
  (agent-workspace-telegram-test-crew-monitors
    (let ((agent-workspace-telegram-crew-monitors-ended-shown 1.5))
      (agent-workspace-telegram-test-crew-monitors--add-temporary "wait")
      (should (string-match-p (concat "\\`⏲ <b>wait</b> · on · ⏳ once · made by ada\n"
                                      "When: barbara at rest · Do: message ada" agent-workspace-telegram-test-crew-monitors--here)
                              (plist-get (car (last (agent-workspace-telegram-test-crew-monitors--posts))) :text)))
      (let ((id (agent-workspace-telegram-test-crew-monitors--id "wait")))
        (agent-workspace-telegram-test-crew-monitors--end "wait" "ended: it fired once")
        (let ((edit (agent-workspace-telegram-test-crew-monitors--edited "wait" 1)))
          (should (string-match-p (concat "\\`⌛ <b>wait</b> · ended: it fired once · made by ada\n"
                                          "When: barbara at rest · Do: message ada\n\n"
                                          "<i>this message is deleted at [0-9][0-9]:[0-9][0-9]</i>\\'")
                                  (plist-get edit :text)))
          (should-not (plist-member edit :reply_markup)))
        (should (> (plist-get (agent-workspace-telegram-test-crew-monitors--kept "wait") :ending) (float-time)))
        (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
        (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
        (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1)
        (agent-workspace-telegram-test-settle 0.3)
        (should-not (agent-workspace-telegram-test-crew-monitors--deleted-p id))
        (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "wait")) 1))
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-monitors--deleted-p id)) "wait's message deleted" 3)
        (should-not (agent-workspace-telegram-test-crew-monitors--kept "wait"))
        (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 1))))))

(ert-deftest agent-workspace-telegram-crew-monitors/a-temporary-monitor-ended-emacs-restarted ()
  "Emacs started again while an ended monitor's message shows (nothing in
memory): kept until its time, deleted then; one whose time came
meanwhile, deleted at once."
  (agent-workspace-telegram-test-crew-monitors
    (let ((agent-workspace-telegram-crew-monitors-ended-shown 1.5))
      (agent-workspace-telegram-test-crew-monitors--add-temporary "wait")
      (agent-workspace-telegram-test-crew-monitors--add-temporary "soon")
      (let ((wait (agent-workspace-telegram-test-crew-monitors--id "wait"))
            (soon (agent-workspace-telegram-test-crew-monitors--id "soon")))
        (agent-workspace-telegram-test-crew-monitors--end "wait" "ended: it fired once")
        (agent-workspace-telegram-test-crew-monitors--end "soon" "removed by ada")
        (agent-workspace-telegram-test-crew-monitors--edited "wait" 1)
        (agent-workspace-telegram-test-crew-monitors--edited "soon" 1)
        (agent-workspace-telegram-crew-listing-forget 'monitors)
        (agent-workspace-telegram-crew-listing-put 'monitors "/proj/" "soon"
                                       (plist-put (copy-sequence (agent-workspace-telegram-test-crew-monitors--kept "soon"))
                                                  :ending (- (float-time) 1)))
        (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
        (should (plist-get (agent-workspace-telegram-test-crew-monitors--kept "wait") :ending))
        (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-monitors--deleted-p soon)) "soon's message deleted")
        (agent-workspace-telegram-test-settle 0.3)
        (should-not (agent-workspace-telegram-test-crew-monitors--deleted-p wait))
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-monitors--deleted-p wait)) "wait's message deleted" 3)
        (should-not (agent-workspace-telegram-test-crew-monitors--kept "wait"))
        (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 2))))))

(ert-deftest agent-workspace-telegram-crew-monitors/a-temporary-monitor-made-again-before-its-message-goes ()
  "A temporary monitor made again (its name) while its ended message
shows: that message its again, edited back with its buttons, not
deleted."
  (agent-workspace-telegram-test-crew-monitors
    (let ((agent-workspace-telegram-crew-monitors-ended-shown 1))
      (agent-workspace-telegram-test-crew-monitors--add-temporary "wait")
      (let ((id (agent-workspace-telegram-test-crew-monitors--id "wait")))
        (agent-workspace-telegram-test-crew-monitors--end "wait" "ended: it fired once")
        (agent-workspace-telegram-test-crew-monitors--edited "wait" 1)
        (agent-workspace-telegram-test-crew-monitors--add-temporary "wait")
        (let ((back (agent-workspace-telegram-test-crew-monitors--edited "wait" 2)))
          (should (string-match-p "\\`⏲ <b>wait</b> · on · ⏳ once · made by ada\n" (plist-get back :text)))
          (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get back :reply_markup))
                         (agent-workspace-telegram-test-crew-monitors--buttons "wait"))))
        (agent-workspace-telegram-test-settle 1.5)
        (should-not (agent-workspace-telegram-test-crew-monitors--deleted-p id))
        (should (equal (agent-workspace-telegram-test-crew-monitors--id "wait") id))
        (should-not (plist-get (agent-workspace-telegram-test-crew-monitors--kept "wait") :ending))
        (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 3))))))

;; TOO OLD TO DELETE

(defun agent-workspace-telegram-test-crew-monitors--remove (name)
  "Monitor NAME removed from the stand-in crew, its change told."
  (let ((status (seq-find (lambda (status) (equal (plist-get status :name) name)) agent-workspace-telegram-test-crew-monitors)))
    (setq agent-workspace-telegram-test-crew-monitors (remq status agent-workspace-telegram-test-crew-monitors))
    (run-hook-with-args 'agent-workspace-monitor-functions "/proj/"
                        (plist-put (copy-sequence status) :status 'removed))))

(defun agent-workspace-telegram-test-crew-monitors--refuse (method description)
  "The stand-in Telegram answers METHOD with the error DESCRIPTION from now."
  (push (cons method (lambda (_params) (list :ok nil :error_code 400 :description description)))
        agent-workspace-telegram-test-bot-replies))

(defmacro agent-workspace-telegram-test-crew-monitors--bot-errors (&rest body)
  "The bot's errors said in Emacs while BODY runs, oldest first."
  (declare (indent 0))
  `(let (said)
     (cl-letf (((symbol-function 'message)
                (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
       ,@body)
     (seq-filter (lambda (line) (string-prefix-p "Telegram bot:" line)) (nreverse said))))

(ert-deftest agent-workspace-telegram-crew-monitors/too-old-to-delete-says-it-s-gone ()
  "A monitor removed, its message too old to delete: edited once to a line
saying so, no buttons, nothing said in Emacs.  Back under its name: a
new message, the old one left."
  (agent-workspace-telegram-test-crew-monitors
    (let ((id (agent-workspace-telegram-test-crew-monitors--id "standup")))
      (agent-workspace-telegram-test-crew-monitors--refuse "deleteMessage" "Bad Request: message can't be deleted")
      (should-not (agent-workspace-telegram-test-crew-monitors--bot-errors
                    (agent-workspace-telegram-test-crew-monitors--remove "standup")
                    (agent-workspace-telegram-test-wait
                     (lambda () (agent-workspace-telegram-test-crew-monitors--edits "standup" id)) "said gone")
                    (agent-workspace-telegram-test-settle 0.2)))
      (let ((edits (agent-workspace-telegram-test-crew-monitors--edits "standup" id)))
        (should (= (length edits) 1))
        (should (equal (plist-get (car edits) :text) "standup: removed"))
        (should-not (plist-member (car edits) :reply_markup)))
      (should-not (agent-workspace-telegram-test-crew-monitors--kept "standup"))
      (setq agent-workspace-telegram-test-crew-monitors
            (append agent-workspace-telegram-test-crew-monitors
                    (list (agent-workspace-telegram-test-crew-monitors--status "standup"))))
      (agent-workspace-telegram-test-crew-monitors--set "standup")
      (agent-workspace-telegram-test-crew-monitors--posted "standup")
      (should-not (equal (agent-workspace-telegram-test-crew-monitors--id "standup") id))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "standup" id)) 1)))))

(ert-deftest agent-workspace-telegram-crew-monitors/too-old-to-delete-its-edit-refused ()
  "Too old to delete, its edit refused too: left, nothing said, neither
tried again, as the bot starts again too."
  (agent-workspace-telegram-test-crew-monitors
    (let ((id (agent-workspace-telegram-test-crew-monitors--id "standup")))
      (agent-workspace-telegram-test-crew-monitors--refuse "deleteMessage" "Bad Request: message can't be deleted")
      (agent-workspace-telegram-test-crew-monitors--refuse "editMessageText" "Bad Request: message can't be edited")
      (should-not (agent-workspace-telegram-test-crew-monitors--bot-errors
                    (agent-workspace-telegram-test-crew-monitors--remove "standup")
                    (agent-workspace-telegram-test-wait
                     (lambda () (agent-workspace-telegram-test-crew-monitors--edits "standup" id)) "its edit asked")
                    (agent-workspace-telegram-test-settle 0.2)))
      (agent-workspace-telegram-crew-listing-prune 'monitors "/proj/")
      (agent-workspace-telegram-test-settle 0.2)
      (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "standup" id)) 1))
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 1)))))

(ert-deftest agent-workspace-telegram-crew-monitors/deleted-or-refused-otherwise-not-edited ()
  "A monitor's message Telegram deletes: not edited.  One it refuses to
delete for another reason: said in Emacs, not edited."
  (agent-workspace-telegram-test-crew-monitors
    (let ((standup (agent-workspace-telegram-test-crew-monitors--id "standup"))
          (stuck (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue")))
      (should-not (agent-workspace-telegram-test-crew-monitors--bot-errors
                    (agent-workspace-telegram-test-crew-monitors--remove "standup")
                    (agent-workspace-telegram-test-wait
                     (lambda () (agent-workspace-telegram-test-crew-monitors--deleted-p standup)) "standup's deleted")
                    (agent-workspace-telegram-test-settle 0.2)))
      (agent-workspace-telegram-test-crew-monitors--refuse "deleteMessage" "Bad Request: CHAT_ADMIN_REQUIRED")
      (should (equal (agent-workspace-telegram-test-crew-monitors--bot-errors
                       (agent-workspace-telegram-test-crew-monitors--remove "stuck-on-issue")
                       (agent-workspace-telegram-test-wait
                        (lambda () (agent-workspace-telegram-test-crew-monitors--deleted-p stuck)) "stuck-on-issue's asked")
                       (agent-workspace-telegram-test-settle 0.2))
                     '("Telegram bot: deleteMessage failed: Bad Request: CHAT_ADMIN_REQUIRED")))
      (should-not (agent-workspace-telegram-test-crew-monitors--edits "standup" standup))
      (should-not (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue" stuck)))))

(ert-deftest agent-workspace-telegram-crew-monitors/emacs-restarted-the-same-messages ()
  "Emacs started again (the links read from their file, nothing in
memory): the same messages, a changed one edited, an unchanged one not,
none posted; one whose monitor was removed meanwhile, deleted."
  (agent-workspace-telegram-test-crew-monitors
    (setq agent-workspace-telegram-test-crew-monitors (append agent-workspace-telegram-test-crew-monitors (list (agent-workspace-telegram-test-crew-monitors--status "hands"))))
    (agent-workspace-telegram-test-crew-monitors--set "hands")
    (agent-workspace-telegram-test-crew-monitors--posted "hands")
    (agent-workspace-telegram-test-presence-set 'away)
    (dolist (name '("stuck-on-issue" "standup" "hands"))
      (agent-workspace-telegram-test-crew-monitors--edited name 1))
    (let ((ids (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup")))
          (hands (agent-workspace-telegram-test-crew-monitors--id "hands")))
      (agent-workspace-telegram-crew-listing-forget 'monitors)
      (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
      (setq agent-workspace-telegram-test-crew-monitors (butlast agent-workspace-telegram-test-crew-monitors))
      (plist-put (car agent-workspace-telegram-test-crew-monitors) :next (agent-workspace-telegram-test-crew-monitors--at 9 10))
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2)
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) hands))
                                                (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))
                           "hands' message deleted")
      (agent-workspace-telegram-test-settle 0.5)
      (should (equal (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup")) ids))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "standup")) 1))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue")) 2))
      (should-not (agent-workspace-telegram-test-crew-monitors--kept "hands"))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 3)))))

(ert-deftest agent-workspace-telegram-crew-monitors/a-message-with-old-buttons-gets-the-new-ones ()
  "A message kept with other buttons than its monitor's now (sent by an
earlier config: Pause, Run now and Firings in one row), or kept before
its buttons were: as the bot starts (or this file is loaded again), its
buttons alone set, in two rows, its text not edited; kept so, after a
restart too: the next look sends nothing."
  (agent-workspace-telegram-test-crew-monitors
    (agent-workspace-telegram-test-presence-set 'away)
    (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1)
    (agent-workspace-telegram-test-crew-monitors--edited "standup" 1)
    (agent-workspace-telegram-test-settle 0.4)
    (let ((stuck (agent-workspace-telegram-test-crew-monitors--kept "stuck-on-issue"))
          (standup (agent-workspace-telegram-test-crew-monitors--kept "standup")))
      (agent-workspace-telegram-crew-listing-put
       'monitors "/proj/" "stuck-on-issue"
       (plist-put (copy-sequence stuck) :buttons
                  (list :inline_keyboard
                        (list (mapcar (lambda (button) (list :text (car button) :callback_data (cdr button)))
                                      (list '("⏸ Pause" . "mon:pause:stuck-on-issue") '("⚡ Run now" . "mon:fire:stuck-on-issue")
                                            '("🕘 Firings" . "mon:firings:stuck-on-issue")))))))
      (agent-workspace-telegram-crew-listing-put 'monitors "/proj/" "standup"
                                     (list :id (plist-get standup :id) :text (plist-get standup :text)
                                           :footer (plist-get standup :footer))))
    (dotimes (_ 2)
      (agent-workspace-telegram-crew-listing-forget 'monitors)
      (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (should (equal (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 1) (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue")))
      (should (equal (agent-workspace-telegram-test-crew-monitors--markups "standup" 1) (agent-workspace-telegram-test-crew-monitors--buttons "standup")))
      (agent-workspace-telegram-test-settle 0.5))
    (dolist (name '("stuck-on-issue" "standup"))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--markup-calls (agent-workspace-telegram-test-crew-monitors--id name))) 1))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--edits name)) 1)))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 2))))

(ert-deftest agent-workspace-telegram-crew-monitors/removed-while-emacs-wasn-t-running ()
  "A monitor removed while Emacs wasn't running (nothing in memory, the
bot started before its crew opened): its message deleted as its crew
opens; the others kept."
  (agent-workspace-telegram-test-crew-monitors
    (setq agent-workspace-telegram-test-crew-monitors (append agent-workspace-telegram-test-crew-monitors (list (agent-workspace-telegram-test-crew-monitors--status "hands"))))
    (agent-workspace-telegram-test-crew-monitors--set "hands")
    (agent-workspace-telegram-test-crew-monitors--posted "hands")
    (let ((hands (agent-workspace-telegram-test-crew-monitors--id "hands"))
          (ids (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup"))))
      (agent-workspace-telegram-crew-listing-forget 'monitors)
      (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
      (setq agent-workspace-telegram-test-crew-monitors (butlast agent-workspace-telegram-test-crew-monitors))
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) hands))
                                                (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))
                           "hands' message deleted")
      (should-not (agent-workspace-telegram-test-crew-monitors--kept "hands"))
      (should (equal (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup")) ids))
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 1)))))

(ert-deftest agent-workspace-telegram-crew-monitors/crew-closed-then-back ()
  "The crew closing: each message says so, its buttons gone (Run or Cancel
asked too); the topic left open. Back (its monitors read again): the same
messages brought up to date, their buttons as before; nothing reopened."
  (agent-workspace-telegram-test-crew-monitors
    (let ((thread (agent-workspace-telegram-test-crew-monitors--thread))
          (ids (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup"))))
      (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "fire")
      (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 1)
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (should (string-match-p "\\`⏲ <b>stuck-on-issue</b>[^\0]+\n\n<i>not updated since [0-9:]+: its crew is closed in Emacs</i>\\'"
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1) :text)))
      (agent-workspace-telegram-test-crew-monitors--edited "standup" 1)
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-test-bot-calls-on "closeForumTopic" thread))
      (should-not (plist-get (agent-workspace-telegram-group-monitors "/proj/") :closed))
      (dolist (status agent-workspace-telegram-test-crew-monitors)
        (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (copy-sequence status)))
      (let ((back (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2)))
        (should (string-match-p agent-workspace-telegram-test-crew-monitors--here (plist-get back :text)))
        (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get back :reply_markup))
                       (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue"))))
      (should-not (plist-member (car (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue")) :reply_markup))
      (agent-workspace-telegram-test-crew-monitors--edited "standup" 2)
      (should-not (agent-workspace-telegram-test-bot-calls-on "reopenForumTopic" thread))
      (should (equal (list (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue") (agent-workspace-telegram-test-crew-monitors--id "standup")) ids))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 2)))))

(ert-deftest agent-workspace-telegram-crew-monitors/crew-closed-as-an-edit-is-on-its-way ()
  "Away, the crew closing as an edit of a message is on its way: its
answer doesn't undo the message kept as closed; back, edited back."
  (agent-workspace-telegram-test-crew-monitors
    (let* ((closing t)
           (agent-workspace-telegram-test-bot-replies
            (list (cons "editMessageText"
                        (lambda (params)
                          (when (and closing (equal (plist-get params :message_id) (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue")))
                            (setq closing nil)
                            (run-hook-with-args 'agent-workspace-closing-functions "/proj/"))
                          (agent-workspace-telegram-test-bot--answer "editMessageText" params))))))
      (agent-workspace-telegram-test-presence-set 'away)
      (should (string-match-p "its crew is closed in Emacs</i>\\'"
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2) :text)))
      (agent-workspace-telegram-test-settle 0.2)
      (should (eq (plist-get (agent-workspace-telegram-test-crew-monitors--kept "stuck-on-issue") :footer) 'closed))
      (dolist (status agent-workspace-telegram-test-crew-monitors)
        (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (copy-sequence status)))
      (should (string-match-p agent-workspace-telegram-test-crew-monitors--stamp (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 3) :text))))))

;; ====== LOADED INTO A RUNNING EMACS ======

(ert-deftest agent-workspace-telegram-crew-monitors/loaded-the-bot-started-a-message-per-monitor ()
  "Loaded into an Emacs whose bot runs, its crew linked before: the
Monitors topic made, a message per monitor at once, though none changed."
  (agent-workspace-telegram-test-crew-monitors--crew
    (let ((agent-workspace-telegram-crew-monitors nil))
      (agent-workspace-telegram-test-crew-link)
      (agent-workspace-telegram-test-settle 0.2))
    (should (= (agent-workspace-telegram-test-crew-monitors--topic-made) 0))
    (load "agent-workspace-telegram-crew-monitors" nil t)
    (agent-workspace-telegram-test-crew-monitors--posted "stuck-on-issue" "standup")
    (should (= (agent-workspace-telegram-test-crew-monitors--topic-made) 1))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--posts)) 2))))

;; ====== WRITING THERE ======

(ert-deftest agent-workspace-telegram-crew-monitors/written-there-to-an-agent ()
  "In the Monitors topic: #name to that agent; anything else, how."
  (agent-workspace-telegram-test-crew-monitors
    (agent-workspace-telegram-test-bot-message "#ada build it" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-monitors--thread))
    (agent-workspace-telegram-test-bot-handled)
    (should (equal (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
                           (seq-filter (lambda (done) (eq (car done) 'send)) agent-workspace-telegram-test-crew-done))
                   '(("ada" "[Telegram] build it"))))
    (agent-workspace-telegram-test-bot-message "hello?" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-monitors--thread))
    (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-prefix-p "To reach an agent" (plist-get params :text)))
                                              (agent-workspace-telegram-test-crew-monitors--posts)))
                         "how, said")))

;; ====== ITS BUTTONS ======

(ert-deftest agent-workspace-telegram-crew-monitors/firings-text ()
  "A firing in Firings: when, to whom, its try, by you, what it did and its
outcome; waiting for it, so; failed, done or told, its outcome alone.
None: so. A firing's line as a popup says it: plain text. A monitor's
name too long for a button's data: no buttons."
  (let ((at (agent-workspace-telegram-test-crew-monitors--at 8 52)))
    (should (equal (agent-workspace-telegram-crew-monitors--firing
                    (list :time at :agent "linus" :try 1 :did "sent linus: You've shown no progress" :outcome 'moved)
                    3)
                   "08:52 → linus, try 1 of 3: sent linus: You've shown no progress · linus moved ✓"))
    (should (equal (agent-workspace-telegram-crew-monitors--firing
                    (list :time at :agent "ada" :try 1 :did "sent ada: <why>" :by-you t) 1)
                   "08:52 → ada (by you): sent ada: &lt;why&gt; · ⏳ waiting for ada to move"))
    (should (equal (agent-workspace-telegram-crew-monitors--firing
                    (list :time at :agent "ken" :try 2 :did "sent ken: hm" :outcome 'still) 3)
                   "08:52 → ken, try 2 of 3: sent ken: hm · ken didn't move ✗"))
    (should (equal (agent-workspace-telegram-crew-monitors--firing
                    (list :time at :did "not started: refused" :outcome 'failed :error "not started: refused") 1)
                   "08:52: failed: not started: refused ✗"))
    (should (equal (agent-workspace-telegram-crew-monitors--firing (list :time at :did "started review-12" :outcome 'done) 1)
                   "08:52: started review-12 ✓"))
    (should (equal (agent-workspace-telegram-crew-monitors--firing (list :time at :agent "ada" :did "told you" :outcome 'told) 3)
                   "08:52 → ada: told you"))
    (should (string-match-p "\\`08:52: sent #all: [^\n]\\{60,80\\}… · ⏳ waiting\\'"
                            (agent-workspace-telegram-crew-monitors--firing
                             (list :time at :did (concat "sent #all: " (make-string 100 ?x))) 1))))
  (should (equal (agent-workspace-telegram-crew-monitors-firings-text nil 3) "🕘 It hasn't fired yet."))
  (should (equal (agent-workspace-telegram-crew-monitors-firings-text
                  (list (list :time (agent-workspace-telegram-test-crew-monitors--at 8 52) :did "told you" :outcome 'told)) 3)
                 "🕘 Its last firing:\n08:52: told you"))
  (should (equal (agent-workspace-telegram-crew-monitors--plain "08:52 → ada: sent ada: &lt;why&gt; &amp;amp; so")
                 "08:52 → ada: sent ada: <why> &amp; so"))
  (let ((agent-workspace-telegram-crew-monitors--asking nil))
    (should (agent-workspace-telegram-crew-monitors--keyboard (cons "/proj/" (make-string 49 ?a))))
    (should-not (agent-workspace-telegram-crew-monitors--keyboard (cons "/proj/" (make-string 60 ?a))))))

(ert-deftest agent-workspace-telegram-crew-monitors/pause-and-resume ()
  "At Emacs: Pause pauses it as p does, said in the press's popup and in
the room from Telegram; its message edited at once, at Emacs too: paused,
its button Resume. Again on it: said, not paused twice. Resume the same
way. Nothing posted in the topic but the messages."
  (agent-workspace-telegram-test-crew-monitors
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "pause") "Monitor stuck-on-issue paused."))
    (should (equal (agent-workspace-telegram-test-crew-monitors--done 'pause) '(("/proj/" "stuck-on-issue"))))
    (should (equal (agent-workspace-telegram-test-crew-monitors--room)
                   '((:kind you :to "monitor stuck-on-issue" :text "paused  (from Telegram)"))))
    (let ((edit (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1)))
      (should (string-match-p (concat "\\`⏸ <b>stuck-on-issue</b> · paused\nWhen: [^\n]+" agent-workspace-telegram-test-crew-monitors--here)
                              (plist-get edit :text)))
      (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get edit :reply_markup))
                     (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue" t))))
    (should (equal (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 1) (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue" t)))
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "pause") "Monitor stuck-on-issue is paused already."))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--done 'pause)) 1))
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "resume") "Monitor stuck-on-issue resumed."))
    (should (equal (agent-workspace-telegram-test-crew-monitors--done 'resume) '(("/proj/" "stuck-on-issue"))))
    (should (equal (car (last (agent-workspace-telegram-test-crew-monitors--room)))
                   '(:kind you :to "monitor stuck-on-issue" :text "resumed  (from Telegram)")))
    (let ((edit (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2)))
      (should (string-prefix-p "⏲ <b>stuck-on-issue</b> · on\n" (plist-get edit :text)))
      (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get edit :reply_markup))
                     (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue"))))
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "resume") "Monitor stuck-on-issue isn't paused."))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--done 'resume)) 1))
    (agent-workspace-telegram-test-settle 0.2)
    (should-not (agent-workspace-telegram-test-crew-monitors--said))
    (should-not (agent-workspace-telegram-test-crew-monitors--edits "standup"))))

(ert-deftest agent-workspace-telegram-crew-monitors/a-refused-monitor-paused-its-button-follows ()
  "A refused monitor paused: its text unchanged (refused all the same),
its button Resume all the same."
  (agent-workspace-telegram-test-crew-monitors
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :status 'refused :why "it calls what waits: sleep-for")
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "pause") "Monitor stuck-on-issue paused."))
    (should (equal (agent-workspace-telegram-test-crew-monitors--done 'pause) '(("/proj/" "stuck-on-issue"))))
    (should (equal (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 1) (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue" t)))))

(ert-deftest agent-workspace-telegram-crew-monitors/run-now-asks-first ()
  "Run now: its message's buttons Run and Cancel, nothing fired nor said.
Cancel: its buttons back, nothing fired, its popup saying so. Run: fired
once, as x does, said in the room from Telegram, what it did in its
popup; its buttons back, its message edited at once, at Emacs too.
Nothing posted in the topic but the messages."
  (agent-workspace-telegram-test-crew-monitors
    (should-not (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "fire"))
    (should (equal (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 1) (agent-workspace-telegram-test-crew-monitors--asking "stuck-on-issue")))
    (should-not (agent-workspace-telegram-test-crew-monitors--done 'fire))
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "cancel") "Monitor stuck-on-issue not run."))
    (should (equal (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 2) (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue")))
    (agent-workspace-telegram-test-settle 0.2)
    (should-not (agent-workspace-telegram-test-crew-monitors--done 'fire))
    (should-not (agent-workspace-telegram-test-crew-monitors--room))
    (should-not (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue"))
    (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "fire")
    (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 3)
    (should (string-match-p (concat "\\`⚡ Ran stuck-on-issue now: [0-9:]+ → ada, try 1 of 3: sent ada: Say why\\. "
                                    "· ⏳ waiting for ada to move\\'")
                            (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "run")))
    (should (equal (agent-workspace-telegram-test-crew-monitors--done 'fire) '(("/proj/" "stuck-on-issue"))))
    (should (equal (agent-workspace-telegram-test-crew-monitors--room)
                   '((:kind you :to "monitor stuck-on-issue" :text "fired now  (from Telegram)"))))
    (should (equal (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 4) (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue")))
    ;; Its next run 20 minutes on: tomorrow's, with its date, after 23:40.
    (should (string-match-p (concat "\nNext: \\(?:[0-9]+ [A-Z][a-z]+ \\)?[0-9][0-9]:[0-9][0-9]"
                                    agent-workspace-telegram-test-crew-monitors--here)
                            (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1) :text)))
    (should-not (agent-workspace-telegram-test-crew-monitors--said))))

(ert-deftest agent-workspace-telegram-crew-monitors/run-now-not-on-or-refused ()
  "Run now on a monitor paused, not trusted, or off: why said in the popup,
nothing asked nor fired. Run refused (no agent in its event): said there,
not in the room. Nothing posted in the topic but the messages."
  (agent-workspace-telegram-test-crew-monitors
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :status 'paused :paused t)
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "fire") "Monitor stuck-on-issue is paused: resume it first."))
    (agent-workspace-telegram-test-crew-monitors--set "standup" :status 'untrusted
                              :why "not trusted yet: M-x agent-workspace-trust-monitor lets it run")
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "standup" "fire")
                   "Monitor standup doesn't run: not trusted yet: M-x agent-workspace-trust-monitor lets it run."))
    (agent-workspace-telegram-test-crew-monitors--set "standup" :status 'off
                              :why "turned off by .agent-workspace/monitors/standup.el")
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "standup" "fire")
                   "Monitor standup is off: turned off by .agent-workspace/monitors/standup.el."))
    (agent-workspace-telegram-test-settle 0.2)
    (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup"))
    (should-not (agent-workspace-telegram-test-crew-monitors--done 'fire))
    (agent-workspace-telegram-test-crew-monitors--set "stuck-on-issue" :status 'on :paused nil)
    (setq agent-workspace-telegram-test-crew-monitors-refuse "Monitor stuck-on-issue: no agent has stalled for 20m, nothing to run it on")
    (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "fire")
    (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 1)
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "run")
                   "Not run: Monitor stuck-on-issue: no agent has stalled for 20m, nothing to run it on."))
    (should (equal (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 2) (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue")))
    (should-not (agent-workspace-telegram-test-crew-monitors--done 'fire))
    (should-not (agent-workspace-telegram-test-crew-monitors--room))
    (should-not (agent-workspace-telegram-test-crew-monitors--said))))

(ert-deftest agent-workspace-telegram-crew-monitors/firings-in-its-message ()
  "Firings: the monitor's recent firings under its status in its own
message, edited at once (at Emacs too), its button Hide firings, nothing
posted nor said: those waiting for their outcome and its crew's log's
\(read back: its outcome a string), the newest first, 10 at most, no
other monitor's. Hide firings: its message as before. None: so. Shown
minutes ago: its next update hides them."
  (agent-workspace-telegram-test-crew-monitors
    (setq agent-workspace-telegram-test-crew-monitors-log
          (append (list (list :time 1 :kind 'monitor :monitor "stuck-on-issue" :fired (round (agent-workspace-telegram-test-crew-monitors--at 8 52))
                              :agent "ken" :try 2 :did "sent ken: Say why." :outcome "still")
                        (list :time 1 :kind 'state :agent "ken" :state 'working)
                        (list :time 1 :kind 'monitor :monitor "standup" :fired (round (agent-workspace-telegram-test-crew-monitors--at 8 51))
                              :agent "ada" :did "sent ada, ken: Say what you did." :outcome 'moved)
                        (list :time 1 :kind 'monitor :monitor "stuck-on-issue" :fired (round (agent-workspace-telegram-test-crew-monitors--at 8 30))
                              :agent "ada" :try 1 :did "sent ada: Say why." :outcome 'moved :by-you t))
                  (cl-loop for minute from 20 downto 10
                           collect (list :time 1 :kind 'monitor :monitor "stuck-on-issue"
                                         :fired (round (agent-workspace-telegram-test-crew-monitors--at 7 minute))
                                         :agent "ken" :try 1 :did "sent ken: Say why." :outcome 'moved))))
    (setq agent-workspace-telegram-test-crew-monitors-pending
          (list (list "stuck-on-issue" (list :time (agent-workspace-telegram-test-crew-monitors--at 9 0) :agent "ada" :try 1
                                             :did "sent ada: Say why." :outcome nil))))
    (let ((stuck (concat "\\`" (regexp-quote (agent-workspace-telegram-crew-monitors-text (car agent-workspace-telegram-test-crew-monitors))))))
      (should-not (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "firings"))
      (let ((edit (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 1)))
        (should (string-match-p
                 (concat stuck
                         (regexp-quote
                          (concat "\n\n🕘 Its last 10 firings, the newest first:\n"
                                  "09:00 → ada, try 1 of 3: sent ada: Say why. · ⏳ waiting for ada to move\n"
                                  "08:52 → ken, try 2 of 3: sent ken: Say why. · ken didn't move ✗\n"
                                  "08:30 → ada, try 1 of 3 (by you): sent ada: Say why. · ada moved ✓\n"
                                  (mapconcat (lambda (minute)
                                               (format "07:%d → ken, try 1 of 3: sent ken: Say why. · ken moved ✓"
                                                       minute))
                                             (number-sequence 20 14 -1) "\n")))
                         agent-workspace-telegram-test-crew-monitors--here)
                 (plist-get edit :text)))
        (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get edit :reply_markup))
                       (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue" nil t))))
      (should-not (agent-workspace-telegram-test-crew-monitors--press "standup" "firings"))
      (should (string-match-p (concat (regexp-quote (concat "\n\n🕘 Its last firing:\n"
                                                            "08:51 → ada: sent ada, ken: Say what you did. · ada moved ✓"))
                                      agent-workspace-telegram-test-crew-monitors--here)
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "standup" 1) :text)))
      (should (= (length (agent-workspace-telegram-test-crew-monitors--edits "stuck-on-issue")) 1))
      (should-not (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "hide"))
      (let ((edit (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 2)))
        (should (string-match-p (concat stuck agent-workspace-telegram-test-crew-monitors--here) (plist-get edit :text)))
        (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get edit :reply_markup))
                       (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue"))))
      (setq agent-workspace-telegram-test-crew-monitors-log nil agent-workspace-telegram-test-crew-monitors-pending nil)
      (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "firings")
      (should (string-match-p (concat stuck "\n\n🕘 It hasn't fired yet\\." agent-workspace-telegram-test-crew-monitors--here)
                              (plist-get (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 3) :text)))
      (setf (alist-get (cons "/proj/" "stuck-on-issue") agent-workspace-telegram-crew-monitors--showing nil nil #'equal)
            (- (float-time) (* 11 60)))
      (agent-workspace-telegram-test-presence-set 'away)
      (let ((edit (agent-workspace-telegram-test-crew-monitors--edited "stuck-on-issue" 4)))
        (should (string-match-p (concat stuck agent-workspace-telegram-test-crew-monitors--stamp) (plist-get edit :text)))
        (should (equal (agent-workspace-telegram-test-crew-monitors--labels (plist-get edit :reply_markup))
                       (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue")))))
    (should-not (agent-workspace-telegram-test-crew-monitors--said))
    (should-not (agent-workspace-telegram-test-crew-monitors--room))))

(ert-deftest agent-workspace-telegram-crew-monitors/buttons-after-a-restart-a-monitor-gone-its-crew-closed ()
  "The buttons need nothing kept in Emacs: after a restart (the bot's
messages forgotten, nothing asked), Pause pauses, Run (left on its
message) fires. A monitor gone, its crew closed, or its group no longer
linked: said in the popup, nothing done nor posted."
  (agent-workspace-telegram-test-crew-monitors
    (clrhash agent-workspace-telegram-bot--handles)
    (clrhash agent-workspace-telegram-bot--by-message)
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "standup" "pause") "Monitor standup paused."))
    (should (equal (agent-workspace-telegram-test-crew-monitors--done 'pause) '(("/proj/" "standup"))))
    (should (string-prefix-p "⚡ Ran stuck-on-issue now: " (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "run")))
    (should (equal (agent-workspace-telegram-test-crew-monitors--done 'fire) '(("/proj/" "stuck-on-issue"))))
    (should (equal (agent-workspace-telegram-test-crew-monitors--markups "stuck-on-issue" 1) (agent-workspace-telegram-test-crew-monitors--buttons "stuck-on-issue")))
    (setq agent-workspace-telegram-test-crew-monitors (list (car agent-workspace-telegram-test-crew-monitors)))
    (should (equal (agent-workspace-telegram-test-crew-monitors--press "standup" "resume") "Monitor standup is no longer in crew · proj."))
    (should-not (agent-workspace-telegram-test-crew-monitors--done 'resume))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (should (equal (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "pause")
                     "crew · proj isn't open in Emacs: open it (M-x agent-workspace-open in its project) first.")))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--done 'pause)) 1))
    (agent-workspace-telegram-test-crew-monitors--press "stuck-on-issue" "pause" "mon:pause")
    (should (= (length (agent-workspace-telegram-test-crew-monitors--done 'pause)) 1))
    (should-not (agent-workspace-telegram-test-crew-monitors--said))
    (let ((stuck (agent-workspace-telegram-test-crew-monitors--id "stuck-on-issue"))
          (thread (agent-workspace-telegram-test-crew-monitors--thread))
          (sent (length (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-monitors--group))))
      (agent-workspace-telegram-groups--unlink "/proj/")
      (agent-workspace-telegram-test-bot-press "mon:pause:stuck-on-issue" stuck :chat agent-workspace-telegram-test-group :thread thread)
      (should (equal (agent-workspace-telegram-test-crew-monitors--answer) "This group isn't linked to a crew any more."))
      (agent-workspace-telegram-test-settle 0.2)
      (should (= (length (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-monitors--group)) sent)))
    (should (= (length (agent-workspace-telegram-test-crew-monitors--done 'pause)) 1))))

;;; agent-workspace-telegram-crew-monitors-tests.el ends here
