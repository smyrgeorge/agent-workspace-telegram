;;; agent-workspace-telegram-crew-commands-tests.el --- Tests for Agent workspace Telegram: crew-commands  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-commands.el, on the stand-in Telegram and crew
;; (the test helper), its group linked, each agent's card sent by
;; /status in its topic: a card's buttons (Sleep, Wake, Loop on and off,
;; Reset, Stop), after Emacs restarted too; Sleep and Reset at once at
;; rest, asked first while it works, waits or asks; Wake at its role's
;; max, said; each said, and in the room from Telegram, the card left as
;; it was (/status again for the latest). The commands in an agent's topic
;; (/status its card, /sleep, /wake, /wakeup, /loop on|off, /loop, /reset,
;; /stop), in General with a name or without, in your chat with the bot;
;; one for an agent gone, or not in the crew.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-commands--group (plist-get agent-workspace-telegram-test-group :id))

(defmacro agent-workspace-telegram-test-crew-commands (&rest body)
  "BODY with the stand-in crew, its group linked, each agent's card sent
by /status in its topic; you here."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil))
       (agent-workspace-telegram-test-presence-set 'here)
       (agent-workspace-telegram-test-crew-link)
       (dolist (name '("ada" "ken"))
         (agent-workspace-telegram-test-bot-message "/status" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-thread name)))
       (agent-workspace-telegram-test-wait (lambda () (and (agent-workspace-telegram-test-crew-commands--card "ada") (agent-workspace-telegram-test-crew-commands--card "ken")))
                            "the cards sent")
       ,@body)))

(defun agent-workspace-telegram-test-crew-commands--cards (name)
  "The cards sent to agent NAME's topic (their sendMessage's params),
oldest first."
  (seq-filter (lambda (params)
                (string-prefix-p "card:" (or (plist-get (caar (plist-get (plist-get params :reply_markup) :inline_keyboard))
                                                        :callback_data)
                                             "")))
              (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-commands--group (agent-workspace-telegram-test-crew-thread name))))

(defun agent-workspace-telegram-test-crew-commands--card (name)
  "Agent NAME's first card's message id."
  (plist-get (car (agent-workspace-telegram-test-crew-commands--cards name)) :message_id))

(defun agent-workspace-telegram-test-crew-commands--press (name action &optional message)
  "Press ACTION's button (card:ACTION:NAME) on agent NAME's card (or
MESSAGE, a copy of it), in its topic."
  (agent-workspace-telegram-test-bot-press (format "card:%s:%s" action name) (or message (agent-workspace-telegram-test-crew-commands--card name))
                            :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-thread name))
  (agent-workspace-telegram-test-settle 0.1))

(defun agent-workspace-telegram-test-crew-commands--write (text &rest args)
  "TEXT from you in the crew's group (ARGS:
`agent-workspace-telegram-test-bot-message''s), then a moment."
  (apply #'agent-workspace-telegram-test-bot-message text :chat agent-workspace-telegram-test-group args)
  (agent-workspace-telegram-test-settle 0.1))

(defun agent-workspace-telegram-test-crew-commands--said (&optional name)
  "What the bot said in agent NAME's topic (nil: the group's General...
and anywhere in it), oldest first."
  (mapcar (lambda (params) (plist-get params :text))
          (seq-filter (lambda (params) (or name (not (plist-get params :message_thread_id))))
                      (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-commands--group
                                                  (and name (agent-workspace-telegram-test-crew-thread name))))))

(defun agent-workspace-telegram-test-crew-commands--wait-said (name text)
  "Wait until the bot said TEXT (a regexp) in agent NAME's topic (nil:
General)."
  (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (said) (string-match-p text said)) (agent-workspace-telegram-test-crew-commands--said name)))
                       text))

(defun agent-workspace-telegram-test-crew-commands--answer (name regexp label)
  "Press LABEL on the last message in agent NAME's topic (nil: General)
matching REGEXP."
  (let* ((params (car (last (seq-filter (lambda (params) (string-match-p regexp (plist-get params :text)))
                                        (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-commands--group
                                                                    (and name (agent-workspace-telegram-test-crew-thread name)))))))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (should button)
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-settle 0.1)))

(defun agent-workspace-telegram-test-crew-commands--settled (text)
  "Non-nil if a message was edited to end with ✓ TEXT."
  (seq-some (lambda (params) (string-suffix-p (concat "✓ " text) (plist-get params :text)))
            (agent-workspace-telegram-test-bot-calls-of "editMessageText")))

(defun agent-workspace-telegram-test-crew-commands--done (what name)
  "Non-nil if the crew was asked WHAT (sleep, wake, restart...) for NAME."
  (seq-some (lambda (done) (and (eq (car done) what) (equal (cadr done) name))) agent-workspace-telegram-test-crew-done))

(defun agent-workspace-telegram-test-crew-commands--room (name)
  "What the room was told was done to NAME from Telegram, oldest first."
  (mapcar (lambda (done) (plist-get (cdr done) :text))
          (reverse (seq-filter (lambda (done) (and (eq (car done) 'room) (eq (plist-get (cdr done) :kind) 'you)
                                                   (equal (plist-get (cdr done) :to) name)))
                               agent-workspace-telegram-test-crew-done))))

(defun agent-workspace-telegram-test-crew-commands--card-edits (name)
  "The edits of agent NAME's first card (their params)."
  (let ((id (agent-workspace-telegram-test-crew-commands--card name)))
    (seq-filter (lambda (params) (equal (plist-get params :message_id) id))
                (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))

;; ====== THE BUTTONS ======

(ert-deftest agent-workspace-telegram-crew-commands/sleep-at-rest-at-once-then-wake ()
  "Sleep on ada at the desk: asleep at once, said in its topic, the room
told from Telegram, its card left as it was; Wake: woken, said."
  (agent-workspace-telegram-test-crew-commands
    (agent-workspace-telegram-test-crew-commands--press "ada" "sleep")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is asleep now\\.\\'")
    (should (agent-workspace-telegram-test-crew-commands--done 'sleep "ada"))
    (should (equal (agent-workspace-telegram-test-crew-commands--room "ada") '("put to sleep  (from Telegram)")))
    (agent-workspace-telegram-test-settle 0.2)
    (should-not (agent-workspace-telegram-test-crew-commands--card-edits "ada"))
    (agent-workspace-telegram-test-crew-commands--press "ada" "wake")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is waking up\\.\\'")
    (should (agent-workspace-telegram-test-crew-commands--done 'wake "ada"))
    (should (member "woken  (from Telegram)" (agent-workspace-telegram-test-crew-commands--room "ada")))
    ;; Awake: said, nothing done.
    (agent-workspace-telegram-test-crew-commands--press "ada" "wake")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is awake already\\.\\'")
    (should (= (seq-count (lambda (done) (eq (car done) 'wake)) agent-workspace-telegram-test-crew-done) 1))))

(ert-deftest agent-workspace-telegram-crew-commands/sleep-while-working-asked-first ()
  "Sleep on ada working, waiting or asking: asked first in its topic,
nothing done; Cancel: not; Sleep: asleep, its turn cut, said under it."
  (agent-workspace-telegram-test-crew-commands
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'working)
    (agent-workspace-telegram-test-crew-commands--press "ada" "sleep")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is working: put it to sleep anyway\\? Its turn is cut")
    (should-not (agent-workspace-telegram-test-crew-commands--done 'sleep "ada"))
    (agent-workspace-telegram-test-crew-commands--answer "ada" "\\`ada is working: put it to sleep" "Cancel")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-commands--settled "Not put to sleep")) "cancelled")
    (should-not (agent-workspace-telegram-test-crew-commands--done 'sleep "ada"))
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'waiting)
    (agent-workspace-telegram-test-crew-commands--press "ada" "sleep")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is waiting on its background work: put it to sleep anyway\\?")
    (agent-workspace-telegram-test-crew-commands--answer "ada" "\\`ada is waiting on its background work" "Sleep")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-commands--settled "ada is asleep now (its turn cut)")) "slept")
    (should (agent-workspace-telegram-test-crew-commands--done 'sleep "ada"))
    (plist-put (agent-workspace-telegram-test-crew-agent "ken") :state 'hand)
    (agent-workspace-telegram-test-crew-commands--press "ken" "sleep")
    (agent-workspace-telegram-test-crew-commands--wait-said "ken" "\\`ken is asking you something: put it to sleep anyway\\?")))

(ert-deftest agent-workspace-telegram-crew-commands/wake-at-its-role-s-max-said ()
  "Wake with ada's role at its max: said why, nothing done."
  (agent-workspace-telegram-test-crew-commands
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'asleep)
    (setq agent-workspace-telegram-test-crew-full '("builder"))
    (agent-workspace-telegram-test-crew-commands--press "ada" "wake")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`Not woken: 1 builder runs already, as many as the role allows\\.\\'")
    (should-not (agent-workspace-telegram-test-crew-commands--done 'wake "ada"))
    (should-not (agent-workspace-telegram-test-crew-commands--room "ada"))))

(ert-deftest agent-workspace-telegram-crew-commands/loop-on-off ()
  "Loop on, for a worker: it loops, said, the room told; Loop off: no
longer; an agent with a role of its own: said, nothing changed."
  (agent-workspace-telegram-test-crew-commands
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :worker t)
    (agent-workspace-telegram-test-crew-commands--press "ada" "loop-on")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada loops now: once free, it takes the next ready issue, of any role\\.\\'")
    (should (plist-get (agent-workspace-telegram-test-crew-agent "ada") :loop))
    (should (equal (agent-workspace-telegram-test-crew-commands--room "ada") '("loop on  (from Telegram)")))
    (agent-workspace-telegram-test-crew-commands--press "ada" "loop-off")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada no longer loops\\.\\'")
    (should-not (plist-get (agent-workspace-telegram-test-crew-agent "ada") :loop))
    (agent-workspace-telegram-test-crew-commands--press "ken" "loop-on")
    (agent-workspace-telegram-test-crew-commands--wait-said "ken" "\\`Not looping: ken has a role of its own, reviewer, so it gets only what you give it")
    (should-not (plist-get (agent-workspace-telegram-test-crew-agent "ken") :loop))))

(ert-deftest agent-workspace-telegram-crew-commands/reset-at-rest-at-once-working-asked ()
  "Reset on ada at the desk: started again at once, said; working: asked
first, Reset: started again, its turn cut; Cancel: nothing."
  (agent-workspace-telegram-test-crew-commands
    (agent-workspace-telegram-test-crew-commands--press "ada" "reset")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada started again, fresh\\.\\'")
    (should (agent-workspace-telegram-test-crew-commands--done 'restart "ada"))
    (should (equal (agent-workspace-telegram-test-crew-commands--room "ada") '("reset: started again, fresh  (from Telegram)")))
    (setq agent-workspace-telegram-test-crew-done nil)
    (plist-put (agent-workspace-telegram-test-crew-agent "ken") :state 'working)
    (agent-workspace-telegram-test-crew-commands--press "ken" "reset")
    (agent-workspace-telegram-test-crew-commands--wait-said "ken" "\\`ken is working: reset it anyway\\? Its turn is cut, its conversation lost")
    (should-not (agent-workspace-telegram-test-crew-commands--done 'restart "ken"))
    (agent-workspace-telegram-test-crew-commands--answer "ken" "\\`ken is working: reset" "Cancel")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-commands--settled "Not reset")) "cancelled")
    (should-not (agent-workspace-telegram-test-crew-commands--done 'restart "ken"))
    (agent-workspace-telegram-test-crew-commands--press "ken" "reset")
    (agent-workspace-telegram-test-crew-commands--answer "ken" "\\`ken is working: reset" "Reset")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-commands--settled "ken started again, fresh (its turn cut)")) "reset")
    (should (agent-workspace-telegram-test-crew-commands--done 'restart "ken"))))

(ert-deftest agent-workspace-telegram-crew-commands/reset-waking-up-always-answered ()
  "Reset on ada waking up: started again at once, said.  Its start failing, cut
by a quit or by any error, or tried again by itself: said too."
  (agent-workspace-telegram-test-crew-commands
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada")))
      (plist-put ada :state 'waking)
      (agent-workspace-telegram-test-crew-commands--press "ada" "reset")
      (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada started again, fresh\\.\\'")
      (should (agent-workspace-telegram-test-crew-commands--done 'restart "ada"))
      (pcase-dolist (`(,restart . ,said)
                     (list (cons (lambda (agent) (plist-put agent :state 'stuck) (plist-put agent :error "its session: no") nil)
                                 "\\`ada didn't start again: its session: no")
                           ;; Cut, or hung and cut: waking up still, tried again.
                           (cons (lambda (_agent) (signal 'quit nil)) "\\`ada is starting again, fresh\\.\\'")
                           (cons (lambda (_agent) nil) "\\`ada is starting again, fresh\\.\\'")
                           (cons (lambda (agent) (plist-put agent :state 'desk) (signal 'quit nil)) "\\`Not reset: Quit")
                           (cons (lambda (_agent) (error "Broken")) "\\`Not reset: Broken")))
        (plist-put ada :state 'waking)
        (cl-letf (((symbol-function 'agent-workspace-restart) restart))
          (agent-workspace-telegram-test-crew-commands--press "ada" "reset")
          (agent-workspace-telegram-test-crew-commands--wait-said "ada" said)))
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")) 6)))))

(ert-deftest agent-workspace-telegram-crew-commands/stop-while-it-works ()
  "Stop on ada working: its turn interrupted, said, the room told; not
working: said, nothing done."
  (agent-workspace-telegram-test-crew-commands
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'working)
    (agent-workspace-telegram-test-crew-commands--press "ada" "stop")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`Stopped ada's turn: its context is kept\\.\\'")
    (should (agent-workspace-telegram-test-crew-commands--done 'interrupt "ada"))
    (should (equal (agent-workspace-telegram-test-crew-commands--room "ada") '("turn stopped  (from Telegram)")))
    (agent-workspace-telegram-test-crew-commands--press "ken" "stop")
    (agent-workspace-telegram-test-crew-commands--wait-said "ken" "\\`ken isn't working: nothing to stop\\.\\'")
    (should-not (agent-workspace-telegram-test-crew-commands--done 'interrupt "ken"))))

(ert-deftest agent-workspace-telegram-crew-commands/buttons-work-after-emacs-restarted ()
  "A card's buttons need nothing kept in Emacs: after a restart (the
bot's messages forgotten), Sleep still puts its agent to sleep. One for
an agent gone, or its crew closed: said."
  (agent-workspace-telegram-test-crew-commands
    (clrhash agent-workspace-telegram-bot--handles)
    (clrhash agent-workspace-telegram-bot--by-message)
    (agent-workspace-telegram-test-crew-commands--press "ada" "sleep")
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is asleep now\\.\\'")
    (should (agent-workspace-telegram-test-crew-commands--done 'sleep "ada"))
    (should (member (car (last (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")))
                    (list (list :callback_query_id (format "cb%d" agent-workspace-telegram-test-bot--update-id)))))
    (let ((ken-thread (agent-workspace-telegram-test-crew-thread "ken"))
          (ken-card (agent-workspace-telegram-test-crew-commands--card "ken")))
      (setq agent-workspace-telegram-test-crew-agents (list (agent-workspace-telegram-test-crew-agent "ada")))
      (agent-workspace-telegram-test-bot-press "card:reset:ken" ken-card :chat agent-workspace-telegram-test-group :thread ken-thread)
      (agent-workspace-telegram-test-wait (lambda () (member "ken is no longer in crew · proj."
                                              (mapcar (lambda (p) (plist-get p :text))
                                                      (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-commands--group ken-thread))))
                           "gone said"))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (agent-workspace-telegram-test-crew-commands--press "ada" "wake")
      (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`crew · proj isn't open in Emacs"))))

;; ====== THE COMMANDS ======

(ert-deftest agent-workspace-telegram-crew-commands/in-its-topic-no-name-needed ()
  "In ada's topic: /sleep, /wake, /wakeup, /loop on, /loop off, /reset,
/stop act on ada, as its buttons do."
  (agent-workspace-telegram-test-crew-commands
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :worker t)
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
      (agent-workspace-telegram-test-crew-commands--write "/sleep@stand_in_emacs_bot" :thread thread)
      (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is asleep now\\.\\'")
      (agent-workspace-telegram-test-crew-commands--write "/wakeup" :thread thread)
      (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is waking up\\.\\'")
      (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'desk)
      (agent-workspace-telegram-test-crew-commands--write "/loop on" :thread thread)
      (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada loops now")
      (agent-workspace-telegram-test-crew-commands--write "/loop off" :thread thread)
      (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada no longer loops\\.\\'")
      (agent-workspace-telegram-test-crew-commands--write "/reset" :thread thread)
      (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada started again, fresh\\.\\'")
      (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'working)
      (agent-workspace-telegram-test-crew-commands--write "/stop" :thread thread)
      (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`Stopped ada's turn")
      (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'asleep)
      (agent-workspace-telegram-test-crew-commands--write "/wake" :thread thread)
      (agent-workspace-telegram-test-wait (lambda () (= (seq-count (lambda (done) (eq (car done) 'wake)) agent-workspace-telegram-test-crew-done) 2))
                           "woken again")
      (dolist (what '(sleep restart interrupt))
        (should (agent-workspace-telegram-test-crew-commands--done what "ada")))
      (should-not (seq-some (lambda (done) (equal (cadr done) "ken")) agent-workspace-telegram-test-crew-done)))))

(ert-deftest agent-workspace-telegram-crew-commands/loop-alone-says-with-its-button ()
  "/loop alone in ada's topic: whether it's on, with the button turning it
the other way; pressed, turned, said under it.  Of an agent with a role of
its own: that it has none, no button."
  (agent-workspace-telegram-test-crew-commands
    (agent-workspace-telegram-test-crew-commands--write "/loop" :thread (agent-workspace-telegram-test-crew-thread "ken"))
    (agent-workspace-telegram-test-crew-commands--wait-said
     "ken" "\\`ken has a role of its own, reviewer: it gets only what you give it, and has no loop\\.\\'")
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :worker t)
    (agent-workspace-telegram-test-crew-commands--write "/loop" :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada's loop is off\\.\\'")
    (agent-workspace-telegram-test-crew-commands--answer "ada" "\\`ada's loop is off" "🔁 Loop on")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-commands--settled "ada loops now: once free, it takes the next ready issue, of any role"))
                         "turned on")
    (should (plist-get (agent-workspace-telegram-test-crew-agent "ada") :loop))
    (agent-workspace-telegram-test-crew-commands--write "/loop" :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada's loop is on\\.\\'")
    (agent-workspace-telegram-test-crew-commands--answer "ada" "\\`ada's loop is on" "⏸ Loop off")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-commands--settled "ada no longer loops")) "turned off")))

(ert-deftest agent-workspace-telegram-crew-commands/status-in-its-topic-its-card ()
  "/status in ada's topic: its card as it is now, a new message there,
its buttons with it (they work); nothing pinned. In General, the board."
  (agent-workspace-telegram-test-crew-commands
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
      (plist-put (agent-workspace-telegram-test-crew-agent "ada") :issue "proj-7")
      (agent-workspace-telegram-test-crew-commands--write "/status" :thread thread)
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-crew-commands--cards "ada")) 2)) "a new card")
      (let ((copy (cadr (agent-workspace-telegram-test-crew-commands--cards "ada"))))
        (should-not (equal (plist-get copy :message_id) (agent-workspace-telegram-test-crew-commands--card "ada")))
        (should (string-match-p "\\`🪑 at the desk · just now\n📋 proj-7\n" (plist-get copy :text)))
        (should (equal (plist-get (caar (plist-get (plist-get copy :reply_markup) :inline_keyboard)) :callback_data)
                       "card:sleep:ada"))
        (agent-workspace-telegram-test-crew-commands--press "ada" "sleep" (plist-get copy :message_id))
        (agent-workspace-telegram-test-crew-commands--wait-said "ada" "\\`ada is asleep now\\.\\'"))
      (should-not (agent-workspace-telegram-test-bot-calls-of "pinChatMessage"))
      (agent-workspace-telegram-test-crew-commands--write "/status")
      (agent-workspace-telegram-test-crew-commands--wait-said nil "\\`<b>crew · proj</b> · updated "))))

(ert-deftest agent-workspace-telegram-crew-commands/in-general-with-a-name-or-said-where ()
  "In General: /sleep ken acts on ken; /reset #ada on ada; without a name,
said where; an agent not in the crew, said; /status ken, its card."
  (agent-workspace-telegram-test-crew-commands
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :worker t)
    (agent-workspace-telegram-test-crew-commands--write "/sleep ken")
    (agent-workspace-telegram-test-crew-commands--wait-said nil "\\`ken is asleep now\\.\\'")
    (should (agent-workspace-telegram-test-crew-commands--done 'sleep "ken"))
    (agent-workspace-telegram-test-crew-commands--write "/reset #ada")
    (agent-workspace-telegram-test-crew-commands--wait-said nil "\\`ada started again, fresh\\.\\'")
    (agent-workspace-telegram-test-crew-commands--write "/loop ada on")
    (agent-workspace-telegram-test-crew-commands--wait-said nil "\\`ada loops now")
    (agent-workspace-telegram-test-crew-commands--write "/sleep")
    (agent-workspace-telegram-test-crew-commands--wait-said nil "\\`Say which: send it in the agent's topic, or add its name (/sleep ada)\\.\\'")
    (agent-workspace-telegram-test-crew-commands--write "/stop nobody")
    (agent-workspace-telegram-test-crew-commands--wait-said nil "\\`No agent nobody in crew · proj\\.\\'")
    (agent-workspace-telegram-test-crew-commands--write "/status ken")
    (agent-workspace-telegram-test-crew-commands--wait-said nil "\\`🌙 asleep · ")))

(ert-deftest agent-workspace-telegram-crew-commands/gone-not-linked-private ()
  "In a gone agent's topic: said; in your chat with the bot: where to send
it; nothing done."
  (agent-workspace-telegram-test-crew-commands
    (let ((ada-thread (agent-workspace-telegram-test-crew-thread "ada")))
      (setq agent-workspace-telegram-test-crew-agents (list (agent-workspace-telegram-test-crew-agent "ken")))
      (agent-workspace-telegram-test-crew-commands--write "/stop" :thread ada-thread)
      (agent-workspace-telegram-test-wait (lambda () (member "ada is no longer in crew · proj."
                                              (mapcar (lambda (p) (plist-get p :text))
                                                      (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-commands--group ada-thread))))
                           "gone said"))
    (agent-workspace-telegram-test-bot-message "/sleep")
    (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (equal "Send /sleep in an agent's topic, in its crew's group."
                                                                      (plist-get params :text)))
                                              (agent-workspace-telegram-test-bot-sent-to 4242)))
                         "where said")
    (should-not (seq-some (lambda (done) (memq (car done) '(sleep restart interrupt wake loop))) agent-workspace-telegram-test-crew-done))))

;;; agent-workspace-telegram-crew-commands-tests.el ends here
