;;; agent-workspace-telegram-crew-pulse-tests.el --- Tests for Agent workspace Telegram: crew-pulse  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-pulse.el, on the stand-in Telegram and crew
;; (the test helper), its pulse's figures stood in for (the
;; pulse's own, agent-workspace's: tests of agent-workspace-pulse.el), its
;; group linked: a Pulse topic, its icon 📈, three messages posted without
;; a notification once the crew has a pulse, Now, Flow by role and Cost.
;; Their text: the figures, the stalls, the hands, the bottleneck, a line
;; per role, the cost by role, the costliest issues, the days as bars, the
;; work sent back; each empty part said; titles cut only where too long.
;; At Emacs: saying so, not edited. Away: a change edits them, nothing
;; changed no edit; back, each edited once saying so. The crew closed:
;; said, the topic closed; back, reopened, the same messages. A message
;; deleted: posted again. /pulse in the group and in the bot's chat; no
;; pulse, why. Written there: how. Its figures: agent-workspace's, the
;; project's prefix with them; bd's histories read by agent-workspace, the
;; messages brought up to date once they're in.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-pulse--group (plist-get agent-workspace-telegram-test-group :id))

(defvar agent-workspace-telegram-test-crew-pulse-figures nil
  "What the stand-in crew's pulse works out now: figures, or nil (no
pulse: its app not open).")

(defvar agent-workspace-telegram-test-crew-pulse-app t "Non-nil: the stand-in crew's app is open.")

(defun agent-workspace-telegram-test-crew-pulse--days (values)
  "VALUES as the pulse's days: ((LABEL . VALUE)...), labelled D1, D2..."
  (let ((n 0))
    (mapcar (lambda (value) (cons (format "D%d" (cl-incf n)) value)) values)))

(defun agent-workspace-telegram-test-crew-pulse--sent-back-time ()
  "When the stand-in's issue was sent back: yesterday, 14:20."
  (let ((now (decode-time)))
    (float-time (encode-time (list 0 20 14 (1- (decoded-time-day now)) (decoded-time-month now)
                                   (decoded-time-year now) nil -1 nil)))))

(defun agent-workspace-telegram-test-crew-pulse--figures (&rest props)
  "The stand-in crew's pulse's figures, PROPS over them: 12 closed today,
64 in 7 days; ada (builder) stalled on raf2.13, ken (reviewer) with his
hand raised; the reviewers the bottleneck; the cost by role, two issues
costing the most, the days, one issue sent back."
  (let* ((ada (agent-workspace-telegram-test-crew-agent "ada"))
         (ken (agent-workspace-telegram-test-crew-agent "ken"))
         (reviewer (list :role "reviewer" :members (list ken) :agents 1 :busy 1 :ready 5 :working 1 :done 2
                         :median 1080.0 :oldest 7300.0 :clears 4200.0 :clears-with (cons 2 2100.0) :waiting t))
         (figures
          (list :prefix "proj-" :today 12 :week 64 :busiest (cons "D12" 18)
                :claimed (cons 1500.0 7800.0) :filed (cons 10800.0 93600.0)
                :days (agent-workspace-telegram-test-crew-pulse--days '(0 1 2 3 4 5 6 7 8 9 10 11 18 12)) :known t
                :working 1 :nap 0 :hand 1
                :roles (list (list :role "builder" :members (list ada) :agents 1 :busy 0 :ready 0 :working 1 :done 10
                                   :median 1500.0)
                             reviewer)
                :bottleneck reviewer
                :stalls (list (list :agent ada :issue "proj-raf2.13" :on "tests/run.sh all" :seconds 1320.0
                                    :usual 480.0 :command t))
                :agents (list ada ken)
                :raised (list (cons ken 720.0))
                :you (list :hands 1 :longest 720.0)
                :returns (list (list (agent-workspace-telegram-test-crew-pulse--sent-back-time) "proj-raf2.9" "Telegram: a <crew>"
                                     "reviewer" "builder"))
                :log (list :usage (list :today (cons 3200000 12.4)
                                        :roles (list (list "builder" 2100000 8.1 11000000 40.2 '("ada"))
                                                     (list "reviewer" 1100000 4.3 4000000 19.8 '("ken")))
                                        :currency "USD"))
                :spent (list 3200000 12.4 "USD")
                :cost-days (agent-workspace-telegram-test-crew-pulse--days '(0 0 0 0 0 0 0 0 0 0 0 10 20 40))
                :costs (list (list "proj-raf2.13" "Telegram crew: a Pulse topic" 1200000 5.2 '("ada" "ken"))
                             (list nil nil 300000 1.1 '("ada"))))))
    (while props
      (setq figures (plist-put figures (pop props) (pop props))))
    figures))

(defmacro agent-workspace-telegram-test-crew-pulse--crew (&rest body)
  "BODY on the stand-in crew, the Pulse topic on (edits a short interval
apart), its pulse stood in for
\(`agent-workspace-telegram-test-crew-pulse-figures', its app open), ken's hand
asking to run npm install, you here (the listings' presence hook alone); its
group not linked yet."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-presence-change-functions (list #'agent-workspace-telegram-crew-listing--presence-h))
           (agent-workspace-telegram-crew-pulse t)
           (agent-workspace-telegram-crew-pulse-interval 0.3)
           (agent-workspace-telegram-test-crew-pulse-app t)
           (agent-workspace-telegram-test-crew-pulse-figures nil))
       (plist-put (agent-workspace-telegram-test-crew-agent "ken") :ask '(:text "wants to run npm install"))
       (setq agent-workspace-telegram-test-crew-pulse-figures (agent-workspace-telegram-test-crew-pulse--figures))
       (agent-workspace-telegram-test-presence-set 'here)
       (dlet ((agent-workspace-pulse t))
         (cl-letf (((symbol-function 'agent-workspace-pulse-figures) #'ignore)
                   ((symbol-function 'agent-workspace-no-pulse-reason)
                    (lambda (project)
                      (cond ((not (equal project "/proj/")) "its crew isn't open in Emacs")
                            ((not agent-workspace-telegram-test-crew-pulse-app) "its app isn't open in Emacs"))))
                   ((symbol-function 'agent-workspace-telegram-crew-pulse--figures)
                    (lambda (project) (and (equal project "/proj/") agent-workspace-telegram-test-crew-pulse-app agent-workspace-telegram-test-crew-pulse-figures))))
           (unwind-protect (progn ,@body)
             (let ((agent-workspace-telegram-test-presence-change-functions nil))
               (agent-workspace-telegram-test-presence-set 'here))))))))

(defmacro agent-workspace-telegram-test-crew-pulse (&rest body)
  "BODY as `agent-workspace-telegram-test-crew-pulse--crew', its group linked: the
three messages posted."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew-pulse--crew
     (agent-workspace-telegram-test-crew-link)
     (agent-workspace-telegram-test-crew-pulse--posted "now" "flow" "cost")
     ,@body))

(defun agent-workspace-telegram-test-crew-pulse--thread ()
  "The Pulse topic's thread, as kept."
  (plist-get (agent-workspace-telegram-group-listing "/proj/" :pulse) :thread))

(defun agent-workspace-telegram-test-crew-pulse--id (key)
  "Message KEY's (now, flow, cost) id, as kept."
  (plist-get (cdr (assoc key (plist-get (agent-workspace-telegram-group-listing "/proj/" :pulse) :messages))) :id))

(defun agent-workspace-telegram-test-crew-pulse--posted (&rest keys)
  "Wait until each message of KEYS is posted."
  (dolist (key keys)
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-pulse--id key)) (format "the %s message" key))))

(defun agent-workspace-telegram-test-crew-pulse--posts ()
  "The messages posted in the Pulse topic: their params, oldest first."
  (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-pulse--group (agent-workspace-telegram-test-crew-pulse--thread)))

(defun agent-workspace-telegram-test-crew-pulse--edits (key)
  "The edits of message KEY: their params, oldest first."
  (let ((id (agent-workspace-telegram-test-crew-pulse--id key)))
    (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) agent-workspace-telegram-test-crew-pulse--group)
                                      (equal (plist-get params :message_id) id)))
                (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))

(defun agent-workspace-telegram-test-crew-pulse--edited (key count)
  "Wait until message KEY has COUNT edits: the last one's params."
  (agent-workspace-telegram-test-wait (lambda () (>= (length (agent-workspace-telegram-test-crew-pulse--edits key)) count))
                       (format "the %s message edited %d times" key count))
  (car (last (agent-workspace-telegram-test-crew-pulse--edits key))))

(defun agent-workspace-telegram-test-crew-pulse--topic-made ()
  "The Pulse topic asked for: their params."
  (seq-filter (lambda (params) (equal (plist-get params :name) "Pulse"))
              (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))

(defconst agent-workspace-telegram-test-crew-pulse--here
  "\n\n<i>not updated since [0-9][0-9]:[0-9][0-9]: you're at Emacs</i>\\'"
  "How a message ends while you're at Emacs (a regexp).")

(defun agent-workspace-telegram-test-crew-pulse--wait-said (regexp &optional chat thread)
  "Wait until the bot said what REGEXP matches in CHAT (the group by
default; topic THREAD if given): its params."
  (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (string-match-p regexp (or (plist-get params :text) "")))
                                            (agent-workspace-telegram-test-bot-sent-to (or chat agent-workspace-telegram-test-crew-pulse--group) thread)))
                       regexp))

;; ====== ITS TEXT ======

(ert-deftest agent-workspace-telegram-crew-pulse/now-text ()
  "Now: closed today and over 7 days, the busiest day, claimed → closed and
filed → closed; the agents working, napping and with a hand raised; the
bottleneck and when it clears; each stall (its agent's colour and name, its
issue without the prefix, for how long, what it's on, how long that
usually takes); the hands waiting on you."
  (agent-workspace-telegram-test-crew
    (plist-put (agent-workspace-telegram-test-crew-agent "ken") :ask '(:text "wants to run <npm> install"))
    (should (equal (agent-workspace-telegram-crew-pulse-text 'now (agent-workspace-telegram-test-crew-pulse--figures))
                   (concat "📈 <b>Now</b>\n\n"
                           "✅ <b>12</b> closed today · 64 in 7 days · busiest D12: 18\n"
                           "⏱ Claimed → closed: 25m (p90 2h 10m)\n"
                           "📥 Filed → closed: 3h (p90 1d 2h)\n\n"
                           "▶️ 1 working · 💤 0 napping · ✋ 1 with a hand raised\n\n"
                           "⚠️ <b>Bottleneck</b> · reviewers: 5 waiting, oldest 2h, clears in ~1h 10m, ~35m with 2\n\n"
                           "🚧 <b>Stalled</b> · 1 agent\n"
                           "🔵 <b>ada</b> · raf2.13 · 22m\n"
                           "↳ tests/run.sh all · usually 8m\n\n"
                           "✋ <b>Waiting on you</b> · 1 · longest 12m\n"
                           "🟣 <b>ken</b> · 12m: wants to run &lt;npm&gt; install")))))

(ert-deftest agent-workspace-telegram-crew-pulse/now-text-empty-parts ()
  "Now with nothing to say: each part says so; its closed issues not
fetched yet, … for what they tell."
  (agent-workspace-telegram-test-crew
    (dlet ((agent-workspace-stall-minutes 20))
      (should (equal (agent-workspace-telegram-crew-pulse-text
                      'now (agent-workspace-telegram-test-crew-pulse--figures :known nil :today 1 :busiest nil :claimed nil :filed nil
                                                      :working 0 :hand 0 :bottleneck nil :stalls nil :raised nil
                                                      :you '(:hands 0 :longest nil)))
                     (concat "📈 <b>Now</b>\n\n"
                             "✅ <b>1</b> closed today · … in 7 days\n"
                             "⏱ Claimed → closed: …\n"
                             "📥 Filed → closed: …\n\n"
                             "▶️ 0 working · 💤 0 napping · ✋ 0 with a hand raised\n\n"
                             "No bottleneck: no role's ready issues wait with all its agents busy.\n\n"
                             "🚧 No stalls: no agent's work has stalled (20 minutes without progress).\n\n"
                             "✋ Nothing waits on you."))))
    (should (string-match-p "\n⏱ Claimed → closed: –\n"
                            (agent-workspace-telegram-crew-pulse-text 'now (agent-workspace-telegram-test-crew-pulse--figures :claimed nil))))))

(ert-deftest agent-workspace-telegram-crew-pulse/flow-text ()
  "Flow by role: a line per role, in order: its name (⚠️ the
bottleneck's), its agents' colours and how many are busy, its issues
ready, in progress and done today, its median, its oldest waiting, when
it clears; those it has. None: said."
  (agent-workspace-telegram-test-crew
    (let ((figures (agent-workspace-telegram-test-crew-pulse--figures)))
      (setq figures (plist-put figures :roles (append (plist-get figures :roles)
                                                      (list (list :role "documenter" :members nil :agents 0 :busy 0
                                                                  :ready 2 :working 0 :done 0
                                                                  :clears-with (cons 1 1800.0))))))
      (should (equal (agent-workspace-telegram-crew-pulse-text 'flow figures)
                     (concat "🔀 <b>Flow by role</b> · 3 roles\n\n"
                             "<b>builder</b> · 🔵 0/1 busy · 0 ready · 1 working · 10 done today · median 25m\n\n"
                             "<b>reviewer</b> ⚠️ · 🟣 1/1 busy · 5 ready · 1 working · 2 done today · median 18m"
                             " · oldest waiting 2h 2m · clears in ~1h 10m, ~35m with 2\n\n"
                             "<b>documenter</b> · no agents · 2 ready · 0 working · 0 done today · clears in ~30m with 1"))))
    (should (equal (agent-workspace-telegram-crew-pulse-text 'flow (agent-workspace-telegram-test-crew-pulse--figures :roles nil :bottleneck nil))
                   "🔀 <b>Flow by role</b> · 0 roles\n\nNo role has agents or issues."))))

(ert-deftest agent-workspace-telegram-crew-pulse/cost-text ()
  "Cost: today's cost and tokens; by role today and over 7 days (its
agents' colours), all of them; the costliest issues over 7 days, their
titles whole; the cost and the issues closed a day as bars; the work sent
back. Nothing logged, nothing sent back: said; histories still read (for
the topic, or by the pulse itself): so said."
  (agent-workspace-telegram-test-crew
    (let ((figures (agent-workspace-telegram-test-crew-pulse--figures)))
      (should (equal (agent-workspace-telegram-crew-pulse-text 'cost figures)
                     (concat "💰 <b>Cost</b>\n\n"
                             "Today: <b>$12.40</b> · 3.2M tokens\n\n"
                             "<b>By role</b> · today · 7 days\n"
                             "<b>builder</b> 🔵: $8.10 (2.1M) · $40.20 (11.0M)\n"
                             "<b>reviewer</b> 🟣: $4.30 (1.1M) · $19.80 (4.0M)\n"
                             "all: $12.40 (3.2M) · $60.00 (15.0M)\n\n"
                             "<b>Costliest issues</b> · 7 days\n"
                             "1. <b>raf2.13</b> · $5.20 · 1.2M · 🔵🟣 Telegram crew: a Pulse topic\n"
                             "2. no issue · $1.10 · 300k · 🔵\n\n"
                             "<b>14 days</b> · D1 → D14\n"
                             "💵 ▁▁▁▁▁▁▁▁▁▁▁▄▅█ $70.00\n"
                             "✅ ▁▂▃▃▃▄▄▄▅▅▅▆█▆ 96 closed\n\n"
                             "<b>Sent back</b> · 7 days · 1\n"
                             "• " (format-time-string "%a %H:%M" (agent-workspace-telegram-test-crew-pulse--sent-back-time))
                             " · <b>raf2.9</b> reviewer → builder: Telegram: a &lt;crew&gt;")))
      (should (string-match-p
               "\n\nNo turns logged in the last 7 days\\.\n\n<b>14 days</b>[^\0]+\n\n<b>Sent back</b> · 7 days · 0\nNothing sent back in the last 7 days\\.\\'"
               (agent-workspace-telegram-crew-pulse-text
                'cost (agent-workspace-telegram-test-crew-pulse--figures :log '(:usage (:roles nil :currency "USD")) :costs nil :returns nil))))
      (should (string-match-p "\n\n<b>Sent back</b> · 7 days · reading bd's history…\n•"
                              (agent-workspace-telegram-crew-pulse-text 'cost figures t)))
      (should (string-match-p "\n\n<b>Sent back</b> · 7 days · reading bd's history…\n…\\'"
                              (agent-workspace-telegram-crew-pulse-text 'cost (agent-workspace-telegram-test-crew-pulse--figures :returns nil) t)))
      ;; The pulse's own reading them (its pane shown): the same.
      (should (string-match-p "\n\n<b>Sent back</b> · 7 days · reading bd's history…\n…\\'"
                              (agent-workspace-telegram-crew-pulse-text 'cost (agent-workspace-telegram-test-crew-pulse--figures :returns nil
                                                                                             :reading '(3 . 10))))))))

(ert-deftest agent-workspace-telegram-crew-pulse/long-titles-cut-only-when-too-long ()
  "The costliest issues' and the work sent back's titles whole; the
message too long for Telegram, cut, within its 4096 characters."
  (agent-workspace-telegram-test-crew
    (let* ((long (string-join (make-list 30 "a long title") " "))
           (returns (cl-loop for n from 1 to 30
                             collect (list (agent-workspace-telegram-test-crew-pulse--sent-back-time) (format "proj-r%d" n) long "reviewer" "builder")))
           (costs (cl-loop for n from 1 to 10 collect (list (format "proj-c%d" n) long 1000 1.0 '("ada"))))
           (whole (agent-workspace-telegram-crew-pulse-text 'cost (agent-workspace-telegram-test-crew-pulse--figures :costs (seq-take costs 2))))
           (cut (agent-workspace-telegram-crew-pulse-text 'cost (agent-workspace-telegram-test-crew-pulse--figures :costs costs :returns returns))))
      (should (string-search long whole))
      (should-not (string-search long cut))
      (should (string-match-p "🔵 a long title a long title [a-z ]+…\n2\\. " cut))
      (should (< (length cut) 4096))
      (should (string-search "\n… and 20 more" cut)))))

(ert-deftest agent-workspace-telegram-crew-pulse/words ()
  "Times as the pulse says them; a day's bar from none (▁) to the most
\(█); a message too long, its last lines left out."
  (should (equal (mapcar #'agent-workspace-telegram-crew-pulse--duration '(20 900 3840 32400 183600))
                 '("&lt;1m" "15m" "1h 4m" "9h" "2d 3h")))
  (should (equal (agent-workspace-telegram-crew-pulse--estimate 4320) "~1h 10m"))
  (should (equal (agent-workspace-telegram-crew-pulse--bars '(0 1 7 14)) "▁▂▅█"))
  (should (equal (agent-workspace-telegram-crew-pulse--bars '(0 0 0)) "▁▁▁"))
  (let ((fit (agent-workspace-telegram-crew-pulse--fit (mapconcat (lambda (n) (format "line %d of a long message" n))
                                                     (number-sequence 1 400) "\n"))))
    (should (< (length fit) 3800))
    (should (string-match-p "\nline [0-9]+ of a long message\n…\\'" fit))))

;; ====== THE TOPIC ======

(ert-deftest agent-workspace-telegram-crew-pulse/linked-a-topic-three-messages ()
  "Linked: a Pulse topic, its icon 📈, kept with the link; Now, Flow by
role and Cost in that order, no notification, never pinned, saying you're
at Emacs; at Emacs, a change edits none."
  (agent-workspace-telegram-test-crew-pulse--crew
    (agent-workspace-telegram-test-crew-link)
    (agent-workspace-telegram-test-crew-pulse--posted "now" "flow" "cost")
    (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id)) (agent-workspace-telegram-test-crew-pulse--topic-made))
                   '("5350305691942788490")))
    (let ((posts (agent-workspace-telegram-test-crew-pulse--posts)))
      (should (equal (mapcar (lambda (params) (plist-get params :message_id)) posts)
                     (mapcar #'agent-workspace-telegram-test-crew-pulse--id '("now" "flow" "cost"))))
      (should (string-match-p (concat "\\`📈 <b>Now</b>\n\n✅ <b>12</b> closed today[^\0]+ install" agent-workspace-telegram-test-crew-pulse--here)
                              (plist-get (nth 0 posts) :text)))
      (should (string-match-p (concat "\\`🔀 <b>Flow by role</b> · 2 roles\n[^\0]+" agent-workspace-telegram-test-crew-pulse--here)
                              (plist-get (nth 1 posts) :text)))
      (should (string-match-p (concat "\\`💰 <b>Cost</b>\n[^\0]+" agent-workspace-telegram-test-crew-pulse--here)
                              (plist-get (nth 2 posts) :text)))
      (dolist (params posts)
        (should (plist-get params :disable_notification))
        (should (equal (plist-get params :parse_mode) "HTML"))
        (should-not (plist-get params :reply_markup))))
    (should-not (agent-workspace-telegram-test-bot-calls-of "pinChatMessage"))
    (should (= (length (agent-workspace-telegram-test-crew-pulse--topic-made)) 1))
    (setq agent-workspace-telegram-test-crew-pulse-figures (agent-workspace-telegram-test-crew-pulse--figures :today 13))
    (run-hook-with-args 'agent-workspace-issues-fetched-functions "/proj/" '(:doing nil))
    (agent-workspace-telegram-test-settle 0.5)
    (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageText"))
    (should (= (length (agent-workspace-telegram-test-crew-pulse--posts)) 3))))

(ert-deftest agent-workspace-telegram-crew-pulse/no-pulse-yet-topic-alone ()
  "Linked while the crew has no pulse (its app not open): the topic made,
nothing in it; the pulse there, with the next change: posted."
  (agent-workspace-telegram-test-crew-pulse--crew
    (setq agent-workspace-telegram-test-crew-pulse-app nil)
    (agent-workspace-telegram-test-crew-link)
    (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-pulse--thread)) "the Pulse topic")
    (agent-workspace-telegram-test-settle 0.3)
    (should-not (agent-workspace-telegram-test-crew-pulse--posts))
    (setq agent-workspace-telegram-test-crew-pulse-app t)
    (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
    (agent-workspace-telegram-test-crew-pulse--posted "now" "flow" "cost")
    (should (= (length (agent-workspace-telegram-test-crew-pulse--topic-made)) 1))))

(ert-deftest agent-workspace-telegram-crew-pulse/off-no-topic ()
  "`agent-workspace-telegram-crew-pulse' nil: no Pulse topic, nothing posted."
  (agent-workspace-telegram-test-crew-pulse--crew
    (let ((agent-workspace-telegram-crew-pulse nil))
      (agent-workspace-telegram-test-crew-link)
      (run-hook-with-args 'agent-workspace-issues-fetched-functions "/proj/" '(:doing nil))
      (agent-workspace-telegram-test-settle 0.3)
      (should-not (agent-workspace-telegram-test-crew-pulse--topic-made))
      (should-not (agent-workspace-telegram-test-crew-pulse--thread)))))

(ert-deftest agent-workspace-telegram-crew-pulse/away-follows-the-crew ()
  "Away: each brought up to date at once; an agent's state changing
\(ken's hand answered) edits the messages it changes; the same again, no
edit. Back at Emacs: each edited once, saying so; a change after, no
edit."
  (agent-workspace-telegram-test-crew-pulse
    (agent-workspace-telegram-test-presence-set 'away)
    (should-not (string-match-p agent-workspace-telegram-test-crew-pulse--here (plist-get (agent-workspace-telegram-test-crew-pulse--edited "now" 1) :text)))
    (agent-workspace-telegram-test-crew-pulse--edited "flow" 1)
    (agent-workspace-telegram-test-crew-pulse--edited "cost" 1)
    (let ((ken (agent-workspace-telegram-test-crew-agent "ken")))
      (setq agent-workspace-telegram-test-crew-pulse-figures (agent-workspace-telegram-test-crew-pulse--figures :hand 0 :raised nil :you '(:hands 0 :longest nil)))
      (plist-put ken :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'hand 'working)
      (should (string-match-p "✋ 0 with a hand raised[^\0]+\n\n✋ Nothing waits on you\\.\\'"
                              (plist-get (agent-workspace-telegram-test-crew-pulse--edited "now" 2) :text)))
      (agent-workspace-telegram-test-settle 0.6)
      ;; Flow and Cost didn't change: not edited.
      (should (= (length (agent-workspace-telegram-test-crew-pulse--edits "flow")) 1))
      (should (= (length (agent-workspace-telegram-test-crew-pulse--edits "cost")) 1))
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'working 'working)
      (agent-workspace-telegram-test-settle 0.6)
      (should (= (length (agent-workspace-telegram-test-crew-pulse--edits "now")) 2))
      (agent-workspace-telegram-test-presence-set 'here)
      (should (string-match-p agent-workspace-telegram-test-crew-pulse--here (plist-get (agent-workspace-telegram-test-crew-pulse--edited "now" 3) :text)))
      (should (string-match-p agent-workspace-telegram-test-crew-pulse--here (plist-get (agent-workspace-telegram-test-crew-pulse--edited "flow" 2) :text)))
      (should (string-match-p agent-workspace-telegram-test-crew-pulse--here (plist-get (agent-workspace-telegram-test-crew-pulse--edited "cost" 2) :text)))
      (setq agent-workspace-telegram-test-crew-pulse-figures (agent-workspace-telegram-test-crew-pulse--figures :today 20))
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'working 'desk)
      (agent-workspace-telegram-test-settle 0.6)
      (should (= (length (agent-workspace-telegram-test-crew-pulse--edits "now")) 3))
      ;; Away again: brought up to date at once.
      (agent-workspace-telegram-test-presence-set 'away)
      (should (string-match-p "\\`📈 <b>Now</b>\n\n✅ <b>20</b> closed today"
                              (plist-get (agent-workspace-telegram-test-crew-pulse--edited "now" 4) :text)))
      (should (= (length (agent-workspace-telegram-test-crew-pulse--posts)) 3)))))

(ert-deftest agent-workspace-telegram-crew-pulse/crew-closed-then-back ()
  "The crew closing: each message says so, the topic closed after them.
Back: reopened, the same messages brought up to date."
  (agent-workspace-telegram-test-crew-pulse
    (let ((thread (agent-workspace-telegram-test-crew-pulse--thread))
          (ids (mapcar #'agent-workspace-telegram-test-crew-pulse--id '("now" "flow" "cost"))))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (agent-workspace-telegram-test-bot-calls-of "closeForumTopic")))
                           "the Pulse topic closed")
      (dolist (key '("now" "flow" "cost"))
        (should (string-match-p "\n\n<i>not updated since [0-9:]+: its crew is closed in Emacs</i>\\'"
                                (plist-get (agent-workspace-telegram-test-crew-pulse--edited key 1) :text))))
      (should (plist-get (agent-workspace-telegram-group-listing "/proj/" :pulse) :closed))
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
      (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (agent-workspace-telegram-test-bot-calls-of "reopenForumTopic")))
                           "reopened")
      (dolist (key '("now" "flow" "cost"))
        (should (string-match-p agent-workspace-telegram-test-crew-pulse--here (plist-get (agent-workspace-telegram-test-crew-pulse--edited key 2) :text))))
      (should-not (plist-get (agent-workspace-telegram-group-listing "/proj/" :pulse) :closed))
      (should (equal (mapcar #'agent-workspace-telegram-test-crew-pulse--id '("now" "flow" "cost")) ids))
      (should (= (length (agent-workspace-telegram-test-crew-pulse--posts)) 3)))))

(ert-deftest agent-workspace-telegram-crew-pulse/a-message-deleted-posted-again ()
  "A message deleted in Telegram (its edit not found): posted again, kept."
  (agent-workspace-telegram-test-crew-pulse
    (let ((id (agent-workspace-telegram-test-crew-pulse--id "cost")))
      (push (cons agent-workspace-telegram-test-crew-pulse--group id) agent-workspace-telegram-test-bot-deleted)
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-crew-pulse--posts)) 4)) "posted again")
      (should-not (equal (agent-workspace-telegram-test-crew-pulse--id "cost") id))
      (should (string-prefix-p "💰 <b>Cost</b>" (plist-get (car (last (agent-workspace-telegram-test-crew-pulse--posts))) :text))))))

(ert-deftest agent-workspace-telegram-crew-pulse/bot-started-a-group-linked-before ()
  "The bot started (Emacs started again), its crew linked before the topic
was on: the topic made, the three messages posted."
  (agent-workspace-telegram-test-crew-pulse--crew
    (let ((agent-workspace-telegram-crew-pulse nil))
      (agent-workspace-telegram-test-crew-link)
      (agent-workspace-telegram-test-settle 0.2))
    (should-not (agent-workspace-telegram-test-crew-pulse--topic-made))
    (run-hooks 'agent-workspace-telegram-bot-started-functions)
    (agent-workspace-telegram-test-crew-pulse--posted "now" "flow" "cost")
    (should (= (length (agent-workspace-telegram-test-crew-pulse--topic-made)) 1))
    (should (= (length (agent-workspace-telegram-test-crew-pulse--posts)) 3))))

;; ====== /PULSE ======

(ert-deftest agent-workspace-telegram-crew-pulse/pulse-command-in-the-group ()
  "/pulse anywhere in the group, at Emacs too: the pulse now, new messages
where it was sent, the first a reply to it, headed by the crew's name; no
pulse, why."
  (agent-workspace-telegram-test-crew-pulse
    (let* ((asked (agent-workspace-telegram-test-bot-message "/pulse" :chat agent-workspace-telegram-test-group))
           (first (agent-workspace-telegram-test-crew-pulse--wait-said "\\`<b>crew · proj</b> · pulse at [0-9:]+\n\n📈 <b>Now</b>\n")))
      (should-not (plist-get first :message_thread_id))
      (should (equal (plist-get (plist-get first :reply_parameters) :message_id)
                     (plist-get (plist-get asked :message) :message_id)))
      (should-not (string-match-p "not updated since" (plist-get first :text)))
      (should-not (plist-get (agent-workspace-telegram-test-crew-pulse--wait-said "\\`🔀 <b>Flow by role</b>") :reply_parameters))
      (should-not (plist-get (agent-workspace-telegram-test-crew-pulse--wait-said "\\`💰 <b>Cost</b>") :reply_parameters)))
    (agent-workspace-telegram-test-bot-message "/pulse@stand_in_emacs_bot" :chat agent-workspace-telegram-test-group
                                :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (agent-workspace-telegram-test-crew-pulse--wait-said "\\`💰 <b>Cost</b>" agent-workspace-telegram-test-crew-pulse--group (agent-workspace-telegram-test-crew-thread "ada"))
    (setq agent-workspace-telegram-test-crew-pulse-app nil)
    (agent-workspace-telegram-test-bot-message "/pulse" :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-crew-pulse--wait-said "\\`No pulse for crew · proj: its app isn't open in Emacs\\.\\'")
    ;; The topic's own messages: none more.
    (should (= (length (agent-workspace-telegram-test-crew-pulse--posts)) 3))))

(ert-deftest agent-workspace-telegram-crew-pulse/pulse-command-in-the-bots-chat ()
  "/pulse in your chat with the bot: each linked crew's pulse there; none
linked, said."
  (agent-workspace-telegram-test-crew-pulse--crew
    (agent-workspace-telegram-test-bot-message "/pulse")
    (agent-workspace-telegram-test-wait (lambda () (string-prefix-p "No crew of yours is linked to a group"
                                                     (or (plist-get (agent-workspace-telegram-test-bot-last-sent) :text) "")))
                         "none linked, said")
    (agent-workspace-telegram-test-crew-link)
    (let ((asked (agent-workspace-telegram-test-bot-message "/pulse")))
      (let ((first (agent-workspace-telegram-test-crew-pulse--wait-said "\\`<b>crew · proj</b> · pulse at" (agent-workspace-telegram-bot-chat))))
        (should (equal (plist-get (plist-get first :reply_parameters) :message_id)
                       (plist-get (plist-get asked :message) :message_id))))
      (agent-workspace-telegram-test-crew-pulse--wait-said "\\`🔀 <b>Flow by role</b>" (agent-workspace-telegram-bot-chat))
      (agent-workspace-telegram-test-crew-pulse--wait-said "\\`💰 <b>Cost</b>" (agent-workspace-telegram-bot-chat)))))

(ert-deftest agent-workspace-telegram-crew-pulse/written-there ()
  "In the Pulse topic: #name to that agent; anything else, how to see the
pulse."
  (agent-workspace-telegram-test-crew-pulse
    (agent-workspace-telegram-test-bot-message "#ada build it" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-pulse--thread))
    (agent-workspace-telegram-test-bot-handled)
    (should (equal (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
                           (seq-filter (lambda (done) (eq (car done) 'send)) agent-workspace-telegram-test-crew-done))
                   '(("ada" "[Telegram] build it"))))
    (agent-workspace-telegram-test-bot-message "how are we doing?" :chat agent-workspace-telegram-test-group :thread (agent-workspace-telegram-test-crew-pulse--thread))
    (agent-workspace-telegram-test-crew-pulse--wait-said "\\`This topic is the crew's pulse: /pulse sends it now"
                                 agent-workspace-telegram-test-crew-pulse--group (agent-workspace-telegram-test-crew-pulse--thread))))

;; ====== ITS FIGURES ======

(ert-deftest agent-workspace-telegram-crew-pulse/figures-agent-workspace-s ()
  "The pulse's own figures, as agent-workspace works them out now, its
pane shown or not; the project's prefix with them. No pulse: nil, and
why, agent-workspace's words."
  (agent-workspace-telegram-test-crew
    (let ((why nil))
      (cl-letf (((symbol-function 'agent-workspace-no-pulse-reason) (lambda (_project) why))
                ((symbol-function 'agent-workspace-pulse-figures) (lambda (project) (list :of project :today 3)))
                ((symbol-function 'agent-workspace-issues-data) (lambda (_project) '(:prefix "proj-" :ready nil))))
        (should (equal (agent-workspace-telegram-crew-pulse--figures "/proj/") '(:prefix "proj-" :of "/proj/" :today 3)))
        (should-not (agent-workspace-telegram-crew-pulse--missing "/proj/"))
        (setq why "its app isn't open in Emacs")
        (should-not (agent-workspace-telegram-crew-pulse--figures "/proj/"))
        (should (equal (agent-workspace-telegram-crew-pulse--missing "/proj/") "its app isn't open in Emacs"))))))

(defvar agent-workspace-telegram-test-crew-pulse-read nil
  "agent-workspace's readings asked for the topic: (PROJECT CALLBACK) each,
the latest first.")

(ert-deftest agent-workspace-telegram-crew-pulse/histories-read-by-agent-workspace ()
  "bd's histories the pulse reads for its pane read for the topic by
agent-workspace, its pane shown or not: waited for once while a reading
runs; all in, the messages brought up to date, unless none came in (bd
failing). None to read: not waited for. The crew closing: no longer
waited for, nothing done once they're in."
  (agent-workspace-telegram-test-crew
    (let ((agent-workspace-telegram-test-crew-pulse-read nil)
          (running t)
          (updated nil))
      (cl-letf (((symbol-function 'agent-workspace-pulse-read)
                 (lambda (project &optional callback)
                   (push (list project callback) agent-workspace-telegram-test-crew-pulse-read)
                   running))
                ((symbol-function 'agent-workspace-telegram-crew-pulse--update) (lambda (project &rest _) (push project updated))))
        (unwind-protect
            (progn
              (agent-workspace-telegram-crew-pulse--read "/proj/")
              (should (agent-workspace-telegram-crew-pulse--reading-p "/proj/"))
              (should (functionp (nth 1 (car agent-workspace-telegram-test-crew-pulse-read))))
              ;; Asked again meanwhile: agent-workspace reads what's new,
              ;; nothing more waited for.
              (agent-workspace-telegram-crew-pulse--read "/proj/")
              (should (= (length agent-workspace-telegram-test-crew-pulse-read) 2))
              (should-not (nth 1 (car agent-workspace-telegram-test-crew-pulse-read)))
              ;; All in, 2 of them: brought up to date.
              (funcall (nth 1 (cadr agent-workspace-telegram-test-crew-pulse-read)) 2)
              (should (equal updated '("/proj/")))
              (should-not (agent-workspace-telegram-crew-pulse--reading-p "/proj/"))
              ;; Read again, bd failing for all: left as they are (else
              ;; each update would read them again).
              (agent-workspace-telegram-crew-pulse--read "/proj/")
              (funcall (nth 1 (car agent-workspace-telegram-test-crew-pulse-read)) 0)
              (should (equal updated '("/proj/")))
              (should-not (agent-workspace-telegram-crew-pulse--reading-p "/proj/"))
              ;; Waited for, then none running (its pane closed meanwhile):
              ;; no longer waited for, a new reading waited for again.
              (agent-workspace-telegram-crew-pulse--read "/proj/")
              (let ((lost (nth 1 (car agent-workspace-telegram-test-crew-pulse-read))))
                (setq running nil)
                (agent-workspace-telegram-crew-pulse--read "/proj/")
                (should-not (agent-workspace-telegram-crew-pulse--reading-p "/proj/"))
                (setq running t)
                (agent-workspace-telegram-crew-pulse--read "/proj/")
                (should (functionp (nth 1 (car agent-workspace-telegram-test-crew-pulse-read))))
                ;; The one before, in at last: nothing done.
                (funcall lost 1)
                (should (equal updated '("/proj/")))
                (should (agent-workspace-telegram-crew-pulse--reading-p "/proj/")))
              ;; The crew closing: no longer waited for.
              (let ((callback (nth 1 (car agent-workspace-telegram-test-crew-pulse-read))))
                (agent-workspace-telegram-crew-pulse--closing-h "/proj/")
                (should-not (agent-workspace-telegram-crew-pulse--reading-p "/proj/"))
                (funcall callback 3)
                (should (equal updated '("/proj/")))))
          (agent-workspace-telegram-crew-pulse--stop-reading))))))

;;; agent-workspace-telegram-crew-pulse-tests.el ends here
