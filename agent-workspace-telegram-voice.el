;;; agent-workspace-telegram-voice.el --- Your voice notes in a crew's group, transcribed here  -*- lexical-binding: t; -*-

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

;; Your voice notes in a crew's group (agent-workspace-telegram.el, A CREW'S
;; GROUP): transcribed on this machine, heard back, then sent as if you'd typed
;; them.  Loaded by agent-workspace-telegram-parts.el.
;;
;; A voice note (or an audio file) from you in a linked group: refused at once
;; when longer than `agent-workspace-telegram-voice-max-seconds', or there's no
;; transcription here (`agent-workspace-telegram-voice-transcribe-function'
;; none, or `agent-workspace-telegram-voice-missing-function' saying what it
;; lacks); else a ✍ on it, downloaded (agent-workspace-telegram-bot-http.el: the
;; token on no command line), transcribed (in the agent's session's buffer: its
;; project's names), the file deleted whatever happened.  Then "Heard: ..."
;; replying to it, with what to do:
;; - in an agent's topic, or a reply to its message: Send (to it; its
;;   question's answer, while it asks you in its session, as typed there:
;;   agent-workspace-telegram-crew-talk.el; a reply to one of its several
;;   questions: your words for it, kept,
;;   agent-workspace-telegram-crew-questions.el);
;; - a reply to a message with buttons (a raised hand, the agent command's
;;   question) whose text names one of them: that one, as if pressed (an
;;   agent's, Send as text too);
;; - a reply to the agent command's question waiting for a text: Send (its
;;   answer);
;; - in General: a button per agent awake, and All.
;; Cancel sends nothing.  With `agent-workspace-telegram-voice-confirm' nil, the
;; first is done at once.  Not telega's speech recognition (Telegram Premium, on
;; Telegram's servers): transcribed here.  Elsewhere (your chat with the bot),
;; where voice notes go said.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram-crew-talk)

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core" (agent) t)
(declare-function agent-workspace-agent-buffer "agent-workspace-core" (agent) t)
(declare-function agent-workspace-live-p "agent-workspace-core")

(defun agent-workspace-telegram-voice--note (message)
  "MESSAGE's voice note or audio file (Telegram's: :file_id :duration :file_size)
or nil."
  (or (plist-get message :voice) (plist-get message :audio)))

(defun agent-workspace-telegram-voice--option (text values)
  "The one of VALUES (button labels: strings)
TEXT names, as a word, or nil (none, or more than one: one inside another counts
once, as the longer)."
  (let* ((text (downcase text))
         (named (seq-filter (lambda (value)
                              (and (stringp value)
                                   (string-match-p (concat "\\b" (regexp-quote (downcase value)) "\\b") text)))
                            values))
         (named (seq-remove (lambda (value)
                              (seq-some (lambda (other) (and (not (equal other value))
                                                             (string-search (downcase value) (downcase other))))
                                        named))
                            named)))
    (and (= (length named) 1) (car named))))

;; WHAT TO DO WITH IT
(defun agent-workspace-telegram-voice--ask (message chat thread text actions &optional cancelled)
  "TEXT said, replying to your MESSAGE in CHAT's topic THREAD, with buttons.
ACTIONS ((LABEL . FUNCTION)...), each returning what it did, said under
TEXT, then Cancel: CANCELLED, if any, called with no argument."
  (let (handle)
    (setq handle
          (agent-workspace-telegram-bot-send
           text :chat chat :thread thread :reply-to (plist-get message :message_id)
           :buttons (let ((buttons (append (mapcar (lambda (action) (cons (car action) (car action))) actions)
                                           (list (cons "Cancel" :cancel)))))
                      (if (> (length buttons) 3) (mapcar #'list buttons) (list buttons)))
           :callback (lambda (value _about)
                       (when (and (eq value :cancel) cancelled)
                         (funcall cancelled))
                       (agent-workspace-telegram-bot-settled
                        handle (if (eq value :cancel) "Not sent" (funcall (cdr (assoc value actions))))))))))

(defun agent-workspace-telegram-voice--to-awake (message project text)
  "TEXT of your MESSAGE to an agent of PROJECT's crew, whichever you pick.
An action for each one awake (`agent-workspace-telegram-voice--ask'), and All
when there are several; nil when none is."
  (let ((awake (seq-filter #'agent-workspace-live-p (agent-workspace-agents project))))
    (append (mapcar (lambda (agent)
                      (cons (agent-workspace-agent-name agent)
                            (lambda () (agent-workspace-telegram-voice--to message project (list agent) text))))
                    awake)
            (and (cdr awake)
                 (list (cons "All" (lambda () (agent-workspace-telegram-voice--to message project awake text))))))))

;; HEARD
(defun agent-workspace-telegram-voice--offer (message chat thread text actions)
  "Heard TEXT from your voice MESSAGE in CHAT's topic THREAD:
said, replying to it, with ACTIONS ((LABEL . FUNCTION)...: each returning what
it did, said under the text) and Cancel; with
`agent-workspace-telegram-voice-confirm' nil, the first done at once."
  (let ((heard (format "Heard: %s" text)))
    (if (not agent-workspace-telegram-voice-confirm)
        (let ((agent-workspace-telegram-bot--reply-chat chat)
              (agent-workspace-telegram-bot--reply-thread thread))
          (agent-workspace-telegram-bot-send (format "%s\n\n✓ %s" heard (funcall (cdar actions)))
                                 :chat chat :thread thread :reply-to (plist-get message :message_id)))
      (agent-workspace-telegram-voice--ask message chat thread heard actions))))

(defun agent-workspace-telegram-voice--to (message project agents text &optional about)
  "An action: TEXT to AGENTS of PROJECT's crew, from your MESSAGE; what it did.
ABOUT (:agent AGENT...: in its topic, or a reply to its message): AGENT
asking you in its session (when it's pressed) gets TEXT as its answer;
a reply to one of its several questions (:hand-question), your words
for it, kept until you Submit them (agent-workspace-telegram-crew-questions.el)."
  (cond
   ((and (plist-get about :agent) (plist-get about :hand-question))
    (or (agent-workspace-telegram--question-words (plist-get about :agent) about text)
        "Kept: Submit under the last question sends them all"))
   ((and (plist-get about :agent) (or (agent-workspace-telegram--hand-question-key (plist-get about :agent) (plist-get about :hand))
                                      (agent-workspace-telegram--hand-questions-sent (plist-get about :agent) (plist-get about :hand))))
    (let ((agent (plist-get about :agent)))
      (or (agent-workspace-telegram-crew-talk--answer message agent text (plist-get about :hand))
          (format "Answered %s" (agent-workspace-agent-name agent)))))
   (t
    (let ((how (agent-workspace-telegram-crew-talk--send project agents text message)))
      (when (seq-some (lambda (entry) (not (stringp (cdr entry)))) how)
        (agent-workspace-telegram-bot-react message "👀"))
      (mapconcat (lambda (entry)
                   (if (stringp (cdr entry))
                       (format "Not sent: %s" (cdr entry))
                     (format "Sent to %s" (agent-workspace-agent-name (car entry)))))
                 how "; ")))))

(defun agent-workspace-telegram-voice--press (entry option)
  "OPTION of the message ENTRY (its handle's) answered, as its button would.
What it did, as the button's popup says it; without one, OPTION."
  (let* ((call (lambda () (funcall (plist-get entry :callback) option (plist-get entry :about))))
         (said (if (plist-get entry :popup) (agent-workspace-telegram-bot-popup call) (funcall call))))
    (if (and (plist-get entry :popup) (stringp said)) said option)))

(defun agent-workspace-telegram-voice--heard (message project chat thread handle about text)
  "TEXT heard in your voice MESSAGE in PROJECT's group CHAT (topic THREAD)
replying to the bot's HANDLE if any, ABOUT what: what to do with it offered (see
above), or why nothing can be said there."
  (let* ((say (lambda (what) (agent-workspace-telegram-bot-send what :chat chat :thread thread)))
         (entry (and handle (gethash handle agent-workspace-telegram-bot--handles)))
         (option (and entry (plist-get entry :callback) (not (plist-get entry :answered))
                      (agent-workspace-telegram-voice--option text (plist-get entry :values))))
         (agent (plist-get about :agent))
         (ask (plist-get about :agent-ask)))
    (cond
     ((not (member project (and (featurep 'agent-workspace-core) (agent-workspace-crews))))
      (funcall say (format "Heard: %s\n\n%s isn't open in Emacs: open it, then send it again."
                           text (agent-workspace-telegram-crew-name project))))
     ((plist-member about :gone)
      (funcall say (format "Heard: %s\n\n%s is no longer in %s." text (plist-get about :gone)
                           (agent-workspace-telegram-crew-name project))))
     (option
      (agent-workspace-telegram-voice--offer
       message chat thread text
       (append (list (cons option (lambda ()
                                    (agent-workspace-telegram-voice--press entry option))))
               (and agent (list (cons "Send as text" (lambda () (agent-workspace-telegram-voice--to message project (list agent) text about))))))))
     (ask
      (agent-workspace-telegram-voice--offer message chat thread text (list (cons "Send" (lambda () (funcall ask text) "Answered")))))
     (agent
      (agent-workspace-telegram-voice--offer message chat thread text
                                 (list (cons "Send" (lambda () (agent-workspace-telegram-voice--to message project (list agent) text about))))))
     ((not thread)
      (if-let* ((actions (agent-workspace-telegram-voice--to-awake message project text)))
          (agent-workspace-telegram-voice--offer message chat thread text actions)
        (funcall say (format "Heard: %s\n\nNo agent of %s is awake." text (agent-workspace-telegram-crew-name project)))))
     (t (funcall say (format "Heard: %s\n\nThis topic is no agent's: send it in an agent's topic." text))))))

;; A VOICE NOTE
(defun agent-workspace-telegram-voice--transcribe (file agent then)
  "FILE transcribed, AGENT's project naming its words.
By `agent-workspace-telegram-voice-transcribe-function'; THEN called
with (TEXT ERROR)."
  (let ((buffer (and agent (agent-workspace-agent-buffer agent))))
    (with-current-buffer (if (buffer-live-p buffer) buffer (current-buffer))
      (funcall agent-workspace-telegram-voice-transcribe-function file then))))

(defun agent-workspace-telegram-voice--delete (file)
  "FILE, a voice note downloaded, deleted; one that can't be, said."
  (condition-case err
      (delete-file file)
    (file-error (message "Telegram: a voice note not deleted: %s" (error-message-string err)))))

(defun agent-workspace-telegram-voice--message-h (message about)
  "Your MESSAGE, a voice note (ABOUT what it replies to, or its topic):
in a linked group, transcribed and heard back (see above); elsewhere, where
voice notes go said.  Non-nil if taken
\(`agent-workspace-telegram-bot-message-functions', before the crew's text)."
  (when-let* ((note (agent-workspace-telegram-voice--note message)))
    (let* ((chat (plist-get (plist-get message :chat) :id))
           (project (agent-workspace-telegram-group-crew chat))
           (thread (plist-get message :message_thread_id))
           (replied (agent-workspace-telegram-bot--replied message))
           (handle (and replied (gethash (agent-workspace-telegram-bot--message-key chat replied) agent-workspace-telegram-bot--by-message)))
           (about (or about (and project thread (agent-workspace-telegram-crew-talk--about chat thread))))
           (missing (and (functionp agent-workspace-telegram-voice-missing-function)
                         (funcall agent-workspace-telegram-voice-missing-function))))
      (cond
       ((not project)
        (agent-workspace-telegram-bot-say "Voice notes go to a crew's agent: send it in its topic, in the crew's group."))
       ((> (or (plist-get note :duration) 0) agent-workspace-telegram-voice-max-seconds)
        (agent-workspace-telegram-bot-say (format "Too long: at most %d minutes." (/ agent-workspace-telegram-voice-max-seconds 60))))
       ((not (functionp agent-workspace-telegram-voice-transcribe-function))
        (agent-workspace-telegram-bot-say "Voice notes aren't transcribed in this Emacs: type it instead."))
       (missing (agent-workspace-telegram-bot-say (format "%s." missing)))
       (t
        (let ((file (make-temp-file "telegram-voice-" nil ".oga"))
              (agent (plist-get about :agent))
              (say (lambda (what) (agent-workspace-telegram-bot-send what :chat chat :thread thread :reply-to (plist-get message :message_id)))))
          (agent-workspace-telegram-bot-react message "✍")
          (agent-workspace-telegram-bot-download
           (plist-get note :file_id) file
           (lambda (why)
             (if why
                 (progn (agent-workspace-telegram-voice--delete file)
                        (funcall say (format "Not heard: %s." why)))
               (agent-workspace-telegram-voice--transcribe
                file agent
                (lambda (text error)
                  (agent-workspace-telegram-voice--delete file)
                  (let ((text (and text (string-trim text))))
                    (cond (error (funcall say (format "Not heard: %s." error)))
                          ((or (null text) (string-empty-p text)) (funcall say "Nothing heard."))
                          (t (agent-workspace-telegram-voice--heard message project chat thread handle about text))))))))))))
      t)))

(provide 'agent-workspace-telegram-voice)

;;; agent-workspace-telegram-voice.el ends here
