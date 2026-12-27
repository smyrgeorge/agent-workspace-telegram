;;; agent-workspace-telegram-voice-tests.el --- Tests for Agent workspace Telegram: voice  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-voice.el, on the stand-in Telegram and crew (the
;; test helper), its group linked, voice input stood in for: your voice note in
;; an agent's topic, ✍ on it, downloaded, transcribed in the agent's session
;; (its project's words), the file deleted, heard back replying to it with Send
;; / Cancel; in General, an agent each and All; a reply to a raised hand naming
;; an option; while the agent asks in its session, its answer, not a prompt; at
;; once without confirming; too long, voice input missing, a transcription
;; failing, your chat with the bot: said.  The download through curl: the token
;; on its stdin.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-voice--group (plist-get agent-workspace-telegram-test-group :id))

(defvar agent-workspace-telegram-test-voice--heard "run the tests" "What voice input hears.")
(defvar agent-workspace-telegram-test-voice--error nil "Voice input's error, if any.")
(defvar agent-workspace-telegram-test-voice--missing nil "What voice input lacks, if anything.")
(defvar agent-workspace-telegram-test-voice--transcribed nil "The files transcribed: (FILE CONTENT BUFFER), the latest first.")

(defmacro agent-workspace-telegram-test-voice (&rest body)
  "BODY with the stand-in crew linked, ada's session `ada-session', voice
input and the download stood in for."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let ((agent-workspace-telegram-test-voice--heard "run the tests")
           (agent-workspace-telegram-test-voice--error nil)
           (agent-workspace-telegram-test-voice--missing nil)
           (agent-workspace-telegram-test-voice--transcribed nil)
           (agent-workspace-telegram-voice-confirm t)
           (agent-workspace-telegram-bot-download-function
            (lambda (_path dest callback)
              (with-temp-file dest (insert "OggS"))
              (run-at-time 0 nil callback nil)))
           (ada-session (agent-workspace-telegram-test-buffer "ada · builder")))
       (plist-put (agent-workspace-telegram-test-crew-agent "ada") :buffer ada-session)
       (dlet ((agent-workspace-telegram-voice-missing-function (lambda () agent-workspace-telegram-test-voice--missing))
              (agent-workspace-telegram-voice-transcribe-function
                  (lambda (file callback)
                    (push (list file (with-temp-buffer (insert-file-contents file) (buffer-string)) (current-buffer))
                          agent-workspace-telegram-test-voice--transcribed)
                    (run-at-time 0 nil callback (and (not agent-workspace-telegram-test-voice--error) agent-workspace-telegram-test-voice--heard) agent-workspace-telegram-test-voice--error))))
         (agent-workspace-telegram-test-crew-link)
         (unwind-protect (progn ,@body)
           (clrhash agent-workspace-telegram--hands)
           (kill-buffer ada-session))))))

(defun agent-workspace-telegram-test-voice--note (&rest args)
  "Your voice note (12 s) in the crew's group (ARGS:
`agent-workspace-telegram-test-bot- message''s): its update's message."
  (plist-get (apply #'agent-workspace-telegram-test-bot-message nil (append args (list :chat agent-workspace-telegram-test-group :voice 12))) :message))

(defun agent-workspace-telegram-test-voice--heard-params ()
  "The last \"Heard: \" message the bot sent the group: its params, waited for."
  (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (string-prefix-p "Heard: " (plist-get params :text)))
                                            (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-voice--group)))
                       "heard back")
  (car (last (seq-filter (lambda (params) (string-prefix-p "Heard: " (plist-get params :text)))
                         (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-voice--group)))))

(defun agent-workspace-telegram-test-voice--buttons (params)
  (mapcar (lambda (button) (plist-get button :text))
          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun agent-workspace-telegram-test-voice--press (params label)
  (let ((button (seq-find (lambda (button) (equal (plist-get button :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-settle 0.1)))

(defun agent-workspace-telegram-test-voice--said (regexp)
  "Wait until the bot said something matching REGEXP in the group."
  (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-match-p regexp (plist-get params :text)))
                                            (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-voice--group)))
                       regexp))

(defun agent-workspace-telegram-test-voice--sent ()
  (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
          (reverse (seq-filter (lambda (done) (eq (car done) 'send)) agent-workspace-telegram-test-crew-done))))

(ert-deftest agent-workspace-telegram-voice/in-an-agent-s-topic ()
  "✍ on it; downloaded, transcribed in ada's session, the file deleted;
heard back replying to it, Send / Cancel; Send: to ada, said, 👀."
  (agent-workspace-telegram-test-voice
    (let* ((note (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada")))
           (heard (agent-workspace-telegram-test-voice--heard-params)))
      (should (equal (plist-get heard :text) "Heard: run the tests"))
      (should (equal (plist-get heard :message_thread_id) (agent-workspace-telegram-test-crew-thread "ada")))
      (should (equal (plist-get (plist-get heard :reply_parameters) :message_id) (plist-get note :message_id)))
      (should (equal (agent-workspace-telegram-test-voice--buttons heard) '("Send" "Cancel")))
      (pcase-let ((`(,file ,content ,buffer) (car agent-workspace-telegram-test-voice--transcribed)))
        (should (equal content "OggS"))
        (should (eq buffer ada-session))
        (should-not (file-exists-p file)))
      (should (equal (plist-get (car (plist-get (car (agent-workspace-telegram-test-bot-calls-of "setMessageReaction")) :reaction)) :emoji) "✍"))
      (should-not (agent-workspace-telegram-test-voice--sent))
      (agent-workspace-telegram-test-voice--press heard "Send")
      (should (equal (agent-workspace-telegram-test-voice--sent) '(("ada" "[Telegram] run the tests"))))
      (should (string-search "✓ Sent to ada" (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageText"))) :text)))
      (should (equal (plist-get (car (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "setMessageReaction"))) :reaction)) :emoji)
                     "👀")))))

(ert-deftest agent-workspace-telegram-voice/cancelled ()
  (agent-workspace-telegram-test-voice
    (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (agent-workspace-telegram-test-voice--press (agent-workspace-telegram-test-voice--heard-params) "Cancel")
    (should-not (agent-workspace-telegram-test-voice--sent))
    (should (string-search "✓ Not sent" (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageText"))) :text)))))

(ert-deftest agent-workspace-telegram-voice/in-general-an-agent-each ()
  (agent-workspace-telegram-test-voice
    (agent-workspace-telegram-test-voice--note)
    (let ((heard (agent-workspace-telegram-test-voice--heard-params)))
      (should (equal (agent-workspace-telegram-test-voice--buttons heard) '("ada" "ken" "All" "Cancel")))
      (agent-workspace-telegram-test-voice--press heard "ken"))
    (should (equal (agent-workspace-telegram-test-voice--sent) '(("ken" "[Telegram] run the tests"))))))

(ert-deftest agent-workspace-telegram-voice/a-reply-to-a-hand-naming-its-option ()
  "A reply to ken's raised hand, \"yes allow it\": Allow offered (and Send
as text); pressed, the hand answered."
  (agent-workspace-telegram-test-voice
    (agent-workspace-telegram-test-presence-set 'away)
    (unwind-protect
        (progn
          (agent-workspace-telegram-test-crew-raise "ken" "req-1" "wants to run npm test")
          (agent-workspace-telegram-test-voice--said "ken (reviewer) wants to run npm test")
          (let* ((hand (seq-find (lambda (params) (plist-get params :reply_markup))
                                 (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-voice--group (agent-workspace-telegram-test-crew-thread "ken"))))
                 (agent-workspace-telegram-test-voice--heard "yes, allow it"))
            (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ken") :reply-to (plist-get hand :message_id))
            (let ((heard (agent-workspace-telegram-test-voice--heard-params)))
              (should (equal (agent-workspace-telegram-test-voice--buttons heard) '("Allow" "Send as text" "Cancel")))
              (agent-workspace-telegram-test-voice--press heard "Allow")))
          (agent-workspace-telegram-test-wait (lambda () (member '(answer "ken" "Allow") agent-workspace-telegram-test-crew-done)) "answered")
          (should-not (agent-workspace-telegram-test-voice--sent)))
      (agent-workspace-telegram-test-presence-set 'here))))

(ert-deftest agent-workspace-telegram-voice/an-option-that-fails ()
  "A hand's option said, then pressed, its answer failing: the voice
note's message says why, nothing sent beside it; the hand still waits."
  (agent-workspace-telegram-test-voice
    (agent-workspace-telegram-test-presence-set 'away)
    (unwind-protect
        (progn
          (agent-workspace-telegram-test-crew-raise "ken" "req-1" "wants to run npm test")
          (agent-workspace-telegram-test-voice--said "ken (reviewer) wants to run npm test")
          (let* ((thread (agent-workspace-telegram-test-crew-thread "ken"))
                 (hand (seq-find (lambda (params) (plist-get params :reply_markup))
                                 (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-voice--group thread)))
                 (agent-workspace-telegram-test-voice--heard "yes, allow it"))
            (agent-workspace-telegram-test-voice--note :thread thread :reply-to (plist-get hand :message_id))
            (let ((heard (agent-workspace-telegram-test-voice--heard-params))
                  (sent (length agent-workspace-telegram-test-bot-sent)))
              (cl-letf (((symbol-function 'agent-workspace-hand-answer) (lambda (&rest _) (error "Its session is gone"))))
                (agent-workspace-telegram-test-voice--press heard "Allow")
                (agent-workspace-telegram-test-wait
                 (lambda () (seq-find (lambda (edit) (string-search "Not answered: Its session is gone" (plist-get edit :text)))
                                      (agent-workspace-telegram-test-bot-calls-of "editMessageText")))
                 "said why"))
              (should (= (length agent-workspace-telegram-test-bot-sent) sent))
              (should (gethash (agent-workspace-telegram-test-crew-agent "ken") agent-workspace-telegram--hands)))))
      (agent-workspace-telegram-test-presence-set 'here))))

(ert-deftest agent-workspace-telegram-voice/while-it-asks-its-answer ()
  "ada asking in its session: Send answers it with what you said, not a
prompt."
  (agent-workspace-telegram-test-voice
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                               :kind 'question :options '("Restore" "Rebuild") :takes-text t)
    (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (agent-workspace-telegram-test-voice--press (agent-workspace-telegram-test-voice--heard-params) "Send")
    (should (equal (seq-filter (lambda (done) (eq (car done) 'answer-text)) agent-workspace-telegram-test-crew-done)
                   '((answer-text "ada" "run the tests"))))
    (should-not (agent-workspace-telegram-test-voice--sent))
    (should (string-search "✓ Answered ada" (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageText"))) :text)))))

(ert-deftest agent-workspace-telegram-voice/at-once-without-confirming ()
  (agent-workspace-telegram-test-voice
    (let ((agent-workspace-telegram-voice-confirm nil))
      (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada"))
      (agent-workspace-telegram-test-voice--said "\\`Heard: run the tests\n\n✓ Sent to ada\\'"))
    (should (equal (agent-workspace-telegram-test-voice--sent) '(("ada" "[Telegram] run the tests"))))))

(ert-deftest agent-workspace-telegram-voice/refused-or-failing ()
  "Too long: refused before downloading; voice input missing: said; the
transcription failing: said, the file deleted; nothing heard: said."
  (agent-workspace-telegram-test-voice
    (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada") :voice 400)
    (agent-workspace-telegram-test-voice--said "Too long: at most 5 minutes")
    (should-not (agent-workspace-telegram-test-bot-calls-of "getFile"))
    (let ((agent-workspace-telegram-test-voice--missing "Voice input needs whisper.cpp: run scripts/whisper.sh"))
      (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada"))
      (agent-workspace-telegram-test-voice--said "Voice input needs whisper.cpp: run scripts/whisper.sh\\.")
      (should-not (agent-workspace-telegram-test-bot-calls-of "getFile")))
    (let ((agent-workspace-telegram-test-voice--error "ffmpeg couldn't read it"))
      (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada"))
      (agent-workspace-telegram-test-voice--said "Not heard: ffmpeg couldn't read it\\.")
      (should-not (file-exists-p (car (car agent-workspace-telegram-test-voice--transcribed)))))
    (let ((agent-workspace-telegram-test-voice--heard "  "))
      (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada"))
      (agent-workspace-telegram-test-voice--said "\\`Nothing heard\\.\\'"))
    (should-not (agent-workspace-telegram-test-voice--sent))))

(ert-deftest agent-workspace-telegram-voice/no-transcription-set ()
  "No transcription set (`agent-workspace-telegram-voice-transcribe-function' nil,
as its default): said, nothing downloaded."
  (agent-workspace-telegram-test-voice
    (let ((agent-workspace-telegram-voice-transcribe-function nil)
          (agent-workspace-telegram-voice-missing-function nil))
      (agent-workspace-telegram-test-voice--note :thread (agent-workspace-telegram-test-crew-thread "ada"))
      (agent-workspace-telegram-test-voice--said "\\`Voice notes aren't transcribed in this Emacs: type it instead\\.\\'")
      (should-not (agent-workspace-telegram-test-bot-calls-of "getFile"))
      (should-not agent-workspace-telegram-test-voice--transcribed))))

(ert-deftest agent-workspace-telegram-voice/in-your-chat-with-the-bot ()
  (agent-workspace-telegram-test-voice
    (agent-workspace-telegram-test-bot-message nil :voice 5)
    (agent-workspace-telegram-test-wait (lambda () (seq-some (lambda (params) (string-prefix-p "Voice notes go to a crew's agent" (plist-get params :text)))
                                              (agent-workspace-telegram-test-bot-sent-to 4242)))
                         "said where")
    (should-not (agent-workspace-telegram-test-bot-calls-of "getFile"))))

(ert-deftest agent-workspace-telegram-voice/an-option-named ()
  (should (equal (agent-workspace-telegram-voice--option "always allow it" '("Allow" "Always allow" "Reject")) "Always allow"))
  (should (equal (agent-workspace-telegram-voice--option "Reject." '("Allow" "Reject" :done)) "Reject"))
  (should-not (agent-workspace-telegram-voice--option "allow or reject" '("Allow" "Reject")))
  (should-not (agent-workspace-telegram-voice--option "disallowed" '("Allow" "Reject"))))

(ert-deftest agent-workspace-telegram-voice/downloaded-the-token-on-curl-s-stdin ()
  "curl's command line: -K - alone; its stdin: the file's URL with the
token, where to write it."
  (let* ((dir (file-name-as-directory (make-temp-file (agent-workspace-telegram-test-tmp-file "telegram/curl-") t)))
         (curl (expand-file-name "curl" dir))
         (dest (expand-file-name "note.oga" dir))
         (agent-workspace-telegram-bot-curl-program curl)
         (agent-workspace-telegram-bot--token "123:SECRET-TOKEN")
         (done :waiting))
    (with-temp-file curl
      (insert "#!/bin/sh\n"
              "echo \"$*\" > \"$(dirname \"$0\")/args\"\n"
              "cat > \"$(dirname \"$0\")/config\"\n"
              "printf OggS > \"$(dirname \"$0\")/note.oga\"\n"))
    (set-file-modes curl #o755)
    (agent-workspace-telegram-bot--curl-download "voice/file_7.oga" dest (lambda (why) (setq done why)))
    (agent-workspace-telegram-test-wait (lambda () (not (eq done :waiting))) "downloaded")
    (should-not done)
    (let ((config (with-temp-buffer (insert-file-contents (expand-file-name "config" dir)) (buffer-string))))
      (should (string-search "url = \"https://api.telegram.org/file/bot123:SECRET-TOKEN/voice/file_7.oga\"" config))
      (should (string-search (format "output = \"%s\"" dest) config)))
    (should (equal (string-trim (with-temp-buffer (insert-file-contents (expand-file-name "args" dir)) (buffer-string)))
                   "-K -"))
    (with-temp-file curl (insert "#!/bin/sh\ncat >/dev/null\necho 'curl: (22) 404 bot123:SECRET-TOKEN' >&2\nexit 22\n"))
    (setq done :waiting)
    (agent-workspace-telegram-bot--curl-download "voice/gone.oga" (expand-file-name "gone.oga" dir) (lambda (why) (setq done why)))
    (agent-workspace-telegram-test-wait (lambda () (not (eq done :waiting))) "failed")
    (should (equal done "curl: (22) 404 bot[redacted]"))))

;;; agent-workspace-telegram-voice-tests.el ends here
