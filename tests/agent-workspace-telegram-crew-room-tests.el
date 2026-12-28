;;; agent-workspace-telegram-crew-room-tests.el --- Tests for Agent workspace Telegram: crew-room  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-room.el, on the stand-in Telegram and crew
;; (the test helper), its group linked: the Activity topic made as
;; it's linked, with its icon; while you're away, the room's news there,
;; not in General, without a notification: a line each (the agent's colour
;; and name, what happened, the issue's id and title), not yours, the
;; agents' answers, their hands or the room's offers; the first at once,
;; more within the window together, all later while the bot's queue is
;; long. A monitor telling you: there too, told (no notification). Here, or
;; the crew not linked: nothing. No Activity topic: the feed in General.
;; The topic deleted in Telegram: made again. The crew closing: what waited
;; sent, the topic left open.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-room--group (plist-get agent-workspace-telegram-test-group :id))

(defconst agent-workspace-telegram-test-crew-room--issues
  '(:issues ((:id "proj-7" :title "Fix the lexer's last token") (:id "proj-8" :title "")))
  "The stand-in crew's issues as last fetched.")

(defmacro agent-workspace-telegram-test-crew-room (&rest body)
  "BODY with the stand-in crew linked, its Activity topic made, you away,
the window short, its issues fetched."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions nil)
           (agent-workspace-telegram-crew-room-batch 0.3)
           (agent-workspace-telegram-crew-activity t))
       (cl-letf (((symbol-function 'agent-workspace-issues-data)
                  (lambda (project) (and (equal project "/proj/") agent-workspace-telegram-test-crew-room--issues))))
         (agent-workspace-telegram-test-crew-link)
         (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-crew-room--thread "the Activity topic")
         (agent-workspace-telegram-test-presence-set 'away)
         (unwind-protect (progn ,@body)
           (agent-workspace-telegram-test-presence-set 'here)
           (maphash (lambda (_ timer) (cancel-timer timer)) agent-workspace-telegram-crew-room--timers)
           (clrhash agent-workspace-telegram-crew-room--timers)
           (clrhash agent-workspace-telegram-crew-room--pending)
           (clrhash agent-workspace-telegram-crew-room--colours))))))

(defun agent-workspace-telegram-test-crew-room--thread ()
  "The stand-in crew's Activity topic, kept with its link."
  (plist-get (agent-workspace-telegram-crew-listing-kept 'activity "/proj/") :thread))

(defun agent-workspace-telegram-test-crew-room--post (&rest entry)
  "ENTRY posted in the stand-in crew's room."
  (run-hook-with-args 'agent-workspace-room-post-functions "/proj/" (append (list :time "10:00") entry)))

(defun agent-workspace-telegram-test-crew-room--in-activity (&optional thread)
  "The messages the bot sent to the Activity topic (THREAD, default its
own now), oldest first."
  (when-let* ((thread (or thread (agent-workspace-telegram-test-crew-room--thread))))
    (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-room--group thread)))

(defun agent-workspace-telegram-test-crew-room--activity (&optional thread)
  "What the bot said in the Activity topic (THREAD, default its own now),
oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (agent-workspace-telegram-test-crew-room--in-activity thread)))

(defun agent-workspace-telegram-test-crew-room--general ()
  "What the bot said in General (no topic), oldest first: the linking's
and the topics' first lines left out."
  (mapcar (lambda (params) (plist-get params :text))
          (seq-filter (lambda (params) (and (not (plist-get params :message_thread_id))
                                            (not (string-prefix-p "Linked to" (plist-get params :text)))))
                      (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-room--group))))

(ert-deftest agent-workspace-telegram-crew-room/the-activity-topic-made-as-the-group-is-linked ()
  "Linking made it, named Activity, its icon 📰, kept with the link."
  (agent-workspace-telegram-test-crew-room
    (let ((made (seq-find (lambda (params) (equal (plist-get params :name) "Activity"))
                          (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))))
      (should made)
      (should (equal (plist-get made :icon_custom_emoji_id) "5434144690511290129"))
      (should (equal (plist-get (agent-workspace-telegram-crew-listing-kept 'activity "/proj/") :icon) "5434144690511290129")))
    (should (= (length (seq-filter (lambda (params) (equal (plist-get params :name) "Activity"))
                                   (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))
               1))))

(ert-deftest agent-workspace-telegram-crew-room/away-the-room-s-news-in-activity ()
  "Each kind as a line, in Activity, not General, no notification: the
first at once, the rest of the window together."
  (agent-workspace-telegram-test-crew-room
    (agent-workspace-telegram-test-crew-room--post :kind 'joined :agent "eve" :text "eve (tester) joined · worktrees/tester-eve ⑂ agent/eve")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-room--activity)) "the first")
    (should (equal (agent-workspace-telegram-test-crew-room--activity) '("⚪ <b>eve</b> (tester) joined · worktrees/tester-eve ⑂ agent/eve")))
    (let ((sent (car (agent-workspace-telegram-test-crew-room--in-activity))))
      (should (eq (plist-get sent :disable_notification) t))
      (should (equal (plist-get sent :parse_mode) "HTML")))
    (agent-workspace-telegram-test-crew-room--post :kind 'stuck :agent "ken" :text "rate limited\nretry in 60 s")
    (agent-workspace-telegram-test-crew-room--post :kind 'event :agent "ada" :to "ken" :text "What does the lexer return?" :issue "proj-7")
    (agent-workspace-telegram-test-crew-room--post :kind 'issue :agent "ada" :text "claimed proj-7")
    (agent-workspace-telegram-test-crew-room--post :kind 'issue :agent "ken" :text "closed proj-8.")
    (agent-workspace-telegram-test-crew-room--post :kind 'issue :agent "ken" :text "handed proj-9 to the testers")
    (agent-workspace-telegram-test-crew-room--post :kind 'home :agent "ada" :text "went home & <slept>")
    (agent-workspace-telegram-test-settle 0.1)
    (should (= (length (agent-workspace-telegram-test-crew-room--activity)) 1))
    (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-crew-room--activity)) 2)) "the window's")
    (should (equal (cadr (agent-workspace-telegram-test-crew-room--activity))
                   (string-join '("🟣 <b>ken</b> (reviewer): ⚠ rate limited"
                                  "🔵 <b>ada</b> (builder) → <b>ken</b>: What does the lexer return? · 📋 proj-7 Fix the lexer's last token"
                                  "🔵 <b>ada</b> (builder): claimed proj-7 · Fix the lexer's last token"
                                  "🟣 <b>ken</b> (reviewer): closed proj-8."
                                  "🟣 <b>ken</b> (reviewer): handed proj-9 to the testers"
                                  "🔵 <b>ada</b> (builder): went home &amp; &lt;slept&gt;")
                                "\n")))
    (should (eq (plist-get (cadr (agent-workspace-telegram-test-crew-room--in-activity)) :disable_notification) t))
    (should-not (agent-workspace-telegram-test-crew-room--general))))

(ert-deftest agent-workspace-telegram-crew-room/an-agent-gone-in-its-colour ()
  "An agent no longer in the crew: its line in its colour as last seen, its
role as the entry kept it."
  (agent-workspace-telegram-test-crew-room
    (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ken") 'state)
    (setq agent-workspace-telegram-test-crew-agents (list (agent-workspace-telegram-test-crew-agent "ada")))
    (agent-workspace-telegram-test-crew-room--post :kind 'left :agent "ken" :role "reviewer" :text "left the crew")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-room--activity)) "its line")
    (should (equal (agent-workspace-telegram-test-crew-room--activity) '("🟣 <b>ken</b> (reviewer): left the crew")))))

(ert-deftest agent-workspace-telegram-crew-room/an-agent-s-role ()
  "The role beside the name: the entry's own, else that of the crew's agent
of that name, else none (an event's source, an agent gone); said once when
the text says it; an entry with no agent as it is."
  (agent-workspace-telegram-test-crew-room
    (dolist (case '(((:kind issue :agent "eve" :role "tester" :text "closed x-1") "⚪ <b>eve</b> (tester): closed x-1")
                    ((:kind home :agent "ada" :role "tester" :text "went home") "🔵 <b>ada</b> (tester): went home")
                    ((:kind home :agent "ada" :text "went home") "🔵 <b>ada</b> (builder): went home")
                    ((:kind left :agent "eve" :text "left the crew") "⚪ <b>eve</b>: left the crew")
                    ((:kind event :agent "ci" :to "ada" :text "broke") "⚪ <b>ci</b> → <b>ada</b>: broke")
                    ((:kind joined :agent "eve" :role "tester" :text "eve (tester) joined") "⚪ <b>eve</b> (tester) joined")
                    ((:kind note :agent "eve" :role "tester" :text "eve naps") "⚪ <b>eve</b> (tester) naps")
                    ((:kind home :agent "eve" :role "r&d" :text "went home") "⚪ <b>eve</b> (r&amp;d): went home")
                    ((:kind note :text "a merge") "• a merge")))
      (should (equal (agent-workspace-telegram-crew-room--line "/proj/" (car case)) (cadr case))))))

(ert-deftest agent-workspace-telegram-crew-room/a-worker ()
  "A worker: worker with no issue, its role with one; said once."
  (agent-workspace-telegram-test-crew-room
    (let ((bob (agent-workspace-telegram-test-crew-worker "bob")))
      (should (equal (agent-workspace-telegram-crew-room--line "/proj/" '(:kind joined :agent "bob" :text "bob (worker) joined"))
                     "🟢 <b>bob</b> (worker) joined"))
      (plist-put bob :role "builder")
      (should (equal (agent-workspace-telegram-crew-room--line "/proj/" '(:kind issue :agent "bob" :text "claimed x-1"))
                     "🟢 <b>bob</b> (builder): claimed x-1")))))

(ert-deftest agent-workspace-telegram-crew-room/not-what-goes-elsewhere ()
  "Yours, the agents' answers, their hands, the room's offers: not there."
  (agent-workspace-telegram-test-crew-room
    (agent-workspace-telegram-test-crew-room--post :kind 'you :to "ada" :text "fix it")
    (agent-workspace-telegram-test-crew-room--post :kind 'reply :agent "ada" :text "Fixed.")
    (agent-workspace-telegram-test-crew-room--post :kind 'hand :agent "ada" :text "wants to run npm test")
    (agent-workspace-telegram-test-crew-room--post :kind 'offer :agent "ada" :text "proj-2 is ready")
    (agent-workspace-telegram-test-settle 0.1)
    (should-not (agent-workspace-telegram-test-crew-room--activity))
    (should-not (agent-workspace-telegram-test-crew-room--general))))

(ert-deftest agent-workspace-telegram-crew-room/a-monitor-tells-you-in-activity ()
  "A crew's monitor tells you while you're away: in Activity, told
\(non-nil: no notification); here, nil, nothing sent."
  (agent-workspace-telegram-test-crew-room
    (should (agent-workspace-telegram-crew-room--monitor-tell "/proj/" "Monitor stuck-on-issue: linus stalled 1h, after 3 tries" nil))
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-room--activity)) "the monitor's")
    (should (equal (agent-workspace-telegram-test-crew-room--activity) '("⏲ Monitor stuck-on-issue: linus stalled 1h, after 3 tries")))
    (should (eq (car agent-workspace-monitor-tell-functions) #'agent-workspace-telegram-crew-room--monitor-tell))
    (agent-workspace-telegram-test-presence-set 'here)
    (should-not (agent-workspace-telegram-crew-room--monitor-tell "/proj/" "Monitor stuck-on-issue: again" nil))
    (agent-workspace-telegram-test-settle 0.4)
    (should (= (length (agent-workspace-telegram-test-crew-room--activity)) 1))
    (should-not (agent-workspace-telegram-test-crew-room--general))))

(ert-deftest agent-workspace-telegram-crew-room/here-or-not-linked-nothing ()
  (agent-workspace-telegram-test-crew-room
    (let ((thread (agent-workspace-telegram-test-crew-room--thread)))
      (agent-workspace-telegram-test-presence-set 'here)
      (agent-workspace-telegram-test-crew-room--post :kind 'left :agent "ken" :text "left the crew")
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-groups--unlink "/proj/")
      (agent-workspace-telegram-test-crew-room--post :kind 'left :agent "ken" :text "left the crew")
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-test-crew-room--activity thread))
      (should-not (agent-workspace-telegram-test-crew-room--general)))))

(ert-deftest agent-workspace-telegram-crew-room/no-activity-topic-the-feed-in-general ()
  "Its topic off: the feed in General, no notification."
  (agent-workspace-telegram-test-crew-room
    (let ((agent-workspace-telegram-crew-activity nil))
      (agent-workspace-telegram-test-crew-room--post :kind 'home :agent "ada" :text "went home")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-room--general)) "the line")
      (should (equal (agent-workspace-telegram-test-crew-room--general) '("🔵 <b>ada</b> (builder): went home")))
      (should (eq (plist-get (car (last (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-room--group))) :disable_notification) t))
      (should-not (agent-workspace-telegram-test-crew-room--activity)))))

(ert-deftest agent-workspace-telegram-crew-room/the-topic-deleted-made-again ()
  "A line refused in the topic (deleted in Telegram): the topic made
again, the line sent there."
  (agent-workspace-telegram-test-crew-room
    (let ((was (agent-workspace-telegram-test-crew-room--thread)))
      (push (cons "sendMessage" '(:ok nil :error_code 400 :description "Bad Request: message thread not found"))
            agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-test-crew-room--post :kind 'home :agent "ada" :text "went home")
      (agent-workspace-telegram-test-wait (lambda () (and (agent-workspace-telegram-test-crew-room--thread) (not (equal (agent-workspace-telegram-test-crew-room--thread) was))
                                           (agent-workspace-telegram-test-crew-room--activity)))
                           "the line in a new topic")
      (should (equal (agent-workspace-telegram-test-crew-room--activity) '("🔵 <b>ada</b> (builder): went home")))
      (should (= (length (seq-filter (lambda (params) (equal (plist-get params :name) "Activity"))
                                     (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))
                 2))
      (should-not (agent-workspace-telegram-test-crew-room--general)))))

(ert-deftest agent-workspace-telegram-crew-room/the-bot-s-queue-long-the-lines-wait ()
  "While the bot's queue is long, nothing goes; then all together."
  (agent-workspace-telegram-test-crew-room
    (let ((agent-workspace-telegram-crew-backlog -1))
      (agent-workspace-telegram-test-crew-room--post :kind 'home :agent "ada" :text "went home")
      (agent-workspace-telegram-test-crew-room--post :kind 'home :agent "ken" :text "went home")
      (agent-workspace-telegram-test-settle 0.4)
      (should-not (agent-workspace-telegram-test-crew-room--activity))
      (setq agent-workspace-telegram-crew-backlog 3)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-room--activity)) "the lines")
      (should (equal (agent-workspace-telegram-test-crew-room--activity) '("🔵 <b>ada</b> (builder): went home\n🟣 <b>ken</b> (reviewer): went home"))))))

(ert-deftest agent-workspace-telegram-crew-room/many-lines-several-messages ()
  "Lines too many for one message: in several, a line each, cut between
lines."
  (agent-workspace-telegram-test-crew-room
    (let ((agent-workspace-telegram-crew-backlog -1)
          (text (make-string 250 ?x)))
      (dotimes (_ 40)
        (agent-workspace-telegram-test-crew-room--post :kind 'note :agent "ada" :text text))
      (setq agent-workspace-telegram-crew-backlog 3)
      (agent-workspace-telegram-test-wait (lambda () (>= (length (agent-workspace-telegram-test-crew-room--activity)) 3)) "the lines")
      (agent-workspace-telegram-test-settle 0.1)
      (let ((messages (agent-workspace-telegram-test-crew-room--activity)))
        (should (= (length messages) 3))
        (should (seq-every-p (lambda (message) (<= (length message) 4000)) messages))
        (should (= (length (mapcan (lambda (message) (split-string message "\n")) messages)) 40))))))

(ert-deftest agent-workspace-telegram-crew-room/the-crew-closing-leaves-the-topic-open ()
  "The crew closing: what waited sent at once; the topic left open, the
same one when an agent is back, nothing closed or reopened."
  (agent-workspace-telegram-test-crew-room
    (agent-workspace-telegram-test-crew-room--post :kind 'home :agent "ada" :text "went home")
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-room--activity)) "the first")
    (agent-workspace-telegram-test-crew-room--post :kind 'home :agent "ken" :text "went home")
    (let ((thread (agent-workspace-telegram-test-crew-room--thread)))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-crew-room--activity)) 2)) "what waited")
      (should (equal (agent-workspace-telegram-test-crew-room--activity) '("🔵 <b>ada</b> (builder): went home" "🟣 <b>ken</b> (reviewer): went home")))
      (should-not (plist-get (agent-workspace-telegram-crew-listing-kept 'activity "/proj/") :closed))
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
      (agent-workspace-telegram-test-settle 0.1)
      (should (equal (agent-workspace-telegram-test-crew-room--thread) thread))
      (should-not (agent-workspace-telegram-test-bot-calls-of "closeForumTopic"))
      (should-not (agent-workspace-telegram-test-bot-calls-of "reopenForumTopic")))))

;;; agent-workspace-telegram-crew-room-tests.el ends here
