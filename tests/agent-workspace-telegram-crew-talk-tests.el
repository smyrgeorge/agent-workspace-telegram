;;; agent-workspace-telegram-crew-talk-tests.el --- Tests for Agent workspace Telegram: crew-talk  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-talk.el, on the stand-in Telegram and crew
;; (the test helper), its group linked: a new topic's first line;
;; your text in an agent's topic to it, marked [Telegram] (the room told,
;; from Telegram, unmarked; a 👀; queued while it works; asleep, said),
;; whatever your presence; in General
;; #name, #role, #all, else how; a reply to an agent's message; an agent
;; gone, the crew not open, not text, a topic no agent's: said; a command
;; no one knows: the bot's own answer. An agent asking in its session:
;; your words in its topic, or a reply to its hand, its answer, not a
;; prompt; one they can't answer, or a hand since changed: said, nothing
;; sent; a question on its canvas: a prompt still. Your prompt, queued and
;; sent with one typed in Emacs: its turn yours from Telegram still. An
;; agent's answers: away, each turn's in its topic, yours from Telegram
;; whatever your presence; a turn not yours from Telegram in short, its
;; first paragraph and a More button sending the rest (cut at a sentence's
;; end, a code block whole); yours from Telegram, and the turns it carries
;; on with, in full; the option off, all in full; a backlog together, each
;; cut on its own.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-talk--group (plist-get agent-workspace-telegram-test-group :id))

(defmacro agent-workspace-telegram-test-crew-talk (&rest body)
  "BODY with the stand-in crew, its group linked, you here."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil))
       (agent-workspace-telegram-test-presence-set 'here)
       (agent-workspace-telegram-test-crew-link)
       ,@body)))

(defun agent-workspace-telegram-test-crew-talk--write (text &rest args)
  "TEXT from you in the crew's group (ARGS:
`agent-workspace-telegram-test-bot-message''s), then a moment."
  (apply #'agent-workspace-telegram-test-bot-message text :chat agent-workspace-telegram-test-group args)
  (agent-workspace-telegram-test-settle 0.1))

(defun agent-workspace-telegram-test-crew-talk--said (&optional thread)
  "What the bot said in the group (in THREAD if given), oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-talk--group thread)))

(defun agent-workspace-telegram-test-crew-talk--sent ()
  "What went to the crew's agents: (NAME TEXT), oldest first."
  (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
          (reverse (seq-filter (lambda (done) (eq (car done) 'send)) agent-workspace-telegram-test-crew-done))))

(ert-deftest agent-workspace-telegram-crew-talk/a-new-topic-says-what-it-s-for ()
  (agent-workspace-telegram-test-crew-talk
    (agent-workspace-telegram-test-wait (lambda () (member "Write here to talk to ada (builder)."
                                            (agent-workspace-telegram-test-crew-talk--said (agent-workspace-telegram-test-crew-thread "ada"))))
                         "ada's first line")
    (should (member "Write here to talk to ken (reviewer)." (agent-workspace-telegram-test-crew-talk--said (agent-workspace-telegram-test-crew-thread "ken"))))))

(ert-deftest agent-workspace-telegram-crew-talk/in-its-topic-to-the-agent ()
  "Your text in ada's topic: ada's prompt, submitted, starting with
[Telegram]; the room says it's yours from Telegram, unmarked, and so are
those told it went; a 👀 on it; you at Emacs, all the same."
  (agent-workspace-telegram-test-crew-talk
    (let (sent-told)
      (add-hook 'agent-workspace-telegram-crew-sent-functions (lambda (agent text) (push (list (plist-get agent :name) text) sent-told)))
      (unwind-protect
          (agent-workspace-telegram-test-crew-talk--write "fix the parser test" :thread (agent-workspace-telegram-test-crew-thread "ada"))
        (setq agent-workspace-telegram-crew-sent-functions nil))
      (should (equal (agent-workspace-telegram-test-crew-talk--sent) '(("ada" "[Telegram] fix the parser test"))))
      (should (member '(send "ada" "[Telegram] fix the parser test" :submit t) agent-workspace-telegram-test-crew-done))
      (should (member '(room :kind you :to "ada" :text "fix the parser test  (from Telegram)") agent-workspace-telegram-test-crew-done))
      (should (equal sent-told '(("ada" "fix the parser test")))))
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "setMessageReaction")) "a reaction")
    (let ((reaction (car (agent-workspace-telegram-test-bot-calls-of "setMessageReaction"))))
      (should (equal (plist-get reaction :chat_id) agent-workspace-telegram-test-crew-talk--group))
      (should (equal (plist-get (car (plist-get reaction :reaction)) :emoji) "👀")))))

(ert-deftest agent-workspace-telegram-crew-talk/queued-or-asleep ()
  "Working: queued, the room says so; asleep: not sent, said in its topic."
  (agent-workspace-telegram-test-crew-talk
    (plist-put (agent-workspace-telegram-test-crew-agent "ada") :state 'working)
    (agent-workspace-telegram-test-crew-talk--write "and the docs" :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (should (member '(room :kind you :to "ada" :text "and the docs  (from Telegram; queued for ada: busy)")
                    agent-workspace-telegram-test-crew-done))
    (plist-put (agent-workspace-telegram-test-crew-agent "ken") :state 'asleep)
    (agent-workspace-telegram-test-crew-talk--write "review it" :thread (agent-workspace-telegram-test-crew-thread "ken"))
    (agent-workspace-telegram-test-wait (lambda () (member "Not sent: ken is asleep." (agent-workspace-telegram-test-crew-talk--said (agent-workspace-telegram-test-crew-thread "ken"))))
                         "said in ken's topic")
    (should (= (length (agent-workspace-telegram-test-bot-calls-of "setMessageReaction")) 1))))

(ert-deftest agent-workspace-telegram-crew-talk/to-one-waking-up ()
  "Kept until its session is there: a 👀, nothing refused; sent it then, the
turn it starts answers you.  Its session never there: said, once, as a reply to
your message, in its topic."
  (agent-workspace-telegram-test-crew-talk
    (let* ((ada (agent-workspace-telegram-test-crew-agent "ada"))
           (thread (agent-workspace-telegram-test-crew-thread "ada"))
           (expected nil))
      (plist-put ada :state 'waking)
      (cl-letf (((symbol-function 'agent-workspace-telegram-crew-talk--expect)
                 (lambda (agent text &optional _) (push (list (plist-get agent :name) text) expected))))
        (agent-workspace-telegram-test-crew-talk--write "now?" :thread thread)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "setMessageReaction")) "a reaction")
        (should-not (agent-workspace-telegram-test-crew-talk--sent))
        (setq expected nil)
        (agent-workspace-telegram-test-crew-up ada)
        (should (equal expected '(("ada" "[Telegram] now?")))))
      (should (equal (agent-workspace-telegram-test-crew-talk--sent) '(("ada" "[Telegram] now?"))))
      (should-not (seq-some (lambda (text) (string-prefix-p "Not sent" text))
                            (agent-workspace-telegram-test-crew-talk--said thread)))
      (plist-put ada :state 'waking)
      (agent-workspace-telegram-test-crew-talk--write "now?" :thread thread)
      (agent-workspace-telegram-test-crew-up ada "ada is stuck (its session: no luck)")
      (should (= (length (agent-workspace-telegram-test-crew-talk--sent)) 1))
      (let ((said "Not sent: ada is stuck (its session: no luck). Your message was \"now?\"."))
        (agent-workspace-telegram-test-wait
         (lambda () (member said (agent-workspace-telegram-test-crew-talk--said thread))) "said it wasn't sent")
        (should (plist-get (seq-find (lambda (params) (equal (plist-get params :text) said))
                                     (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-talk--group thread))
                           :reply_parameters))))))

(ert-deftest agent-workspace-telegram-crew-talk/in-general-the-room-s-rules ()
  "#name, #role, #all, marked [Telegram], a command for the agent as it
is; without #, how; someone not there, said."
  (agent-workspace-telegram-test-crew-talk
    (agent-workspace-telegram-test-crew-talk--write "#ken have a look")
    (agent-workspace-telegram-test-crew-talk--write "#builder build it")
    (agent-workspace-telegram-test-crew-talk--write "#all stand up")
    (should (equal (agent-workspace-telegram-test-crew-talk--sent)
                   '(("ken" "[Telegram] have a look") ("ada" "[Telegram] build it")
                     ("ada" "[Telegram] stand up") ("ken" "[Telegram] stand up"))))
    (should (member '(room :kind you :to "all" :text "stand up  (from Telegram)") agent-workspace-telegram-test-crew-done))
    (agent-workspace-telegram-test-crew-talk--write "#ken /compact")
    (should (equal (car (last (agent-workspace-telegram-test-crew-talk--sent))) '("ken" "/compact")))
    (agent-workspace-telegram-test-crew-talk--write "hello?")
    (agent-workspace-telegram-test-crew-talk--write "#nobody hi")
    (agent-workspace-telegram-test-wait (lambda () (member "No agent or role nobody." (agent-workspace-telegram-test-crew-talk--said))) "no one said")
    (should (seq-some (lambda (text) (string-prefix-p "To reach an agent, write in its topic" text)) (agent-workspace-telegram-test-crew-talk--said)))
    (should (= (length (agent-workspace-telegram-test-crew-talk--sent)) 5))))

(ert-deftest agent-workspace-telegram-crew-talk/a-reply-to-an-agent-s-message ()
  "A reply in General to a message about ada: to ada."
  (agent-workspace-telegram-test-crew-talk
    (agent-workspace-telegram-bot-send "ada says hi" :chat agent-workspace-telegram-test-crew-talk--group :about (list :agent (agent-workspace-telegram-test-crew-agent "ada")))
    (agent-workspace-telegram-test-wait (lambda () (member "ada says hi" (agent-workspace-telegram-test-crew-talk--said))) "sent")
    (let ((id (plist-get (seq-find (lambda (params) (equal (plist-get params :text) "ada says hi"))
                                   (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-talk--group))
                         :message_id)))
      (agent-workspace-telegram-test-crew-talk--write "hi ada" :reply-to id))
    (should (equal (agent-workspace-telegram-test-crew-talk--sent) '(("ada" "[Telegram] hi ada"))))))

(ert-deftest agent-workspace-telegram-crew-talk/said-when-it-can-t-go ()
  "An agent gone from the crew; not text; a topic that's no agent's; the
crew not open in Emacs: said there, nothing sent. A command no one knows:
the bot's own answer."
  (agent-workspace-telegram-test-crew-talk
    (let ((ada-thread (agent-workspace-telegram-test-crew-thread "ada")))
      (setq agent-workspace-telegram-test-crew-agents (list (agent-workspace-telegram-test-crew-agent "ken")))
      (agent-workspace-telegram-test-crew-talk--write "still there?" :thread ada-thread)
      (agent-workspace-telegram-test-wait (lambda () (member "ada is no longer in crew · proj." (agent-workspace-telegram-test-crew-talk--said ada-thread)))
                           "gone said"))
    (agent-workspace-telegram-test-crew-talk--write nil :thread (agent-workspace-telegram-test-crew-thread "ken") :extra '(:sticker (:file_id "s")))
    (agent-workspace-telegram-test-wait (lambda () (member "Only text, voice notes and files (images, PDFs) reach your agents here." (agent-workspace-telegram-test-crew-talk--said))) "not text said")
    (agent-workspace-telegram-test-crew-talk--write "where am I" :thread 4)
    (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (text) (string-prefix-p "To reach an agent" text)) (agent-workspace-telegram-test-crew-talk--said 4)))
                         "how said")
    (agent-workspace-telegram-test-crew-talk--write "/frobnicate")
    (agent-workspace-telegram-test-wait (lambda () (member "Emacs doesn't know that command." (agent-workspace-telegram-test-crew-talk--said))) "unknown command")
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (agent-workspace-telegram-test-crew-talk--write "anyone?" :thread (agent-workspace-telegram-test-crew-thread "ken"))
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (text) (string-prefix-p "crew · proj isn't open in Emacs" text))
                                                (agent-workspace-telegram-test-crew-talk--said)))
                           "not open said"))
    (should-not (agent-workspace-telegram-test-crew-talk--sent))))

;; ====== YOUR ANSWER ======

(defun agent-workspace-telegram-test-crew-talk--answered ()
  "The questions answered with your words: (NAME TEXT), oldest first."
  (mapcar #'cdr (reverse (seq-filter (lambda (done) (eq (car done) 'answer-text)) agent-workspace-telegram-test-crew-done))))

(defun agent-workspace-telegram-test-crew-talk--yours-in-room ()
  "What the room was told you sent."
  (seq-filter (lambda (done) (and (eq (car done) 'room) (eq (plist-get (cdr done) :kind) 'you))) agent-workspace-telegram-test-crew-done))

(defun agent-workspace-telegram-test-crew-talk--hand-message (chat thread)
  "The bot's message of a raised question in CHAT (THREAD): its params,
waited for."
  (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (string-search " asks: " (plist-get params :text)))
                                            (agent-workspace-telegram-test-bot-sent-to chat thread)))
                       "the question sent"))

(defun agent-workspace-telegram-test-crew-talk--edited (regexp)
  "Wait until the bot edited a message to say something matching REGEXP."
  (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-match-p regexp (plist-get params :text)))
                                            (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
                       regexp))

(ert-deftest agent-workspace-telegram-crew-talk/while-it-asks-your-words-answer-it ()
  "ada asking in its session (you away: its question in its topic): what
you write there is its answer, not a prompt (nothing sent or queued, the
room not told it's a prompt); a 👀; its question's message settled, not
\"answered in Emacs\" (its hand lowered within the answer); the rest of
its turn yours from Telegram."
  (agent-workspace-telegram-test-crew-talk
    (let ((session (agent-workspace-telegram-test-buffer "ada · builder"))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (plist-put (agent-workspace-telegram-test-crew-agent "ada") :buffer session)
      (unwind-protect
          (progn
            (agent-workspace-telegram-test-presence-set 'away)
            (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                                       :kind 'question :options '("Restore" "Rebuild") :takes-text t)
            (agent-workspace-telegram-test-crew-talk--hand-message agent-workspace-telegram-test-crew-talk--group thread)
            (agent-workspace-telegram-test-crew-talk--write "Neither: rebase it first\nthen ask again" :thread thread)
            (should (equal (agent-workspace-telegram-test-crew-talk--answered) '(("ada" "Neither: rebase it first\nthen ask again"))))
            (should-not (agent-workspace-telegram-test-crew-talk--sent))
            (should-not (agent-workspace-telegram-test-crew-talk--yours-in-room))
            (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "setMessageReaction")) "a 👀")
            (agent-workspace-telegram-test-crew-talk--edited "✓ answered: Neither: rebase it first …\\'")
            (should-not (seq-some (lambda (params) (string-search "answered in Emacs" (plist-get params :text)))
                                  (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
            (should (agent-workspace-telegram-crew-from-telegram-p (agent-workspace-telegram-test-crew-agent "ada")))
            ;; Answered: what you write next is a prompt again.
            (agent-workspace-telegram-test-crew-talk--write "and the docs" :thread thread)
            (should (equal (agent-workspace-telegram-test-crew-talk--sent) '(("ada" "[Telegram] and the docs")))))
        (agent-workspace-telegram-test-presence-set 'here)
        (kill-buffer session)))))

(ert-deftest agent-workspace-telegram-crew-talk/a-question-your-words-can-t-answer ()
  "Several questions, or one with no free answer: said, to answer it in
Emacs (or with its buttons); nothing sent, nothing answered, no 👀. You at
Emacs: all the same, its question never sent to Telegram."
  (agent-workspace-telegram-test-crew-talk
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Two things" :kind 'question :options '("Go to it"))
    (agent-workspace-telegram-test-crew-talk--write "the first" :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (agent-workspace-telegram-test-wait (lambda () (member "Not sent: ada asks something your words can't answer from here. Answer it in Emacs."
                                            (agent-workspace-telegram-test-crew-talk--said (agent-workspace-telegram-test-crew-thread "ada"))))
                         "said in ada's topic")
    (agent-workspace-telegram-test-crew-raise "ken" "q-2" "asks: Yes or no?" :kind 'question :options '("Yes" "No"))
    (agent-workspace-telegram-test-crew-talk--write "maybe" :thread (agent-workspace-telegram-test-crew-thread "ken"))
    (agent-workspace-telegram-test-wait (lambda () (member "Not sent: ken asks something your words can't answer from here. Answer it with its buttons, or in Emacs."
                                            (agent-workspace-telegram-test-crew-talk--said (agent-workspace-telegram-test-crew-thread "ken"))))
                         "said in ken's topic")
    (should-not (agent-workspace-telegram-test-crew-talk--sent))
    (should-not (agent-workspace-telegram-test-crew-talk--answered))
    (should-not (agent-workspace-telegram-test-crew-talk--yours-in-room))
    (should-not (agent-workspace-telegram-test-bot-calls-of "setMessageReaction"))))

(ert-deftest agent-workspace-telegram-crew-talk/a-reply-to-its-hand-in-general ()
  "Its topic refused, ada's question in General, labelled: a reply to it
answers it, that hand alone: its hand since changed, said, nothing sent;
answered once it's that hand again."
  (agent-workspace-telegram-test-crew-talk
    (push (cons "createForumTopic" (lambda (_) '(:ok nil :error_code 400 :description "Bad Request: not enough rights to create a topic")))
          agent-workspace-telegram-test-bot-replies)
    (agent-workspace-telegram-groups--unlink "/proj/")
    (agent-workspace-telegram-groups--link "/proj/" agent-workspace-telegram-test-group nil)
    (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "createForumTopic")) 4)) "topics refused")
    (agent-workspace-telegram-test-presence-set 'away)
    (unwind-protect
        (let ((ada (agent-workspace-telegram-test-crew-agent "ada")))
          (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                                     :kind 'question :options '("Restore" "Rebuild") :takes-text t)
          (let ((hand (agent-workspace-telegram-test-crew-talk--hand-message agent-workspace-telegram-test-crew-talk--group nil)))
            (should (string-suffix-p "Or reply to this with your own answer." (plist-get hand :text)))
            (plist-put (plist-get ada :ask) :key "q-2")
            (agent-workspace-telegram-test-crew-talk--write "rebuild it" :reply-to (plist-get hand :message_id))
            (agent-workspace-telegram-test-wait (lambda () (member "Not sent: ada no longer asks that: nothing answered." (agent-workspace-telegram-test-crew-talk--said)))
                                 "a changed hand said")
            (should-not (agent-workspace-telegram-test-crew-talk--answered))
            (plist-put (plist-get ada :ask) :key "q-1")
            (agent-workspace-telegram-test-crew-talk--write "rebuild it" :reply-to (plist-get hand :message_id)))
          (should (equal (agent-workspace-telegram-test-crew-talk--answered) '(("ada" "rebuild it"))))
          (agent-workspace-telegram-test-crew-talk--edited "✓ answered: rebuild it\\'")
          (should-not (agent-workspace-telegram-test-crew-talk--sent)))
      (agent-workspace-telegram-test-presence-set 'here))))

(ert-deftest agent-workspace-telegram-crew-talk/a-question-on-its-canvas-a-prompt-still ()
  "ada's question on its Agent UI canvas: its answer is a prompt, so what
you write goes as one."
  (agent-workspace-telegram-test-crew-talk
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Which one?" :kind 'question :canvas 'ask :takes-text t)
    (agent-workspace-telegram-test-crew-talk--write "the second" :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (should (equal (agent-workspace-telegram-test-crew-talk--sent) '(("ada" "[Telegram] the second"))))
    (should-not (agent-workspace-telegram-test-crew-talk--answered))))

;; ====== AN AGENT TO YOU ======

(defun agent-workspace-telegram-test-crew-talk--turn (session &rest parts)
  "A turn of SESSION's, not from Telegram: PARTS said, a tool call between
each, then its end."
  (agent-workspace-telegram-test-session-fire session 'input-submitted :prompt "next issue")
  (let ((first t))
    (dolist (part parts)
      (unless first (agent-workspace-telegram-test-session-fire session 'tool-call-update))
      (setq first nil)
      (agent-workspace-telegram-test-session-fire session 'agent-message-chunk :text-chunk part)))
  (agent-workspace-telegram-test-session-fire session 'turn-complete :stop-reason "end_turn"))

(defun agent-workspace-telegram-test-crew-talk--wait-said (thread text)
  "Wait until the bot said TEXT in THREAD of the crew's group."
  (agent-workspace-telegram-test-wait (lambda () (member text (agent-workspace-telegram-test-crew-talk--said thread))) text))

(ert-deftest agent-workspace-telegram-crew-talk/away-each-turn-answers-in-its-topic ()
  "Away: a turn of ada's, whoever started it, answers in ada's topic, what
it said after its last tool call, in full; a reply to it goes to ada."
  (agent-workspace-telegram-test-crew-sessions
    (agent-workspace-telegram-test-crew-talk--turn ada-session "Let me look." "Fixed the parser test:\n- the lexer\n- its tests")
    (agent-workspace-telegram-test-crew-talk--wait-said (agent-workspace-telegram-test-crew-thread "ada") "Fixed the parser test:\n- the lexer\n- its tests")
    (should-not (member "Let me look." (agent-workspace-telegram-test-crew-talk--said)))
    (let ((answer (seq-find (lambda (params) (string-prefix-p "Fixed" (plist-get params :text)))
                            (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-talk--group))))
      (agent-workspace-telegram-test-crew-talk--write "thanks, now the docs" :reply-to (plist-get answer :message_id)
                              :thread (agent-workspace-telegram-test-crew-thread "ada")))
    (should (equal (agent-workspace-telegram-test-crew-talk--sent) '(("ada" "[Telegram] thanks, now the docs"))))))

(ert-deftest agent-workspace-telegram-crew-talk/here-only-turns-you-started-from-telegram ()
  "Here: a turn not from Telegram, nothing; one you started from Telegram
answers you there, and its raised hand comes there too."
  (agent-workspace-telegram-test-crew-sessions
    (agent-workspace-telegram-test-presence-set 'here)
    (agent-workspace-telegram-test-crew-talk--turn ada-session "Not for Telegram.")
    (agent-workspace-telegram-test-settle 0.1)
    (should-not (member "Not for Telegram." (agent-workspace-telegram-test-crew-talk--said)))
    ;; Submitted within the send, as agent-shell does.
    (agent-workspace-telegram-test-crew-talk--write "how far are you?" :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (should-not (buffer-local-value 'agent-workspace-telegram-crew--asked ada-session))
    (agent-workspace-telegram-test-crew-raise "ada" "req-1" "wants to run npm test")
    (agent-workspace-telegram-test-crew-talk--wait-said (agent-workspace-telegram-test-crew-thread "ada") "ada (builder) wants to run npm test")
    (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "Halfway.")
    (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "end_turn")
    (agent-workspace-telegram-test-crew-talk--wait-said (agent-workspace-telegram-test-crew-thread "ada") "Halfway.")
    (agent-workspace-telegram-test-crew-talk--turn ada-session "Not this one either.")
    (agent-workspace-telegram-test-settle 0.1)
    (should-not (member "Not this one either." (agent-workspace-telegram-test-crew-talk--said)))))

(ert-deftest agent-workspace-telegram-crew-talk/queued-then-sent-with-one-typed-in-emacs ()
  "Here, ada working: your text from Telegram queued, marked; agent-shell
sends it with a prompt typed in Emacs meanwhile, joined by a blank line:
the turn is yours from Telegram, its answer a reply to your message. The
same text typed in Emacs, unmarked: not yours from Telegram."
  (agent-workspace-telegram-test-crew-sessions
    (agent-workspace-telegram-test-presence-set 'here)
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (plist-put ada :state 'working)
      (let ((yours (plist-get (plist-get (agent-workspace-telegram-test-bot-message "and the docs" :chat agent-workspace-telegram-test-group :thread thread)
                                         :message)
                              :message_id)))
        (agent-workspace-telegram-test-settle 0.1)
        (should (equal (agent-workspace-telegram-test-crew-talk--sent) '(("ada" "[Telegram] and the docs"))))
        (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "and the docs")
        (should-not (agent-workspace-telegram-crew-from-telegram-p ada))
        (should (buffer-local-value 'agent-workspace-telegram-crew--asked ada-session))
        (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "end_turn")
        (agent-workspace-telegram-test-session-fire ada-session 'input-submitted
                                     :prompt "and the tests\n\n[Telegram] and the docs")
        (should (agent-workspace-telegram-crew-from-telegram-p ada))
        (should-not (buffer-local-value 'agent-workspace-telegram-crew--asked ada-session))
        (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "Both done.")
        (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "end_turn")
        (agent-workspace-telegram-test-crew-talk--wait-said thread "Both done.")
        (let ((answer (seq-find (lambda (params) (equal (plist-get params :text) "Both done."))
                                (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-talk--group thread))))
          (should (equal (plist-get (plist-get answer :reply_parameters) :message_id) yours)))))))

(ert-deftest agent-workspace-telegram-crew-talk/stopped-said ()
  (agent-workspace-telegram-test-crew-sessions
    (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
    (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "Started.")
    (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "cancelled")
    (agent-workspace-telegram-test-crew-talk--wait-said (agent-workspace-telegram-test-crew-thread "ada") "Started.\n\nCancelled.")
    (agent-workspace-telegram-test-session-fire ken-session 'input-submitted :prompt "go")
    (agent-workspace-telegram-test-session-fire ken-session 'error :message "rate limited\nretry later")
    (agent-workspace-telegram-test-crew-talk--wait-said (agent-workspace-telegram-test-crew-thread "ken") "Stopped on an error: rate limited")))

(ert-deftest agent-workspace-telegram-crew-talk/away-a-raised-hand-in-its-topic ()
  "Away: ken's hand in ken's topic, its options as buttons; a press
answers it."
  (agent-workspace-telegram-test-crew-sessions
    (agent-workspace-telegram-test-crew-raise "ken" "req-7" "wants to run rm -rf build")
    (agent-workspace-telegram-test-crew-talk--wait-said (agent-workspace-telegram-test-crew-thread "ken") "ken (reviewer) wants to run rm -rf build")
    (let* ((params (seq-find (lambda (params) (plist-get params :reply_markup))
                             (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-talk--group (agent-workspace-telegram-test-crew-thread "ken"))))
           (buttons (car (plist-get (plist-get params :reply_markup) :inline_keyboard))))
      (should (equal (mapcar (lambda (b) (plist-get b :text)) buttons) '("Allow" "Reject")))
      (agent-workspace-telegram-test-bot-press (plist-get (cadr buttons) :callback_data) (plist-get params :message_id)
                                :chat agent-workspace-telegram-test-group)
      (agent-workspace-telegram-test-wait (lambda () (member '(answer "ken" "Reject") agent-workspace-telegram-test-crew-done)) "answered"))))

(ert-deftest agent-workspace-telegram-crew-talk/a-backlog-goes-together ()
  "The bot's queue long: an agent's answers wait, then go as one message."
  (agent-workspace-telegram-test-crew-sessions
    (let ((agent-workspace-telegram-crew-backlog 0))
      (setq agent-workspace-telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (agent-workspace-telegram-test-crew-talk--turn ada-session "First.")
      (agent-workspace-telegram-test-crew-talk--turn ada-session "Second.")
      (agent-workspace-telegram-test-settle 0.2)
      (should-not (member "First." (agent-workspace-telegram-test-crew-talk--said)))
      (setq agent-workspace-telegram-bot--queue nil)
      (agent-workspace-telegram-test-crew-talk--wait-said (agent-workspace-telegram-test-crew-thread "ada") "First.\n\n· · ·\n\nSecond."))))

;; ====== AN ANSWER IN SHORT ======

(defun agent-workspace-telegram-test-crew-talk--message (thread text)
  "The params of the bot's message TEXT in THREAD of the crew's group,
waited for."
  (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :text) text))
                                            (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-talk--group thread)))
                       text))

(defun agent-workspace-telegram-test-crew-talk--buttons (params)
  "The buttons on the bot's message PARAMS: Telegram's, a row after the
other."
  (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun agent-workspace-telegram-test-crew-talk--more (params)
  "Press the More button on the bot's message PARAMS."
  (let ((button (seq-find (lambda (button) (equal (plist-get button :text) "More")) (agent-workspace-telegram-test-crew-talk--buttons params))))
    (should button)
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat agent-workspace-telegram-test-group)))

(defun agent-workspace-telegram-test-crew-talk--state (name state)
  "Agent NAME in STATE, as agent-workspace has it: the change told."
  (let* ((agent (agent-workspace-telegram-test-crew-agent name))
         (old (plist-get agent :state)))
    (plist-put agent :state state)
    (run-hook-with-args 'agent-workspace-state-change-functions agent old state)))

(ert-deftest agent-workspace-telegram-crew-talk/away-a-turn-not-yours-in-short ()
  "Away, a turn not started from Telegram: its first paragraph, a More
button under it (not waiting on you, for /status). More: the rest, a
reply to it in its topic, the button gone; pressed again, nothing more."
  (agent-workspace-telegram-test-crew-sessions
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
      (agent-workspace-telegram-test-crew-talk--turn ada-session "Let me look."
                             "Fixed the parser test: the lexer dropped its last token.\n\nWhat changed:\n- lexer.rs\n- its tests\n\nAll 412 tests pass.")
      (let* ((brief (agent-workspace-telegram-test-crew-talk--message thread "Fixed the parser test: the lexer dropped its last token."))
             (id (plist-get brief :message_id)))
        (should (equal (mapcar (lambda (button) (plist-get button :text)) (agent-workspace-telegram-test-crew-talk--buttons brief)) '("More")))
        (should-not (agent-workspace-telegram-bot-waiting))
        (agent-workspace-telegram-test-crew-talk--more brief)
        (let ((rest (agent-workspace-telegram-test-crew-talk--message thread "What changed:\n- lexer.rs\n- its tests\n\nAll 412 tests pass.")))
          (should (equal (plist-get (plist-get rest :reply_parameters) :message_id) id))
          (should-not (plist-get rest :reply_markup)))
        (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :message_id) id))
                                                  (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")))
                             "its button gone")
        (should-not (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup"))) :reply_markup))
        (agent-workspace-telegram-test-crew-talk--more brief)
        (agent-workspace-telegram-test-bot-handled)
        (agent-workspace-telegram-test-settle 0.1)
        (should (= (length (agent-workspace-telegram-test-crew-talk--said thread)) 3))))))

(ert-deftest agent-workspace-telegram-crew-talk/a-short-answer-as-it-is ()
  "Away: an answer of one paragraph goes as it is, no button."
  (agent-workspace-telegram-test-crew-sessions
    (agent-workspace-telegram-test-crew-talk--turn ada-session "All done: the parser test passes.\n\n")
    (let ((sent (agent-workspace-telegram-test-crew-talk--message (agent-workspace-telegram-test-crew-thread "ada") "All done: the parser test passes.")))
      (should-not (plist-get sent :reply_markup)))))

(ert-deftest agent-workspace-telegram-crew-talk/a-long-first-paragraph-cut-at-a-sentence-end ()
  "Away: a first paragraph over 600 characters, cut after its last
sentence within them; More: the rest of it, then what follows."
  (agent-workspace-telegram-test-crew-sessions
    (let* ((sentences (mapcar (lambda (i) (format "Step %02d of the fix went well." i)) (number-sequence 1 30)))
           (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (should (= agent-workspace-telegram-crew-forward-brief-max 600))
      (agent-workspace-telegram-test-crew-talk--turn ada-session (concat (string-join sentences " ") "\n\nThe end."))
      (let ((brief (agent-workspace-telegram-test-crew-talk--message thread (string-join (seq-take sentences 20) " "))))
        (should (<= (length (plist-get brief :text)) 600))
        (agent-workspace-telegram-test-crew-talk--more brief)
        (agent-workspace-telegram-test-crew-talk--message thread (concat (string-join (nthcdr 20 sentences) " ") "\n\nThe end."))))))

(ert-deftest agent-workspace-telegram-crew-talk/stopped-said-under-the-short-answer ()
  "Away, a turn cancelled: its first paragraph, then that it was
cancelled; More: the rest."
  (agent-workspace-telegram-test-crew-sessions
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
      (agent-workspace-telegram-test-session-fire ada-session 'input-submitted :prompt "go")
      (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "Half the suite ran.\n\n200 passed so far.")
      (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "cancelled")
      (agent-workspace-telegram-test-crew-talk--more (agent-workspace-telegram-test-crew-talk--message thread "Half the suite ran.\n\nCancelled."))
      (agent-workspace-telegram-test-crew-talk--message thread "200 passed so far."))))

(ert-deftest agent-workspace-telegram-crew-talk/yours-from-telegram-in-full ()
  "Away: a turn you started from Telegram answers in full, no button; so
does the turn it carries on with, after its background work."
  (agent-workspace-telegram-test-crew-sessions
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
      (agent-workspace-telegram-test-crew-talk--write "run the whole suite" :thread thread)
      (agent-workspace-telegram-test-crew-talk--state "ada" 'working)
      (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk
                                   :text-chunk "It runs in the background.\n\nI'll pick it up when it finishes.")
      (agent-workspace-telegram-test-crew-talk--state "ada" 'done)
      (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "end_turn")
      (agent-workspace-telegram-test-crew-talk--state "ada" 'waiting)
      (should-not (plist-get (agent-workspace-telegram-test-crew-talk--message thread "It runs in the background.\n\nI'll pick it up when it finishes.")
                             :reply_markup))
      (agent-workspace-telegram-test-crew-talk--state "ada" 'working)
      (agent-workspace-telegram-test-session-fire ada-session 'agent-message-chunk :text-chunk "The suite passed.\n\nAll 412 tests.")
      (should (agent-workspace-telegram-crew-from-telegram-p (agent-workspace-telegram-test-crew-agent "ada")))
      (agent-workspace-telegram-test-session-fire ada-session 'turn-complete :stop-reason "end_turn")
      (should-not (plist-get (agent-workspace-telegram-test-crew-talk--message thread "The suite passed.\n\nAll 412 tests.") :reply_markup)))))

(ert-deftest agent-workspace-telegram-crew-talk/in-short-turned-off ()
  "`agent-workspace-telegram-crew-forward-brief' nil: away, every answer in full."
  (agent-workspace-telegram-test-crew-sessions
    (let ((agent-workspace-telegram-crew-forward-brief nil))
      (agent-workspace-telegram-test-crew-talk--turn ada-session "Fixed it.\n\nThe lexer, and its tests.")
      (should-not (plist-get (agent-workspace-telegram-test-crew-talk--message (agent-workspace-telegram-test-crew-thread "ada") "Fixed it.\n\nThe lexer, and its tests.")
                             :reply_markup)))))

(ert-deftest agent-workspace-telegram-crew-talk/a-backlog-in-short ()
  "The bot's queue long: each answer cut on its own, together in one
message; More: their rests together."
  (agent-workspace-telegram-test-crew-sessions
    (let ((agent-workspace-telegram-crew-backlog 0)
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (setq agent-workspace-telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (agent-workspace-telegram-test-crew-talk--turn ada-session "First.\n\nIts details.")
      (agent-workspace-telegram-test-crew-talk--turn ada-session "Short.")
      (agent-workspace-telegram-test-crew-talk--turn ada-session "Third.\n\nAnd its.")
      (agent-workspace-telegram-test-settle 0.2)
      (setq agent-workspace-telegram-bot--queue nil)
      (agent-workspace-telegram-test-crew-talk--more (agent-workspace-telegram-test-crew-talk--message thread "First.\n\n· · ·\n\nShort.\n\n· · ·\n\nThird."))
      (agent-workspace-telegram-test-crew-talk--message thread "Its details.\n\n· · ·\n\nAnd its."))))

(ert-deftest agent-workspace-telegram-crew-talk/where-an-answer-is-cut ()
  "Its first paragraph: up to a blank line outside a code block, a heading
alone with the paragraph under it. A long one: after a sentence's end, not
a numbered item's; else a line's end, else a space (…); not in a code
block: before it, else after it."
  (should (equal (agent-workspace-telegram-crew-talk--brief "Done.") '("Done.")))
  (should (equal (agent-workspace-telegram-crew-talk--brief "  Done.\n\n  \n") '("Done.")))
  (should (equal (agent-workspace-telegram-crew-talk--brief "## Report\n\nAll passed.\n\nDetails.")
                 '("## Report\n\nAll passed." . "Details.")))
  (should (equal (agent-workspace-telegram-crew-talk--brief "Run:\n```sh\na\n\nb\n```\n\nThen more.")
                 '("Run:\n```sh\na\n\nb\n```" . "Then more.")))
  (let ((agent-workspace-telegram-crew-forward-brief-max 20))
    (should (equal (agent-workspace-telegram-crew-talk--brief "One. Two three four five six.")
                   '("One." . "Two three four five six.")))
    (should (equal (agent-workspace-telegram-crew-talk--brief "aaaa bbbb cccc dddd eeee ffff")
                   '("aaaa bbbb cccc dddd …" . "eeee ffff")))
    (should (equal (agent-workspace-telegram-crew-talk--brief "Run this now:\n```\nmake all\nmake test\n```\n\nRest.")
                   '("Run this now:" . "```\nmake all\nmake test\n```\n\nRest.")))
    (should (equal (agent-workspace-telegram-crew-talk--brief "```\nline one\nline two\n```\nafter it all\n\nRest.")
                   '("```\nline one\nline two\n```" . "after it all\n\nRest.")))
    (should (equal (agent-workspace-telegram-crew-talk--brief "Done it all\n1. lexer\n2. tests\n\nMore.")
                   '("Done it all\n1. lexer" . "2. tests\n\nMore.")))))

(ert-deftest agent-workspace-telegram-crew-talk/cmd-telegram-from-an-agent-in-its-topic ()
  "the agent command from ada's session: in ada's topic, a reply to it to ada;
its question there, answered by what you write in the topic."
  (agent-workspace-telegram-test-crew-sessions
    (let (where)
      (agent-workspace-telegram--agent-where (agent-workspace-telegram-test-crew-agent "ada") (lambda (from about) (setq where (list from about))))
      (agent-workspace-telegram-test-wait (lambda () where) "where")
      (should (equal (car where) (list :chat agent-workspace-telegram-test-crew-talk--group :thread (agent-workspace-telegram-test-crew-thread "ada"))))
      (should (equal (cadr where) (list :agent (agent-workspace-telegram-test-crew-agent "ada"))))
      (let ((dir (make-temp-file (agent-workspace-telegram-test-tmp-file "telegram/ask-") t)))
        (agent-workspace-telegram--agent-ask dir "Which branch?" nil nil 60 (car where))
        (agent-workspace-telegram-test-crew-talk--wait-said (agent-workspace-telegram-test-crew-thread "ada") "Which branch?\n\nReply to this message with your answer.")
        (agent-workspace-telegram-test-crew-talk--write "main" :thread (agent-workspace-telegram-test-crew-thread "ada"))
        (agent-workspace-telegram-test-wait (lambda () (file-exists-p (expand-file-name "status" dir))) "answered")
        (should (equal (with-temp-buffer (insert-file-contents (expand-file-name "out" dir)) (buffer-string)) "main\n"))
        (should-not (agent-workspace-telegram-test-crew-talk--sent))))))

;;; agent-workspace-telegram-crew-talk-tests.el ends here
