;;; agent-workspace-telegram-crew-pause-tests.el --- Tests for Agent workspace Telegram: crew-pause  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-pause.el, on the stand-in Telegram and crew
;; (the test helper), Agent workspace's pause stood in for: the crew's message
;; in the Agents topic, before its agents'.  Its buttons in each state, and
;; what each does.  Pause now: asked first, naming those it interrupts, asked
;; again when others work since, nobody interrupted before.  A pause, its last
;; agent finishing and a resume made in Emacs: its message edited, at Emacs
;; too.  Since when, kept over Emacs restarted.  How many agents, in all and in
;; each role, at Emacs too, kept once closed.  First in a topic older than it,
;; or posted again: the messages exchanged, each edited to its new owner's.  The
;; crew closed and back, its last agent gone, no crew, an Agent workspace
;; without a pause.  Resume with a tracker slow to answer: Emacs not held, what
;; it did said once it has, a second press refused.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defvar agent-workspace-telegram-test-pause--state nil
  "The stand-in crew's pause: (:since TIME), or nil.")

(defvar agent-workspace-telegram-test-pause--bd nil
  "Seconds the stand-in crew's bd takes to answer a resume; nil: not asked.")

(defvar agent-workspace-telegram-test-pause--resuming nil
  "The stand-in crew's pause being resumed, bd not having answered yet.")

(defconst agent-workspace-telegram-test-pause--group (plist-get agent-workspace-telegram-test-group :id))

(defun agent-workspace-telegram-test-pause--working ()
  "The names of the stand-in crew's agents at work."
  (cl-loop for agent in agent-workspace-telegram-test-crew-agents
           when (eq (plist-get agent :state) 'working) collect (plist-get agent :name)))

(defun agent-workspace-telegram-test-pause--read (_project)
  "The stand-in crew's pause, as `agent-workspace-crew-pause-state' says it."
  (when agent-workspace-telegram-test-pause--state
    (let ((finishing (agent-workspace-telegram-test-pause--working)))
      (list :state (if finishing 'pausing 'paused)
            :since (plist-get agent-workspace-telegram-test-pause--state :since)
            :finishing finishing))))

(defun agent-workspace-telegram-test-pause--posted (text)
  "TEXT posted in the stand-in crew's room, as agent-workspace does."
  (run-hook-with-args 'agent-workspace-room-post-functions "/proj/" (list :kind 'note :text text)))

(defun agent-workspace-telegram-test-pause--set (name state)
  "Agent NAME now in STATE, the hooks told."
  (let ((agent (agent-workspace-telegram-test-crew-agent name)))
    (plist-put agent :state state)
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

(cl-defun agent-workspace-telegram-test-pause--pause (project &key now by)
  "Agent workspace's `agent-workspace-crew-pause' of PROJECT stood in for.
NOW: those at work asleep.  BY: who asks, recorded with it."
  (push (list 'pause (and now t) by) agent-workspace-telegram-test-crew-done)
  (setq agent-workspace-telegram-test-pause--resuming nil)
  (unless agent-workspace-telegram-test-pause--state
    (setq agent-workspace-telegram-test-pause--state (list :since (float-time))))
  (when now
    (dolist (name (agent-workspace-telegram-test-pause--working))
      (agent-workspace-telegram-test-pause--set name 'asleep)))
  (agent-workspace-telegram-test-pause--posted "⏸ Pause")
  (agent-workspace-telegram-test-pause--read project))

(defun agent-workspace-telegram-test-pause--resume (_project &optional by then)
  "Agent workspace's `agent-workspace-crew-resume' stood in for; BY: who asks.
bd is waited for without THEN, as there; with it, THEN is called once bd
has answered, the crew paused until then."
  (let ((pause (or agent-workspace-telegram-test-pause--state (user-error "The crew is not paused")))
        (bd agent-workspace-telegram-test-pause--bd)
        (go-on (lambda ()
                 (push (list 'resume by) agent-workspace-telegram-test-crew-done)
                 (setq agent-workspace-telegram-test-pause--state nil)
                 (agent-workspace-telegram-test-pause--posted "▶ Resume")
                 '("ken"))))
    (cond ((not then) (when bd (sleep-for bd))
                      (funcall go-on))
          ((eq pause agent-workspace-telegram-test-pause--resuming)
           (user-error "The crew is being resumed already"))
          ((not bd) (funcall then (funcall go-on) nil)
                    nil)
          (t (setq agent-workspace-telegram-test-pause--resuming pause)
             (run-at-time bd nil
                          (lambda ()
                            (let ((on (eq pause agent-workspace-telegram-test-pause--resuming)))
                              (setq agent-workspace-telegram-test-pause--resuming nil)
                              (if on
                                  (funcall then (funcall go-on) nil)
                                (funcall then nil "The crew was paused again, or closed")))))
             nil))))

(defmacro agent-workspace-telegram-test-pause (&rest body)
  "BODY on the stand-in crew, linked, its pause stood in for, you away.
The crew's message and its agents' posted."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions (list #'agent-workspace-telegram-crew-listing--presence-h))
           (agent-workspace-telegram-crew-agents t)
           (agent-workspace-telegram-crew-agents-interval 0.1)
           (agent-workspace-telegram-crew-pause--asking nil)
           (agent-workspace-telegram-test-pause--state nil)
           (agent-workspace-telegram-test-pause--bd nil)
           (agent-workspace-telegram-test-pause--resuming nil))
       (agent-workspace-telegram-test-presence-set 'away)
       (cl-letf (((symbol-function 'agent-workspace-activity) #'ignore)
                 ((symbol-function 'agent-workspace-activity-where) #'ignore)
                 ((symbol-function 'agent-workspace-crew-pause-state) #'agent-workspace-telegram-test-pause--read)
                 ((symbol-function 'agent-workspace-crew-pause-interrupts)
                  (lambda (_project)
                    (when-let* ((names (agent-workspace-telegram-test-pause--working)))
                      (list :names names
                            :typed (seq-filter (lambda (name)
                                                 (plist-get (agent-workspace-telegram-test-crew-agent name) :typed))
                                               names)))))
                 ((symbol-function 'agent-workspace-crew-pause) #'agent-workspace-telegram-test-pause--pause)
                 ((symbol-function 'agent-workspace-crew-resume) #'agent-workspace-telegram-test-pause--resume))
         (unwind-protect
             (progn
               (agent-workspace-telegram-test-crew-link)
               (dolist (key (list agent-workspace-telegram-crew-pause-key "ada" "ken"))
                 (agent-workspace-telegram-test-wait
                  (lambda () (agent-workspace-telegram-crew-listing-message 'agents "/proj/" key))
                  (format "%s's message" key)))
               ,@body)
           (let ((agent-workspace-telegram-test-presence-change-functions nil))
             (agent-workspace-telegram-test-presence-set 'here)))))))

(defun agent-workspace-telegram-test-pause--id ()
  "The crew's message's id, as kept."
  (plist-get (agent-workspace-telegram-crew-listing-message 'agents "/proj/" agent-workspace-telegram-crew-pause-key)
             :id))

(defun agent-workspace-telegram-test-pause--calls ()
  "What was sent of the crew's message: its post and edits, oldest first."
  (let ((id (agent-workspace-telegram-test-pause--id)))
    (seq-filter (lambda (params) (equal (plist-get params :message_id) id))
                (append (agent-workspace-telegram-test-bot-sent-to
                         agent-workspace-telegram-test-pause--group
                         (plist-get (agent-workspace-telegram-group-agents "/proj/") :thread))
                        (agent-workspace-telegram-test-bot-calls-of "editMessageText")))))

(defun agent-workspace-telegram-test-pause--shows (regexp &rest labels)
  "Wait until the crew's message is as REGEXP says, its buttons LABELS."
  (let ((shown (lambda ()
                 (let ((last (car (last (agent-workspace-telegram-test-pause--calls)))))
                   (and (string-match-p regexp (plist-get last :text))
                        (equal (mapcar (lambda (button) (plist-get button :text))
                                       (agent-workspace-telegram-test-pause--buttons last))
                               labels))))))
    (agent-workspace-telegram-test-wait
     shown (format "%s %S, not %S" regexp labels
                   (plist-get (car (last (agent-workspace-telegram-test-pause--calls))) :text)))))

(defun agent-workspace-telegram-test-pause--buttons (params)
  "The buttons PARAMS' message carries, in one row."
  (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun agent-workspace-telegram-test-pause--press (label &optional data)
  "Press the button LABEL on the crew's message (DATA: that button's instead).
The popup the press was answered with (nil: none)."
  (let ((buttons (agent-workspace-telegram-test-pause--buttons
                  (car (last (agent-workspace-telegram-test-pause--calls))))))
    (agent-workspace-telegram-test-bot-press
     (or data
         (plist-get (seq-find (lambda (button) (equal (plist-get button :text) label)) buttons) :callback_data)
         (error "No button %s" label))
     (agent-workspace-telegram-test-pause--id)
     :chat agent-workspace-telegram-test-group))
  (let* ((id (format "cb%d" agent-workspace-telegram-test-bot--update-id))
         (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                      (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")))))
    (agent-workspace-telegram-test-wait answer "the press answered")
    (plist-get (funcall answer) :text)))

(defun agent-workspace-telegram-test-pause--done ()
  "The pauses and resumes the stand-in crew was asked for, oldest first."
  (reverse (seq-filter (lambda (done) (memq (car done) '(pause resume))) agent-workspace-telegram-test-crew-done)))

;; ====== ITS STATES AND BUTTONS ======

(ert-deftest agent-workspace-telegram-crew-pause/each-state-its-buttons ()
  "The crew's message first in the topic: running, Pause and Pause now.
Pause with one at work: pausing, naming it, Resume and Pause now; it done:
paused, Resume alone; Resume: running, since then.  Each said in a popup,
nothing else posted."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--shows "\\`👥 <b>Crew</b> · ▶️ running\n2 agents: 1 builder, 1 reviewer\\'" "⏸ Pause" "⏹ Pause now")
    (let ((first (car (agent-workspace-telegram-test-bot-sent-to
                       agent-workspace-telegram-test-pause--group
                       (plist-get (agent-workspace-telegram-group-agents "/proj/") :thread)))))
      (should (equal (plist-get first :message_id) (agent-workspace-telegram-test-pause--id)))
      (should (plist-get first :disable_notification))
      (should (agent-workspace-telegram-test-fits-a-phone (plist-get first :reply_markup))))
    (agent-workspace-telegram-test-pause--set "ken" 'working)
    (should (equal (agent-workspace-telegram-test-pause--press "⏸ Pause") "Pausing: ken still finishing."))
    (agent-workspace-telegram-test-pause--shows
     "\\`👥 <b>Crew</b> · ⏸ pausing since [0-9]+:[0-9]+\n2 agents: 1 builder, 1 reviewer\nStill finishing: ken\\'" "▶️ Resume" "⏹ Pause now")
    (agent-workspace-telegram-test-pause--set "ken" 'asleep)
    (agent-workspace-telegram-test-pause--shows "\\`👥 <b>Crew</b> · ⏸ paused since [0-9]+:[0-9]+\n2 agents: 1 builder, 1 reviewer\\'" "▶️ Resume")
    (should (equal (agent-workspace-telegram-test-pause--press "▶️ Resume") "The crew goes on: woke ken."))
    (agent-workspace-telegram-test-pause--shows "\\`👥 <b>Crew</b> · ▶️ running since [0-9]+:[0-9]+\n2 agents: 1 builder, 1 reviewer\\'"
                                                "⏸ Pause" "⏹ Pause now")
    (should (equal (agent-workspace-telegram-test-pause--done) '((pause nil "Telegram") (resume "Telegram"))))
    (should (= (length (agent-workspace-telegram-test-bot-sent-to
                        agent-workspace-telegram-test-pause--group
                        (plist-get (agent-workspace-telegram-group-agents "/proj/") :thread)))
               3))))

(ert-deftest agent-workspace-telegram-crew-pause/a-button-pressed-too-late ()
  "A button of the message as it was before: said, nothing done."
  (agent-workspace-telegram-test-pause
    (should (equal (agent-workspace-telegram-test-pause--press nil "crew:resume") "Not done: The crew is not paused."))
    (setq agent-workspace-telegram-test-pause--state (list :since (float-time)))
    (should (equal (agent-workspace-telegram-test-pause--press nil "crew:pause") "The crew is paused already."))
    (should (equal (agent-workspace-telegram-test-pause--press nil "crew:now") "The crew is paused already."))
    (should-not (agent-workspace-telegram-test-pause--done))
    (agent-workspace-telegram-test-pause--shows "paused since" "▶️ Resume")))

;; ====== RESUME, BD SLOW ======

(defun agent-workspace-telegram-test-pause--popups ()
  "The texts of the presses' popups so far, oldest first."
  (mapcar (lambda (params) (plist-get params :text))
          (reverse (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery"))))

(defun agent-workspace-telegram-test-pause--resume-h ()
  "Resume pressed, as the bot hears it; the seconds Emacs was held."
  (let ((start (float-time)))
    (agent-workspace-telegram-bot--press
     (list :id "resume" :from agent-workspace-telegram-test-you :data "crew:resume"
           :message (list :message_id (agent-workspace-telegram-test-pause--id)
                          :chat agent-workspace-telegram-test-group
                          :message_thread_id (plist-get (agent-workspace-telegram-group-agents "/proj/") :thread))))
    (- (float-time) start)))

(defun agent-workspace-telegram-test-pause--said ()
  "The texts sent in the Agents topic, its messages' own aside."
  (seq-remove (lambda (text) (string-match-p "<b>" text))
              (mapcar (lambda (params) (plist-get params :text))
                      (agent-workspace-telegram-test-bot-sent-to
                       agent-workspace-telegram-test-pause--group
                       (plist-get (agent-workspace-telegram-group-agents "/proj/") :thread)))))

(ert-deftest agent-workspace-telegram-crew-pause/resume-does-not-wait-for-bd ()
  "bd taking 1 s: the press returns at once, the crew paused until bd has
answered.  Pressed again meanwhile: said, nothing changed.  Then whom it woke
is said in the first press's popup, the message running."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--press "⏸ Pause")
    (agent-workspace-telegram-test-pause--shows "paused since" "▶️ Resume")
    (setq agent-workspace-telegram-test-pause--bd 1)
    (let ((before (length (agent-workspace-telegram-test-pause--popups))))
      (should (< (agent-workspace-telegram-test-pause--resume-h) 0.5))
      (should agent-workspace-telegram-test-pause--state)
      (should (= (length (agent-workspace-telegram-test-pause--popups)) before))
      (should (equal (agent-workspace-telegram-test-pause--press "▶️ Resume")
                     "Not done: The crew is being resumed already."))
      (should agent-workspace-telegram-test-pause--state)
      (should (equal (agent-workspace-telegram-test-pause--done) '((pause nil "Telegram"))))
      (agent-workspace-telegram-test-wait
       (lambda () (member "The crew goes on: woke ken." (agent-workspace-telegram-test-pause--popups)))
       "whom it woke, in the popup")
      (should (= (length (agent-workspace-telegram-test-pause--popups)) (+ before 2))))
    (agent-workspace-telegram-test-pause--shows "running since" "⏸ Pause" "⏹ Pause now")
    (should (equal (agent-workspace-telegram-test-pause--done) '((pause nil "Telegram") (resume "Telegram"))))
    (should-not (agent-workspace-telegram-test-pause--said))))

(ert-deftest agent-workspace-telegram-crew-pause/resume-not-done-says-why ()
  "Paused again while bd is asked: the popup says why it wasn't resumed."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--press "⏸ Pause")
    (agent-workspace-telegram-test-pause--shows "paused since" "▶️ Resume")
    (setq agent-workspace-telegram-test-pause--bd 0.3)
    (agent-workspace-telegram-test-pause--resume-h)
    (agent-workspace-telegram-test-pause--pause "/proj/")
    (agent-workspace-telegram-test-wait
     (lambda () (member "Not resumed: The crew was paused again, or closed."
                        (agent-workspace-telegram-test-pause--popups)))
     "why it wasn't resumed")
    (agent-workspace-telegram-test-pause--shows "paused since" "▶️ Resume")))

(ert-deftest agent-workspace-telegram-crew-pause/resume-too-late-for-a-popup ()
  "bd slower than a popup waits: the popup says it's still being resumed, and
whom it woke is sent in the topic."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--press "⏸ Pause")
    (agent-workspace-telegram-test-pause--shows "paused since" "▶️ Resume")
    (setq agent-workspace-telegram-test-pause--bd 0.6)
    (let ((agent-workspace-telegram-bot--popup-wait 0.2))
      (should (string-prefix-p "The crew is still being resumed"
                               (agent-workspace-telegram-test-pause--press "▶️ Resume")))
      (agent-workspace-telegram-test-wait
       (lambda () (equal (agent-workspace-telegram-test-pause--said) '("The crew goes on: woke ken.")))
       "whom it woke, in the topic"))))

;; ====== PAUSE NOW ASKS ======

(ert-deftest agent-workspace-telegram-crew-pause/now-asks-first ()
  "Pause now: asked on the message, naming those at work and whose typed text
is lost, nobody interrupted.  Cancel: as before.  Confirmed: paused now."
  (agent-workspace-telegram-test-pause
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :typed t)
    (agent-workspace-telegram-test-pause--set "ada" 'working)
    (agent-workspace-telegram-test-pause--set "ken" 'working)
    (should-not (agent-workspace-telegram-test-pause--press "⏹ Pause now"))
    (agent-workspace-telegram-test-pause--shows
     "interrupts ada and ken, with the commands they run\\(.\\|\n\\)*typed in Emacs at ada's prompt" "⏹ Pause now" "Cancel")
    (should-not (agent-workspace-telegram-test-pause--done))
    (should (equal (agent-workspace-telegram-test-pause--press "Cancel") "Nobody was interrupted."))
    (agent-workspace-telegram-test-pause--shows "running\n2 agents: 1 builder, 1 reviewer\\'" "⏸ Pause" "⏹ Pause now")
    (should-not (agent-workspace-telegram-test-pause--done))
    (agent-workspace-telegram-test-pause--press "⏹ Pause now")
    (agent-workspace-telegram-test-pause--shows "interrupts ada and ken" "⏹ Pause now" "Cancel")
    (should (equal (agent-workspace-telegram-test-pause--press "⏹ Pause now") "The crew is paused."))
    (should (equal (agent-workspace-telegram-test-pause--done) '((pause t "Telegram"))))
    (agent-workspace-telegram-test-pause--shows "paused since [0-9:]+\n2 agents: 1 builder, 1 reviewer\\'" "▶️ Resume")))

(ert-deftest agent-workspace-telegram-crew-pause/now-while-pausing ()
  "Pause now while it's pausing: asked too, then those finishing interrupted."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--set "ken" 'working)
    (agent-workspace-telegram-test-pause--press "⏸ Pause")
    (agent-workspace-telegram-test-pause--shows "pausing" "▶️ Resume" "⏹ Pause now")
    (agent-workspace-telegram-test-pause--press "⏹ Pause now")
    (agent-workspace-telegram-test-pause--shows "interrupts ken, with" "⏹ Pause now" "Cancel")
    (should (eq (plist-get (agent-workspace-telegram-test-crew-agent "ken") :state) 'working))
    (agent-workspace-telegram-test-pause--press "⏹ Pause now")
    (agent-workspace-telegram-test-pause--shows "paused since [0-9:]+\n2 agents: 1 builder, 1 reviewer\\'" "▶️ Resume")
    (should (eq (plist-get (agent-workspace-telegram-test-crew-agent "ken") :state) 'asleep))))

(ert-deftest agent-workspace-telegram-crew-pause/now-asks-again-when-others-work ()
  "Another at work since it asked: confirmed, it asks again with its name.
The question before pressed once more (its message not edited yet): again,
nobody interrupted.  Fewer at work: paused.  Emacs restarted: asked again."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--set "ken" 'working)
    (agent-workspace-telegram-test-pause--press "⏹ Pause now")
    (agent-workspace-telegram-test-pause--shows "interrupts ken, with" "⏹ Pause now" "Cancel")
    (let ((before (plist-get (car (agent-workspace-telegram-test-pause--buttons
                                   (car (last (agent-workspace-telegram-test-pause--calls)))))
                             :callback_data)))
      (agent-workspace-telegram-test-pause--set "ada" 'working)
      (should (string-match-p "press again" (agent-workspace-telegram-test-pause--press nil before)))
      (should (string-match-p "press again" (agent-workspace-telegram-test-pause--press nil before))))
    (agent-workspace-telegram-test-pause--shows "interrupts ada and ken, with" "⏹ Pause now" "Cancel")
    ;; Emacs restarted: what it asked forgotten, and with it a look at the
    ;; message still due (else drawn without its question).
    (agent-workspace-telegram-crew-listing-forget 'agents)
    (setq agent-workspace-telegram-crew-pause--asking nil)
    (should (string-match-p "press again" (agent-workspace-telegram-test-pause--press "⏹ Pause now")))
    (agent-workspace-telegram-test-pause--shows "interrupts ada and ken, with" "⏹ Pause now" "Cancel")
    (should-not (agent-workspace-telegram-test-pause--done))
    (agent-workspace-telegram-test-pause--set "ada" 'desk)
    (agent-workspace-telegram-test-pause--press "⏹ Pause now")
    (should (equal (agent-workspace-telegram-test-pause--done) '((pause t "Telegram"))))))

(ert-deftest agent-workspace-telegram-crew-pause/now-nobody-at-work ()
  "Nobody at work: asked all the same, saying so."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--press "⏹ Pause now")
    (agent-workspace-telegram-test-pause--shows "Nobody is working" "⏹ Pause now" "Cancel")
    (should (equal (agent-workspace-telegram-test-pause--press "⏹ Pause now") "The crew is paused."))))

;; ====== FROM THE APP OR THE SHELL ======

(ert-deftest agent-workspace-telegram-crew-pause/made-in-emacs-followed-there ()
  "You at Emacs: a pause, its last agent finishing and a resume made there
edit the message, what Pause now asked no longer asked."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--set "ken" 'working)
    (agent-workspace-telegram-test-pause--press "⏹ Pause now")
    (agent-workspace-telegram-test-pause--shows "interrupts ken" "⏹ Pause now" "Cancel")
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-pause--shows "you're at Emacs" "⏹ Pause now" "Cancel")
    (agent-workspace-telegram-test-pause--pause "/proj/")
    (agent-workspace-telegram-test-pause--shows "pausing since [0-9:]+\n2 agents: 1 builder, 1 reviewer\nStill finishing: ken\n\n<i>not updated"
                                                "▶️ Resume" "⏹ Pause now")
    (agent-workspace-telegram-test-pause--set "ken" 'asleep)
    (agent-workspace-telegram-test-pause--shows "paused since [0-9:]+\n2 agents: 1 builder, 1 reviewer\n\n<i>not updated" "▶️ Resume")
    (agent-workspace-telegram-test-pause--resume "/proj/")
    (agent-workspace-telegram-test-pause--shows "running since [0-9:]+\n2 agents: 1 builder, 1 reviewer\n\n<i>not updated" "⏸ Pause" "⏹ Pause now")
    (let ((count (length (agent-workspace-telegram-test-pause--calls))))
      (agent-workspace-telegram-test-pause--posted "ken joined")
      (agent-workspace-telegram-test-pause--set "ken" 'working)
      (agent-workspace-telegram-test-settle 0.4)
      (should (= (length (agent-workspace-telegram-test-pause--calls)) count)))))

(ert-deftest agent-workspace-telegram-crew-pause/kept-over-emacs-restarted ()
  "Paused, Emacs started again: the same message; resumed, running since then."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--press "⏸ Pause")
    (agent-workspace-telegram-test-pause--shows "paused since" "▶️ Resume")
    (let ((id (agent-workspace-telegram-test-pause--id)))
      (agent-workspace-telegram-crew-listing-forget 'agents)
      (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-settle 0.2)
      (agent-workspace-telegram-test-pause--resume "/proj/")
      (agent-workspace-telegram-test-pause--shows "running since [0-9:]+\n2 agents: 1 builder, 1 reviewer\\'" "⏸ Pause" "⏹ Pause now")
      (should (equal (agent-workspace-telegram-test-pause--id) id)))))

;; ====== HOW MANY AGENTS ======

(defun agent-workspace-telegram-test-pause--join (name role)
  "Agent NAME of ROLE in the stand-in crew, the hooks told."
  (let ((agent (list :name name :role role :colour "green" :project "/proj/" :state 'desk)))
    (setq agent-workspace-telegram-test-crew-agents
          (append agent-workspace-telegram-test-crew-agents (list agent)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'created)))

(defun agent-workspace-telegram-test-pause--leave (name)
  "Agent NAME out of the stand-in crew, the hooks told."
  (let ((agent (agent-workspace-telegram-test-crew-agent name)))
    (setq agent-workspace-telegram-test-crew-agents (remq agent agent-workspace-telegram-test-crew-agents))
    (run-hook-with-args 'agent-workspace-change-functions agent 'forgotten)))

(ert-deftest agent-workspace-telegram-crew-pause/numbers-follow-the-crew ()
  "You at Emacs: an agent joining, given another role or leaving edits the
numbers.  A worker with no issue: worker.  One agent: 1 agent."
  ;; More calls than the bot's rate lets through at once.
  (let ((agent-workspace-telegram-bot-rate 100))
    (agent-workspace-telegram-test-pause
      (agent-workspace-telegram-test-presence-set 'here)
      (agent-workspace-telegram-test-pause--shows
       "running\n2 agents: 1 builder, 1 reviewer\n\n<i>not updated" "⏸ Pause" "⏹ Pause now")
      (agent-workspace-telegram-test-pause--join "eve" "builder")
      (agent-workspace-telegram-test-pause--shows "\n3 agents: 2 builder, 1 reviewer\n\n" "⏸ Pause" "⏹ Pause now")
      (let ((eve (agent-workspace-telegram-test-crew-agent "eve")))
        (plist-put eve :role nil)
        (run-hook-with-args 'agent-workspace-change-functions eve 'role)
        (agent-workspace-telegram-test-pause--shows "\n3 agents: 1 builder, 1 reviewer, 1 worker\n\n"
                                                    "⏸ Pause" "⏹ Pause now")
        (plist-put eve :role "q&a")
        (run-hook-with-args 'agent-workspace-change-functions eve 'role)
        (agent-workspace-telegram-test-pause--shows "\n3 agents: 1 builder, 1 reviewer, 1 q&amp;a\n\n"
                                                    "⏸ Pause" "⏹ Pause now"))
      (agent-workspace-telegram-test-pause--leave "eve")
      (agent-workspace-telegram-test-pause--shows "\n2 agents: 1 builder, 1 reviewer\n\n" "⏸ Pause" "⏹ Pause now")
      (agent-workspace-telegram-test-pause--leave "ken")
      (agent-workspace-telegram-test-pause--shows "\n1 agent: 1 builder\n\n" "⏸ Pause" "⏹ Pause now"))))

(ert-deftest agent-workspace-telegram-crew-pause/numbers-kept-once-closed ()
  "The crew closed: the numbers last seen, read back after Emacs restarted."
  (agent-workspace-telegram-test-pause
    (let ((agents agent-workspace-telegram-test-crew-agents))
      (setq agent-workspace-telegram-test-crew-agents nil)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (agent-workspace-telegram-test-pause--shows
       "running\n2 agents: 1 builder, 1 reviewer\n\n<i>.*its crew is closed in Emacs</i>\\'")
      (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
      (should (string-match-p "\n2 agents: 1 builder, 1 reviewer\\'"
                              (agent-workspace-telegram-crew-pause-text "/proj/"))))))

;; ====== THE FIRST IN ITS TOPIC ======

(defun agent-workspace-telegram-test-pause--ids (&rest keys)
  "The ids of the messages of KEYS (`crew' for the crew's), as kept."
  (mapcar (lambda (key)
            (plist-get (agent-workspace-telegram-crew-listing-message
                        'agents "/proj/" (if (eq key 'crew) agent-workspace-telegram-crew-pause-key key))
                       :id))
          keys))

(defun agent-workspace-telegram-test-pause--reads (id regexp)
  "Wait until message ID reads as REGEXP says, as last edited."
  (agent-workspace-telegram-test-wait
   (lambda ()
     (when-let* ((last (car (last (seq-filter (lambda (params) (equal (plist-get params :message_id) id))
                                              (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))))
       (string-match-p regexp (plist-get last :text))))
   (format "message %s reading %s" id regexp)))

(defun agent-workspace-telegram-test-pause--older ()
  "The topic as one older than the crew's message: ada's, ken's, the crew's.
Settled first.  Their ids, in that order."
  (agent-workspace-telegram-test-settle 0.3)
  (let ((ids (agent-workspace-telegram-test-pause--ids 'crew "ada" "ken")))
    (cl-mapc (lambda (key id)
               (agent-workspace-telegram-crew-listing-put
                'agents "/proj/" key
                (plist-put (copy-sequence (agent-workspace-telegram-crew-listing-message 'agents "/proj/" key)) :id id)))
             (list "ada" "ken" agent-workspace-telegram-crew-pause-key) ids)
    ids))

(defun agent-workspace-telegram-test-pause--posted-count ()
  "How many messages were posted or deleted."
  (+ (length (agent-workspace-telegram-test-bot-calls-of "sendMessage"))
     (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage"))))

(ert-deftest agent-workspace-telegram-crew-pause/first-in-an-older-topic ()
  "A topic older than the crew's message, the bot started or the package loaded
again, you at Emacs or away: the crew's the first, the agents' after it in their
order, each edited to its owner's text and buttons; none posted or deleted.
A button or a reply there: its new owner's."
  (dolist (presence '(here away))
    (dolist (start (list (lambda () (run-hook-with-args 'agent-workspace-telegram-bot-started-functions))
                         (lambda () (load "agent-workspace-telegram-crew-agents" nil t))))
      (agent-workspace-telegram-test-pause
        (agent-workspace-telegram-test-presence-set presence)
        (let ((ids (agent-workspace-telegram-test-pause--older))
              (count (agent-workspace-telegram-test-pause--posted-count)))
          (funcall start)
          (agent-workspace-telegram-test-wait
           (lambda () (equal (agent-workspace-telegram-test-pause--ids 'crew "ada" "ken") ids)) "the crew's the first")
          (agent-workspace-telegram-test-settle 0.3)
          (agent-workspace-telegram-test-pause--reads (nth 0 ids) "\\`👥 <b>Crew</b>")
          (agent-workspace-telegram-test-pause--reads (nth 1 ids) "<b>ada</b>")
          (agent-workspace-telegram-test-pause--reads (nth 2 ids) "<b>ken</b>")
          (let ((edits (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
            (should (equal (sort (mapcar (lambda (params) (plist-get params :message_id)) (last edits 3)) #'<) ids))
            (should (string-match-p ":ada\\'"
                                    (plist-get (car (agent-workspace-telegram-test-pause--buttons
                                                     (seq-find (lambda (params)
                                                                 (equal (plist-get params :message_id) (nth 1 ids)))
                                                               (reverse edits))))
                                               :callback_data)))
            (funcall start)
            (agent-workspace-telegram-test-settle 0.3)
            (should (= (length (agent-workspace-telegram-test-bot-calls-of "editMessageText")) (length edits))))
          (should (= (agent-workspace-telegram-test-pause--posted-count) count))
          (should (seq-every-p (lambda (id)
                                 (not (plist-get (cdr (seq-find (lambda (message) (equal (plist-get (cdr message) :id) id))
                                                                (plist-get (agent-workspace-telegram-crew-listing-kept
                                                                            'agents "/proj/")
                                                                           :messages)))
                                                 :moved)))
                               ids))
          (should-not (agent-workspace-telegram-crew-agents-about agent-workspace-telegram-test-pause--group (nth 0 ids)))
          (should (equal (agent-workspace-telegram-crew-agents-about agent-workspace-telegram-test-pause--group (nth 1 ids))
                         (list :agent (agent-workspace-telegram-test-crew-agent "ada"))))
          (should (equal (agent-workspace-telegram-test-pause--press "⏸ Pause") "The crew is paused.")))))))

(ert-deftest agent-workspace-telegram-crew-pause/first-already-no-edit ()
  "The topic in the right order, the bot started again: nothing edited."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-settle 0.3)
    (let ((ids (agent-workspace-telegram-test-pause--ids 'crew "ada" "ken"))
          (count (length (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-settle 0.3)
      (should (equal (agent-workspace-telegram-test-pause--ids 'crew "ada" "ken") ids))
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "editMessageText")) count)))))

(ert-deftest agent-workspace-telegram-crew-pause/first-again-once-posted-again ()
  "The crew's message deleted in Telegram: posted again, then the first again."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-settle 0.3)
    (pcase-let ((`(,crew ,ada ,ken) (agent-workspace-telegram-test-pause--ids 'crew "ada" "ken")))
      (push (cons agent-workspace-telegram-test-pause--group crew) agent-workspace-telegram-test-bot-deleted)
      (agent-workspace-telegram-test-pause--pause "/proj/")
      (agent-workspace-telegram-test-pause--reads ada "\\`👥 <b>Crew</b> · ⏸ paused")
      (agent-workspace-telegram-test-pause--reads ken "<b>ada</b>")
      (pcase-let ((`(,first ,second ,third) (agent-workspace-telegram-test-pause--ids 'crew "ada" "ken")))
        (should (equal (list first second) (list ada ken)))
        (should (> third ken))
        (agent-workspace-telegram-test-pause--reads third "<b>ken</b>")))))

(ert-deftest agent-workspace-telegram-crew-pause/first-after-an-edit-on-its-way ()
  "An agent's edit on its way: no message changes hands until it's answered,
so it can't arrive after its new owner's."
  (agent-workspace-telegram-test-pause
    (let ((ids (agent-workspace-telegram-test-pause--older))
          (respond (symbol-function 'agent-workspace-telegram-test-bot--respond))
          (hold t)
          (held nil))
      (cl-letf (((symbol-function 'agent-workspace-telegram-test-bot--respond)
                 (lambda (callback response)
                   (if hold
                       (push (cons callback response) held)
                     (funcall respond callback response)))))
        (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'asleep)
        ;; Its own look, without the order's: as sent before this was loaded.
        (cl-letf (((symbol-function 'agent-workspace-telegram-crew-listing--order) #'ignore))
          (agent-workspace-telegram-crew-listing-update 'agents (agent-workspace-telegram-test-crew-agent "ada") t)
          (agent-workspace-telegram-test-wait (lambda () held) "ada's edit on its way"))
        (setq hold nil)
        (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
        (agent-workspace-telegram-test-settle 0.3)
        (should (equal (agent-workspace-telegram-test-pause--ids "ada" "ken" 'crew) ids))
        (pcase-dolist (`(,callback . ,response) held)
          (funcall respond callback response))
        (agent-workspace-telegram-test-pause--reads (nth 0 ids) "\\`👥 <b>Crew</b>")
        (agent-workspace-telegram-test-pause--reads (nth 1 ids) "<b>ada</b>")
        (agent-workspace-telegram-test-pause--reads (nth 2 ids) "<b>ken</b>")
        (should (equal (agent-workspace-telegram-test-pause--ids 'crew "ada" "ken") ids))))))

(ert-deftest agent-workspace-telegram-crew-pause/first-before-one-gone ()
  "A message of an agent no longer in the crew, kept: moved too, its text with
it."
  (agent-workspace-telegram-test-pause
    (let ((ids (agent-workspace-telegram-test-pause--older)))
      (setq agent-workspace-telegram-test-crew-agents
            (list (agent-workspace-telegram-test-crew-agent "ken")))
      (run-hook-with-args 'agent-workspace-telegram-bot-started-functions)
      (agent-workspace-telegram-test-pause--reads (nth 0 ids) "\\`👥 <b>Crew</b>")
      (agent-workspace-telegram-test-pause--reads (nth 1 ids) "<b>ada</b>")
      (agent-workspace-telegram-test-pause--reads (nth 2 ids) "<b>ken</b>")
      (should (equal (agent-workspace-telegram-crew-agents-about agent-workspace-telegram-test-pause--group (nth 1 ids))
                     '(:gone "ada"))))))

;; ====== THE CREW CLOSED, OR GONE ======

(ert-deftest agent-workspace-telegram-crew-pause/closed-and-back ()
  "The crew closed: its message says so once, its buttons gone, its pause no
longer read.  Back: the same message, its buttons again."
  (agent-workspace-telegram-test-pause
    (agent-workspace-telegram-test-pause--press "⏸ Pause")
    (agent-workspace-telegram-test-pause--shows "paused since" "▶️ Resume")
    (let ((agents agent-workspace-telegram-test-crew-agents)
          (id (agent-workspace-telegram-test-pause--id))
          (count (length (agent-workspace-telegram-test-pause--calls))))
      (setq agent-workspace-telegram-test-crew-agents nil)
      (cl-letf (((symbol-function 'agent-workspace-crew-pause-state) (lambda (_project) (error "Read once closed"))))
        (dolist (agent agents)
          (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
        (agent-workspace-telegram-test-pause--shows "paused since [0-9:]+\n2 agents: 1 builder, 1 reviewer\n\n<i>.*its crew is closed in Emacs</i>\\'")
        (should (string-match-p "isn't open in Emacs" (agent-workspace-telegram-test-pause--press nil "crew:resume"))))
      (should (= (length (agent-workspace-telegram-test-pause--calls)) (1+ count)))
      (setq agent-workspace-telegram-test-crew-agents agents)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'created))
      (agent-workspace-telegram-test-pause--shows "paused since [0-9:]+\n2 agents: 1 builder, 1 reviewer\\'" "▶️ Resume")
      (should (equal (agent-workspace-telegram-test-pause--id) id)))))

(ert-deftest agent-workspace-telegram-crew-pause/its-last-agent-gone ()
  "The crew's last agent forgotten: its message deleted."
  (agent-workspace-telegram-test-pause
    (let ((id (agent-workspace-telegram-test-pause--id)))
      (while agent-workspace-telegram-test-crew-agents
        (run-hook-with-args 'agent-workspace-change-functions
                            (pop agent-workspace-telegram-test-crew-agents) 'forgotten))
      (should-not (agent-workspace-telegram-test-pause--id))
      (agent-workspace-telegram-test-wait
       (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) id))
                            (agent-workspace-telegram-test-bot-calls-of "deleteMessage")))
       "its message deleted"))))

(ert-deftest agent-workspace-telegram-crew-pause/no-pause-no-message ()
  "An Agent workspace that can't pause a crew: no such message."
  (agent-workspace-telegram-test-crew
    (should-not (fboundp 'agent-workspace-crew-pause-interrupts))
    (should (equal (agent-workspace-telegram-crew-agents--handles "/proj/") agent-workspace-telegram-test-crew-agents))))

(ert-deftest agent-workspace-telegram-crew-pause/a-reply-to-it-is-no-agent-s ()
  "A reply to the crew's message is about no agent, nor one gone."
  (agent-workspace-telegram-test-pause
    (should-not (agent-workspace-telegram-crew-agents-about agent-workspace-telegram-test-pause--group
                                                            (agent-workspace-telegram-test-pause--id)))))

;;; agent-workspace-telegram-crew-pause-tests.el ends here
