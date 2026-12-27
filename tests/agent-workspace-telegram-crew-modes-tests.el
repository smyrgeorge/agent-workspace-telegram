;;; agent-workspace-telegram-crew-modes-tests.el --- Tests for Agent workspace Telegram: crew-modes  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-modes.el, on the stand-in Telegram and crew
;; (the test helper), its group linked: an agent's card saying its mode, its
;; Mode button; the modes its session offers, Cancel, the confirmation, the
;; change once its session took it, a refusal, in its topic and in the Agents
;; topic; an agent asleep, gone or without modes; a stranger's press; after
;; Emacs restarted.  Each agent's session is a stand-in: its :modes, its :mode.

;;; Code:

(require 'agent-workspace-telegram-test-helper)
(require 'agent-workspace-telegram-crew-modes)

(defconst agent-workspace-telegram-test-crew-modes--group (plist-get agent-workspace-telegram-test-group :id))

(defvar agent-workspace-telegram-test-crew-modes--answer nil
  "The session's answer to the mode it was asked last:
a function of why not (nil: taken), to call.")

(defun agent-workspace-telegram-test-crew-modes--modes (agent)
  "The modes stand-in AGENT's session offers."
  (unless (memq (plist-get agent :state) '(asleep home))
    (mapcar (lambda (mode)
              (let ((current (equal (car mode) (plist-get agent :mode))))
                (list :id (car mode) :name (cdr mode) :current current
                      :event (and current (plist-get agent :event)))))
            (plist-get agent :modes))))

(defun agent-workspace-telegram-test-crew-modes--set (agent mode then)
  "MODE asked of stand-in AGENT's session, THEN called as the test answers."
  (push (list 'mode (plist-get agent :name) mode) agent-workspace-telegram-test-crew-done)
  (setq agent-workspace-telegram-test-crew-modes--answer
        (lambda (why)
          (unless why (plist-put agent :mode mode))
          (funcall then why))))

(defmacro agent-workspace-telegram-test-crew-modes (&rest body)
  "BODY on the stand-in crew, its group linked, you away:
ada's and ken's sessions in Auto, one mode's id a long URL."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil)
           (agent-workspace-telegram-crew-agents t)
           (agent-workspace-telegram-crew-agents-interval 0)
           (agent-workspace-telegram-test-crew-modes--answer nil)
           ;; More presses in a few seconds than you'd make: their edits not
           ;; held for the rate (bot-tests.el checks it).
           (agent-workspace-telegram-bot-rate 1000))
       (clrhash agent-workspace-telegram-crew-modes--asking)
       (agent-workspace-telegram-test-presence-set 'away)
       (dolist (agent agent-workspace-telegram-test-crew-agents)
         (nconc agent (list :mode "auto" :event nil
                            :modes '(("https://agent.example/protocol/session-modes#a-very-long-id-of-a-mode" . "Ask <Me>")
                                     ("auto" . "Auto") ("yolo" . "Yolo")))))
       (cl-letf (((symbol-function 'agent-workspace-session-modes) #'agent-workspace-telegram-test-crew-modes--modes)
                 ((symbol-function 'agent-workspace-session-mode-set) #'agent-workspace-telegram-test-crew-modes--set))
         (agent-workspace-telegram-test-crew-link)
         ,@body))))

(defun agent-workspace-telegram-test-crew-modes--card ()
  "ada's card, sent by /status in its topic: a plist, :id, :thread, :sent."
  (let* ((thread (agent-workspace-telegram-test-crew-thread "ada"))
         (sent (lambda () (seq-find (lambda (params) (string-search "updated " (or (plist-get params :text) "")))
                                    (agent-workspace-telegram-test-bot-sent-to
                                     agent-workspace-telegram-test-crew-modes--group thread)))))
    (agent-workspace-telegram-test-bot-message "/status" :chat agent-workspace-telegram-test-group :thread thread)
    (agent-workspace-telegram-test-wait sent "ada's card")
    (list :id (plist-get (funcall sent) :message_id) :thread thread :sent (funcall sent))))

(defun agent-workspace-telegram-test-crew-modes--listed ()
  "ada's message in the Agents topic, once posted: as its card."
  (let ((message (lambda () (agent-workspace-telegram-crew-listing-message 'agents "/proj/" "ada"))))
    (agent-workspace-telegram-test-wait message "ada's message in Agents")
    (agent-workspace-telegram-test-settle 0.2)
    (let ((id (plist-get (funcall message) :id)))
      (list :id id :thread (plist-get (agent-workspace-telegram-crew-listing-kept 'agents "/proj/") :thread)
            :sent (seq-find (lambda (params) (equal (plist-get params :message_id) id))
                            agent-workspace-telegram-test-bot-sent)))))

(defun agent-workspace-telegram-test-crew-modes--shown (card prop)
  "CARD's PROP (:text, :reply_markup) as it is now: its last edit's, else as sent."
  (plist-get (or (seq-find (lambda (params) (and (equal (plist-get params :message_id) (plist-get card :id))
                                                 (plist-get params prop)))
                           (mapcar #'cdr (seq-filter (lambda (call) (string-prefix-p "editMessage" (car call)))
                                                     agent-workspace-telegram-test-bot-calls)))
                 (plist-get card :sent))
             prop))

(defun agent-workspace-telegram-test-crew-modes--buttons (card)
  "CARD's buttons as they are now: (LABEL . DATA) each."
  (let ((markup (agent-workspace-telegram-test-crew-modes--shown card :reply_markup)))
    (should (agent-workspace-telegram-test-fits-a-phone markup))
    (mapcar (lambda (button) (cons (plist-get button :text) (plist-get button :callback_data)))
            (apply #'append (plist-get markup :inline_keyboard)))))

(defun agent-workspace-telegram-test-crew-modes--popups ()
  "The popups shown, the newest first (nil: a press answered with none)."
  (mapcar (lambda (call) (plist-get (cdr call) :text))
          (seq-filter (lambda (call) (equal (car call) "answerCallbackQuery")) agent-workspace-telegram-test-bot-calls)))

(defun agent-workspace-telegram-test-crew-modes--asked ()
  "The modes the sessions were asked for: (NAME MODE) each."
  (mapcar #'cdr (seq-filter (lambda (done) (eq (car done) 'mode)) agent-workspace-telegram-test-crew-done)))

(defmacro agent-workspace-telegram-test-crew-modes--soon (form)
  "Wait until FORM is non-nil: an edit goes out once the one before did."
  `(agent-workspace-telegram-test-wait (lambda () ,form) ,(format "%S" form)))

(defun agent-workspace-telegram-test-crew-modes--press-data (card data &rest from)
  "Press DATA's button on CARD, and wait until it was taken:
answered with a popup or none, or a session asked for a mode.  FROM:
`agent-workspace-telegram-test-bot-press''s; a stranger's, never
answered: until it was read."
  (let* ((taken (lambda () (+ (length (agent-workspace-telegram-test-crew-modes--popups))
                              (length (agent-workspace-telegram-test-crew-modes--asked)))))
         (before (funcall taken)))
    (apply #'agent-workspace-telegram-test-bot-press data (plist-get card :id)
           :chat agent-workspace-telegram-test-group :thread (plist-get card :thread) from)
    (if from
        (agent-workspace-telegram-test-bot-handled)
      (agent-workspace-telegram-test-wait (lambda () (> (funcall taken) before)) (format "%s taken" data)))))

(defun agent-workspace-telegram-test-crew-modes--press (card label &rest from)
  "Press LABEL on CARD, once it's there (FROM: see above)."
  (agent-workspace-telegram-test-crew-modes--soon (assoc label (agent-workspace-telegram-test-crew-modes--buttons card)))
  (let ((data (cdr (assoc label (agent-workspace-telegram-test-crew-modes--buttons card)))))
    (should (<= (string-bytes data) 64))
    (apply #'agent-workspace-telegram-test-crew-modes--press-data card data from)))

(defun agent-workspace-telegram-test-crew-modes--room ()
  "What the room was told as yours: (TO TEXT) each."
  (mapcar (lambda (done) (list (plist-get (cdr done) :to) (plist-get (cdr done) :text)))
          (seq-filter (lambda (done) (and (eq (car done) 'room) (eq (plist-get (cdr done) :kind) 'you)))
                      agent-workspace-telegram-test-crew-done)))

(defun agent-workspace-telegram-test-crew-modes--through (card)
  "On CARD: ada's mode shown, Cancel, then one chosen, refused, then taken."
  (let ((own (agent-workspace-telegram-test-crew-modes--buttons card)))
    (should (equal (assoc "🔐 Mode" own) '("🔐 Mode" . "card:mode:ada")))
    (should (string-search "🔐 mode: Auto\n" (concat (agent-workspace-telegram-test-crew-modes--shown card :text) "\n")))
    ;; Its modes, by name, the one it's in marked; Cancel: nothing changed.
    (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
    (agent-workspace-telegram-test-crew-modes--soon (equal (mapcar #'car (agent-workspace-telegram-test-crew-modes--buttons card))
                   '("Ask <Me>" "✓ Auto" "Yolo" "Cancel")))
    (agent-workspace-telegram-test-crew-modes--press card "Cancel")
    (agent-workspace-telegram-test-crew-modes--soon (equal (agent-workspace-telegram-test-crew-modes--buttons card) own))
    (should (equal (car (agent-workspace-telegram-test-crew-modes--popups)) "ada's mode not changed."))
    ;; The one it's in: said.
    (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
    (agent-workspace-telegram-test-crew-modes--press card "✓ Auto")
    (should (equal (car (agent-workspace-telegram-test-crew-modes--popups)) "ada's mode is Auto already."))
    ;; Another: confirmed first, the agent and the mode named; Cancel.
    (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
    (agent-workspace-telegram-test-crew-modes--press card "Yolo")
    (agent-workspace-telegram-test-crew-modes--soon (equal (mapcar #'car (agent-workspace-telegram-test-crew-modes--buttons card)) '("Set ada to Yolo" "Cancel")))
    (should (string-prefix-p "Set ada to Yolo?" (car (agent-workspace-telegram-test-crew-modes--popups))))
    (agent-workspace-telegram-test-crew-modes--press card "Cancel")
    (agent-workspace-telegram-test-crew-modes--soon (equal (agent-workspace-telegram-test-crew-modes--buttons card) own))
    (should-not (agent-workspace-telegram-test-crew-modes--asked))
    ;; Confirmed: nothing said or shown before its session answers. Refused:
    ;; why, in the popup, its mode as it was.
    (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
    (agent-workspace-telegram-test-crew-modes--press card "Yolo")
    (let ((popups (length (agent-workspace-telegram-test-crew-modes--popups))))
      (agent-workspace-telegram-test-crew-modes--press card "Set ada to Yolo")
      (should (equal (agent-workspace-telegram-test-crew-modes--asked) '(("ada" "yolo"))))
      (should (= (length (agent-workspace-telegram-test-crew-modes--popups)) popups))
      (should (string-search "mode: Auto" (agent-workspace-telegram-test-crew-modes--shown card :text)))
      (funcall agent-workspace-telegram-test-crew-modes--answer "not allowed here.")
      (agent-workspace-telegram-test-crew-modes--soon (= (length (agent-workspace-telegram-test-crew-modes--popups)) (1+ popups))))
    (should (equal (car (agent-workspace-telegram-test-crew-modes--popups)) "ada's mode not changed: not allowed here."))
    (should (string-search "mode: Auto" (agent-workspace-telegram-test-crew-modes--shown card :text)))
    (agent-workspace-telegram-test-crew-modes--soon (equal (agent-workspace-telegram-test-crew-modes--buttons card) own))
    (should-not (agent-workspace-telegram-test-crew-modes--room))
    ;; Taken: the card shows it, the room says who changed it, and to what.
    (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
    (agent-workspace-telegram-test-crew-modes--press card "Ask <Me>")
    (agent-workspace-telegram-test-crew-modes--press card "Set ada to Ask <Me>")
    (should (string-search "mode: Auto" (agent-workspace-telegram-test-crew-modes--shown card :text)))
    (funcall agent-workspace-telegram-test-crew-modes--answer nil)
    (agent-workspace-telegram-test-crew-modes--soon
     (equal (car (agent-workspace-telegram-test-crew-modes--popups)) "ada's mode is Ask <Me> now."))
    (agent-workspace-telegram-test-crew-modes--soon (string-search "mode: Ask &lt;Me&gt;" (agent-workspace-telegram-test-crew-modes--shown card :text)))
    (agent-workspace-telegram-test-crew-modes--soon (equal (agent-workspace-telegram-test-crew-modes--buttons card) own))
    (should (equal (agent-workspace-telegram-test-crew-modes--room)
                   '(("ada" "mode changed from Auto to Ask <Me>  (from Telegram)"))))))

(ert-deftest agent-workspace-telegram-crew-modes/from-its-card ()
  "On ada's card in its topic: her mode said, changed from its Mode button."
  (agent-workspace-telegram-test-crew-modes
    (agent-workspace-telegram-test-crew-modes--through (agent-workspace-telegram-test-crew-modes--card))))

(ert-deftest agent-workspace-telegram-crew-modes/from-the-agents-topic ()
  "On ada's message in the Agents topic: the same, nothing posted there."
  (agent-workspace-telegram-test-crew-modes
    (let* ((card (agent-workspace-telegram-test-crew-modes--listed))
           (posted (lambda () (length (agent-workspace-telegram-test-bot-sent-to
                                       agent-workspace-telegram-test-crew-modes--group (plist-get card :thread)))))
           (before (funcall posted)))
      (agent-workspace-telegram-test-crew-modes--through card)
      (should (= (funcall posted) before)))))

(ert-deftest agent-workspace-telegram-crew-modes/shown-while-its-message-changes ()
  "ada's modes shown in the Agents topic, then her state changed: her message
edited, still showing them."
  (agent-workspace-telegram-test-crew-modes
    (let ((card (agent-workspace-telegram-test-crew-modes--listed))
          (ada (agent-workspace-telegram-test-crew-agent "ada")))
      (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
      (plist-put ada :state 'working)
      (run-hook-with-args 'agent-workspace-change-functions ada 'state)
      (agent-workspace-telegram-test-wait
       (lambda () (string-search "working" (agent-workspace-telegram-test-crew-modes--shown card :text)))
       "ada's message edited")
      (agent-workspace-telegram-test-crew-modes--soon (assoc "✓ Auto" (agent-workspace-telegram-test-crew-modes--buttons card))))))

(ert-deftest agent-workspace-telegram-crew-modes/asleep-gone-or-without-modes ()
  "ada asleep, gone home, without modes, no longer offering one, out of her
crew: said in the popup, nothing asked of her session."
  (agent-workspace-telegram-test-crew-modes
    (let ((card (agent-workspace-telegram-test-crew-modes--card))
          (ada (agent-workspace-telegram-test-crew-agent "ada")))
      (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
      (agent-workspace-telegram-test-crew-modes--press card "Yolo")
      (agent-workspace-telegram-test-crew-modes--soon
       (assoc "Set ada to Yolo" (agent-workspace-telegram-test-crew-modes--buttons card)))
      (let* ((yes (cdr (assoc "Set ada to Yolo" (agent-workspace-telegram-test-crew-modes--buttons card))))
             (said (lambda (data)
                     (agent-workspace-telegram-test-crew-modes--press-data card data)
                     (car (agent-workspace-telegram-test-crew-modes--popups)))))
        (plist-put ada :state 'asleep)
        (should (equal (funcall said yes) "ada is asleep: wake it first."))
        (should (equal (funcall said "card:mode:ada") "ada is asleep: wake it first."))
        (should-not (string-search "mode:" (agent-workspace-telegram-test-crew-modes--shown card :text)))
        (plist-put ada :state 'home)
        (should (equal (funcall said yes) "ada has gone home: wake it first."))
        (plist-put ada :state 'desk)
        (plist-put ada :modes '(("auto" . "Auto")))
        (should (equal (funcall said yes) "ada's session no longer offers that mode."))
        (plist-put ada :modes nil)
        (should (equal (funcall said yes) "ada's session has no modes to choose from."))
        (setq agent-workspace-telegram-test-crew-agents (remq ada agent-workspace-telegram-test-crew-agents))
        (should (string-prefix-p "ada is no longer in " (funcall said yes)))
        (should-not (agent-workspace-telegram-test-crew-modes--asked))
        (should-not (agent-workspace-telegram-test-crew-modes--room))))))

(ert-deftest agent-workspace-telegram-crew-modes/only-your-press ()
  "A stranger's presses, on Mode and on its confirmation: nothing."
  (agent-workspace-telegram-test-crew-modes
    (let ((card (agent-workspace-telegram-test-crew-modes--card)))
      (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode" :from agent-workspace-telegram-test-stranger)
      (agent-workspace-telegram-test-crew-modes--soon (assoc "🔐 Mode" (agent-workspace-telegram-test-crew-modes--buttons card)))
      (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
      (agent-workspace-telegram-test-crew-modes--press card "Yolo")
      (agent-workspace-telegram-test-crew-modes--press card "Set ada to Yolo" :from agent-workspace-telegram-test-stranger)
      (should-not (agent-workspace-telegram-test-crew-modes--asked)))))

(ert-deftest agent-workspace-telegram-crew-modes/after-emacs-restarts ()
  "The modes shown, then Emacs restarted (nothing kept in it): pressed, one is
confirmed, then set."
  (agent-workspace-telegram-test-crew-modes
    (let ((card (agent-workspace-telegram-test-crew-modes--listed))
          (forget (lambda ()
                    (clrhash agent-workspace-telegram-crew-modes--asking)
                    (clrhash agent-workspace-telegram-bot--handles))))
      (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
      (funcall forget)
      (agent-workspace-telegram-test-crew-modes--press card "Yolo")
      (funcall forget)
      (agent-workspace-telegram-test-crew-modes--press card "Set ada to Yolo")
      (funcall agent-workspace-telegram-test-crew-modes--answer nil)
      (agent-workspace-telegram-test-crew-modes--soon (string-search "mode: Yolo" (agent-workspace-telegram-test-crew-modes--shown card :text))))))

(ert-deftest agent-workspace-telegram-crew-modes/in-an-event-s-turn ()
  "ada in a mode for an event's turn only: her card says so, and that mode
chosen is confirmed and set, to stay."
  (agent-workspace-telegram-test-crew-modes
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :event t)
    (let ((card (agent-workspace-telegram-test-crew-modes--card)))
      (should (string-search "mode: Auto (for this event)" (agent-workspace-telegram-test-crew-modes--shown card :text)))
      (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
      (agent-workspace-telegram-test-crew-modes--press card "✓ Auto")
      (agent-workspace-telegram-test-crew-modes--press card "Set ada to Auto")
      (should (equal (agent-workspace-telegram-test-crew-modes--asked) '(("ada" "auto")))))))

(ert-deftest agent-workspace-telegram-crew-modes/a-session-slow-to-answer ()
  "Its session not answering in time: the popup says so; its refusal, late, is
said in the topic, never lost."
  (let ((agent-workspace-telegram-bot--popup-wait 0.3))
    (agent-workspace-telegram-test-crew-modes
      (let ((card (agent-workspace-telegram-test-crew-modes--card)))
        (agent-workspace-telegram-test-crew-modes--press card "🔐 Mode")
        (agent-workspace-telegram-test-crew-modes--press card "Yolo")
        (agent-workspace-telegram-test-crew-modes--press card "Set ada to Yolo")
        (agent-workspace-telegram-test-crew-modes--soon
         (string-prefix-p "ada hasn't answered yet" (or (car (agent-workspace-telegram-test-crew-modes--popups)) "")))
        (let ((popups (length (agent-workspace-telegram-test-crew-modes--popups))))
          (funcall agent-workspace-telegram-test-crew-modes--answer "no")
          (agent-workspace-telegram-test-wait
           (lambda () (seq-some (lambda (params) (equal (plist-get params :text) "ada's mode not changed: no."))
                                (agent-workspace-telegram-test-bot-sent-to
                                 agent-workspace-telegram-test-crew-modes--group (plist-get card :thread))))
           "its refusal said")
          (should (= (length (agent-workspace-telegram-test-crew-modes--popups)) popups)))))))

(provide 'agent-workspace-telegram-crew-modes-tests)

;;; agent-workspace-telegram-crew-modes-tests.el ends here
