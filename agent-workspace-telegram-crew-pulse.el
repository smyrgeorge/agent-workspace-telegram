;;; agent-workspace-telegram-crew-pulse.el --- The Pulse topic in a crew's group  -*- lexical-binding: t; -*-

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

;; The Pulse topic in a crew's group (agent-workspace-telegram.el, THE PULSE
;; TOPIC): a listing topic (agent-workspace-telegram-crew-listing.el: made,
;; kept, edited while you're away, closed with the crew).  Loaded by
;; agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-listing.el,
;; agent-workspace-telegram-crew-board.el (its escaping, the agents' colours)
;; and agent-workspace-telegram-crew-issues.el (the ids without the project's
;; prefix).
;;
;; A linked crew (agent-workspace-telegram-groups.el): a topic named Pulse, its
;; icon 📈, made as the group is linked.  In it, three messages, never pinned,
;; posted without a notification, the crew's pulse as its app's pulse shows it
;; (agent-workspace-pulse.el: its bar and its pane), laid out for a phone, each
;; within Telegram's 4096 characters:
;;
;;   📈 Now
;;
;;   ✅ 12 closed today · 64 in 7 days · busiest Tue 15: 18
;;   ⏱ Claimed → closed: 25m (p90 2h 10m)
;;   📥 Filed → closed: 3h (p90 1d 2h)
;;
;;   ▶️ 4 working · 💤 2 napping · ✋ 1 with a hand raised
;;
;;   ⚠️ Bottleneck · reviewers: 5 waiting, oldest 2h, clears in ~1h 10m
;;
;;   🚧 Stalled · 1 agent
;;   🔵 ada · raf2.13 · 22m
;;   ↳ tests/run.sh all · usually 8m
;;
;;   ✋ Waiting on you · 1 · longest 12m
;;   🟢 linus · 12m: wants to run npm install
;;
;; NOW: the issues closed today and over 7 days, the busiest day, claimed →
;; closed and filed → closed (median, p90); the agents working, napping and with
;; a hand raised; the worst bottleneck (the role whose ready issues wait longest
;; with none of its agents free) and when it clears; each agent stalled (its
;; colour and name, its issue, for how long, what it's on, how long that usually
;; takes); the hands waiting on you, the longest.  FLOW BY ROLE: a line per
;; role, its agents' colours and how many are busy, its issues ready, in
;; progress and closed today, its median, its oldest waiting, when its issues
;; clear at its pace (and with one more agent).  COST: today's tokens and cost,
;; by role (today, 7 days), the issues that cost the most over 7 days (their
;; titles whole, cut only where the message would be too long), the cost and the
;; issues closed a day over 14 days as a line of bars each, the work sent back
;; over 7 days.  An empty part says so in a line.  Ids as the crew's issue list
;; shows them.
;;
;; WHERE IT COMES FROM: the pulse's own figures, worked out as each message is,
;; its pane shown or not (`agent-workspace-pulse-figures': its app open, the
;; pulse on, else no message yet).  bd's histories it reads for its pane (what
;; was sent back, the oldest waiting) read for the topic too
;; (`agent-workspace-pulse-read': in the background, a few at a time, kept with
;; the pulse's, each read again only once it changed); all in, the messages
;; brought up to date.
;;
;; EDITED as the crew changes (its issues fetched, an agent's state, one
;; joining, leaving, renamed), as the Issues topic's are: while you're away (an
;; edit never notifies), every `agent-workspace-telegram-crew-pulse-interval'
;; seconds at most, nothing changed no edit, none while the bot's queue is long;
;; back at Emacs, each saying it's not updated since.  While you're away, looked
;; at again every `agent-workspace-telegram-crew-pulse--tick' seconds (how long
;; things have waited).
;;
;; /PULSE, anywhere in the group: the pulse as it is now, new messages where you
;; wrote, the first a reply to it (at Emacs too); in your chat with the bot,
;; each linked crew's.  No pulse (its app not open): why.
;;
;; THE CREW CLOSED: each message says so
;; (agent-workspace-telegram-crew-listing.el), the topic closed; back, reopened,
;; each brought up to date.  `agent-workspace-telegram-crew-pulse' nil: no Pulse
;; topic.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-issues)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-colour "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")
(declare-function agent-workspace-issues-data "agent-workspace-issues")
(declare-function agent-workspace-pulse-figures "agent-workspace-pulse")
(declare-function agent-workspace-pulse-read "agent-workspace-pulse")
(declare-function agent-workspace-no-pulse-reason "agent-workspace-pulse")
(defvar agent-workspace-stall-minutes)

(defconst agent-workspace-telegram-crew-pulse--tick 300
  "Seconds between two looks at the messages while you're away, nothing changed:
how long things have waited.")

(defconst agent-workspace-telegram-crew-pulse--most-sent-back 10
  "The issues sent back the Cost message lists at most (the rest counted).")

(defconst agent-workspace-telegram-crew-pulse--bars "▁▂▃▄▅▆▇█"
  "A day's bar, from none to the most of the days shown.")

(defconst agent-workspace-telegram-crew-pulse--soon 5
  "Seconds after which the messages are looked at again.
While the crew's log is still read.")

(defvar agent-workspace-telegram-crew-pulse--again (make-hash-table :test #'equal)
  "Each crew's next look at its messages while its log is read:
PROJECT → its timer.")

(defvar agent-workspace-telegram-crew-pulse--reading (make-hash-table :test #'equal)
  "Each crew's bd histories being read for its Pulse topic, waited for:
PROJECT → a token of its own, the reading's
\(`agent-workspace-telegram-crew-pulse-- read').")

;; ITS MESSAGES
(defun agent-workspace-telegram-crew-pulse--handles (project)
  "PROJECT's messages in its Pulse topic, in order:
\(PROJECT . now), (PROJECT . flow), (PROJECT . cost); none if its crew isn't
open in Emacs, or agent-workspace has no pulse."
  (and (fboundp 'agent-workspace-pulse-figures)
       (member project (agent-workspace-crews))
       (list (cons project 'now) (cons project 'flow) (cons project 'cost))))

(defun agent-workspace-telegram-crew-pulse--member-p (handle)
  "Non-nil if HANDLE's message is still one of its crew's."
  (member handle (agent-workspace-telegram-crew-pulse--handles (car handle))))

;; ITS FIGURES
(defun agent-workspace-telegram-crew-pulse--missing (project)
  "Why PROJECT has no pulse now, in words, or nil if it has one.
See `agent-workspace-no-pulse-reason'."
  (if (fboundp 'agent-workspace-no-pulse-reason)
      (agent-workspace-no-pulse-reason project)
    "agent-workspace has no pulse"))

(defun agent-workspace-telegram-crew-pulse--figures (project)
  "PROJECT's pulse's figures as its app works them out now.
Its pane shown or not (`agent-workspace-pulse-figures'), and :prefix,
the project's issue prefix.  nil without a pulse
\(`agent-workspace-telegram-crew-pulse--missing')."
  (unless (agent-workspace-telegram-crew-pulse--missing project)
    (append (list :prefix (plist-get (agent-workspace-issues-data project) :prefix))
            (agent-workspace-pulse-figures project))))

;; BD'S HISTORIES
(defun agent-workspace-telegram-crew-pulse--read (project)
  "The bd histories PROJECT's pulse lacks read for its Pulse topic.
In the background, as its pane reads them, its app shown or not
\(`agent-workspace-pulse-read').  All in, the messages brought up to date if one
came in (bd failing for all: left as they are, else each update would
read them again).  Waited for once while a reading runs; none running (all
read meanwhile, its pane closed), no longer waited for."
  (when (fboundp 'agent-workspace-pulse-read)
    (let* ((waited (gethash project agent-workspace-telegram-crew-pulse--reading))
           (token (or waited (list project)))
           (running (agent-workspace-pulse-read
                     project
                     (unless waited
                       (lambda (read)
                         (when (eq (gethash project agent-workspace-telegram-crew-pulse--reading) token)
                           (remhash project agent-workspace-telegram-crew-pulse--reading)
                           (when (> read 0)
                             (agent-workspace-telegram-crew-pulse--update project))))))))
      (if running
          (puthash project token agent-workspace-telegram-crew-pulse--reading)
        (remhash project agent-workspace-telegram-crew-pulse--reading)))))

(defun agent-workspace-telegram-crew-pulse--reading-p (project)
  "Non-nil while bd's histories are read for PROJECT's Pulse topic."
  (and (gethash project agent-workspace-telegram-crew-pulse--reading) t))

(defun agent-workspace-telegram-crew-pulse--stop-reading (&optional project)
  "The histories read for PROJECT's Pulse topic (default: every crew's)
no longer waited for: once they're in, nothing done for the topic."
  (if project
      (remhash project agent-workspace-telegram-crew-pulse--reading)
    (clrhash agent-workspace-telegram-crew-pulse--reading)))

;; ITS WORDS
(defun agent-workspace-telegram-crew-pulse--duration (seconds &optional coarse)
  "SECONDS as the pulse says a time: <1m, 15m, 1h 4m, 9h, 2d 3h.  COARSE:
its first unit alone, 1h, 2d."
  (let ((m (round seconds 60)))
    (cond ((< m 1) "&lt;1m")
          ((< m 60) (format "%dm" m))
          ((< m 1440) (if (or coarse (zerop (% m 60)))
                          (format "%dh" (/ m 60))
                        (format "%dh %dm" (/ m 60) (% m 60))))
          (t (let ((h (/ m 60)))
               (if (or coarse (zerop (% h 24)))
                   (format "%dd" (/ h 24))
                 (format "%dd %dh" (/ h 24) (% h 24))))))))

(defun agent-workspace-telegram-crew-pulse--estimate (seconds)
  "SECONDS as the pulse forecasts a time, to the nearest 5 minutes: ~1h 10m."
  (concat "~" (agent-workspace-telegram-crew-pulse--duration (* 300 (max 1 (round seconds 300))))))

(defun agent-workspace-telegram-crew-pulse--money (cost currency)
  "COST in CURRENCY as the pulse says it: $12.40, 3.10 EUR."
  (if (member currency '(nil "USD"))
      (format "$%.2f" cost)
    (format "%.2f %s" cost currency)))

(defun agent-workspace-telegram-crew-pulse--tokens (n)
  "N tokens, short: 950, 12k, 1.2M, 3.4B."
  (cond ((< n 1000) (format "%d" n))
        ((< n 999500) (format "%dk" (round n 1000)))
        ((< n 999500000) (format "%.1fM" (/ n 1e6)))
        (t (format "%.1fB" (/ n 1e9)))))

(defun agent-workspace-telegram-crew-pulse--plural (role)
  "ROLE's agents, said of them all: reviewers; security as it is."
  (if (string-match-p "[sy]\\'" role) role (concat role "s")))

(defun agent-workspace-telegram-crew-pulse--colour (agent)
  "AGENT's colour as an emoji."
  (or (cdr (assoc (agent-workspace-agent-colour agent) agent-workspace-telegram-crew-board--colours)) "⚪"))

(defun agent-workspace-telegram-crew-pulse--agent (agent)
  "AGENT as the topic names it (HTML): its colour, its name in bold."
  (format "%s <b>%s</b>" (agent-workspace-telegram-crew-pulse--colour agent)
          (agent-workspace-telegram-crew-board--escape (agent-workspace-agent-name agent))))

(defun agent-workspace-telegram-crew-pulse--colours (names agents)
  "NAMES' colours, of AGENTS (the crew), side by side (HTML);
one gone from the crew, its name."
  (mapconcat (lambda (name)
               (if-let* ((agent (seq-find (lambda (agent) (equal (agent-workspace-agent-name agent) name)) agents)))
                   (agent-workspace-telegram-crew-pulse--colour agent)
                 (format " %s " (agent-workspace-telegram-crew-board--escape name))))
             names ""))

(defun agent-workspace-telegram-crew-pulse--id (id figures)
  "ID as the crew's issue list shows it, without FIGURES' :prefix (HTML)."
  (agent-workspace-telegram-crew-board--escape (agent-workspace-telegram-crew-issues--short id (plist-get figures :prefix))))

(defun agent-workspace-telegram-crew-pulse--title (title cut)
  "TITLE (HTML), CUT to that many columns if non-nil."
  (agent-workspace-telegram-crew-board--escape (agent-workspace-telegram-crew-board--cut title cut)))

(defun agent-workspace-telegram-crew-pulse--spread (pair known)
  "PAIR, (MEDIAN . P90) in seconds, in words: 25m (p90 2h 10m);
none, – once KNOWN (the closed issues fetched), … before."
  (if pair
      (format "%s (p90 %s)" (agent-workspace-telegram-crew-pulse--duration (car pair)) (agent-workspace-telegram-crew-pulse--duration (cdr pair)))
    (if known "–" "…")))

(defun agent-workspace-telegram-crew-pulse--clears (row)
  "When ROW's (a role's of the flow) issues clear, in words, or nil: ~1h 10m;
with one more agent too, ~1h 10m, ~35m with 2; none of its agents running, ~1h
10m with 1."
  (when-let* ((parts (delq nil (list (when-let* ((seconds (plist-get row :clears)))
                                       (agent-workspace-telegram-crew-pulse--estimate seconds))
                                     (when-let* ((more (plist-get row :clears-with)))
                                       (format "%s with %d" (agent-workspace-telegram-crew-pulse--estimate (cdr more)) (car more)))))))
    (string-join parts ", ")))

(defun agent-workspace-telegram-crew-pulse--bars (values)
  "VALUES (numbers) as a line of bars, one each: none ▁, the most █."
  (let ((most (apply #'max 0 values)))
    (mapconcat (lambda (value)
                 (string (aref agent-workspace-telegram-crew-pulse--bars
                               (if (or (<= value 0) (<= most 0))
                                   0
                                 (1+ (round (* 6 (/ (float value) most))))))))
               values "")))

;; NOW
(defun agent-workspace-telegram-crew-pulse--bottleneck (figures)
  "FIGURES' worst bottleneck, a line (HTML); none, said."
  (if-let* ((row (plist-get figures :bottleneck)))
      (let ((clears (agent-workspace-telegram-crew-pulse--clears row)))
        (format "⚠️ <b>Bottleneck</b> · %s: %d waiting, oldest %s%s"
                (agent-workspace-telegram-crew-board--escape (agent-workspace-telegram-crew-pulse--plural (plist-get row :role)))
                (plist-get row :ready)
                (agent-workspace-telegram-crew-pulse--duration (or (plist-get row :oldest) 0) t)
                (if clears (concat ", clears in " clears) "")))
    "No bottleneck: no role's ready issues wait with all its agents busy."))

(defun agent-workspace-telegram-crew-pulse--stalls (figures)
  "FIGURES' agents stalled, the longest first, their lines (HTML):
its colour and name, its issue, for how long; what it's on, how long that
usually takes.  None, said."
  (let ((stalls (plist-get figures :stalls)))
    (if (not stalls)
        (let ((minutes (bound-and-true-p agent-workspace-stall-minutes)))
          (if (and (numberp minutes) (= minutes 0))
              "🚧 Stalls aren't told: agent-workspace-stall-minutes is 0."
            (format "🚧 No stalls: no agent's work has stalled%s."
                    (if (numberp minutes) (format " (%d minutes without progress)" minutes) ""))))
      (concat (format "🚧 <b>Stalled</b> · %d %s\n" (length stalls) (if (= (length stalls) 1) "agent" "agents"))
              (mapconcat (lambda (stall)
                           (let ((on (agent-workspace-telegram-crew-board--cut (plist-get stall :on) 120))
                                 (usual (plist-get stall :usual)))
                             (concat (format "%s · %s · %s"
                                             (agent-workspace-telegram-crew-pulse--agent (plist-get stall :agent))
                                             (agent-workspace-telegram-crew-pulse--id (plist-get stall :issue) figures)
                                             (agent-workspace-telegram-crew-pulse--duration (plist-get stall :seconds)))
                                     (if (or (not (string-empty-p on)) usual)
                                         (format "\n↳ %s%s" (agent-workspace-telegram-crew-board--escape on)
                                                 (if usual
                                                     (format "%susually %s" (if (string-empty-p on) "" " · ")
                                                             (agent-workspace-telegram-crew-pulse--duration usual))
                                                   ""))
                                       ""))))
                         stalls "\n")))))

(defun agent-workspace-telegram-crew-pulse--hands (figures)
  "FIGURES' hands waiting on you, the longest first, their lines (HTML):
how many, the longest; each its agent's colour and name, how long, what
it asks.  None, said."
  (let ((raised (plist-get figures :raised))
        (longest (plist-get (plist-get figures :you) :longest)))
    (if (not raised)
        "✋ Nothing waits on you."
      (concat (format "✋ <b>Waiting on you</b> · %d%s\n" (length raised)
                      (if longest (concat " · longest " (agent-workspace-telegram-crew-pulse--duration longest)) ""))
              (mapconcat (pcase-lambda (`(,agent . ,seconds))
                           (let ((asks (agent-workspace-telegram-crew-board--cut (ignore-errors (agent-workspace-state-text agent)) 120)))
                             (format "%s · %s%s" (agent-workspace-telegram-crew-pulse--agent agent)
                                     (agent-workspace-telegram-crew-pulse--duration seconds)
                                     (if (string-empty-p asks) "" (concat ": " (agent-workspace-telegram-crew-board--escape asks))))))
                         raised "\n")))))

(defun agent-workspace-telegram-crew-pulse--now-text (figures)
  "The Now message from FIGURES (Telegram's HTML)."
  (let ((known (plist-get figures :known))
        (busiest (plist-get figures :busiest)))
    (string-join
     (list "📈 <b>Now</b>"
           (concat (format "✅ <b>%d</b> closed today · %s in 7 days%s"
                           (plist-get figures :today) (if known (plist-get figures :week) "…")
                           (if busiest (format " · busiest %s: %d" (car busiest) (cdr busiest)) ""))
                   "\n⏱ Claimed → closed: " (agent-workspace-telegram-crew-pulse--spread (plist-get figures :claimed) known)
                   "\n📥 Filed → closed: " (agent-workspace-telegram-crew-pulse--spread (plist-get figures :filed) known))
           (format "▶️ %d working · 💤 %d napping · ✋ %d with a hand raised"
                   (plist-get figures :working) (plist-get figures :nap) (plist-get figures :hand))
           (agent-workspace-telegram-crew-pulse--bottleneck figures)
           (agent-workspace-telegram-crew-pulse--stalls figures)
           (agent-workspace-telegram-crew-pulse--hands figures))
     "\n\n")))

;; FLOW BY ROLE
(defun agent-workspace-telegram-crew-pulse--role (row figures)
  "ROW, a role's of FIGURES' flow, its line (HTML):
its name (⚠️ the bottleneck's), its agents' colours and how many are busy of
all, its issues ready, in progress and closed today, its median, its oldest
waiting, when its issues clear; those it has."
  (let ((members (plist-get row :members)))
    (string-join
     (delq nil
           (list (concat "<b>" (agent-workspace-telegram-crew-board--escape (plist-get row :role)) "</b>"
                         (if (eq row (plist-get figures :bottleneck)) " ⚠️" ""))
                 (if members
                     (format "%s %d/%d busy"
                             (mapconcat #'agent-workspace-telegram-crew-pulse--colour members "")
                             (plist-get row :busy) (plist-get row :agents))
                   "no agents")
                 (format "%d ready" (plist-get row :ready))
                 (format "%d working" (plist-get row :working))
                 (format "%d done today" (plist-get row :done))
                 (and (plist-get row :median)
                      (concat "median " (agent-workspace-telegram-crew-pulse--duration (plist-get row :median))))
                 (and (plist-get row :oldest)
                      (concat "oldest waiting " (agent-workspace-telegram-crew-pulse--duration (plist-get row :oldest))))
                 (and (agent-workspace-telegram-crew-pulse--clears row)
                      (concat "clears in " (agent-workspace-telegram-crew-pulse--clears row)))))
     " · ")))

(defun agent-workspace-telegram-crew-pulse--flow-text (figures)
  "The Flow by role message from FIGURES (Telegram's HTML):
a line per role, in its roles' order."
  (let ((rows (plist-get figures :roles)))
    (concat (format "🔀 <b>Flow by role</b> · %d %s\n\n" (length rows) (if (= (length rows) 1) "role" "roles"))
            (if rows
                (mapconcat (lambda (row) (agent-workspace-telegram-crew-pulse--role row figures)) rows "\n\n")
              "No role has agents or issues."))))

;; COST
(defun agent-workspace-telegram-crew-pulse--by-role (figures money)
  "FIGURES' tokens and cost by role, today and over 7 days, then all of them:
its lines (HTML), MONEY saying a cost.  None logged, said."
  (let* ((usage (plist-get (plist-get figures :log) :usage))
         (roles (plist-get usage :roles))
         (agents (plist-get figures :agents))
         (line (lambda (name tokens-today cost-today tokens cost)
                 (format "%s: %s (%s) · %s (%s)" name (funcall money cost-today)
                         (agent-workspace-telegram-crew-pulse--tokens tokens-today)
                         (funcall money cost) (agent-workspace-telegram-crew-pulse--tokens tokens)))))
    (if (not roles)
        "No turns logged in the last 7 days."
      (concat "<b>By role</b> · today · 7 days\n"
              (mapconcat (pcase-lambda (`(,role ,tokens-today ,cost-today ,tokens ,cost ,names))
                           (funcall line (concat "<b>" (agent-workspace-telegram-crew-board--escape (or role "no role")) "</b> "
                                                 (agent-workspace-telegram-crew-pulse--colours names agents))
                                    tokens-today cost-today tokens cost))
                         roles "\n")
              "\n"
              (funcall line "all"
                       (apply #'+ (mapcar (lambda (row) (nth 1 row)) roles))
                       (apply #'+ (mapcar (lambda (row) (nth 2 row)) roles))
                       (apply #'+ (mapcar (lambda (row) (nth 3 row)) roles))
                       (apply #'+ (mapcar (lambda (row) (nth 4 row)) roles)))))))

(defun agent-workspace-telegram-crew-pulse--costliest (figures money cut)
  "FIGURES' issues that cost the most over 7 days, their lines (HTML):
its id, its cost and tokens, its agents' colours, its title (CUT to that
many columns if non-nil).  MONEY says a cost.  None, nil."
  (when-let* ((costs (plist-get figures :costs)))
    (let ((index 0))
      (concat "<b>Costliest issues</b> · 7 days\n"
              (mapconcat (pcase-lambda (`(,id ,title ,tokens ,cost ,names))
                           (let ((who (agent-workspace-telegram-crew-pulse--colours names (plist-get figures :agents)))
                                 (title (and id title (not (string-empty-p title))
                                             (agent-workspace-telegram-crew-pulse--title title cut))))
                             (format "%d. %s"
                                     (cl-incf index)
                                     (string-join
                                      (delq nil (list (if id (concat "<b>" (agent-workspace-telegram-crew-pulse--id id figures) "</b>")
                                                        "no issue")
                                                      (funcall money cost) (agent-workspace-telegram-crew-pulse--tokens tokens)
                                                      (and (not (string-empty-p (concat who title)))
                                                           (string-join (delq nil (list (and (not (string-empty-p who)) who)
                                                                                        title))
                                                                        " "))))
                                      " · "))))
                         costs "\n")))))

(defun agent-workspace-telegram-crew-pulse--days (figures money)
  "FIGURES' cost and issues closed a day over its days, as bars (HTML).
A line of bars each, the days they span on top.  MONEY says a cost."
  (let ((days (plist-get figures :days))
        (costs (plist-get figures :cost-days)))
    (when days
      (concat (format "<b>%d days</b> · %s → %s\n" (length days)
                      (agent-workspace-telegram-crew-board--escape (car (car days)))
                      (agent-workspace-telegram-crew-board--escape (car (car (last days)))))
              (if (plist-get figures :log)
                  (format "💵 %s %s\n" (agent-workspace-telegram-crew-pulse--bars (mapcar #'cdr costs))
                          (funcall money (apply #'+ (mapcar #'cdr costs))))
                "💵 …\n")
              (if (plist-get figures :known)
                  (format "✅ %s %d closed" (agent-workspace-telegram-crew-pulse--bars (mapcar #'cdr days))
                          (apply #'+ (mapcar #'cdr days)))
                "✅ …")))))

(defun agent-workspace-telegram-crew-pulse--sent-back (figures cut reading)
  "FIGURES' work sent back over 7 days, the newest first, its lines (HTML):
when, the issue, from which role to which, its title (CUT to that many columns
if non-nil); the first `agent-workspace-telegram-crew-pulse--most-sent-back',
how many more said.  READING: bd's histories still being read (so said, and … if
none yet).  None, said."
  (let* ((returns (plist-get figures :returns))
         (shown (seq-take returns agent-workspace-telegram-crew-pulse--most-sent-back)))
    (concat (format "<b>Sent back</b> · 7 days%s" (if reading " · reading bd's history…" (format " · %d" (length returns))))
            "\n"
            (cond (returns
                   (concat (mapconcat (pcase-lambda (`(,time ,id ,title ,from ,to))
                                        (format "• %s · <b>%s</b> %s → %s%s"
                                                (format-time-string "%a %H:%M" time)
                                                (agent-workspace-telegram-crew-pulse--id id figures)
                                                (agent-workspace-telegram-crew-board--escape from)
                                                (agent-workspace-telegram-crew-board--escape to)
                                                (if (and title (not (string-empty-p title)))
                                                    (concat ": " (agent-workspace-telegram-crew-pulse--title title cut))
                                                  "")))
                                      shown "\n")
                           (if (> (length returns) (length shown))
                               (format "\n… and %d more" (- (length returns) (length shown)))
                             "")))
                  ((or reading (not (plist-get figures :known))) "…")
                  (t "Nothing sent back in the last 7 days.")))))

(defun agent-workspace-telegram-crew-pulse--cost-text (figures cut reading)
  "The Cost message from FIGURES (Telegram's HTML)
its titles CUT to that many columns (nil: whole).  READING: bd's histories still
being read for the topic (the pulse's own reading them, FIGURES' :reading, too)."
  (let* ((reading (or reading (plist-get figures :reading)))
         (usage (plist-get (plist-get figures :log) :usage))
         (spent (plist-get figures :spent))
         (currency (or (plist-get usage :currency) (nth 2 spent)))
         (money (lambda (cost) (agent-workspace-telegram-crew-pulse--money cost currency))))
    (string-join
     (delq nil
           (list (concat "💰 <b>Cost</b>" (if (plist-get figures :log-reading) " · reading the log…" ""))
                 (format "Today: <b>%s</b> · %s tokens" (funcall money (or (nth 1 spent) 0))
                         (agent-workspace-telegram-crew-pulse--tokens (or (nth 0 spent) 0)))
                 (agent-workspace-telegram-crew-pulse--by-role figures money)
                 (agent-workspace-telegram-crew-pulse--costliest figures money cut)
                 (agent-workspace-telegram-crew-pulse--days figures money)
                 (agent-workspace-telegram-crew-pulse--sent-back figures cut reading)))
     "\n\n")))

(defun agent-workspace-telegram-crew-pulse--fit (text)
  "TEXT (Telegram's HTML, each line whole)
its last lines left out where it's too long for a message, … said instead."
  (if (< (length text) 3800)
      text
    (concat (substring text 0 (or (cl-position ?\n text :end 3780 :from-end t)
                                  ;; No line's end: cut anywhere.
                                  3780))
            "\n…")))

(defun agent-workspace-telegram-crew-pulse-text (part figures &optional reading)
  "FIGURES' PART (now, flow, cost) as its message says it (Telegram's HTML)
within a message's length: the titles whole, cut where too long; too long still,
its last lines left out.  READING: bd's histories still being read for it."
  (agent-workspace-telegram-crew-pulse--fit
   (pcase part
     ('now (agent-workspace-telegram-crew-pulse--now-text figures))
     ('flow (agent-workspace-telegram-crew-pulse--flow-text figures))
     (_ (cl-loop for cut in '(nil 72 36)
                 for text = (agent-workspace-telegram-crew-pulse--cost-text figures cut reading)
                 when (or (eql cut 36) (< (length text) 3800))
                 return text)))))

(defun agent-workspace-telegram-crew-pulse--body (handle _chat)
  "HANDLE's message (Telegram's HTML)
or nil while its crew has no pulse (its app not open).  bd's histories it lacks
read meanwhile; its log still being read, looked at again."
  (when-let* ((project (car handle))
              (figures (agent-workspace-telegram-crew-pulse--figures project)))
    (agent-workspace-telegram-crew-pulse--read project)
    (when (plist-get figures :log-reading)
      (agent-workspace-telegram-crew-pulse--again project))
    (agent-workspace-telegram-crew-pulse-text (cdr handle) figures (agent-workspace-telegram-crew-pulse--reading-p project))))

(defun agent-workspace-telegram-crew-pulse--again (project)
  "PROJECT's messages looked at again soon, its log read by then.
In `agent-workspace-telegram-crew-pulse--soon' seconds, once however
often asked meanwhile."
  (unless (timerp (gethash project agent-workspace-telegram-crew-pulse--again))
    (puthash project (run-at-time agent-workspace-telegram-crew-pulse--soon nil
                                  (lambda ()
                                    (remhash project agent-workspace-telegram-crew-pulse--again)
                                    (agent-workspace-telegram-crew-pulse--update project)))
             agent-workspace-telegram-crew-pulse--again)))

(agent-workspace-telegram-crew-listing-define
 'pulse
 :title "Pulse"
 :icon "5350305691942788490"            ; 📈
 :prop :pulse
 :on (lambda () agent-workspace-telegram-crew-pulse)
 :interval (lambda () agent-workspace-telegram-crew-pulse-interval)
 :tick agent-workspace-telegram-crew-pulse--tick
 :test #'equal
 :handles #'agent-workspace-telegram-crew-pulse--handles
 :key (lambda (handle) (symbol-name (cdr handle)))
 :project #'car
 :member-p #'agent-workspace-telegram-crew-pulse--member-p
 :body #'agent-workspace-telegram-crew-pulse--body)

;; /PULSE
(defun agent-workspace-telegram-crew-pulse-texts (project)
  "PROJECT's pulse as /pulse sends it now:
its messages' texts (Telegram's HTML), the first headed by its crew's name and
the time; nil without a pulse.  bd's histories it lacks read meanwhile."
  (when-let* ((figures (agent-workspace-telegram-crew-pulse--figures project)))
    (agent-workspace-telegram-crew-pulse--read project)
    (let ((reading (agent-workspace-telegram-crew-pulse--reading-p project)))
      (cons (concat (format "<b>%s</b> · pulse at %s\n\n"
                            (agent-workspace-telegram-crew-board--escape (agent-workspace-telegram-crew-name project))
                            (format-time-string "%H:%M"))
                    (agent-workspace-telegram-crew-pulse-text 'now figures reading))
            (mapcar (lambda (part) (agent-workspace-telegram-crew-pulse-text part figures reading)) '(flow cost))))))

(defun agent-workspace-telegram-crew-pulse-send (project chat &optional thread reply-to)
  "PROJECT's pulse as it is now, new messages in CHAT (its topic THREAD)
the first a reply to message REPLY-TO there; without one, why, said there."
  (let ((texts (agent-workspace-telegram-crew-pulse-texts project))
        (reply (and reply-to (list :reply_parameters (list :message_id reply-to :allow_sending_without_reply t)))))
    (dolist (text (or texts (list (format "No pulse for %s: %s."
                                          (agent-workspace-telegram-crew-board--escape (agent-workspace-telegram-crew-name project))
                                          (agent-workspace-telegram-crew-pulse--missing project)))))
      (agent-workspace-telegram-bot--enqueue
       "sendMessage"
       (append (list :chat_id chat :text text :parse_mode "HTML" :link_preview_options '(:is_disabled t))
               (and thread (list :message_thread_id thread))
               reply)
       #'ignore)
      (setq reply nil))))

(defconst agent-workspace-telegram-crew-pulse--regexp
  "\\`/pulse\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-.*\\)?\\'"
  "/pulse.")

(defun agent-workspace-telegram-crew-pulse--command-h (message &optional _about)
  "Your MESSAGE, /pulse:
in a linked group, its crew's pulse, new messages where you wrote, the first a
reply to it; in your chat with the bot, each linked crew's.  Non-nil if it was
one (`agent-workspace-telegram-bot-message-functions')."
  (when (string-match-p agent-workspace-telegram-crew-pulse--regexp (string-trim (or (plist-get message :text) "")))
    (let* ((chat (plist-get (plist-get message :chat) :id))
           (project (agent-workspace-telegram-group-crew chat))
           (id (plist-get message :message_id)))
      (cond (project (agent-workspace-telegram-crew-pulse-send project chat (plist-get message :message_thread_id) id))
            ((not (agent-workspace-telegram-groups--read))
             (agent-workspace-telegram-bot-say "No crew of yours is linked to a group: /pulse shows a linked crew's pulse."))
            (t (dolist (link (agent-workspace-telegram-groups--read))
                 (agent-workspace-telegram-crew-pulse-send (car link) (agent-workspace-telegram-bot-chat) nil id)))))
    t))

(add-hook 'agent-workspace-telegram-bot-message-functions #'agent-workspace-telegram-crew-pulse--command-h -55)

;; WHEN IT CHANGES
(defun agent-workspace-telegram-crew-pulse--update (project &optional now)
  "PROJECT's messages in its Pulse topic brought up to date soon (NOW: at once)."
  (when (agent-workspace-telegram-crew-listing-on-p 'pulse)
    (dolist (handle (agent-workspace-telegram-crew-pulse--handles project))
      (agent-workspace-telegram-crew-listing-update 'pulse handle now))))

(defun agent-workspace-telegram-crew-pulse--fetched-h (project data)
  "PROJECT's issues just fetched, DATA: its messages brought up to date.
In `agent-workspace-issues-fetched-functions'; unless bd failed."
  (unless (plist-get data :error)
    (agent-workspace-telegram-crew-pulse--update project)))

(defun agent-workspace-telegram-crew-pulse--state-h (agent _old _new)
  "AGENT's state changed (`agent-workspace-state-change-functions'):
its crew's messages brought up to date."
  (agent-workspace-telegram-crew-pulse--update (agent-workspace-agent-project agent)))

(defun agent-workspace-telegram-crew-pulse--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'):
its crew back (or it joined), the topic reopened, its messages brought up to
date at once; else soon."
  (agent-workspace-telegram-crew-pulse--update (agent-workspace-agent-project agent) (eq what 'created)))

(defun agent-workspace-telegram-crew-pulse--renamed-h (agent _was)
  "AGENT renamed (`agent-workspace-renamed-functions'):
its crew's messages brought up to date."
  (agent-workspace-telegram-crew-pulse--update (agent-workspace-agent-project agent)))

(defun agent-workspace-telegram-crew-pulse--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'):
its histories no longer read; each of its messages saying so, the topic closed.
An error only said: the crew closes all the same."
  (with-demoted-errors "Telegram's Pulse topic: %S"
    (unwind-protect
        (when (agent-workspace-telegram-crew-listing-on-p 'pulse)
          (dolist (message (plist-get (agent-workspace-telegram-crew-listing-kept 'pulse project) :messages))
            (agent-workspace-telegram-crew-listing-closed 'pulse (cons project (intern (car message))))))
      ;; After them: working their text out may have started a reading.
      (agent-workspace-telegram-crew-pulse--stop-reading project)
      (when (timerp (gethash project agent-workspace-telegram-crew-pulse--again))
        (cancel-timer (gethash project agent-workspace-telegram-crew-pulse--again)))
      (remhash project agent-workspace-telegram-crew-pulse--again))))

(defun agent-workspace-telegram-crew-pulse--forgotten-h ()
  "The bot forgotten: no history read for it any more, no look to come."
  (agent-workspace-telegram-crew-pulse--stop-reading)
  (maphash (lambda (_project timer) (when (timerp timer) (cancel-timer timer))) agent-workspace-telegram-crew-pulse--again)
  (clrhash agent-workspace-telegram-crew-pulse--again))

(add-hook 'agent-workspace-telegram-bot-forgotten-functions #'agent-workspace-telegram-crew-pulse--forgotten-h)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh): each
;; linked crew's messages brought up to date now.
(when (agent-workspace-telegram-bot-polling-p)
  (agent-workspace-telegram-crew-listing-catch-up 'pulse))

(provide 'agent-workspace-telegram-crew-pulse)

;;; agent-workspace-telegram-crew-pulse.el ends here
