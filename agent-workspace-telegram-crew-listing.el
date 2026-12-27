;;; agent-workspace-telegram-crew-listing.el --- A listing topic in a crew's group: its messages kept  -*- lexical-binding: t; -*-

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

;; A listing topic in a crew's group: the Agents topic
;; (agent-workspace-telegram-crew-agents.el), the Monitors topic
;; (agent-workspace-telegram-crew-monitors.el), each defined with
;; `agent-workspace-telegram-crew-listing-define'.  Loaded by
;; agent-workspace-telegram-parts.el, before them.  The Activity topic
;; (agent-workspace-telegram-crew-room.el) is one without items: the topic alone
;; (made, kept, given its icon), its lines sent by
;; agent-workspace-telegram-crew-room.el.
;;
;; In a linked group (agent-workspace-telegram-groups.el), a topic of its own
;; (its title, its :icon if it has one): made with its first message, left open
;; when the crew closes; the same topic after Emacs restarts (kept with the
;; link, under its own key).  A topic made without its
;; icon (before the listing had one) given it as the bot starts or this is
;; loaded, at Emacs too, its messages kept.  In it, a message per item of the
;; crew (an agent, a monitor), in the crew's order, never pinned, posted without
;; a notification, with its buttons if it has any.  An item added: its message,
;; at the end; gone: deleted.
;;
;; EDITED WHILE YOU'RE AWAY (`agent-workspace-telegram-presence-function': away
;; or quiet, as an edit never notifies): an item's change edits its message,
;; every :tick seconds too if the listing has one (for how long).  Back at
;; Emacs: each edited once, as it is then, ending with "not updated since HH:MM:
;; you're at Emacs", and no longer edited; away again, each brought up to date
;; at once.  A listing with :stamp ends each message with "no change since
;; HH:MM" meanwhile: when its text last changed (kept with it, an edit for its
;; footer alone aside), its day too if not today (18 Dec
;; 08:52).
;;
;; BATCHED: at most one edit a message every :interval seconds, showing the item
;; as it is then; one on its way, the next waits for it.  Nothing changed (its
;; text as last sent, kept with the link, its stamp aside): no edit.  While the
;; bot's queue is longer than `agent-workspace-telegram-crew-backlog', none goes
;; (the next shows the latest): your answers and hands first.
;;
;; LOADED INTO A RUNNING EMACS (scripts/config-reload.sh), its bot started: each
;; linked crew's messages brought up to date at once, in the crew's order, as
;; when the bot starts (the same ones, edited if changed).  A listing with
;; :prune: the messages of items gone meanwhile deleted
;; (`agent-workspace-telegram-crew-listing-prune', which its file calls as a
;; crew opens too).
;;
;; AN ITEM ENDED (`agent-workspace-telegram-crew-listing-end': a temporary
;; monitor): its message edited once more to say so, its buttons gone, ending
;; with "this message is deleted at HH:MM"; kept with the link till then (not
;; pruned), deleted then, after Emacs restarts too (as its crew opens or the bot
;; starts, once that time has come).  The item back meanwhile (made again, the
;; same key): that message is its again, edited.  A message the topic has beside
;; its items (the Requests topic's answered requests:
;; agent-workspace-telegram-crew-requests.el), kept and deleted at its time the
;; same way (`agent-workspace-telegram-crew-listing-delete-at').
;;
;; THE CREW CLOSED: each message edited to end with "not updated since HH:MM:
;; its crew is closed in Emacs", its buttons gone (an ended one's left as it
;; is); the topic left open.  Closing it would only add its lock (you, an admin,
;; still write there) and Telegram's line for each close and reopen ("closed
;; the topic"), two each time the crew closes and opens again.  Back (Emacs
;; started again too): each message (the same ones, kept by the item's key with
;; the link) brought up to date.  A topic kept closed (closed with its crew, as
;; it was before) reopened once, as it's next used.
;;
;; ONE THAT COMES FIRST (:first, the crew's own message in the Agents topic).
;; Telegram shows messages as they were posted and moves none, and a bot can't
;; delete one older than 48 hours.  So one posted after others (the topic older
;; than it, or it was posted again) takes the oldest one's ID, and those before
;; it one further each; every message whose owner changed is then edited, which
;; notifies nobody.  Only while no call of theirs is on its way: an edit sent
;; for an ID's owner before could arrive after the new one's.
;;
;; TOO OLD TO DELETE: a bot can't delete a message older than 48 hours, but can
;; edit it.  Refused so, a message is edited once to one line saying its item is
;; gone ("standup: removed", the listing's :name for it), its buttons gone;
;; nothing said in Emacs, not tried again.  Its item back: a new message.
;;
;; GONE IN TELEGRAM: a message deleted there (its edit not found), posted again;
;; the topic deleted (a message to it refused), made again with its messages.
;; Telegram refusing to make it (the bot no longer an admin, the group's topics
;; off): said once in Emacs, nothing goes to General, not asked again until the
;; group is linked again, an agent's topic is made there, or the bot starts.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-live)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)

(defvar agent-workspace-telegram-crew-listings nil
  "The listing topics, in the order they were defined: (NAME . PLIST)...
PLIST what `agent-workspace-telegram-crew-listing-define' was given, and its
calls: :runs, each message's, by its item's handle (a plist: :timer its next
look's, :busy non-nil while a call of it is on its way, :again non-nil \(now: at
once) if its item changed meanwhile, :force non-nil to edit it while you're at
Emacs too, :sent when it was last sent, a `float-time'); :waiting, the crews
whose topic is being made or reopened (PROJECT → the functions waiting for it);
:refused, the groups where Telegram refused to make it, said once each;
:iconing, the topics (CHAT . THREAD) whose icon was asked for, not given yet;
:ticker, while you're away, each message looked at again every :tick seconds;
:endings, the messages of items ended, their deletion's timer by (PROJECT .
KEY).")

(defun agent-workspace-telegram-crew-listing-define (name &rest props)
  "The listing topic NAME (a symbol), as PROPS say:
:title, its topic's name; :icon, its topic's icon, a custom emoji's id
\(a string, one of Telegram's topic icons: getForumTopicIconStickers),
nil for Telegram's own; :prop, its key in the group's link
\(agent-workspace-telegram-groups.el); :on, a function: non-nil if linked crews
have it (its package there, its variable on); :interval, a function: the seconds
between two edits of a message, at least; :tick, the seconds between two looks
at each message while you're away, nil for none; :test, its handles' (`eq' by
default); :handles, a function of a project: its items' handles, in order (none
ever: the topic alone, what follows not needed); :key, a function of a handle:
its item's name in the topic, a string; :project, a function of a handle: its
project; :name, nil or a function of a key: what its item is called once it's
gone, its message too old to delete (nil: its key); :member-p, a function of a
handle: non-nil if its item is still in its crew; :body, a function of a
handle and the group's chat: its message's text (Telegram's HTML), nil if it's
gone; :keyboard, nil or a function of a handle: its message's
buttons (an inline keyboard, nil for none); :first, the key of the item whose
message comes first in the topic, nil for none (see
`agent-workspace-telegram-crew-listing--order'); :stamp, non-nil: \"no
change since HH:MM\" under each message meanwhile \(when its text last changed);
:prune, non-nil: brought up to date at once, the messages of items gone deleted
\(see `agent-workspace-telegram-crew-listing-prune').  Defined again (its file
loaded again): its calls kept."
  (let* ((was (alist-get name agent-workspace-telegram-crew-listings))
         (listing (append props
                          (list :runs (or (plist-get was :runs)
                                          (make-hash-table :test (or (plist-get props :test) #'eq)))
                                :waiting (or (plist-get was :waiting) (make-hash-table :test #'equal))
                                :endings (or (plist-get was :endings) (make-hash-table :test #'equal))
                                :refused (plist-get was :refused)
                                :iconing (plist-get was :iconing)
                                :ticker (plist-get was :ticker)))))
    (if was
        (setcdr (assq name agent-workspace-telegram-crew-listings) listing)
      (setq agent-workspace-telegram-crew-listings (append agent-workspace-telegram-crew-listings (list (cons name listing)))))
    name))

(defun agent-workspace-telegram-crew-listing--get (listing prop)
  "PROP of LISTING (its name)."
  (plist-get (alist-get listing agent-workspace-telegram-crew-listings) prop))

(defun agent-workspace-telegram-crew-listing--set (listing prop value)
  "PROP of LISTING (its name) now VALUE."
  (plist-put (alist-get listing agent-workspace-telegram-crew-listings) prop value))

(defun agent-workspace-telegram-crew-listing--call (listing prop &rest args)
  "LISTING's function PROP called with ARGS."
  (apply (agent-workspace-telegram-crew-listing--get listing prop) args))

;; KEPT WITH THE LINK
(defun agent-workspace-telegram-crew-listing-kept (listing project)
  "PROJECT's LISTING topic as kept:
\(:thread ID :closed BOOL :icon ICON :messages ((KEY :id ID :text TEXT :footer
KIND :buttons MARKUP :changed TIME :ending WHEN :moved MOVED)...) :crew STATE
:numbers NUMBERS), STATE and NUMBERS the crew's as its message says them
\(agent-workspace-telegram-crew-pause.el; the Agents topic's alone), BOOL
non-nil if it was closed with its crew (as it was before a crew closing left it
open: reopened as it's next used), ICON the icon it was given (nil:
Telegram's own), TEXT a message's text as last sent without its footer, KIND
that footer's (nil, here, closed, ending), MARKUP its buttons as last sent (an
inline keyboard, nil for none), TIME when that text was first sent \(a
`float-time'), WHEN when it's deleted, its item ended (a `float-time'; none for
an item still there), MOVED non-nil if ID was another item's, not edited to this
one's text yet."
  (agent-workspace-telegram-group-listing project (agent-workspace-telegram-crew-listing--get listing :prop)))

(defun agent-workspace-telegram-crew-listing--keep (listing project prop value)
  "PROP of PROJECT's LISTING topic now VALUE, kept."
  (agent-workspace-telegram-group-set-listing project (agent-workspace-telegram-crew-listing--get listing :prop)
                                  (plist-put (copy-sequence (agent-workspace-telegram-crew-listing-kept listing project))
                                             prop value)))

(defun agent-workspace-telegram-crew-listing-message (listing project key)
  "The message of PROJECT's item KEY in its LISTING topic:
\(:id ID :text TEXT :footer KIND :buttons MARKUP :changed TIME), or nil."
  (cdr (assoc key (plist-get (agent-workspace-telegram-crew-listing-kept listing project) :messages))))

(defun agent-workspace-telegram-crew-listing-put (listing project key message)
  "The message of PROJECT's item KEY in its LISTING topic now MESSAGE (nil:
none), kept."
  (let ((messages (assoc-delete-all key (copy-sequence (plist-get (agent-workspace-telegram-crew-listing-kept listing project)
                                                                  :messages)))))
    (agent-workspace-telegram-crew-listing--keep listing project :messages
                                     (if message (append messages (list (cons key message))) messages))))

(defun agent-workspace-telegram-crew-listing-topic-p (chat thread &optional listing)
  "Non-nil if THREAD is a listing topic of linked group CHAT.
LISTING's, if given."
  (when-let* ((thread)
              (project (agent-workspace-telegram-group-crew chat)))
    (seq-some (lambda (each)
                (equal (plist-get (agent-workspace-telegram-crew-listing-kept each project) :thread) thread))
              (if listing (list listing) (mapcar #'car agent-workspace-telegram-crew-listings)))))

(defun agent-workspace-telegram-crew-listing-key-of (listing project id)
  "The key of PROJECT's item whose message in its LISTING topic is ID, or nil."
  (car (seq-find (lambda (message) (equal (plist-get (cdr message) :id) id))
                 (plist-get (agent-workspace-telegram-crew-listing-kept listing project) :messages))))

;; ITS TEXT
(defun agent-workspace-telegram-crew-listing--time (time)
  "TIME (a `float-time') as a footer says it: 08:52 today, else 18 Dec 08:52."
  (format-time-string (if (equal (format-time-string "%F" time) (format-time-string "%F")) "%H:%M" "%-d %b %H:%M")
                      time))

(defun agent-workspace-telegram-crew-listing--footer (listing footer time)
  "The footer under a message of LISTING:
FOOTER (here, closed) why it's no longer updated; ending (its item ended), TIME
when it's deleted; nil, its stamp if it has one: TIME when its text last
changed.  TIME a `float-time', said 08:52 today, else 18 Dec 08:52."
  (let ((now (format-time-string "%H:%M")))
    (pcase footer
      ('here (format "\n\n<i>not updated since %s: you're at Emacs</i>" now))
      ('closed (format "\n\n<i>not updated since %s: its crew is closed in Emacs</i>" now))
      ('ending (format "\n\n<i>this message is deleted at %s</i>" (agent-workspace-telegram-crew-listing--time time)))
      (_ (if (agent-workspace-telegram-crew-listing--get listing :stamp)
             (format "\n\n<i>no change since %s</i>" (agent-workspace-telegram-crew-listing--time time))
           "")))))

(defun agent-workspace-telegram-crew-listing--changed (kept text)
  "When a message's text last changed, sent now as TEXT.
KEPT its message as kept (nil: none): KEPT's time if TEXT is its text,
else now."
  (or (and (equal text (plist-get kept :text)) (plist-get kept :changed))
      (float-time)))

(defun agent-workspace-telegram-crew-listing--markup (listing handle)
  "The buttons of HANDLE's message in its LISTING topic:
an inline keyboard, or nil if it has none."
  (when-let* ((keyboard (agent-workspace-telegram-crew-listing--get listing :keyboard)))
    (funcall keyboard handle)))

(defun agent-workspace-telegram-crew-listing--buttons (markup)
  "MARKUP (an inline keyboard, nil for none) as a call's params:
\(:reply_markup MARKUP), or nil."
  (and markup (list :reply_markup markup)))

;; WHEN
(defun agent-workspace-telegram-crew-listing-on-p (listing)
  "Non-nil if linked crews have their LISTING topic: on, the bot paired."
  (and (featurep 'agent-workspace-core) (agent-workspace-telegram-bot-paired-p)
       (agent-workspace-telegram-crew-listing--call listing :on)))

(defun agent-workspace-telegram-crew-listing--live-p ()
  "Non-nil if the messages are kept up to date: you're away (or quiet)."
  (not (eq (agent-workspace-telegram-presence) 'here)))

(defun agent-workspace-telegram-crew-listing--handles (listing &optional project)
  "LISTING's handles in PROJECT's crew (default: every crew open in Emacs)
those of crews linked to a group."
  (and (featurep 'agent-workspace-core)
       (mapcan (lambda (crew)
                 (and (agent-workspace-telegram-group crew)
                      (copy-sequence (agent-workspace-telegram-crew-listing--call listing :handles crew))))
               (if project
                   (and (member project (agent-workspace-crews)) (list project))
                 (agent-workspace-crews)))))

(defun agent-workspace-telegram-crew-listing--error (answer regexp)
  "Non-nil if ANSWER (Telegram's) is an error whose description matches REGEXP."
  (and answer (not (plist-get answer :ok))
       (string-match-p regexp (downcase (or (plist-get answer :description) "")))))

;; THE TOPIC
(defun agent-workspace-telegram-crew-listing-topic (listing project then)
  "PROJECT's LISTING topic, to THEN as (CHAT THREAD):
made first if it has none, reopened if closed, given its icon if it hasn't it.
THREAD nil: Telegram refused (once refused, not asked again until the group is
linked again, an agent's topic is made there or the bot starts), or the crew
isn't linked."
  (let* ((chat (agent-workspace-telegram-group project))
         (kept (and chat (agent-workspace-telegram-crew-listing-kept listing project)))
         (thread (plist-get kept :thread))
         (waiting (agent-workspace-telegram-crew-listing--get listing :waiting)))
    (cond ((not chat) (funcall then nil nil))
          ((and thread (not (plist-get kept :closed)))
           (agent-workspace-telegram-crew-listing--icon listing project)
           (funcall then chat thread))
          ((and (not thread) (member chat (agent-workspace-telegram-crew-listing--get listing :refused))) (funcall then chat nil))
          ((gethash project waiting) (push then (gethash project waiting)))
          (t (puthash project (list then) waiting)
             (if thread
                 (agent-workspace-telegram-crew-listing--reopen listing project chat thread)
               (agent-workspace-telegram-crew-listing--make listing project chat))))))

(defun agent-workspace-telegram-crew-listing--ready (listing project chat thread)
  "PROJECT's LISTING topic THREAD in CHAT ready (nil: refused):
given its icon if it hasn't it, those waiting told."
  (let* ((table (agent-workspace-telegram-crew-listing--get listing :waiting))
         (waiting (reverse (gethash project table))))
    (remhash project table)
    (agent-workspace-telegram-crew-listing--icon listing project)
    (dolist (then waiting)
      (funcall then chat thread))))

(defun agent-workspace-telegram-crew-listing--refuse (listing chat refused)
  "Group CHAT refused (REFUSED non-nil) LISTING's topic, or no longer."
  (let ((groups (delete chat (copy-sequence (agent-workspace-telegram-crew-listing--get listing :refused)))))
    (agent-workspace-telegram-crew-listing--set listing :refused (if refused (cons chat groups) groups))))

(defun agent-workspace-telegram-crew-listing--make (listing project chat)
  "PROJECT's LISTING topic made in group CHAT with its icon, kept.
Its messages before, gone with the topic before, forgotten.  Refused by
Telegram: said once in Emacs, not asked again meanwhile (see
`agent-workspace-telegram-crew-listing-topic'); no answer: asked again with the
next message."
  (let ((title (agent-workspace-telegram-crew-listing--get listing :title))
        (icon (agent-workspace-telegram-crew-listing--get listing :icon)))
    (agent-workspace-telegram-bot--enqueue
     "createForumTopic" (append (list :chat_id chat :name title) (and icon (list :icon_custom_emoji_id icon)))
     (lambda (answer)
       (let* ((thread (plist-get (plist-get answer :result) :message_thread_id))
              (ours (and thread (equal (agent-workspace-telegram-group project) chat))))
         (cond (ours
                (agent-workspace-telegram-crew-listing--refuse listing chat nil)
                (agent-workspace-telegram-group-set-listing project (agent-workspace-telegram-crew-listing--get listing :prop)
                                                (append (list :thread thread) (and icon (list :icon icon)))))
               ((or thread (null answer) (member chat (agent-workspace-telegram-crew-listing--get listing :refused))))
               (t (agent-workspace-telegram-crew-listing--refuse listing chat t)
                  (message "Telegram: no %s topic in %s's group (%s): make the bot an admin with Manage Topics"
                           title (agent-workspace-telegram-crew-name project) (or (plist-get answer :description) "refused"))))
         (agent-workspace-telegram-crew-listing--ready listing project chat (and ours thread)))))))

(defun agent-workspace-telegram-crew-listing--reopen (listing project chat thread)
  "PROJECT's closed LISTING topic THREAD in CHAT reopened;
gone (deleted in Telegram), a new one made; not reopened otherwise (no answer),
used as it is (the bot, an admin, still writes there)."
  (agent-workspace-telegram-bot--enqueue
   "reopenForumTopic" (list :chat_id chat :message_thread_id thread)
   (lambda (answer)
     (cond ((or (plist-get answer :ok) (agent-workspace-telegram-crew-listing--error answer "topic_not_modified"))
            (agent-workspace-telegram-crew-listing--keep listing project :closed nil)
            (agent-workspace-telegram-crew-listing--ready listing project chat thread))
           ((agent-workspace-telegram-bot--thread-refused-p answer)
            (agent-workspace-telegram-group-set-listing project (agent-workspace-telegram-crew-listing--get listing :prop) nil)
            (agent-workspace-telegram-crew-listing--make listing project chat))
           (t (agent-workspace-telegram-crew-listing--ready listing project chat thread))))))

(defun agent-workspace-telegram-crew-listing--icon (listing project)
  "PROJECT's LISTING topic, open, given LISTING's icon if it hasn't it.
Made before the listing had one, or had another; its messages kept:
kept once given.  No answer: asked again as the topic is next used;
refused by Telegram: not until the bot starts."
  (when-let* ((icon (agent-workspace-telegram-crew-listing--get listing :icon))
              (chat (agent-workspace-telegram-group project))
              (kept (agent-workspace-telegram-crew-listing-kept listing project))
              (thread (plist-get kept :thread))
              ((not (plist-get kept :closed)))
              ((not (equal icon (plist-get kept :icon))))
              (topic (cons chat thread))
              ((not (member topic (agent-workspace-telegram-crew-listing--get listing :iconing)))))
    (agent-workspace-telegram-crew-listing--set listing :iconing (cons topic (agent-workspace-telegram-crew-listing--get listing :iconing)))
    (agent-workspace-telegram-bot--enqueue
     "editForumTopic" (list :chat_id chat :message_thread_id thread :icon_custom_emoji_id icon)
     (lambda (answer)
       (let ((given (or (plist-get answer :ok) (agent-workspace-telegram-crew-listing--error answer "topic_not_modified"))))
         (when (or given (null answer))
           (agent-workspace-telegram-crew-listing--set listing :iconing
                                           (remove topic (agent-workspace-telegram-crew-listing--get listing :iconing))))
         (when (and given (equal (agent-workspace-telegram-group project) chat)
                    (equal (plist-get (agent-workspace-telegram-crew-listing-kept listing project) :thread) thread))
           (agent-workspace-telegram-crew-listing--keep listing project :icon icon)))))))

(defun agent-workspace-telegram-crew-listing--topic-gone (listing project thread)
  "PROJECT's LISTING topic THREAD refused a message:
deleted in Telegram, forgotten with its messages; made again, each posted there."
  (when (equal (plist-get (agent-workspace-telegram-crew-listing-kept listing project) :thread) thread)
    (agent-workspace-telegram-group-set-listing project (agent-workspace-telegram-crew-listing--get listing :prop) nil)
    (message "Telegram: %s's %s topic is gone: made again"
             (agent-workspace-telegram-crew-name project) (agent-workspace-telegram-crew-listing--get listing :title))
    (dolist (handle (agent-workspace-telegram-crew-listing--call listing :handles project))
      (agent-workspace-telegram-crew-listing-update listing handle t))))

;; AN ITEM'S MESSAGE
(defun agent-workspace-telegram-crew-listing--run (listing handle)
  "HANDLE's message's calls in its LISTING topic."
  (let ((runs (agent-workspace-telegram-crew-listing--get listing :runs)))
    (or (gethash handle runs)
        (puthash handle (list :handle handle) runs))))

(defun agent-workspace-telegram-crew-listing--forget-run (listing handle)
  "HANDLE's message's next look in its LISTING topic cancelled.
Its calls forgotten."
  (let ((runs (agent-workspace-telegram-crew-listing--get listing :runs)))
    (when-let* ((run (gethash handle runs)))
      (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer)))
      (remhash handle runs))))

(defun agent-workspace-telegram-crew-listing-update (listing handle &optional now force)
  "HANDLE's message in its LISTING topic brought up to date soon: NOW, at once;
else once its :interval seconds have gone since its last call.  FORCE: while
you're at Emacs too (renamed: its buttons name it).  Its item back after it
ended, its message still there: its again."
  (when (and (agent-workspace-telegram-crew-listing-on-p listing)
             (agent-workspace-telegram-group (agent-workspace-telegram-crew-listing--call listing :project handle)))
    (agent-workspace-telegram-crew-listing--back listing handle)
    (let ((run (agent-workspace-telegram-crew-listing--run listing handle)))
      (when force (plist-put run :force t))
      (cond ((plist-get run :busy)
             (plist-put run :again (if (or now (eq (plist-get run :again) 'now)) 'now t)))
            ((and (plist-get run :timer) (not now)))
            (t (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer)))
               (plist-put run :timer
                          (run-at-time (if now 0 (max 0 (- (+ (or (plist-get run :sent) 0)
                                                               (agent-workspace-telegram-crew-listing--call listing :interval))
                                                            (float-time))))
                                       nil #'agent-workspace-telegram-crew-listing--flush listing handle)))))))

(defun agent-workspace-telegram-crew-listing--flush (listing handle)
  "HANDLE's message in its LISTING topic, its time come: brought up to date;
the bot's queue long, a second later."
  (when-let* ((run (gethash handle (agent-workspace-telegram-crew-listing--get listing :runs))))
    (plist-put run :timer nil)
    (cond ((not (agent-workspace-telegram-crew-listing-on-p listing)))
          ((not (agent-workspace-telegram-crew-listing--call listing :member-p handle)))
          ((> (length agent-workspace-telegram-bot--queue) agent-workspace-telegram-crew-backlog)
           (plist-put run :timer (run-at-time 1 nil #'agent-workspace-telegram-crew-listing--flush listing handle)))
          ;; Given another message: its turn comes again at once.
          ((progn (agent-workspace-telegram-crew-listing--order
                   listing (agent-workspace-telegram-crew-listing--call listing :project handle))
                  (plist-get run :timer)))
          (t (agent-workspace-telegram-crew-listing--sync listing handle run)))))

(defun agent-workspace-telegram-crew-listing--sync (listing handle run)
  "HANDLE's message in its LISTING topic as it should be now:
posted if it has none, else edited if its text changed, its buttons alone if
only they did (a message sent before they changed: this config's new ones).  You
at Emacs: once, saying so, then left as it is (unless RUN's :force)."
  (let* ((project (agent-workspace-telegram-crew-listing--call listing :project handle))
         (live (agent-workspace-telegram-crew-listing--live-p))
         (force (plist-get run :force)))
    (plist-put run :force nil)
    (when live (agent-workspace-telegram-crew-listing--ticking listing))
    (unless (and (not live) (not force)
                 (eq (plist-get (agent-workspace-telegram-crew-listing-message
                                 listing project (agent-workspace-telegram-crew-listing--call listing :key handle))
                                :footer)
                     'here))
      (agent-workspace-telegram-crew-listing--sending run)
      (agent-workspace-telegram-crew-listing-topic
       listing project
       (lambda (chat thread)
         (let* ((kept (agent-workspace-telegram-crew-listing-message
                       listing project (agent-workspace-telegram-crew-listing--call listing :key handle)))
                (footer (unless live 'here))
                (text (and thread (agent-workspace-telegram-crew-listing--call listing :member-p handle)
                           (agent-workspace-telegram-crew-listing--call listing :body handle chat)))
                (buttons (and text (agent-workspace-telegram-crew-listing--markup listing handle)))
                (changed (agent-workspace-telegram-crew-listing--changed kept text)))
           (cond ((not text) (agent-workspace-telegram-crew-listing--done listing handle run))
                 ((not (plist-get kept :id))
                  (agent-workspace-telegram-crew-listing--post listing handle run chat thread text footer buttons changed))
                 ((or (plist-get kept :moved)
                      (not (and (equal text (plist-get kept :text)) (eq footer (plist-get kept :footer)))))
                  (agent-workspace-telegram-crew-listing--edit listing handle run chat (plist-get kept :id)
                                                   text footer buttons changed))
                 ((equal buttons (plist-get kept :buttons))
                  (agent-workspace-telegram-crew-listing--done listing handle run))
                 (t (agent-workspace-telegram-crew-listing--edit-buttons
                     listing handle run chat (plist-get kept :id) buttons)))))))))

(defun agent-workspace-telegram-crew-listing--sending (run)
  "RUN's call on its way."
  (plist-put run :busy t)
  (plist-put run :sent (float-time)))

(defun agent-workspace-telegram-crew-listing--done (listing handle run)
  "HANDLE's message's call answered (RUN its calls), in its LISTING topic:
its item changed meanwhile, looked at again."
  (plist-put run :busy nil)
  (agent-workspace-telegram-crew-listing--order
   listing (agent-workspace-telegram-crew-listing--call listing :project handle))
  (when-let* ((again (plist-get run :again)))
    (plist-put run :again nil)
    (when (eq run (gethash handle (agent-workspace-telegram-crew-listing--get listing :runs)))
      (agent-workspace-telegram-crew-listing-update listing handle (eq again 'now)))))

;; ONE THAT COMES FIRST
(defun agent-workspace-telegram-crew-listing--order (listing project)
  "The message of LISTING's :first item made the first of PROJECT's topic.
Posted after others, it takes the oldest one's ID, and each before it the
next one's: 12 ada, 13 ken, 20 the crew becomes 12 the crew, 13 ada, 20
ken.  Kept so at once, then each edited.  First already, a call of one of
them on its way \(tried again once it's answered), or its crew closed:
nothing."
  (when-let* ((first (agent-workspace-telegram-crew-listing--get listing :first))
              ((member project (agent-workspace-crews)))
              (own (agent-workspace-telegram-crew-listing-message listing project first))
              (id (plist-get own :id))
              ;; An ended item's is deleted soon: left where it is.
              (before (seq-filter (lambda (message)
                                    (and (< (plist-get (cdr message) :id) id)
                                         (not (plist-get (cdr message) :ending))))
                                  (plist-get (agent-workspace-telegram-crew-listing-kept listing project) :messages)))
              (handles (agent-workspace-telegram-crew-listing--call listing :handles project))
              (runs (agent-workspace-telegram-crew-listing--get listing :runs))
              ((not (seq-some (lambda (handle) (plist-get (gethash handle runs) :busy)) handles))))
    (let ((before (seq-sort-by (lambda (message) (plist-get (cdr message) :id)) #'< before)))
      (agent-workspace-telegram-crew-listing--move
       listing project handles
       (cl-mapcar (lambda (message to) (cons (car message) to))
                  (cons (cons first own) before)
                  (append (mapcar (lambda (message) (plist-get (cdr message) :id)) before) (list id)))))))

(defun agent-workspace-telegram-crew-listing--move (listing project handles moves)
  "PROJECT's messages in its LISTING topic given the IDs of MOVES.
MOVES: (KEY . ID)...  Kept, then each edited to what its item, one of
HANDLES, says now, you at Emacs too.  One whose item is gone: to its text
as last sent."
  (let ((messages (plist-get (agent-workspace-telegram-crew-listing-kept listing project) :messages))
        (items (mapcar (lambda (handle) (cons (agent-workspace-telegram-crew-listing--call listing :key handle) handle))
                       handles)))
    (agent-workspace-telegram-crew-listing--keep
     listing project :messages
     (mapcar (lambda (message)
               (pcase-let ((`(,key . ,kept) message))
                 (if-let* ((id (cdr (assoc key moves))))
                     (append (list key :id id :text (plist-get kept :text) :changed (plist-get kept :changed) :moved t)
                             ;; Its item there: its footer is said anew.
                             (unless (assoc key items)
                               (list :footer (plist-get kept :footer) :buttons (plist-get kept :buttons))))
                   message)))
             messages))
    (pcase-dolist (`(,key . ,id) moves)
      (if-let* ((item (assoc key items)))
          (agent-workspace-telegram-crew-listing-update listing (cdr item) t)
        (let ((kept (cdr (assoc key messages))))
          (agent-workspace-telegram-bot--enqueue
           "editMessageText"
           (append (list :chat_id (agent-workspace-telegram-group project) :message_id id :parse_mode "HTML"
                         :text (concat (plist-get kept :text)
                                       (agent-workspace-telegram-crew-listing--footer
                                        listing (plist-get kept :footer) (plist-get kept :changed)))
                         :link_preview_options '(:is_disabled t))
                   (agent-workspace-telegram-crew-listing--buttons (plist-get kept :buttons)))
           #'ignore))))))

(defun agent-workspace-telegram-crew-listing--post (listing handle run chat thread text footer buttons changed)
  "HANDLE's message posted in its LISTING topic THREAD of CHAT.
TEXT and FOOTER's line with BUTTONS (a markup, nil for none), no
notification; kept, its text CHANGED then (a `float-time').  Its item gone
meanwhile, or the topic another: deleted.  The topic refused (deleted in
Telegram): forgotten, made again at once."
  (agent-workspace-telegram-bot--enqueue
   "sendMessage"
   (append (list :chat_id chat :message_thread_id thread
                 :text (concat text (agent-workspace-telegram-crew-listing--footer listing footer changed)) :parse_mode "HTML"
                 :disable_notification t :link_preview_options '(:is_disabled t))
           (agent-workspace-telegram-crew-listing--buttons buttons))
   (lambda (answer)
     (let ((project (agent-workspace-telegram-crew-listing--call listing :project handle))
           (id (plist-get (plist-get answer :result) :message_id)))
       (cond ((and id (agent-workspace-telegram-crew-listing--call listing :member-p handle)
                   (equal (agent-workspace-telegram-group project) chat)
                   (equal (plist-get (agent-workspace-telegram-crew-listing-kept listing project) :thread) thread))
              (agent-workspace-telegram-crew-listing-put listing project (agent-workspace-telegram-crew-listing--call listing :key handle)
                                             (list :id id :text text :footer footer :buttons buttons
                                                   :changed changed)))
             (id (agent-workspace-telegram-bot--enqueue "deleteMessage" (list :chat_id chat :message_id id) #'ignore))
             ((agent-workspace-telegram-bot--thread-refused-p answer)
              (plist-put run :again 'now)
              (agent-workspace-telegram-crew-listing--topic-gone listing project thread))))
     (agent-workspace-telegram-crew-listing--done listing handle run))))

(defun agent-workspace-telegram-crew-listing--edit (listing handle run chat id text footer buttons changed)
  "HANDLE's message ID in CHAT edited to TEXT and FOOTER's line.
In its LISTING topic, RUN its calls.  BUTTONS its buttons (a markup, nil for
none); kept, its text CHANGED then \(a `float-time'), unless its crew closed
meanwhile (kept as closed, edited back once it's back) or its item ended (kept
as ended).  Not found \(deleted in Telegram): forgotten, posted again at once;
another error: tried again with the next change."
  (let ((closed (eq (plist-get (agent-workspace-telegram-crew-listing-message
                                listing (agent-workspace-telegram-crew-listing--call listing :project handle)
                                (agent-workspace-telegram-crew-listing--call listing :key handle))
                               :footer)
                    'closed)))
    (agent-workspace-telegram-bot--enqueue
     "editMessageText"
     (append (list :chat_id chat :message_id id
                   :text (concat text (agent-workspace-telegram-crew-listing--footer listing footer changed)) :parse_mode "HTML"
                   :link_preview_options '(:is_disabled t))
             (agent-workspace-telegram-crew-listing--buttons buttons))
     (lambda (answer)
       (let* ((project (agent-workspace-telegram-crew-listing--call listing :project handle))
              (key (agent-workspace-telegram-crew-listing--call listing :key handle))
              (kept (agent-workspace-telegram-crew-listing-message listing project key)))
         (cond ((not (equal (plist-get kept :id) id)))
               ((and (eq (plist-get kept :footer) 'closed) (not closed)))
               ((plist-get kept :ending))
               ((or (plist-get answer :ok) (agent-workspace-telegram-crew-listing--error answer "not modified"))
                (agent-workspace-telegram-crew-listing-put listing project key
                                               (list :id id :text text :footer footer :buttons buttons
                                                     :changed changed)))
               ((agent-workspace-telegram-crew-listing--error answer "not found\\|can't be edited\\|message_id_invalid")
                (agent-workspace-telegram-crew-listing-put listing project key nil)
                (plist-put run :again 'now))))
       (agent-workspace-telegram-crew-listing--done listing handle run)))))

(defun agent-workspace-telegram-crew-listing--edit-buttons (listing handle run chat id buttons)
  "HANDLE's message ID in CHAT given BUTTONS (a markup, nil for none).
In its LISTING topic, RUN its calls: its text as it is; kept (unless its item
ended meanwhile: kept as ended).  Not found (deleted in Telegram): forgotten,
posted again at once; another error: tried again with the next look."
  (agent-workspace-telegram-bot--enqueue
   "editMessageReplyMarkup"
   (append (list :chat_id chat :message_id id) (agent-workspace-telegram-crew-listing--buttons buttons))
   (lambda (answer)
     (let* ((project (agent-workspace-telegram-crew-listing--call listing :project handle))
            (key (agent-workspace-telegram-crew-listing--call listing :key handle))
            (kept (agent-workspace-telegram-crew-listing-message listing project key)))
       (cond ((not (equal (plist-get kept :id) id)))
             ((plist-get kept :ending))
             ((or (plist-get answer :ok) (agent-workspace-telegram-crew-listing--error answer "not modified"))
              (agent-workspace-telegram-crew-listing-put listing project key (plist-put (copy-sequence kept) :buttons buttons)))
             ((agent-workspace-telegram-crew-listing--error answer "not found\\|can't be edited\\|message_id_invalid")
              (agent-workspace-telegram-crew-listing-put listing project key nil)
              (plist-put run :again 'now))))
     (agent-workspace-telegram-crew-listing--done listing handle run))))

(defun agent-workspace-telegram-crew-listing-set-buttons (listing handle chat id)
  "HANDLE's message ID in CHAT (its LISTING topic)
given its buttons as they are now, at once (at Emacs too), its text as it is:
kept as sent, so its next look doesn't send them again."
  (let* ((buttons (agent-workspace-telegram-crew-listing--markup listing handle))
         (project (agent-workspace-telegram-crew-listing--call listing :project handle))
         (key (agent-workspace-telegram-crew-listing--call listing :key handle))
         (kept (agent-workspace-telegram-crew-listing-message listing project key)))
    (when (equal (plist-get kept :id) id)
      (agent-workspace-telegram-crew-listing-put listing project key (plist-put (copy-sequence kept) :buttons buttons)))
    (agent-workspace-telegram-bot--enqueue
     "editMessageReplyMarkup"
     (append (list :chat_id chat :message_id id) (agent-workspace-telegram-crew-listing--buttons buttons))
     #'ignore)))

(defun agent-workspace-telegram-crew-listing--delete (listing project key)
  "The message of PROJECT's item KEY in its LISTING topic deleted, forgotten.
Telegram refusing (over 48 hours old): left there, saying its item is gone."
  (let ((chat (agent-workspace-telegram-group project))
        (id (plist-get (agent-workspace-telegram-crew-listing-message listing project key) :id)))
    (when (and chat id)
      (agent-workspace-telegram-crew-listing-put listing project key nil)
      (agent-workspace-telegram-bot--enqueue
       "deleteMessage" (list :chat_id chat :message_id id)
       (lambda (answer)
         (when (agent-workspace-telegram-crew-listing--error answer agent-workspace-telegram-bot--undeletable)
           (agent-workspace-telegram-crew-listing--say-gone listing key chat id)))
       agent-workspace-telegram-bot--undeletable))))

(defun agent-workspace-telegram-crew-listing--say-gone (listing key chat id)
  "Message ID in CHAT, too old to delete, edited to say its item is gone.
The item KEY of LISTING: \"standup: removed\", without buttons.  Refused
too: left as it is, nothing said, not tried again."
  (agent-workspace-telegram-bot--enqueue
   "editMessageText"
   (list :chat_id chat :message_id id
         :text (format "%s: removed" (funcall (or (agent-workspace-telegram-crew-listing--get listing :name) #'identity)
                                              key))
         :link_preview_options '(:is_disabled t))
   #'ignore t))

(defun agent-workspace-telegram-crew-listing-remove (listing handle)
  "HANDLE's item gone from its crew:
its message in its LISTING topic deleted, forgotten."
  (agent-workspace-telegram-crew-listing--forget-run listing handle)
  (agent-workspace-telegram-crew-listing--delete listing (agent-workspace-telegram-crew-listing--call listing :project handle)
                                     (agent-workspace-telegram-crew-listing--call listing :key handle)))

(defun agent-workspace-telegram-crew-listing-end (listing handle text seconds)
  "HANDLE's item ended, gone from its crew:
its message in its LISTING topic edited to TEXT (Telegram's HTML) and a line
saying when it's deleted, its buttons gone, no longer edited; kept until then,
SECONDS from now (see `agent-workspace-telegram-crew-listing--ending').  None
posted: nothing."
  (agent-workspace-telegram-crew-listing--forget-run listing handle)
  (let* ((project (agent-workspace-telegram-crew-listing--call listing :project handle))
         (key (agent-workspace-telegram-crew-listing--call listing :key handle))
         (chat (agent-workspace-telegram-group project))
         (id (plist-get (agent-workspace-telegram-crew-listing-message listing project key) :id))
         (ending (+ (float-time) seconds)))
    (when (and chat id)
      (agent-workspace-telegram-crew-listing-put listing project key
                                     (list :id id :text text :footer 'ending :buttons nil :changed (float-time)
                                           :ending ending))
      (agent-workspace-telegram-bot--enqueue "editMessageText"
                                 (list :chat_id chat :message_id id :parse_mode "HTML"
                                       :text (concat text (agent-workspace-telegram-crew-listing--footer listing 'ending ending))
                                       :link_preview_options '(:is_disabled t))
                                 #'ignore)
      (agent-workspace-telegram-crew-listing--ending listing project key))))

(defun agent-workspace-telegram-crew-listing-delete-at (listing project key id when)
  "Message ID of PROJECT's group, in its LISTING topic, deleted at WHEN.
WHEN a `float-time'.  Kept with the link under KEY till then, as an ended
item's message is: deleted after Emacs restarts too, as its crew opens or
the bot starts once that time has come
\(`agent-workspace-telegram-crew-listing-prune', with no item of KEY).
For a message the topic has beside its items' (the Requests topic's
answered requests)."
  (agent-workspace-telegram-crew-listing-put listing project key (list :id id :ending when))
  (agent-workspace-telegram-crew-listing--ending listing project key))

(defun agent-workspace-telegram-crew-listing--ending (listing project key)
  "The message of PROJECT's item KEY, ended, deleted at its :ending.
In its LISTING topic; at once if that's gone: its timer, the one before
\(if any) cancelled."
  (when-let* ((ending (plist-get (agent-workspace-telegram-crew-listing-message listing project key) :ending)))
    (let ((timers (agent-workspace-telegram-crew-listing--get listing :endings))
          (place (cons project key)))
      (when (timerp (gethash place timers))
        (cancel-timer (gethash place timers)))
      (puthash place (run-at-time (max 0 (- ending (float-time))) nil
                                  #'agent-workspace-telegram-crew-listing--ended listing project key ending)
               timers))))

(defun agent-workspace-telegram-crew-listing--ended (listing project key ending)
  "The message of PROJECT's item KEY in its LISTING topic, its time come:
deleted if it's still the one that ended to go at ENDING (its item not
back meanwhile)."
  (remhash (cons project key) (agent-workspace-telegram-crew-listing--get listing :endings))
  (when (equal (plist-get (agent-workspace-telegram-crew-listing-message listing project key) :ending) ending)
    (agent-workspace-telegram-crew-listing--delete listing project key)))

(defun agent-workspace-telegram-crew-listing--back (listing handle)
  "HANDLE's item of LISTING back in its crew, its message ended (gone before):
its again, no longer deleted, edited as the item is with its next look."
  (let* ((project (agent-workspace-telegram-crew-listing--call listing :project handle))
         (key (agent-workspace-telegram-crew-listing--call listing :key handle))
         (kept (agent-workspace-telegram-crew-listing-message listing project key)))
    (when (and (plist-get kept :ending) (agent-workspace-telegram-crew-listing--call listing :member-p handle))
      (let ((timer (gethash (cons project key) (agent-workspace-telegram-crew-listing--get listing :endings))))
        (when (timerp timer) (cancel-timer timer)))
      (remhash (cons project key) (agent-workspace-telegram-crew-listing--get listing :endings))
      (agent-workspace-telegram-crew-listing-put listing project key
                                     (list :id (plist-get kept :id) :text (plist-get kept :text) :footer nil
                                           :buttons nil :changed (plist-get kept :changed))))))

(defun agent-workspace-telegram-crew-listing-closed (listing handle)
  "HANDLE's crew closed:
its message in its LISTING topic saying so (its text as it is now, or as last
sent if it's gone), its buttons gone, no longer edited; the topic left open.
Its item ended (its message going soon): left as it is."
  (agent-workspace-telegram-crew-listing--forget-run listing handle)
  (let* ((project (agent-workspace-telegram-crew-listing--call listing :project handle))
         (key (agent-workspace-telegram-crew-listing--call listing :key handle))
         (chat (agent-workspace-telegram-group project))
         (kept (agent-workspace-telegram-crew-listing-message listing project key))
         (id (plist-get kept :id)))
    (when (and chat id (not (plist-get kept :ending)))
      (let ((text (or (agent-workspace-telegram-crew-listing--call listing :body handle chat) (plist-get kept :text))))
        (agent-workspace-telegram-crew-listing-put listing project key
                                       (list :id id :text text :footer 'closed :buttons nil
                                             :changed (agent-workspace-telegram-crew-listing--changed kept text)))
        (agent-workspace-telegram-bot--enqueue "editMessageText"
                                   (list :chat_id chat :message_id id :parse_mode "HTML"
                                         :text (concat text (agent-workspace-telegram-crew-listing--footer listing 'closed nil))
                                         :link_preview_options '(:is_disabled t))
                                   #'ignore)))))

;; WHILE YOU'RE AWAY
(defun agent-workspace-telegram-crew-listing--ticking (listing)
  "Each message of LISTING looked at again every :tick seconds.
If it has one and isn't yet."
  (when-let* ((tick (agent-workspace-telegram-crew-listing--get listing :tick))
              ((not (agent-workspace-telegram-crew-listing--get listing :ticker))))
    (agent-workspace-telegram-crew-listing--set listing :ticker
                                    (run-at-time tick tick #'agent-workspace-telegram-crew-listing--tick listing))))

(defun agent-workspace-telegram-crew-listing--tick (listing)
  "Each message of LISTING looked at again (for how long);
you back at Emacs, or none: no longer."
  (if (and (agent-workspace-telegram-crew-listing-on-p listing) (agent-workspace-telegram-crew-listing--live-p))
      (dolist (handle (agent-workspace-telegram-crew-listing--handles listing))
        (agent-workspace-telegram-crew-listing-update listing handle))
    (when (timerp (agent-workspace-telegram-crew-listing--get listing :ticker))
      (cancel-timer (agent-workspace-telegram-crew-listing--get listing :ticker)))
    (agent-workspace-telegram-crew-listing--set listing :ticker nil)))

(defun agent-workspace-telegram-crew-listing-forget (listing)
  "Every message's calls of LISTING forgotten here, none made again."
  (let ((runs (agent-workspace-telegram-crew-listing--get listing :runs)))
    (maphash (lambda (_handle run) (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer))))
             runs)
    (clrhash runs))
  (let ((endings (agent-workspace-telegram-crew-listing--get listing :endings)))
    (maphash (lambda (_place timer) (when (timerp timer) (cancel-timer timer))) endings)
    (clrhash endings))
  (clrhash (agent-workspace-telegram-crew-listing--get listing :waiting))
  (agent-workspace-telegram-crew-listing--set listing :refused nil)
  (agent-workspace-telegram-crew-listing--set listing :iconing nil)
  (when (timerp (agent-workspace-telegram-crew-listing--get listing :ticker))
    (cancel-timer (agent-workspace-telegram-crew-listing--get listing :ticker)))
  (agent-workspace-telegram-crew-listing--set listing :ticker nil))

(defun agent-workspace-telegram-crew-listing--forget-all ()
  "Every listing's calls forgotten here (the bot forgotten)."
  (dolist (each agent-workspace-telegram-crew-listings)
    (agent-workspace-telegram-crew-listing-forget (car each))))

;; ALL AT ONCE
(defun agent-workspace-telegram-crew-listing-prune (listing project)
  "The messages of items no longer in PROJECT's crew deleted, forgotten.
In its LISTING topic; gone while Emacs wasn't running: its crew open in
Emacs and linked.  One of an item ended, its time to go not come yet:
kept till then."
  (when (and (agent-workspace-telegram-group project) (member project (agent-workspace-crews)))
    (let ((keys (mapcar (lambda (handle) (agent-workspace-telegram-crew-listing--call listing :key handle))
                        (agent-workspace-telegram-crew-listing--call listing :handles project))))
      (dolist (message (plist-get (agent-workspace-telegram-crew-listing-kept listing project) :messages))
        (unless (member (car message) keys)
          (if (> (or (plist-get (cdr message) :ending) 0) (float-time))
              (agent-workspace-telegram-crew-listing--ending listing project (car message))
            (agent-workspace-telegram-crew-listing--delete listing project (car message))))))))

(defun agent-workspace-telegram-crew-listing-catch-up (listing)
  "Each linked crew's messages in its LISTING topic brought up to date now.
In its crew's order: posted where there's none, the same ones edited
otherwise (at Emacs too, its topic given its icon if it hasn't it).  With
:prune, those of items gone deleted."
  (when (agent-workspace-telegram-crew-listing-on-p listing)
    (dolist (project (agent-workspace-crews))
      (agent-workspace-telegram-crew-listing--icon listing project)
      (when (agent-workspace-telegram-crew-listing--get listing :prune)
        (agent-workspace-telegram-crew-listing-prune listing project)))
    (dolist (handle (agent-workspace-telegram-crew-listing--handles listing))
      (agent-workspace-telegram-crew-listing-update listing handle t))))

;; WHEN IT CHANGES
(defun agent-workspace-telegram-crew-listing--presence-h (old new)
  "You back at Emacs, or away from it: each message brought up to date now.
Your presence OLD, now NEW
\(`agent-workspace-telegram-presence-change-functions'); back: saying
you're at Emacs."
  (when (or (eq old 'here) (eq new 'here))
    (dolist (each agent-workspace-telegram-crew-listings)
      (agent-workspace-telegram-crew-listing-catch-up (car each)))))

(defun agent-workspace-telegram-crew-listing--linked-h (project chat)
  "PROJECT's crew just linked to group CHAT:
its listings' topics (asked again if refused before), a message for each of its
items."
  (dolist (each agent-workspace-telegram-crew-listings)
    (let ((listing (car each)))
      (agent-workspace-telegram-crew-listing--refuse listing chat nil)
      (when (agent-workspace-telegram-crew-listing-on-p listing)
        (dolist (handle (agent-workspace-telegram-crew-listing--call listing :handles project))
          (agent-workspace-telegram-crew-listing-update listing handle t))))))

(defun agent-workspace-telegram-crew-listing--unlinked-h (project _chat)
  "PROJECT's crew no longer linked: its messages' calls forgotten."
  (dolist (each agent-workspace-telegram-crew-listings)
    (let ((listing (car each)))
      (remhash project (agent-workspace-telegram-crew-listing--get listing :waiting))
      (dolist (handle (hash-table-keys (agent-workspace-telegram-crew-listing--get listing :runs)))
        (when (equal (agent-workspace-telegram-crew-listing--call listing :project handle) project)
          (agent-workspace-telegram-crew-listing--forget-run listing handle))))))

(defun agent-workspace-telegram-crew-listing--topic-made-h (agent chat _thread)
  "AGENT's topic made in group CHAT: the bot may make topics there now.
In `agent-workspace-telegram-crew-topic-made-functions'; a listing's
topic, if refused before, asked again."
  (dolist (each agent-workspace-telegram-crew-listings)
    (let ((listing (car each)))
      (when (member chat (agent-workspace-telegram-crew-listing--get listing :refused))
        (agent-workspace-telegram-crew-listing--refuse listing chat nil)
        (when (agent-workspace-telegram-crew-listing-on-p listing)
          (dolist (handle (agent-workspace-telegram-crew-listing--call listing :handles (agent-workspace-agent-project agent)))
            (agent-workspace-telegram-crew-listing-update listing handle t)))))))

(defun agent-workspace-telegram-crew-listing--started-h ()
  "The bot started:
each linked crew's messages brought up to date (Emacs started again: the same
ones; a listing's topic or its icon refused, asked again)."
  (dolist (each agent-workspace-telegram-crew-listings)
    (agent-workspace-telegram-crew-listing--set (car each) :refused nil)
    (agent-workspace-telegram-crew-listing--set (car each) :iconing nil)
    (agent-workspace-telegram-crew-listing-catch-up (car each))))

(provide 'agent-workspace-telegram-crew-listing)

;;; agent-workspace-telegram-crew-listing.el ends here
