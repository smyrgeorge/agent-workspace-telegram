;;; agent-workspace-telegram-crew-modes.el --- An agent's mode, changed from its card  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Yorgos S.

;; Author: Yorgos S.  <https://github.com/smyrgeorge>
;; Assisted-by: Claude:claude-opus-5-6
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

;; The Mode button of an agent's card (agent-workspace-telegram-crew-cards.el),
;; in its topic or in the Agents topic.  Loaded by
;; agent-workspace-telegram-parts.el, after
;; agent-workspace-telegram-crew-commands.el, whose button handler gives it the
;; presses.
;;
;; Mode: the card's buttons become the modes the agent's own session offers
;; (`agent-workspace-session-modes'), the one it's in marked, and Cancel.  One
;; pressed: they become its confirmation, naming the agent and the mode, and
;; Cancel.  Every change is confirmed: a session names its modes, never saying
;; which asks you for less.  Confirmed: the session is asked, and the card shows
;; the mode once it took it.  All of it said in the press's popup, a refusal too.
;;
;; Only a press of yours changes a mode (the bot ignores anyone else's): no
;; command does, here or in agent-workspace, since the mode is what an agent may
;; do without you.
;;
;; The buttons' data name the agent and the mode (card:ACTION:NAME), so they work
;; after Emacs restarts: mode, mode-cancel, mode-is-KEY (chosen), mode-yes-KEY
;; (confirmed), KEY eight letters of its id's hash.  An id itself may be a URL,
;; longer than Telegram's 64 bytes.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-cards)
(require 'agent-workspace-telegram-crew-listing)
(require 'agent-workspace-telegram-crew-commands)

(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-state "agent-workspace-core" (agent) t)
(declare-function agent-workspace-session-modes "agent-workspace-inbox")
(declare-function agent-workspace-session-mode-set "agent-workspace-inbox")
(defvar agent-workspace-telegram-bot--reply-thread)

(defvar agent-workspace-telegram-crew-modes--asking (make-hash-table :test #'eq :weakness 'key)
  "The agents whose message in the Agents topic shows modes, not its buttons:
AGENT → `choose', or the key of the mode to confirm.  Its message is edited as
the agent changes: they stay.")

;; ITS MODES
(defun agent-workspace-telegram-crew-modes--key (mode)
  "MODE's key in a button's data."
  (substring (md5 (plist-get mode :id) nil nil 'utf-8) 0 8))

(defun agent-workspace-telegram-crew-modes--find (agent key)
  "The mode with KEY among those AGENT's session offers, or nil."
  (seq-find (lambda (mode) (equal (agent-workspace-telegram-crew-modes--key mode) key))
            (agent-workspace-session-modes agent)))

(defun agent-workspace-telegram-crew-modes--current (agent)
  "The mode AGENT's session is in, or nil."
  (seq-find (lambda (mode) (plist-get mode :current)) (agent-workspace-session-modes agent)))

;; ITS BUTTONS
(defun agent-workspace-telegram-crew-modes--rows (agent asking)
  "The rows of buttons, (LABEL . ACTION) each, AGENT's card shows ASKING.
`choose': its modes, the one it's in marked; a mode's key: its
confirmation; Cancel under them.  nil if its session offers it no more."
  (let ((cancel '(("Cancel" . "mode-cancel"))))
    (if (eq asking 'choose)
        (when-let* ((modes (agent-workspace-session-modes agent)))
          (append (seq-mapn (lambda (mode label)
                              (list (cons label (concat "mode-is-" (agent-workspace-telegram-crew-modes--key mode)))))
                            modes
                            (agent-workspace-telegram-bot-short-labels
                             (mapcar (lambda (mode)
                                       (concat (if (plist-get mode :current) "✓ " "") (plist-get mode :name)))
                                     modes)))
                  (list cancel)))
      (when-let* ((mode (agent-workspace-telegram-crew-modes--find agent asking)))
        (list (list (cons (format "Set %s to %s" (agent-workspace-agent-name agent) (plist-get mode :name))
                          (concat "mode-yes-" asking)))
              cancel)))))

(defun agent-workspace-telegram-crew-modes-rows (agent)
  "The rows AGENT's message in the Agents topic shows in place of its buttons.
While you choose its mode there; else nil."
  (when-let* ((asking (gethash agent agent-workspace-telegram-crew-modes--asking)))
    (agent-workspace-telegram-crew-modes--rows agent asking)))

(defun agent-workspace-telegram-crew-modes--show (agent card asking)
  "AGENT's CARD given the buttons it shows ASKING (nil: its own).
CARD: a plist, its :chat, :message (an id), and :listed non-nil in the
Agents topic."
  (let ((chat (plist-get card :chat))
        (message (plist-get card :message)))
    (if (plist-get card :listed)
        (progn (if asking
                   (puthash agent asking agent-workspace-telegram-crew-modes--asking)
                 (remhash agent agent-workspace-telegram-crew-modes--asking))
               (agent-workspace-telegram-crew-listing-set-buttons 'agents agent chat message))
      (agent-workspace-telegram-bot--enqueue
       "editMessageReplyMarkup"
       (list :chat_id chat :message_id message
             :reply_markup (agent-workspace-telegram-crew-cards--keyboard
                            agent (and asking (agent-workspace-telegram-crew-modes--rows agent asking))))
       #'ignore "not modified"))))

(defun agent-workspace-telegram-crew-modes--settle (agent card)
  "AGENT's CARD as it is now, its own buttons back: its text too."
  (if (plist-get card :listed)
      (progn (agent-workspace-telegram-crew-modes--show agent card nil)
             (agent-workspace-telegram-crew-listing-update 'agents agent t t))
    (agent-workspace-telegram-bot--enqueue
     "editMessageText"
     (list :chat_id (plist-get card :chat) :message_id (plist-get card :message)
           :text (agent-workspace-telegram-crew-card-text agent) :parse_mode "HTML"
           :link_preview_options '(:is_disabled t)
           :reply_markup (agent-workspace-telegram-crew-cards--keyboard agent))
     #'ignore "not modified")))

;; WHAT THEY DO
(defun agent-workspace-telegram-crew-modes--not-now (agent)
  "Why AGENT's mode can't be changed now, a sentence; nil if it can."
  (let ((name (agent-workspace-agent-name agent)))
    (pcase (agent-workspace-agent-state agent)
      ('asleep (format "%s is asleep: wake it first." name))
      ('home (format "%s has gone home: wake it first." name))
      (state (unless (agent-workspace-session-modes agent)
               (if (eq state 'waking)
                   (format "%s is waking up: try again in a moment." name)
                 (format "%s's session has no modes to choose from." name)))))))

(defun agent-workspace-telegram-crew-modes--set (agent mode card)
  "AGENT's session given MODE, confirmed on its CARD: the press's popup.
Said once its session answered, its card then as it is."
  (let ((name (agent-workspace-agent-name agent))
        (was (plist-get (agent-workspace-telegram-crew-modes--current agent) :name)))
    (agent-workspace-telegram-bot-popup-later
     (lambda (say)
       (condition-case err
           (agent-workspace-session-mode-set
            agent (plist-get mode :id)
            (lambda (why)
              (unless why
                (agent-workspace-telegram-crew-commands--did
                 agent (format "mode changed%s to %s" (if was (concat " from " was) "") (plist-get mode :name))))
              (agent-workspace-telegram-crew-modes--settle agent card)
              (funcall say (if why
                               (format "%s's mode not changed: %s." name (string-remove-suffix "." why))
                             (format "%s's mode is %s now." name (plist-get mode :name))))))
         (user-error (agent-workspace-telegram-crew-modes--settle agent card)
                     (funcall say (format "Not changed: %s." (error-message-string err))))))
     (format "%s hasn't answered yet: its card shows its mode once it does." name))))

(defun agent-workspace-telegram-crew-modes--chosen (agent mode confirmed card)
  "MODE pressed on AGENT's CARD: asked first, set once CONFIRMED.
The press's popup.  The one it's in already: said, unless it's in it only
for an event's turn, and would leave it."
  (let ((name (agent-workspace-agent-name agent)))
    (cond ((and (plist-get mode :current) (not (plist-get mode :event)))
           (agent-workspace-telegram-crew-modes--settle agent card)
           (format "%s's mode is %s already." name (plist-get mode :name)))
          (confirmed (agent-workspace-telegram-crew-modes--set agent mode card))
          (t (agent-workspace-telegram-crew-modes--show agent card (agent-workspace-telegram-crew-modes--key mode))
             (format "Set %s to %s? It may then do more without asking you: confirm on its card."
                     name (plist-get mode :name))))))

(defun agent-workspace-telegram-crew-modes-press (agent action chat message)
  "ACTION, Mode's or one of the buttons it shows, on AGENT's card.
Its card: MESSAGE in CHAT, pressed in the topic being answered.  What its
press's popup says: a string, t (nothing), or
`agent-workspace-telegram-bot-popup-later''s."
  (let ((card (list :chat chat :message message
                    :listed (agent-workspace-telegram-crew-listing-topic-p
                             chat agent-workspace-telegram-bot--reply-thread 'agents)))
        (why (agent-workspace-telegram-crew-modes--not-now agent)))
    (cond ((equal action "mode-cancel")
           (agent-workspace-telegram-crew-modes--show agent card nil)
           (format "%s's mode not changed." (agent-workspace-agent-name agent)))
          (why (agent-workspace-telegram-crew-modes--settle agent card)
               why)
          ((equal action "mode")
           (agent-workspace-telegram-crew-modes--show agent card 'choose)
           t)
          ((string-match "\\`mode-\\(is\\|yes\\)-\\([0-9a-f]+\\)\\'" action)
           (let ((confirmed (equal (match-string 1 action) "yes")))
             (if-let* ((mode (agent-workspace-telegram-crew-modes--find agent (match-string 2 action))))
                 (agent-workspace-telegram-crew-modes--chosen agent mode confirmed card)
               (agent-workspace-telegram-crew-modes--settle agent card)
               (format "%s's session no longer offers that mode." (agent-workspace-agent-name agent)))))
          (t t))))

(provide 'agent-workspace-telegram-crew-modes)

;;; agent-workspace-telegram-crew-modes.el ends here
