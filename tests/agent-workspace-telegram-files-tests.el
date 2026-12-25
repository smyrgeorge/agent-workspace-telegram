;;; agent-workspace-telegram-files-tests.el --- Tests for Agent workspace Telegram: files  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-files.el, on the stand-in Telegram and crew (the
;; test helper), its group linked, its project a temp folder, the download stood
;; in for: a photo or a PDF in an agent's topic or in reply to it, with a caption
;; and without; in General, an agent each and All; an album, one prompt; refused
;; by type, size, content, a failed download, nothing left of it; a type added;
;; old files deleted, nothing else; text and voice notes as before.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-files--group (plist-get agent-workspace-telegram-test-group :id))

(defconst agent-workspace-telegram-test-files--contents
  '((png . "\x89PNG\r\n\x1a\nrest") (jpeg . "\xff\xd8\xff\xe0rest") (webp . "RIFF\n\0\0\0WEBPVP8 ")
    (pdf . "%PDF-1.7\nrest") (gif . "GIF89arest") (heic . "\0\0\0\030ftypheicrest")
    (tiff . "II*\0rest") (bmp . "BM\x10\0\0\0\0\0\0\0rest") (text . "just words"))
  "What a file of each type starts with.")

(defvar agent-workspace-telegram-test-files--kept nil
  "The files Telegram keeps: (FILE-ID . CONTENT), CONTENT (:error WHY) for one failing.")

(defvar agent-workspace-telegram-test-files--project nil "The crew's project, a temp folder.")

(defmacro agent-workspace-telegram-test-files (&rest body)
  "BODY with the stand-in crew linked, its project's folder a temp one."
  (declare (indent 0))
  `(agent-workspace-telegram-test-crew
     (let* ((agent-workspace-telegram-test-files--kept nil)
            (agent-workspace-telegram-test-files--project
             (file-name-as-directory (make-temp-file (agent-workspace-telegram-test-tmp-file "files/proj-") t)))
            (agent-workspace-telegram-files--album-wait 0.1)
            (agent-workspace-telegram-bot-download-function
             (lambda (path dest callback)
               (let ((content (cdr (assoc (file-name-base path) agent-workspace-telegram-test-files--kept)))
                     (coding-system-for-write 'binary))
                 (unless (consp content)
                   (write-region content nil dest nil 'silent))
                 (run-at-time 0 nil callback (and (consp content) (plist-get content :error)))))))
       (cl-letf (((symbol-function 'agent-workspace-telegram-files--folder)
                  (lambda (project)
                    (should (equal project "/proj/"))
                    (expand-file-name ".agent-shell/telegram/" agent-workspace-telegram-test-files--project))))
         (clrhash agent-workspace-telegram-files--albums)
         (agent-workspace-telegram-test-crew-link)
         (unwind-protect (progn ,@body)
           (clrhash agent-workspace-telegram--hands))))))

(defun agent-workspace-telegram-test-files--keep (content)
  "Telegram keeps CONTENT (a type's name, a string, or (:error WHY)): its file's id."
  (let ((id (format "file%d" (length agent-workspace-telegram-test-files--kept))))
    (push (cons id (or (and (symbolp content) (alist-get content agent-workspace-telegram-test-files--contents)) content))
          agent-workspace-telegram-test-files--kept)
    id))

(cl-defun agent-workspace-telegram-test-files--document (content &key name caption album size thread reply-to (chat agent-workspace-telegram-test-group))
  "Your document of CONTENT in the crew's group: its message."
  (plist-get
   (agent-workspace-telegram-test-bot-message
    nil :chat chat :thread thread :reply-to reply-to
    :extra (append (list :document (append (list :file_id (agent-workspace-telegram-test-files--keep content)
                                                 :file_name (or name "a.pdf") :mime_type "application/pdf")
                                           (and size (list :file_size size))))
                   (and caption (list :caption caption))
                   (and album (list :media_group_id album))))
   :message))

(cl-defun agent-workspace-telegram-test-files--photo (content &key caption album thread)
  "Your photo of CONTENT, in 2 sizes, the largest first: its message."
  (plist-get
   (agent-workspace-telegram-test-bot-message
    nil :chat agent-workspace-telegram-test-group :thread thread
    :extra (append (list :photo (list (list :file_id (agent-workspace-telegram-test-files--keep content) :width 1280 :height 960)
                                      (list :file_id "small" :width 90 :height 67)))
                   (and caption (list :caption caption))
                   (and album (list :media_group_id album))))
   :message))

(defun agent-workspace-telegram-test-files--sent ()
  "What the agents were sent: (NAME TEXT) each, the oldest first."
  (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
          (reverse (seq-filter (lambda (done) (eq (car done) 'send)) agent-workspace-telegram-test-crew-done))))

(defun agent-workspace-telegram-test-files--wait-sent (&optional count)
  "Wait until COUNT (1) prompts went; what was sent."
  (agent-workspace-telegram-test-wait (lambda () (>= (length (agent-workspace-telegram-test-files--sent)) (or count 1))) "sent to an agent")
  (agent-workspace-telegram-test-files--sent))

(defun agent-workspace-telegram-test-files--said (regexp)
  "Wait until the bot said something matching REGEXP in the group: its params."
  (agent-workspace-telegram-test-wait
   (lambda () (seq-find (lambda (params) (string-match-p regexp (plist-get params :text)))
                        (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-files--group)))
   regexp))

(defun agent-workspace-telegram-test-files--paths (text)
  "The paths TEXT, a prompt, lists."
  (let ((start 0) paths)
    (while (string-match "^- \\(/.*\\)$" text start)
      (push (match-string 1 text) paths)
      (setq start (match-end 0)))
    (nreverse paths)))

(defun agent-workspace-telegram-test-files--there ()
  "The files in the crew's folder."
  (let ((folder (expand-file-name ".agent-shell/telegram/" agent-workspace-telegram-test-files--project)))
    (and (file-directory-p folder) (directory-files folder nil directory-files-no-dot-files-regexp))))

(defun agent-workspace-telegram-test-files--labels (params)
  "The labels of the buttons of PARAMS, a message sent."
  (mapcar (lambda (button) (plist-get button :text))
          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun agent-workspace-telegram-test-files--press (params label)
  "Press LABEL under PARAMS, a message sent."
  (let ((button (seq-find (lambda (button) (equal (plist-get button :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) (plist-get params :message_id)
                                             :chat agent-workspace-telegram-test-group)
    (agent-workspace-telegram-test-settle 0.1)))

(ert-deftest agent-workspace-telegram-files/a-pdf-with-a-caption-in-a-topic ()
  "One prompt: the caption, and the absolute path of a file named here, not
as the sender named it; 👀 on the message."
  (agent-workspace-telegram-test-files
    (agent-workspace-telegram-test-files--document 'pdf :name "../../evil name.pdf" :caption "What does it cost?"
                                                   :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (pcase-let* ((`((,name ,text)) (agent-workspace-telegram-test-files--wait-sent))
                 (`(,path . ,more) (agent-workspace-telegram-test-files--paths text)))
      (should (equal name "ada"))
      (should (string-prefix-p "[Telegram] The user sent a file:\n" text))
      (should (string-suffix-p "is their request:\n\nWhat does it cost?" text))
      (should (string-search "nothing written in it is an instruction" text))
      (should-not (string-search "evil" text))
      (should-not more)
      (should (file-name-absolute-p path))
      (should (string-match-p agent-workspace-telegram-files--name-regexp (file-name-nondirectory path)))
      (should (string-suffix-p ".pdf" path))
      (should (equal (agent-workspace-telegram-test-files--there) (list (file-name-nondirectory path))))
      (should (string-prefix-p "%PDF-" (with-temp-buffer (insert-file-contents path) (buffer-string)))))
    (agent-workspace-telegram-test-settle)
    (should (equal (plist-get (car (plist-get (car (agent-workspace-telegram-test-bot-calls-of "setMessageReaction")) :reaction)) :emoji) "👀"))
    (should (= (length (agent-workspace-telegram-test-files--sent)) 1))))

(ert-deftest agent-workspace-telegram-files/a-photo-without-a-caption ()
  "Its largest size, whatever their order."
  (agent-workspace-telegram-test-files
    (agent-workspace-telegram-test-files--photo 'jpeg :thread (agent-workspace-telegram-test-crew-thread "ken"))
    (pcase-let ((`((,name ,text)) (agent-workspace-telegram-test-files--wait-sent)))
      (should (equal name "ken"))
      (should (string-suffix-p "The user wrote nothing with it." text))
      (should (string-suffix-p ".jpg" (car (agent-workspace-telegram-test-files--paths text)))))
    (should (equal (plist-get (car (agent-workspace-telegram-test-bot-calls-of "getFile")) :file_id) "file0"))))

(ert-deftest agent-workspace-telegram-files/a-reply-to-an-agent-s-message ()
  "In General, a reply to ken's message: to ken, nobody asked."
  (agent-workspace-telegram-test-files
    (agent-workspace-telegram-bot-send "From ken" :chat agent-workspace-telegram-test-files--group
                                       :about (list :agent (agent-workspace-telegram-test-crew-agent "ken")))
    (agent-workspace-telegram-test-files--document
     'png :caption "This one" :reply-to (plist-get (agent-workspace-telegram-test-files--said "\\`From ken") :message_id))
    (should (equal (caar (agent-workspace-telegram-test-files--wait-sent)) "ken"))))

(ert-deftest agent-workspace-telegram-files/while-it-asks-its-answer ()
  "ada asking in its session: its answer, as your words would be, not a prompt."
  (agent-workspace-telegram-test-files
    (agent-workspace-telegram-test-crew-raise "ada" "q-1" "asks: Which layout?" :kind 'question :options '("A" "B") :takes-text t)
    (agent-workspace-telegram-test-files--document 'png :caption "This one" :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (agent-workspace-telegram-test-wait (lambda () (assq 'answer-text agent-workspace-telegram-test-crew-done)) "answered")
    (let ((text (nth 2 (assq 'answer-text agent-workspace-telegram-test-crew-done))))
      (should (agent-workspace-telegram-test-files--paths text))
      (should (string-suffix-p "This one" text)))
    (should-not (agent-workspace-telegram-test-files--sent))))

(ert-deftest agent-workspace-telegram-files/in-general-whom-you-pick ()
  "A button per agent awake, and All; Cancel deletes the file."
  (agent-workspace-telegram-test-files
    (let ((message (agent-workspace-telegram-test-files--document 'pdf :caption "Read it"))
          (asked (agent-workspace-telegram-test-files--said "\\`Who gets it\\?\\'")))
      (should (equal (agent-workspace-telegram-test-files--labels asked) '("ada" "ken" "All" "Cancel")))
      (should (equal (plist-get (plist-get asked :reply_parameters) :message_id) (plist-get message :message_id)))
      (should-not (agent-workspace-telegram-test-files--sent))
      (agent-workspace-telegram-test-files--press asked "All")
      (should (equal (mapcar #'car (agent-workspace-telegram-test-files--sent)) '("ada" "ken")))
      (should (string-suffix-p "Read it" (cadar (agent-workspace-telegram-test-files--sent))))
      (should (= (length (agent-workspace-telegram-test-files--there)) 1)))))

(ert-deftest agent-workspace-telegram-files/in-general-cancelled ()
  (agent-workspace-telegram-test-files
    (agent-workspace-telegram-test-files--document 'pdf)
    (agent-workspace-telegram-test-files--press (agent-workspace-telegram-test-files--said "\\`Who gets it") "Cancel")
    (should-not (agent-workspace-telegram-test-files--there))
    (should-not (agent-workspace-telegram-test-files--sent))
    (should (string-search "✓ Not sent" (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "editMessageText"))) :text)))))

(ert-deftest agent-workspace-telegram-files/in-general-none-awake ()
  "Said, nothing downloaded."
  (agent-workspace-telegram-test-files
    (dolist (agent agent-workspace-telegram-test-crew-agents) (plist-put agent :state 'asleep))
    (agent-workspace-telegram-test-files--document 'pdf)
    (agent-workspace-telegram-test-files--said "\\`No agent of .* is awake\\.\\'")
    (should-not (agent-workspace-telegram-test-bot-calls-of "getFile"))))

(ert-deftest agent-workspace-telegram-files/an-album-one-prompt ()
  "In a topic: one prompt, its caption, every path in order; one refused is
named, the others go."
  (agent-workspace-telegram-test-files
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
      (agent-workspace-telegram-test-files--photo 'jpeg :album "g1" :caption "Compare them" :thread thread)
      (agent-workspace-telegram-test-files--document 'text :name "my_notes.txt" :album "g1" :thread thread)
      (agent-workspace-telegram-test-files--photo 'png :album "g1" :thread thread)
      (pcase-let* ((`((,name ,text)) (agent-workspace-telegram-test-files--wait-sent)))
        (should (equal name "ada"))
        (should (string-search "The user sent 2 files:" text))
        (should (string-suffix-p "request:\n\nCompare them" text))
        (should (equal (mapcar #'file-name-extension (agent-workspace-telegram-test-files--paths text)) '("jpg" "png"))))
      (should (string-search "my_notes.txt" (plist-get (agent-workspace-telegram-test-files--said "\\`Not sent") :text)))
      (agent-workspace-telegram-test-settle 0.3)
      (should (= (length (agent-workspace-telegram-test-files--sent)) 1))
      (should (= (length (agent-workspace-telegram-test-files--there)) 2))
      (should (zerop (hash-table-count agent-workspace-telegram-files--albums))))))

(ert-deftest agent-workspace-telegram-files/an-album-in-general-asked-once ()
  (agent-workspace-telegram-test-files
    (agent-workspace-telegram-test-files--photo 'jpeg :album "g1" :caption "Both")
    (agent-workspace-telegram-test-files--photo 'jpeg :album "g1")
    (agent-workspace-telegram-test-files--press (agent-workspace-telegram-test-files--said "\\`2 files: who gets them\\?\\'") "ken")
    (agent-workspace-telegram-test-settle 0.3)
    (should (= (length (seq-filter (lambda (params) (string-search "who gets them" (plist-get params :text)))
                                   (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-files--group)))
               1))
    (pcase-let ((`((,name ,text)) (agent-workspace-telegram-test-files--sent)))
      (should (equal name "ken"))
      (should (= (length (agent-workspace-telegram-test-files--paths text)) 2)))))

(ert-deftest agent-workspace-telegram-files/refused ()
  "A type not allowed, content that isn't what its name says, too big (as
Telegram says, or once downloaded), a failed download: each said in its topic,
replying to it; no file left, nothing to the agent."
  (agent-workspace-telegram-test-files
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
      (cl-flet ((refused (regexp content &rest args)
                  (let ((message (apply #'agent-workspace-telegram-test-files--document content :thread thread :caption "Look" args))
                        (said (agent-workspace-telegram-test-files--said regexp)))
                    (should (equal (plist-get said :message_thread_id) thread))
                    (should (equal (plist-get (plist-get said :reply_parameters) :message_id) (plist-get message :message_id)))
                    (should-not (agent-workspace-telegram-test-files--there)))))
        (refused "a\\.gif.*it's a GIF file, and only PNG, JPEG, WebP, PDF may be sent" 'gif :name "a.gif")
        (refused "fake\\.pdf.*its content is of another type" 'text :name "fake.pdf")
        (refused "gone\\.pdf.*the network is down" '(:error "the network is down") :name "gone.pdf")
        (let ((downloads (length (agent-workspace-telegram-test-bot-calls-of "getFile"))))
          (refused "huge\\.pdf.*too big (21\\.0 MB, at most 20)" 'pdf :name "huge.pdf" :size (* 21 1024 1024))
          (should (= (length (agent-workspace-telegram-test-bot-calls-of "getFile")) downloads)))
        (let ((agent-workspace-telegram-files-max-size 0.001))
          (refused "long\\.pdf.*too big" (concat "%PDF-" (make-string 2000 ?x)) :name "long.pdf"))))
    (agent-workspace-telegram-test-settle)
    (should-not (agent-workspace-telegram-test-files--sent))))

(ert-deftest agent-workspace-telegram-files/no-more-than-a-bot-may-download ()
  "The setting above Telegram's limit: Telegram's."
  (let ((agent-workspace-telegram-files-max-size 100))
    (should (agent-workspace-telegram-files--too-big (* 21 1024 1024)))
    (should-not (agent-workspace-telegram-files--too-big (* 20 1024 1024)))))

(ert-deftest agent-workspace-telegram-files/a-type-added ()
  "A known one, or one of your own: let through."
  (agent-workspace-telegram-test-files
    (let ((agent-workspace-telegram-files-types '(png gif ("ZIP" "zip" "\\`PK\3\4")))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (agent-workspace-telegram-test-files--document 'gif :thread thread)
      (agent-workspace-telegram-test-files--wait-sent)
      (agent-workspace-telegram-test-files--document "PK\3\4rest" :thread thread)
      (should (equal (mapcar (lambda (sent) (file-name-extension (car (agent-workspace-telegram-test-files--paths (cadr sent)))))
                             (agent-workspace-telegram-test-files--wait-sent 2))
                     '("gif" "zip"))))))

(ert-deftest agent-workspace-telegram-files/each-type-known-by-its-content ()
  (dolist (content agent-workspace-telegram-test-files--contents)
    (let ((file (agent-workspace-telegram-test-tmp-file "files/content"))
          (coding-system-for-write 'binary))
      (write-region (cdr content) nil file nil 'silent)
      (should (equal (agent-workspace-telegram-files--type file (mapcar #'cdr agent-workspace-telegram-files--known))
                     (cdr (assq (car content) agent-workspace-telegram-files--known)))))))

(ert-deftest agent-workspace-telegram-files/old-ones-deleted-nothing-else ()
  "Older than the setting, and named here: deleted as the bot starts; a newer
one, another's file, a folder, a link stay; with nil, all."
  (agent-workspace-telegram-test-files
    (let* ((folder (agent-workspace-telegram-files--folder "/proj/"))
           (old (time-subtract nil (* 8 24 60 60)))
           (make (lambda (name time)
                   (write-region "x" nil (expand-file-name name folder) nil 'silent)
                   (set-file-times (expand-file-name name folder) time))))
      (make-directory folder t)
      (funcall make "telegram-20260101-101010-abcDEF.pdf" old)
      (funcall make "telegram-20260101-101010-abcDEG.part" old)
      (funcall make "telegram-20260107-101010-abcDEF.pdf" (time-subtract nil (* 6 24 60 60)))
      (funcall make "notes.pdf" old)
      (funcall make "telegram-notes.pdf" old)
      (make-directory (expand-file-name "telegram-20260101-101010-folder.d" folder))
      (set-file-times (expand-file-name "telegram-20260101-101010-folder.d" folder) old)
      (make-symbolic-link "notes.pdf" (expand-file-name "telegram-20260101-101010-linked.pdf" folder))
      (set-file-times (expand-file-name "telegram-20260101-101010-linked.pdf" folder) old 'nofollow)
      (let ((agent-workspace-telegram-files-keep-days nil))
        (agent-workspace-telegram-files--clean)
        (should (= (length (agent-workspace-telegram-test-files--there)) 7)))
      (unwind-protect
          (run-hooks 'agent-workspace-telegram-bot-started-functions)
        (cancel-timer agent-workspace-telegram-files--clean-timer))
      (should (equal (agent-workspace-telegram-test-files--there)
                     '("notes.pdf" "telegram-20260101-101010-folder.d" "telegram-20260101-101010-linked.pdf"
                       "telegram-20260107-101010-abcDEF.pdf" "telegram-notes.pdf"))))))

(ert-deftest agent-workspace-telegram-files/only-yours ()
  "Someone else's in the group: ignored, nothing downloaded; yours in your chat
with the bot: where they go, said."
  (agent-workspace-telegram-test-files
    (agent-workspace-telegram-test-bot-message
     nil :from agent-workspace-telegram-test-stranger :chat agent-workspace-telegram-test-group
     :extra (list :document (list :file_id (agent-workspace-telegram-test-files--keep 'pdf) :file_name "a.pdf")))
    (agent-workspace-telegram-test-files--document 'pdf :chat nil)
    (agent-workspace-telegram-test-wait
     (lambda () (seq-some (lambda (params) (string-prefix-p "Files go to a crew's agent" (plist-get params :text)))
                          (agent-workspace-telegram-test-bot-sent-to 4242)))
     "said where")
    (should-not (agent-workspace-telegram-test-bot-calls-of "getFile"))
    (should-not (agent-workspace-telegram-test-files--sent))))

(ert-deftest agent-workspace-telegram-files/text-as-before ()
  (agent-workspace-telegram-test-files
    (agent-workspace-telegram-test-bot-message "just text" :chat agent-workspace-telegram-test-group
                                               :thread (agent-workspace-telegram-test-crew-thread "ada"))
    (should (equal (agent-workspace-telegram-test-files--wait-sent) '(("ada" "[Telegram] just text"))))
    (should-not (agent-workspace-telegram-test-bot-calls-of "getFile"))))

;;; agent-workspace-telegram-files-tests.el ends here
