;;; agent-workspace-telegram-bot-http.el --- The bot's calls to Telegram's Bot API, through curl  -*- lexical-binding: t; -*-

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

;; The bot's calls to Telegram's Bot API (agent-workspace-telegram.el, THE BOT):
;; curl, asynchronous, never waited for.  Loaded by
;; agent-workspace-telegram-parts.el.
;;
;; A call's URL holds the bot's token (https://api.telegram.org/botTOKEN/
;; METHOD), and a command line's arguments are visible to every program (ps):
;; curl reads its whole configuration from its stdin (-K -), the URL and the
;; request's body in it, nothing on its command line.  Its answer (JSON) parsed
;; to a plist for the caller; no answer (the network down, curl failing): nil.
;; The token never in anything said (`agent-workspace-telegram-bot-redact').
;;
;; Every call goes through `agent-workspace-telegram-bot-http-function' (METHOD
;; PARAMS
;; CALLBACK): the tests' stand-in Telegram answers there.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'agent-workspace-telegram)

;; Defined by a later part, loaded after this one.
(declare-function agent-workspace-telegram-bot--token-get "agent-workspace-telegram-bot")

(defvar agent-workspace-telegram-bot--token nil
  "The bot's token, read where it's kept once, held in memory only.")

(defvar agent-workspace-telegram-bot-http-function #'agent-workspace-telegram-bot--curl
  "How the bot calls the Bot API:
a function of (METHOD PARAMS CALLBACK), calling CALLBACK later with Telegram's
answer (a plist: :ok, :result, :error_code, :description, :parameters), or nil
when none came.")

(defun agent-workspace-telegram-bot-redact (text)
  "TEXT without the bot's token: [redacted] in its place."
  (if (and (stringp text) agent-workspace-telegram-bot--token (not (string-empty-p agent-workspace-telegram-bot--token)))
      (string-replace agent-workspace-telegram-bot--token "[redacted]" text)
    text))

(defun agent-workspace-telegram-bot--curl-quote (value)
  "VALUE as curl's configuration quotes it:
in double quotes, its \\, \", newlines, returns and tabs escaped."
  (concat "\""
          (replace-regexp-in-string
           "[\\\\\"\n\r\t]"
           (lambda (char)
             (pcase char ("\\" "\\\\") ("\"" "\\\"") ("\n" "\\n") ("\r" "\\r") ("\t" "\\t")))
           value t t)
          "\""))

(defun agent-workspace-telegram-bot--json-value (value)
  "VALUE as `json-serialize' takes it:
lists of objects or rows (a button keyboard's) as arrays, nil as false."
  (cond ((null value) :false)
        ((eq value t) t)
        ((and (consp value) (keywordp (car value)))
         (cl-loop for (key val) on value by #'cddr
                  append (list key (agent-workspace-telegram-bot--json-value val))))
        ((consp value) (vconcat (mapcar #'agent-workspace-telegram-bot--json-value value)))
        ((vectorp value) (vconcat (mapcar #'agent-workspace-telegram-bot--json-value value)))
        (t value)))

(defun agent-workspace-telegram-bot--files (params)
  "PARAMS' files: (KEY . PATH) for each value (:file PATH)."
  (cl-loop for (key val) on params by #'cddr
           when (and (consp val) (eq (car val) :file))
           collect (cons key (cadr val))))

(defun agent-workspace-telegram-bot--curl-config (method params timeout)
  "The configuration of curl for METHOD with PARAMS: its URL, its body (JSON;
multipart when a value is a file, (:file PATH)), at most TIMEOUT seconds."
  (let ((files (agent-workspace-telegram-bot--files params)))
    (concat
     (format "url = %s\n" (agent-workspace-telegram-bot--curl-quote
                           (format "https://api.telegram.org/bot%s/%s" agent-workspace-telegram-bot--token method)))
     "silent\nshow-error\n"
     (format "max-time = %d\n" timeout)
     (if files
         (cl-loop for (key val) on params by #'cddr
                  concat (let ((name (substring (symbol-name key) 1)))
                           (if (and (consp val) (eq (car val) :file))
                               (format "form = %s\n" (agent-workspace-telegram-bot--curl-quote
                                                      (format "%s=@%s" name (expand-file-name (cadr val)))))
                             (format "form-string = %s\n"
                                     (agent-workspace-telegram-bot--curl-quote
                                      (format "%s=%s" name (if (stringp val) val
                                                             (json-serialize (agent-workspace-telegram-bot--json-value val)))))))))
       (concat "header = \"Content-Type: application/json\"\n"
               (format "data-binary = %s\n"
                       (agent-workspace-telegram-bot--curl-quote
                        (if params (json-serialize (agent-workspace-telegram-bot--json-value params)) "{}"))))))))

(defun agent-workspace-telegram-bot--parse (text)
  "Telegram's answer TEXT (JSON) as a plist (true t, false and null nil);
nil if it isn't JSON."
  (condition-case nil
      (json-parse-string text :object-type 'plist :array-type 'list :null-object nil :false-object nil)
    (json-error nil)))

(defun agent-workspace-telegram-bot--curl (method params callback)
  "Call METHOD with PARAMS through curl (see above);
CALLBACK gets the answer (a plist), or nil when none came.  getUpdates waits up
to its :timeout."
  (let* ((timeout (+ 10 (or (plist-get params :timeout) 20)))
         (buffer (generate-new-buffer " *telegram-bot-call*"))
         (process (make-process
                   :name "telegram-bot-call" :buffer buffer
                   :command (list agent-workspace-telegram-bot-curl-program "-K" "-")
                   :connection-type 'pipe :noquery t
                   :coding '(utf-8 . utf-8)
                   :stderr (get-buffer-create " *telegram-bot-curl-errors*")
                   :sentinel (lambda (process _event)
                               (unless (process-live-p process)
                                 (let ((answer (and (eq (process-status process) 'exit)
                                                    (with-current-buffer (process-buffer process)
                                                      (agent-workspace-telegram-bot--parse (buffer-string))))))
                                   (kill-buffer (process-buffer process))
                                   (funcall callback answer)))))))
    (process-send-string process (agent-workspace-telegram-bot--curl-config method params timeout))
    (process-send-eof process)
    process))

(defvar agent-workspace-telegram-bot--under-way 0
  "Calls under way: not answered yet, or waiting to be made again.
Not getUpdates, which waits for an update.")

(defun agent-workspace-telegram-bot-call (method params &optional callback)
  "Call the Bot API's METHOD with PARAMS (a plist; a file's value (:file PATH));
CALLBACK, if any, gets the answer (a plist, or nil).  The bot needn't run: its
token is read first if it wasn't yet."
  (unless agent-workspace-telegram-bot--token
    (agent-workspace-telegram-bot--token-get))
  (let ((callback (or callback #'ignore)))
    (if (equal method "getUpdates")
        (funcall agent-workspace-telegram-bot-http-function method params callback)
      (cl-incf agent-workspace-telegram-bot--under-way)
      (condition-case err
          (funcall agent-workspace-telegram-bot-http-function method params
                   (lambda (answer)
                     (cl-decf agent-workspace-telegram-bot--under-way)
                     (funcall callback answer)))
        ;; Not made (no curl): nothing will answer it.
        (error (cl-decf agent-workspace-telegram-bot--under-way)
               (signal (car err) (cdr err)))))))

;; DOWNLOADING
;; A file Telegram keeps (a voice note you sent): getFile gives its path, then
;; its URL (https://api.telegram.org/file/botTOKEN/PATH) holds the token too:
;; curl reads it from its stdin, as a call's; it writes the file.

(defvar agent-workspace-telegram-bot-download-function #'agent-workspace-telegram-bot--curl-download
  "How the bot downloads a file Telegram keeps:
a function of (PATH DEST CALLBACK), PATH getFile's, CALLBACK called with nil
once DEST has it, else with why not (the tests use a stand-in).")

(defconst agent-workspace-telegram-bot-download-limit (* 20 1024 1024)
  "The biggest file a bot may download, in bytes (Telegram's limit).")

(defun agent-workspace-telegram-bot--curl-download (path dest callback)
  "Download Telegram's file PATH to DEST through curl.
Its configuration on its stdin; CALLBACK gets nil once done, else why
not."
  (let* ((errors (generate-new-buffer " *telegram-bot-download-errors*"))
         ;; Its errors through a pipe of their own, nothing added to them (the
         ;; default sentinel's "Process ... finished").
         (pipe (make-pipe-process :name "telegram-bot-download errors" :buffer errors
                                  :sentinel #'ignore :noquery t :coding 'utf-8))
         (process (make-process
                   :name "telegram-bot-download" :buffer nil
                   :command (list agent-workspace-telegram-bot-curl-program "-K" "-")
                   :connection-type 'pipe :noquery t
                   :coding '(utf-8 . utf-8)
                   :stderr pipe
                   :sentinel (lambda (process _event)
                               (unless (process-live-p process)
                                 ;; All of its errors read, then the pipe gone
                                 ;; before its buffer.
                                 (let ((until (+ (float-time) 2)))
                                   (while (and (process-live-p pipe) (< (float-time) until))
                                     (accept-process-output pipe 0.05)))
                                 (delete-process pipe)
                                 (let ((why (unless (and (eq (process-status process) 'exit)
                                                         (= (process-exit-status process) 0)
                                                         (file-exists-p dest))
                                              (let ((said (string-trim (with-current-buffer errors (buffer-string)))))
                                                (agent-workspace-telegram-bot-redact (if (string-empty-p said) "curl failed" said))))))
                                   (kill-buffer errors)
                                   (funcall callback why)))))))
    (process-send-string
     process
     (concat (format "url = %s\n" (agent-workspace-telegram-bot--curl-quote
                                   (format "https://api.telegram.org/file/bot%s/%s" agent-workspace-telegram-bot--token path)))
             "silent\nshow-error\nfail\nmax-time = 120\n"
             (format "output = %s\n" (agent-workspace-telegram-bot--curl-quote (expand-file-name dest)))))
    (process-send-eof process)
    process))

(defun agent-workspace-telegram-bot-download (file-id dest callback)
  "Download the file Telegram keeps as FILE-ID to DEST;
CALLBACK gets nil once done, else why not (too big for a bot, gone, the
network)."
  (agent-workspace-telegram-bot-call
   "getFile" (list :file_id file-id)
   (lambda (answer)
     (let ((file (plist-get answer :result)))
       (cond ((not (plist-get file :file_path))
              (funcall callback (or (plist-get answer :description) "Telegram didn't give the file")))
             ((> (or (plist-get file :file_size) 0) agent-workspace-telegram-bot-download-limit)
              (funcall callback "too big for a bot to download (20 MB at most)"))
             (t (funcall agent-workspace-telegram-bot-download-function (plist-get file :file_path) dest callback)))))))

(provide 'agent-workspace-telegram-bot-http)

;;; agent-workspace-telegram-bot-http.el ends here
