;;; agent-workspace-telegram-crew-requests.el --- The Requests topic in a crew's group  -*- lexical-binding: t; -*-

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

;; The Requests topic in a crew's group (agent-workspace-telegram.el, THE
;; REQUESTS TOPIC): what the crew's agents ask of you when they've no thread
;; open to ask in.  Loaded by agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-listing.el (the topic's) and
;; agent-workspace-telegram-crew-board.el (the agents' colours).
;;
;; In a linked group (agent-workspace-telegram-groups.el), a topic named
;; Requests, its icon ❓: a listing topic without items
;; (agent-workspace-telegram-crew-listing.el: kept with the link, given its
;; icon, left open when the crew closes), made as the group is linked, as an
;; agent joins and as the bot starts.
;; Deleted in Telegram (a request there refused, sent to General instead): made
;; again.
;;
;; A REQUEST: what an agent asks of you, of a kind
;; (`agent-workspace-telegram-crew-request-kinds'): a raised hand (a permission,
;; a question, a decision: agent-workspace-telegram-crews.el), here when its
;; agent has no thread open (`agent-workspace-telegram-crew-thread-open-p'), or
;; Telegram refused it a topic.  Its message: the agent's colour, name and role,
;; its issue, then its kind's mark and what it asks, its options as buttons; a
;; reply to it in your own words answers it, as in the agent's topic.  Each kept
;; while it waits, by its message's handle
;; (`agent-workspace-telegram-crew-requests--waiting').  A question of the
;; crew's coordinator, no agent's: agent-workspace-telegram-crew-coordinator.el.
;;
;; TELEGRAM OUT OF REACH: sent once it answers, if it still waits then.  Refused
;; for good: a short one that names its agent and says to answer in Emacs
;; (agent-workspace-telegram-bot.el).
;;
;; ANSWERED (here, in Emacs, or by the agent going on): its message edited to
;; say what was chosen and by whom, its buttons gone, so the topic shows what
;; still waits at a glance.  The crew closing: each still waiting says so, its
;; buttons gone, then the topic closes.
;;
;; DELETED, answered (or its crew's closing): its message ends with "this
;; message is deleted at HH:MM", and is deleted then
;; (`agent-workspace-telegram-crew-requests-answered-shown' seconds later; nil:
;; kept), each of its parts, its questions' messages with it
;; (agent-workspace-telegram-crew-questions.el).  Kept with the link by their
;; ids till then, as an ended item's in a listing topic
;; (`agent-workspace-telegram-crew-listing-delete-at'): after Emacs restarts
;; too, as its crew opens or the bot starts once that time has come.  One
;; deleted by hand in Telegram meanwhile: nothing said.  Those still waiting
;; stay.
;;
;; The topic off (`agent-workspace-telegram-crew-requests' nil) or refused by
;; Telegram: a request goes to the group's General, labelled with its agent.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-room)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-role "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-colour "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-project "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-issue "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-issue-title "agent-workspace-core" (agent) t)

(defvar agent-workspace-telegram-crew-request-kinds
  '((hand :mark "✋") (question :mark "❓"))
  "The kinds of request made of you:
\(KIND :mark MARK)..., MARK what starts what it asks in the Requests topic.
`hand': an agent's raised hand (a permission, a question, a decision:
agent-workspace-telegram-crews.el).  `question': the crew's coordinator's
\(agent-workspace-telegram-crew-coordinator.el).")

(defvar agent-workspace-telegram-crew-requests--waiting (make-hash-table)
  "The requests sent that still wait for you:
their message's handle (the bot's) → (:kind KIND :project PROJECT :agent NAME
:body TEXT :topic TOPIC :others HANDLES), NAME nil for one that's no agent's,
TEXT their message above how to answer it, TOPIC non-nil in the Requests topic,
nil in General, HANDLES their other messages'
\(`agent-workspace-telegram-crew-request-add-messages').")

(agent-workspace-telegram-crew-listing-define
 'requests
 :title "Requests"
 :icon "5377316857231450742"            ; ❓
 :prop :requests
 :on (lambda () agent-workspace-telegram-crew-requests)
 :handles #'ignore
 ;; Their keys are their messages' ids.
 :name (lambda (_key) "An answered request")
 ;; Its messages kept with the link: answered requests, each deleted once its
 ;; time has come.
 :prune t)

;; WHERE
(defun agent-workspace-telegram-crew-requests-where (agent then)
  "Where a request of AGENT's goes, to THEN as the bot's sending takes it.
Its arguments, `agent-workspace-telegram-bot-send''s: its crew's Requests topic,
\(:chat CHAT :thread THREAD :request t); the topic off or refused by Telegram,
the group's General, labelled with AGENT.  Its crew not linked: nothing."
  (agent-workspace-telegram-crew-requests-where-of
   (agent-workspace-agent-project agent) (agent-workspace-telegram--agent-name agent) then))

(defun agent-workspace-telegram-crew-requests-where-of (project label then)
  "Where a request of PROJECT's crew goes, to THEN: its Requests topic.
As `agent-workspace-telegram-crew-requests-where' says; LABEL its label in
General, or nil."
  (let ((general (lambda (chat) (funcall then (list :chat chat :thread nil :label label)))))
    (cond ((not (agent-workspace-telegram-group project)))
          ((agent-workspace-telegram-crew-listing-on-p 'requests)
           (agent-workspace-telegram-crew-listing-topic 'requests project
                                            (lambda (chat thread)
                                              (cond (thread (funcall then (list :chat chat :thread thread :request t)))
                                                    (chat (funcall general chat))))))
          (t (funcall general (agent-workspace-telegram-group project))))))

;; A REQUEST
(defun agent-workspace-telegram-crew-request-text (kind agent text)
  "A request of KIND from AGENT asking TEXT, as the Requests topic shows it.
In Markdown: AGENT's colour, name and role, its issue and its title,
then KIND's mark and TEXT."
  (agent-workspace-telegram-crew-request-body
   kind
   (format "%s **%s** · %s"
           (or (cdr (assoc (agent-workspace-agent-colour agent) agent-workspace-telegram-crew-board--colours)) "⚪")
           (agent-workspace-agent-name agent) (agent-workspace-agent-role agent))
   (agent-workspace-agent-issue agent) (agent-workspace-agent-issue-title agent) text))

(defun agent-workspace-telegram-crew-request-body (kind who issue title text)
  "A request of KIND asking TEXT, in Markdown.
WHO asks, its first line; ISSUE, the id of the one it's about, and its TITLE,
each nil if none; then KIND's mark and TEXT."
  (let ((mark (plist-get (alist-get kind agent-workspace-telegram-crew-request-kinds) :mark)))
    (concat who
            (if issue
                (format "\n📋 %s%s" issue (if (and title (not (string-empty-p title))) (concat " " title) ""))
              "")
            "\n\n" (if mark (concat mark " ") "") text)))

(defun agent-workspace-telegram-crew-request-send (kind agent text where &rest keys)
  "Ask you a request of KIND from AGENT, TEXT what it asks.
WHERE its crew's Requests topic
\(`agent-workspace-telegram-crew-requests-where''s): its message
\(`agent-workspace-telegram-crew-request-text'), KEYS as
`agent-workspace-telegram-crew-request-send-body' takes them.  Its handle."
  (apply #'agent-workspace-telegram-crew-request-send-body
         kind (agent-workspace-agent-project agent) (agent-workspace-agent-name agent)
         (agent-workspace-telegram-crew-request-text kind agent text) where keys))

(cl-defun agent-workspace-telegram-crew-request-send-body (kind project agent body where &key hint buttons callback popup still short about)
  "Ask you a request of KIND of PROJECT's crew, its message BODY.
AGENT the name of the agent asking, or nil.  WHERE it goes
\(`agent-workspace-telegram-crew-requests-where-of''s).  HINT under it (how
to answer it), BUTTONS, CALLBACK, POPUP, STILL, SHORT and ABOUT as
`agent-workspace-telegram-bot-send' takes them.  Kept while it waits.  Its
handle."
  (let ((handle (agent-workspace-telegram-bot-send (concat body (or hint ""))
                                       :buttons buttons :callback callback :popup popup :still still :short short :about about
                                       :chat (plist-get where :chat) :thread (plist-get where :thread)
                                       :label (plist-get where :label))))
    (puthash handle (list :kind kind :project project :agent agent :body body :topic (plist-get where :request))
             agent-workspace-telegram-crew-requests--waiting)
    handle))

(defun agent-workspace-telegram-crew-request-add-messages (handle others)
  "HANDLE's request has OTHERS too, its other messages there (handles).
Its questions' (agent-workspace-telegram-crew-questions.el): deleted with
it once it's answered.  No longer waiting: nothing."
  (when-let* ((request (gethash handle agent-workspace-telegram-crew-requests--waiting)))
    (puthash handle (plist-put (copy-sequence request) :others (append (plist-get request :others) others))
             agent-workspace-telegram-crew-requests--waiting)))

(defun agent-workspace-telegram-crew-request-settle (handle outcome &optional where)
  "HANDLE's request no longer waits:
its message edited to the request and OUTCOME under it (what was chosen and by
whom), without how to answer it, its buttons gone; answered WHERE (`telegram';
nil, `emacs').  With `agent-workspace-telegram-crew-requests-answered-shown',
ending with when it's deleted, then deleted with its other messages
\(`agent-workspace-telegram-crew-request-add-messages'); one in General is
kept.  Non-nil if it waited."
  (when-let* ((request (gethash handle agent-workspace-telegram-crew-requests--waiting)))
    (remhash handle agent-workspace-telegram-crew-requests--waiting)
    (agent-workspace-telegram-bot-mark-answered handle (or where 'emacs))
    (let ((ending (and agent-workspace-telegram-crew-requests-answered-shown (plist-get request :topic)
                       (+ (float-time) agent-workspace-telegram-crew-requests-answered-shown))))
      (agent-workspace-telegram-bot-edit handle (concat (or (agent-workspace-telegram-bot-short-text handle)
                                                (plist-get request :body))
                                            "\n\n" outcome
                                            (if ending
                                                (format "\n\nthis message is deleted at %s"
                                                        (agent-workspace-telegram-crew-listing--time ending))
                                              "")))
      (when ending
        (dolist (each (cons handle (plist-get request :others)))
          (agent-workspace-telegram-crew-requests--delete-at (plist-get request :project) each ending))))
    t))

(defun agent-workspace-telegram-crew-requests--delete-at (project handle ending)
  "HANDLE's message in PROJECT's group deleted at ENDING, each of its parts.
ENDING a `float-time'.  Kept with the link till then, by its id, once Telegram
has it (`agent-workspace-telegram-crew-listing-delete-at'); the crew linked to
another group meanwhile, not.  HANDLE nil: nothing."
  (when-let* ((handle)
              (chat (agent-workspace-telegram-group project)))
    (agent-workspace-telegram-bot--when-sent
     handle (lambda (ids)
              (when (equal (agent-workspace-telegram-group project) chat)
                (dolist (id ids)
                  (agent-workspace-telegram-crew-listing-delete-at 'requests project id id ending)))))))

(defun agent-workspace-telegram-crew-requests-waiting (project)
  "The handles of PROJECT's requests still waiting, the oldest first."
  (let (handles)
    (maphash (lambda (handle request)
               (when (equal (plist-get request :project) project)
                 (push handle handles)))
             agent-workspace-telegram-crew-requests--waiting)
    (sort handles #'<)))

;; THE TOPIC
(defun agent-workspace-telegram-crew-requests--topic (project)
  "PROJECT's Requests topic made, or reopened, if it has one.
It's on, the bot set up, the crew linked."
  (when (agent-workspace-telegram-crew-listing-on-p 'requests)
    (agent-workspace-telegram-crew-listing-topic 'requests project #'ignore)))

(defun agent-workspace-telegram-crew-requests--linked-h (project _chat)
  "PROJECT's crew just linked to a group: its Requests topic made."
  (agent-workspace-telegram-crew-requests--topic project))

(defun agent-workspace-telegram-crew-requests--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'):
joined (or its crew back), its crew's Requests topic made or reopened; the
answered requests whose time came meanwhile (Emacs not running) deleted."
  (when-let* (((eq what 'created))
              (project (agent-workspace-agent-project agent)))
    (agent-workspace-telegram-crew-requests--topic project)
    (when (agent-workspace-telegram-crew-listing-on-p 'requests)
      (agent-workspace-telegram-crew-listing-prune 'requests project))))

(defun agent-workspace-telegram-crew-requests--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'):
each of its requests still waiting says so, its buttons gone, deleted as an
answered one; its Requests topic left open.  An error only said: the crew
closes all the same."
  (with-demoted-errors "Telegram's Requests topic: %S"
    (dolist (handle (agent-workspace-telegram-crew-requests-waiting project))
      (agent-workspace-telegram-crew-request-settle handle "— no longer asked: its crew closed in Emacs"))))

(defun agent-workspace-telegram-crew-requests--failed-h (chat thread _why)
  "Telegram refused a message to topic THREAD of group CHAT.
In `agent-workspace-telegram-bot-group-thread-failed-functions': the
Requests topic, deleted there, forgotten and made again (that message in
General)."
  (when-let* ((project (agent-workspace-telegram-group-crew chat))
              ((equal (plist-get (agent-workspace-telegram-crew-listing-kept 'requests project) :thread) thread)))
    (agent-workspace-telegram-crew-listing--topic-gone 'requests project thread)
    (agent-workspace-telegram-crew-requests--topic project)))

(defun agent-workspace-telegram-crew-requests--started-h ()
  "The bot started: each linked crew's Requests topic made, or reopened."
  (when (agent-workspace-telegram-crew-listing-on-p 'requests)
    (mapc #'agent-workspace-telegram-crew-requests--topic (agent-workspace-crews))))

(defun agent-workspace-telegram-crew-requests--forget ()
  "The requests waiting forgotten here (the bot forgotten)."
  (clrhash agent-workspace-telegram-crew-requests--waiting))

;; After agent-workspace-telegram-crew-listing.el's: a topic refused before
;; asked again.

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh): each
;; linked crew's Requests topic made now, not as an agent next joins.
(when (agent-workspace-telegram-bot-polling-p)
  (agent-workspace-telegram-crew-requests--started-h))

(provide 'agent-workspace-telegram-crew-requests)

;;; agent-workspace-telegram-crew-requests.el ends here
