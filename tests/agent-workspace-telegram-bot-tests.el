;;; agent-workspace-telegram-bot-tests.el --- Tests for Agent workspace Telegram: bot  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-bot.el and agent-workspace-telegram-bot-http.el, on
;; the stand-in Telegram (the test helper, its Bot API and keyring): setting the
;; bot up (its token checked and kept, the pairing's code), only you heard, long
;; polling (again at once, after a while when Telegram is out of reach, stopped
;; on a refused token), sending (HTML, long text cut, a file, buttons and their
;; presses (a popup), a reply traced to what it's about, an edit, answered
;; elsewhere, a message in several parts), the rate, Telegram out of reach or
;; refusing what waits for you, forgetting it; when it runs (a crew open, being
;; paired), what you wrote while it didn't.  curl: its configuration on its
;; stdin, the token on no command line.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defvar agent-workspace-telegram-bot-retries)
(defvar agent-workspace-telegram-bot-rate)
(defvar agent-workspace-telegram-bot-rate-window)
(defvar agent-workspace-telegram-bot--code)
(defvar agent-workspace-telegram-bot-qrencode-program)
(defvar agent-workspace-telegram-bot-token-get-function)
(defvar agent-workspace-telegram-bot-token-save-function)
(defvar agent-workspace-telegram-bot-token-delete-function)
(defvar agent-workspace-telegram-bot-token-read-function)
(defvar auth-sources)
(defvar auth-source-save-behavior)
(defvar auth-source-netrc-use-gpg-tokens)

(defun agent-workspace-telegram-test-bot--sent-texts ()
  "The texts the bot sent, the oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (agent-workspace-telegram-test-bot-calls-of "sendMessage")))

(defun agent-workspace-telegram-test-bot--wait-sent (n)
  "Wait until the bot sent N messages."
  (agent-workspace-telegram-test-wait (lambda () (>= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) n))
                       (format "%d messages sent" n)))

;; ====== SETTING IT UP ======

(ert-deftest agent-workspace-telegram-bot/set-up-and-paired ()
  "The token checked (getMe), kept in the keyring under the bot's name; a
code shown; polling; a wrong code nothing; the right one from you: paired,
said, kept in its file (no secret), the window with its QR code closed."
  (agent-workspace-telegram-test-with
    (let ((code (agent-workspace-telegram-test-bot-setup-code)))
      (should (equal (agent-workspace-telegram-test--keyring-get :host "api.telegram.org" :user "stand_in_emacs_bot")
                     agent-workspace-telegram-test-bot-token))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-polling-p "polling")
      (should-not (agent-workspace-telegram-bot-paired-p))
      (let ((inhibit-message t))
        (agent-workspace-telegram-test-bot-message "/start 000000")
        (agent-workspace-telegram-test-bot-handled))
      (should-not (agent-workspace-telegram-bot-paired-p))
      (let ((window (display-buffer "*Telegram bot*" '(display-buffer-pop-up-window))))
        (should (window-live-p window))
        (agent-workspace-telegram-test-bot-message (concat "/start " code))
        (agent-workspace-telegram-test-wait #'agent-workspace-telegram-bot-paired-p "paired")
        (should-not (window-live-p window)))
      (should-not (get-buffer "*Telegram bot*"))
      (should (equal (plist-get (agent-workspace-telegram-bot-pairing) :user-id) 4242))
      (agent-workspace-telegram-test-bot--wait-sent 1)
      (should (string-prefix-p "Paired" (car (agent-workspace-telegram-test-bot--sent-texts))))
      (let ((file (with-temp-buffer (insert-file-contents agent-workspace-telegram-bot-file) (buffer-string))))
        (should (string-search ":user-id 4242" file))
        (should-not (string-search agent-workspace-telegram-test-bot-token file))))))

(ert-deftest agent-workspace-telegram-bot/a-token-refused-or-malformed ()
  (agent-workspace-telegram-test-with
    (should-error (agent-workspace-telegram-bot-setup "not a token") :type 'user-error)
    (push '("getMe" . (:ok nil :error_code 401 :description "Unauthorized")) agent-workspace-telegram-test-bot-replies)
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (push (apply #'format format args) said))))
        (agent-workspace-telegram-bot-setup agent-workspace-telegram-test-bot-token)
        (agent-workspace-telegram-test-wait (lambda () said) "said"))
      (should (string-search "refused" (car said))))
    (should-not agent-workspace-telegram-test-keyring)))

(ert-deftest agent-workspace-telegram-bot/pairing-by-a-link ()
  "The pairing's code: 32 of a link's characters, the system's random, a new
one each time; shown as the bot's link (a button opening it) and as the
/start line; no QR code without qrencode."
  (agent-workspace-telegram-test-with
    (let ((code (agent-workspace-telegram-test-bot-setup-code))
          (link nil))
      (should (string-match-p "\\`[A-Za-z0-9_-]\\{32\\}\\'" code))
      (with-current-buffer "*Telegram bot*"
        (should (string-search (concat "/start " code) (buffer-string)))
        (should-not (string-search "scan this" (buffer-string)))
        (goto-char (point-min))
        (search-forward "https://t.me/")
        (let ((button (button-at (point))))
          (should button)
          (cl-letf (((symbol-function 'browse-url) (lambda (url &rest _) (setq link url))))
            (button-activate button))))
      (should (equal link (concat "https://t.me/stand_in_emacs_bot?start=" code)))
      (agent-workspace-telegram-bot-stop)
      (should-not (equal code (agent-workspace-telegram-test-bot-setup-code))))))

(ert-deftest agent-workspace-telegram-bot/pairing-qr-code ()
  "With qrencode: the link drawn as a QR code (text in a batch Emacs), the
link on qrencode's stdin, never on its command line."
  (agent-workspace-telegram-test-with
    (let ((qrencode (agent-workspace-telegram-test-tmp-file "telegram/qrencode")))
      (with-temp-file qrencode
        (insert "#!/bin/sh\nprintf 'ARGS[%s] ' \"$*\"; printf 'IN<'; cat; printf '>\\n'\n"))
      (set-file-modes qrencode #o755)
      (let* ((agent-workspace-telegram-bot-qrencode-program qrencode)
             (code (agent-workspace-telegram-test-bot-setup-code))
             (text (with-current-buffer "*Telegram bot*" (buffer-string))))
        (should (string-search "scan this" text))
        (should (string-search (format "IN<https://t.me/stand_in_emacs_bot?start=%s>" code) text))
        (should (string-match "ARGS\\[\\([^]]*\\)\\]" text))
        (should-not (string-search code (match-string 1 text)))))))

(ert-deftest agent-workspace-telegram-bot/wrong-pairing-codes-counted ()
  "Wrong codes, from anyone, counted and said with who sent them; a bare
/start not counted; at the fifth, the code dropped, said: the right one
then pairs no one."
  (agent-workspace-telegram-test-with
    (let ((code (agent-workspace-telegram-test-bot-setup-code))
          said warned)
      ;; It polls on without the code.
      (agent-workspace-telegram-bot-need 'test)
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-polling-p "polling")
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (push (apply #'format format args) said)))
                ((symbol-function 'display-warning)
                 (lambda (_type text &rest _) (push text warned))))
        (dotimes (i 4)
          (agent-workspace-telegram-test-bot-message (format "/start wrong%d" i) :from agent-workspace-telegram-test-stranger)
          (agent-workspace-telegram-test-bot-handled))
        (should (string-search "a wrong pairing code from stranger, id 6666 (4 of 5)" (car said)))
        (agent-workspace-telegram-test-bot-message "/start" :from agent-workspace-telegram-test-stranger)
        (agent-workspace-telegram-test-bot-handled)
        (should (= (length (plist-get agent-workspace-telegram-bot--code :wrong)) 4))
        (should-not warned)
        (agent-workspace-telegram-test-bot-message "/start wrong-again")
        (agent-workspace-telegram-test-bot-handled)
        (should-not agent-workspace-telegram-bot--code)
        (should (string-search "dropped after 5 wrong ones (from stranger, id 6666; me, id 4242)" (car warned)))
        (agent-workspace-telegram-test-bot-message (concat "/start " code))
        (agent-workspace-telegram-test-bot-handled))
      (should-not (agent-workspace-telegram-bot-paired-p)))))

(ert-deftest agent-workspace-telegram-bot/pairing-code-expired ()
  "The right code after 10 minutes: not paired, said, the code dropped."
  (agent-workspace-telegram-test-with
    (let ((code (agent-workspace-telegram-test-bot-setup-code))
          said)
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-polling-p "polling")
      (plist-put agent-workspace-telegram-bot--code :until (time-subtract nil 1))
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (push (apply #'format format args) said))))
        (agent-workspace-telegram-test-bot-message (concat "/start " code))
        (agent-workspace-telegram-test-bot-handled))
      (should-not (agent-workspace-telegram-bot-paired-p))
      (should-not agent-workspace-telegram-bot--code)
      (should (seq-some (lambda (line) (string-search "expired" line)) said)))))

(ert-deftest agent-workspace-telegram-bot/only-you ()
  "Someone else writing: ignored, kept, never answered."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (cl-letf (((symbol-function 'message) #'ignore))
      (agent-workspace-telegram-test-bot-message "let me in" :from agent-workspace-telegram-test-stranger)
      (agent-workspace-telegram-test-bot-handled))
    (should-not (agent-workspace-telegram-test-bot-calls-of "sendMessage"))
    (should (equal (plist-get (car agent-workspace-telegram-bot-ignored) :text) "let me in"))))

(ert-deftest agent-workspace-telegram-bot/its-own-messages-nothing ()
  "Its own messages coming back (with topics on, a topic made): nothing
done, nothing kept, nothing said."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (&rest args) (push args said))))
        (agent-workspace-telegram-test-bot-message nil :from agent-workspace-telegram-test-bot-me)
        (agent-workspace-telegram-test-bot-handled))
      (should-not said))
    (should-not (agent-workspace-telegram-test-bot-calls-of "sendMessage"))
    (should-not agent-workspace-telegram-bot-ignored)))

;; ====== RECEIVING ======

(ert-deftest agent-workspace-telegram-bot/polls-again-at-once ()
  "Each answer, the next call at once, past the updates seen."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((update (agent-workspace-telegram-test-bot-message "/unknown")))
      (agent-workspace-telegram-test-bot--wait-sent 1)
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-polling-p "polling again")
      (should (equal (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "getUpdates"))) :offset)
                     (1+ (plist-get update :update_id)))))))

(ert-deftest agent-workspace-telegram-bot/out-of-reach-then-again ()
  "No answer (the network down): again after a while; a refused token
\(401): stopped, said, the token forgotten."
  (agent-workspace-telegram-test-with
    (let ((agent-workspace-telegram-bot-retries '(0.05)))
      (push '("getUpdates" . network-error) agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-test-bot-paired)
      (should (>= (length (agent-workspace-telegram-test-bot-calls-of "getUpdates")) 2)))
    (agent-workspace-telegram-bot-stop)
    (push '("getUpdates" . (:ok nil :error_code 401 :description "Unauthorized")) agent-workspace-telegram-test-bot-replies)
    (let (warned)
      (cl-letf (((symbol-function 'display-warning) (lambda (_type text &rest _) (push text warned))))
        (agent-workspace-telegram-bot-start)
        (agent-workspace-telegram-test-wait (lambda () warned) "the warning"))
      (should (string-search "agent-workspace-telegram-bot-setup" (car warned))))
    (should-not (agent-workspace-telegram-bot-polling-p))
    (should-not agent-workspace-telegram-bot--token)))

(ert-deftest agent-workspace-telegram-bot/your-message-to-the-hook ()
  "Your message to agent-workspace-telegram-bot-message-functions, with what the
message it replies to is about; none takes it: how to answer, said."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let (got)
      (add-hook 'agent-workspace-telegram-bot-message-functions
                (lambda (message about) (push (list (plist-get message :text) about) got) (equal about 'q1)))
      (unwind-protect
          (progn
            (agent-workspace-telegram-bot-send "What colour?" :about 'q1)
            (agent-workspace-telegram-test-bot--wait-sent 1)
            (let ((id (plist-get (agent-workspace-telegram-test-bot-last-sent) :message_id)))
              (agent-workspace-telegram-test-bot-message "blue" :reply-to id)
              (agent-workspace-telegram-test-wait (lambda () got) "the hook")
              (should (equal (car got) '("blue" q1)))
              (should (= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) 1))
              (agent-workspace-telegram-test-bot-message "hello")
              (agent-workspace-telegram-test-bot--wait-sent 2)
              (should (equal (car got) '("hello" nil)))
              (should (string-search "Your agents are in their crews' groups" (car (last (agent-workspace-telegram-test-bot--sent-texts)))))))
        (setq agent-workspace-telegram-bot-message-functions nil)))))

(ert-deftest agent-workspace-telegram-bot/what-a-reply-nobody-takes-is-told ()
  "Not a reply: where your agents are. A reply to a message from before
Emacs started: said. A reply to one taking no answer: said."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (agent-workspace-telegram-test-bot-message "hello")
    (agent-workspace-telegram-test-bot--wait-sent 1)
    (should (string-search "write to one in its topic there" (car (last (agent-workspace-telegram-test-bot--sent-texts)))))
    (agent-workspace-telegram-test-bot-message "and this?" :reply-to 999)
    (agent-workspace-telegram-test-bot--wait-sent 2)
    (should (string-search "before Emacs started" (car (last (agent-workspace-telegram-test-bot--sent-texts)))))
    (agent-workspace-telegram-bot-send "The tests pass")
    (agent-workspace-telegram-test-bot--wait-sent 3)
    (agent-workspace-telegram-test-bot-message "great" :reply-to (plist-get (agent-workspace-telegram-test-bot-last-sent) :message_id))
    (agent-workspace-telegram-test-bot--wait-sent 4)
    (should (string-search "takes no answer" (car (last (agent-workspace-telegram-test-bot--sent-texts)))))))

;; ====== SENDING ======

(ert-deftest agent-workspace-telegram-bot/html ()
  (should (equal (agent-workspace-telegram-bot-html "a < b & c > d") "a &lt; b &amp; c &gt; d"))
  (should (equal (agent-workspace-telegram-bot-html "run `npm install` **now**") "run <code>npm install</code> <b>now</b>"))
  (should (equal (agent-workspace-telegram-bot-html "```elisp\n(message \"<hi>\")\n```") "<pre>(message \"&lt;hi&gt;\")</pre>"))
  (should (equal (agent-workspace-telegram-bot-html "Then:\n```\nmake\n```\nand **go**" "ada")
                 "<b>ada</b>\nThen:\n<pre>make</pre>\nand <b>go</b>")))

(ert-deftest agent-workspace-telegram-bot/html-a-table ()
  "A table in aligned columns, a ─ line under its header, in <pre>: its
cells' inline markup plain, \\| a |, a missing cell empty, the text around
it as before."
  (should (equal (agent-workspace-telegram-bot-html
                  (concat "The **roles**:\n"
                          "| Role | Labels |\n"
                          "|------|--------|\n"
                          "| builder | `build` |\n"
                          "| reviewer | **review** |\n"
                          "| x \\| y |\n"
                          "Done.")
                  "ada")
                 (concat "<b>ada</b>\nThe <b>roles</b>:\n<pre>"
                         "Role      Labels\n"
                         "────────  ──────\n"
                         "builder   build\n"
                         "reviewer  review\n"
                         "x | y"
                         "</pre>\nDone.")))
  ;; Not a table: no rule under it, or not as many cells as its header.
  (should (equal (agent-workspace-telegram-bot-html "a | b\nc | d") "a | b\nc | d"))
  (should (equal (agent-workspace-telegram-bot-html "a | b\n|---|") "a | b\n|---|")))

(ert-deftest agent-workspace-telegram-bot/html-a-table-right-aligned-escaped-after ()
  "A column the rule right-aligns (---:) right-aligned, :---: centred;
widths by the text as typed, escaped after."
  (should (equal (agent-workspace-telegram-bot-html
                  "| Test | Time | Runs |\n|:--|--:|:-:|\n| a<b | 1.2s | 1 |\n| c&d | 10s | 100 |")
                 (concat "<pre>"
                         "Test  Time  Runs\n"
                         "────  ────  ────\n"
                         "a&lt;b   1.2s   1\n"
                         "c&amp;d    10s  100"
                         "</pre>"))))

(ert-deftest agent-workspace-telegram-bot/html-a-table-wide-characters ()
  "Wide characters and emoji line up: widths by `string-width'."
  (should (equal (agent-workspace-telegram-bot-html "| Country | Code |\n|---|---|\n| 日本 | ja |\n| 🙂 | ok |\n| Italy | it |")
                 (concat "<pre>"
                         "Country  Code\n"
                         "───────  ────\n"
                         "日本     ja\n"
                         "🙂       ok\n"
                         "Italy    it"
                         "</pre>"))))

(ert-deftest agent-workspace-telegram-bot/html-headings ()
  "A heading's text in bold, its #s gone, its inline markup plain; a
#hashtag, or # in a line, as typed."
  (should (equal (agent-workspace-telegram-bot-html "## The **plan**\nFirst `x`, issue #12\n#hashtag\n### Done ###\n####### seven")
                 "<b>The plan</b>\nFirst <code>x</code>, issue #12\n#hashtag\n<b>Done</b>\n####### seven"))
  (should (equal (agent-workspace-telegram-bot-html "# A < B") "<b>A &lt; B</b>")))

(ert-deftest agent-workspace-telegram-bot/html-code-blocks-untouched ()
  "In a code block nothing's converted: a table, a heading, `code` as
typed. After it, mid-line, no heading."
  (should (equal (agent-workspace-telegram-bot-html "```\n| a | b |\n|---|---|\n# not a heading\n`x`\n```")
                 "<pre>| a | b |\n|---|---|\n# not a heading\n`x`</pre>"))
  (should (equal (agent-workspace-telegram-bot-html "```(+ 1 2)``` # no\n# yes")
                 "<pre>(+ 1 2)</pre> # no\n<b>yes</b>")))

(ert-deftest agent-workspace-telegram-bot/html-headings-closed ()
  "A heading's closing #s gone, after a blank only and once; the blanks
around it too, tabs as spaces.  Nothing but #s after the first ones: its text.
No text: as typed."
  (pcase-dolist (`(,line . ,html)
                 '(("# Done #" . "<b>Done</b>")
                   ("# Done ####### \t" . "<b>Done</b>")
                   ("# Done \t \t##\t" . "<b>Done</b>")
                   ("# Done  \t " . "<b>Done</b>")
                   ("#\tDone\there\t#" . "<b>Done\there</b>")
                   ("# In C#" . "<b>In C#</b>")
                   ("# In C# #" . "<b>In C#</b>")
                   ("# One # #" . "<b>One #</b>")
                   ("# # One" . "<b># One</b>")
                   ("# ##" . "<b>##</b>")
                   ("#  ## " . "<b>##</b>")
                   ("# ## ##" . "<b>##</b>")
                   ("   ###### Six" . "<b>Six</b>")
                   ("    # Four spaces" . "    # Four spaces")
                   ("#" . "#")
                   ("## \t " . "## \t ")))
    (should (equal (cons line (agent-workspace-telegram-bot-html line)) (cons line html)))))

(ert-deftest agent-workspace-telegram-bot/html-code-blocks-fences ()
  "A code block's language and the line ends at its fences aren't its code;
an empty one shows nothing, one with no closing fence is as typed."
  (pcase-dolist (`(,text . ,html)
                 '(("``````" . "")
                   ("```\n```" . "")
                   ("```\n\n```" . "")
                   ("```\n\n\n```" . "<pre>\n</pre>")
                   ("```emacs-lisp\n(car x)\n```" . "<pre>(car x)</pre>")
                   ("```c++\n\nx;\n\n```" . "<pre>\nx;\n</pre>")
                   ("```sh```" . "")
                   ("```two words```" . "<pre> words</pre>")
                   ("a\n```\nb\n```\nc\n```sh\nd\n```\ne" . "a\n<pre>b</pre>\nc\n<pre>d</pre>\ne")
                   ("````\na\n````" . "<pre>`\na</pre>`")
                   ("a\n```sh\nb" . "a\n```sh\nb")
                   ("```\na\n```\n```\n# b" . "<pre>a</pre>\n```\n<b>b</b>")))
    (should (equal (cons text (agent-workspace-telegram-bot-html text)) (cons text html)))))

(ert-deftest agent-workspace-telegram-bot/html-a-heading-of-many-blanks ()
  "A heading line with a long run of blanks, wherever it is, laid out at once."
  (let ((blanks (make-string 100000 ?\s)))
    (pcase-dolist (`(,line . ,laid-out)
                   (list (cons (concat "# a" blanks "b") (concat "a" blanks "b"))
                         (cons (concat "# a" blanks "#" blanks) "a")
                         (cons (concat "#" blanks "a") "a")
                         (cons (concat "#" blanks) (concat "#" blanks))))
      (garbage-collect)
      (let ((start (float-time)))
        ;; `string=': a failure doesn't print them.
        (should (string= (agent-workspace-telegram-bot--layout line) laid-out))
        (should (< (- (float-time) start) 0.1))))))

(ert-deftest agent-workspace-telegram-bot/html-a-code-block-of-1-mb ()
  "A code block of 1 MB, closed or not, laid out with no error."
  (let ((lines (apply #'concat (make-list 20000 (concat (make-string 49 ?x) "\n"))))
        (line (make-string 1000000 ?x)))
    (dolist (code (list (substring lines 0 -1) line))
      (let ((parts (agent-workspace-telegram-bot--parts
                    (agent-workspace-telegram-bot--layout (concat "```\n" code "\n```")))))
        (should (equal (mapcar #'car parts) '(code)))
        (should (string= (cdar parts) code)))
      ;; Not closed, its first line a language's name to its end or not.
      (dolist (text (list (concat "```\n" code) (concat "```" code)))
        (should (string= (agent-workspace-telegram-bot--layout text) text))))))

(ert-deftest agent-workspace-telegram-bot/sends-to-you ()
  "To your chat, as HTML, no link preview; a long text in pieces."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (agent-workspace-telegram-bot-send "Tests **pass**")
    (agent-workspace-telegram-test-bot--wait-sent 1)
    (let ((params (car (agent-workspace-telegram-test-bot-calls-of "sendMessage"))))
      (should (equal (plist-get params :chat_id) 4242))
      (should (equal (plist-get params :parse_mode) "HTML"))
      (should (equal (plist-get params :text) "Tests <b>pass</b>")))
    (agent-workspace-telegram-bot-send (mapconcat (lambda (n) (format "line %d of a long log" n)) (number-sequence 1 500) "\n"))
    (agent-workspace-telegram-test-bot--wait-sent 4)
    (should (seq-every-p (lambda (text) (<= (length text) 4096)) (agent-workspace-telegram-test-bot--sent-texts)))))

(ert-deftest agent-workspace-telegram-bot/a-table-across-two-messages ()
  "A table too long for one message: cut between two, each piece in <pre>,
its columns the same in both (as the whole table's), its rows whole."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let* ((table (string-join (append '("| Name | Value |" "|---|---:|" "| A much longer name than the others | 0 |")
                                       (mapcar (lambda (n) (format "| item %d | %d |" n n)) (number-sequence 1 150)))
                               "\n"))
           (whole (agent-workspace-telegram-bot-html table)))
      (should (> (length whole) 4500))
      (agent-workspace-telegram-bot-send table)
      (agent-workspace-telegram-test-bot--wait-sent 2)
      (let ((texts (agent-workspace-telegram-test-bot--sent-texts)))
        (should (= (length texts) 2))
        (should (seq-every-p (lambda (text) (string-match-p "\\`<pre>[^<]+</pre>\\'" text)) texts))
        (should (equal (car (last (split-string (substring (cadr texts) 5 -6) "\n")))
                       (format "%-34s  %5s" "item 150" "150")))
        (should (equal (mapconcat (lambda (text) (substring text 5 -6)) texts "\n")
                       (substring whole 5 -6)))))))

(ert-deftest agent-workspace-telegram-bot/a-file-or-a-photo ()
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((log (agent-workspace-telegram-test-file "telegram/build.log" "error\n")))
      (agent-workspace-telegram-bot-send "The build's log" :file log)
      (agent-workspace-telegram-bot-send "What I see" :photo log)
      (agent-workspace-telegram-test-wait (lambda () (and (agent-workspace-telegram-test-bot-calls-of "sendDocument") (agent-workspace-telegram-test-bot-calls-of "sendPhoto")))
                           "both sent")
      (let ((document (car (agent-workspace-telegram-test-bot-calls-of "sendDocument"))))
        (should (equal (plist-get document :document) (list :file log)))
        (should (equal (plist-get document :caption) "The build's log"))))))

(ert-deftest agent-workspace-telegram-bot/buttons-and-their-presses ()
  "Buttons under the last piece; a press: acknowledged, the callback gets
its value and what the message is about. A press on a message from before
Emacs started: said, its buttons gone."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let (pressed)
      (agent-workspace-telegram-bot-send "Run npm install?" :about 'perm
                             :buttons '((("Allow" . allow) ("Reject" . reject)))
                             :callback (lambda (value about) (push (list value about) pressed)))
      (agent-workspace-telegram-test-bot--wait-sent 1)
      (let* ((sent (agent-workspace-telegram-test-bot-last-sent))
             (row (car (plist-get (plist-get sent :reply_markup) :inline_keyboard))))
        (should (equal (mapcar (lambda (b) (plist-get b :text)) row) '("Allow" "Reject")))
        (agent-workspace-telegram-test-bot-press (plist-get (nth 1 row) :callback_data) (plist-get sent :message_id))
        (agent-workspace-telegram-test-wait (lambda () pressed) "the press")
        (should (equal pressed '((reject perm))))
        (should (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery"))
        ;; An old message's button.
        (agent-workspace-telegram-test-bot-press "999:0" 12345)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")) "buttons gone")
        (should (string-search "before Emacs started"
                               (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery"))) :text)))))))

(ert-deftest agent-workspace-telegram-bot/buttons-fit-a-phone ()
  "As many buttons a row as a phone shows uncut, by the widest: three when
each fits 7 columns, two when 14, else one. A label too long for a row
of its own cut to fit, \"…\" at its end; cut alike another, numbered by
its place first, so each still tells its option apart."
  (should (= (agent-workspace-telegram-bot-per-row '("Allow" "Reject" "pbk.237")) 3))
  (should (= (agent-workspace-telegram-bot-per-row '("Allow" "Reject (C-c C-c)")) 1))
  (should (= (agent-workspace-telegram-bot-per-row '("Yes (y)" "No (C-c C-c)")) 2))
  (should (= (agent-workspace-telegram-bot-per-row '("Yes, and don't ask again for git log commands (!)")) 1))
  (should (= (agent-workspace-telegram-bot-per-row nil) 3))
  (should (equal (agent-workspace-telegram-bot-short-labels '("Yes (y)" "No (C-c C-c)" "Yes, and don't ask again for git log commands (!)"))
                 '("Yes (y)" "No (C-c C-c)" "Yes, and don't ask again for…")))
  ;; Alike once cut: numbered.
  (let ((shorts (agent-workspace-telegram-bot-short-labels
                 '("Yes" "Yes, and always allow access to src/ from this project"
                   "Yes, and always allow access to docs/ from this project"))))
    (should (equal shorts '("Yes" "2. Yes, and always allow acce…" "3. Yes, and always allow acce…")))
    (dolist (short shorts)
      (should (<= (string-width short) (alist-get 1 agent-workspace-telegram-test-phone))))))

(ert-deftest agent-workspace-telegram-bot/a-button-s-popup ()
  "A button of `agent-workspace-telegram-bot-button-functions' answered with a
popup \(`agent-workspace-telegram-bot-popup'): what the bot says meanwhile shown
there, cut to 200 characters, nothing sent; nothing said, no text. Without one:
no popup, what it says sent where it was pressed."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((agent-workspace-telegram-bot-button-functions
           (list (lambda (data _chat _id)
                   (pcase data
                     ("pop:two" (agent-workspace-telegram-bot-popup (lambda () (agent-workspace-telegram-bot-say "Done.") (agent-workspace-telegram-bot-say "Also this."))))
                     ("pop:long" (agent-workspace-telegram-bot-popup (lambda () (agent-workspace-telegram-bot-say (make-string 250 ?x)))))
                     ("pop:none" (agent-workspace-telegram-bot-popup #'ignore))
                     ("say" (agent-workspace-telegram-bot-say "Said.") t)))))
          (popup (lambda (data)
                   (agent-workspace-telegram-test-bot-press data 12345)
                   (let* ((id (format "cb%d" agent-workspace-telegram-test-bot--update-id))
                          (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                                       (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")))))
                     (agent-workspace-telegram-test-wait answer "the press answered")
                     (funcall answer)))))
      (should (equal (funcall popup "pop:two") (list :callback_query_id (format "cb%d" agent-workspace-telegram-test-bot--update-id)
                                                     :text "Done. Also this.")))
      (let ((text (plist-get (funcall popup "pop:long") :text)))
        (should (= (length text) 200))
        (should (string-suffix-p "x…" text)))
      (should-not (plist-member (funcall popup "pop:none") :text))
      (agent-workspace-telegram-test-settle 0.1)
      (should-not (agent-workspace-telegram-test-bot-calls-of "sendMessage"))
      (should-not (plist-member (funcall popup "say") :text))
      (agent-workspace-telegram-test-wait (lambda () (member "Said." (agent-workspace-telegram-test-bot--sent-texts))) "said where pressed"))))

(ert-deftest agent-workspace-telegram-bot/edited-and-answered-elsewhere ()
  "An edit: the message's text changed, its buttons gone; answered in
Emacs: said under its text. Asked before its id came: done once it did."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((handle (agent-workspace-telegram-bot-send "Allow?" :buttons '(("Yes")))))
      (agent-workspace-telegram-bot-answered handle "answered in Emacs")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageText")) "the edit")
      (let ((edit (car (agent-workspace-telegram-test-bot-calls-of "editMessageText"))))
        (should (equal (plist-get edit :message_id) (plist-get (agent-workspace-telegram-test-bot-last-sent) :message_id)))
        (should (equal (plist-get edit :text) "Allow?\n\n— answered in Emacs"))
        (should-not (plist-get edit :reply_markup))))))

(ert-deftest agent-workspace-telegram-bot/an-edit-refused-its-buttons-gone ()
  "Telegram refusing the edit that settles a message: its buttons are
removed all the same. Refusing one of a message without buttons, or one that
gives it some: nothing more."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((agent-workspace-telegram-test-bot-replies
           (list (cons "editMessageText"
                       (lambda (_) (list :ok nil :error_code 400 :description "Bad Request: MESSAGE_TOO_LONG")))))
          (asked (agent-workspace-telegram-bot-send "Allow?" :buttons '(("Yes"))))
          (said (agent-workspace-telegram-bot-send "Hello")))
      (agent-workspace-telegram-test-wait (lambda () (and (agent-workspace-telegram-bot-message-id asked)
                                                          (agent-workspace-telegram-bot-message-id said)))
                                          "their ids")
      (agent-workspace-telegram-bot-edit said "Hello again")
      (agent-workspace-telegram-bot-edit asked "Allow it?" :buttons '(("Yes")))
      (agent-workspace-telegram-bot-settled asked "Yes")
      (agent-workspace-telegram-test-wait
       (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")) "its buttons gone")
      (agent-workspace-telegram-test-settle 0.1)
      (let ((calls (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")))
        (should (= (length calls) 1))
        (should (equal (plist-get (car calls) :message_id) (agent-workspace-telegram-bot-message-id asked)))
        (should-not (plist-get (car calls) :reply_markup))))))

(ert-deftest agent-workspace-telegram-bot/a-press-on-an-answered-message ()
  "Its buttons left on the phone, an answered message is pressed: its
callback isn't called, the popup says it's closed, its buttons are removed."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let* ((called nil)
           (handle (agent-workspace-telegram-bot-send "Allow?" :buttons '(("Yes"))
                                                      :callback (lambda (value _about) (push value called)))))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-bot-message-id handle)) "its id")
      (let* ((id (agent-workspace-telegram-bot-message-id handle))
             (sent (agent-workspace-telegram-test-bot-last-sent))
             (button (caar (plist-get (plist-get sent :reply_markup) :inline_keyboard))))
        (agent-workspace-telegram-bot-settled handle "Yes")
        (agent-workspace-telegram-test-bot-press (plist-get button :callback_data) id)
        (agent-workspace-telegram-test-wait
         (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")) "its buttons gone")
        (should-not called)
        (should (string-search "closed" (plist-get (car (last (agent-workspace-telegram-test-bot-calls-of "answerCallbackQuery")))
                                                   :text)))
        (should (equal (plist-get (car (agent-workspace-telegram-test-bot-calls-of "editMessageReplyMarkup")) :message_id)
                       id))))))

(ert-deftest agent-workspace-telegram-bot/sent-again-as-last-edited ()
  "Its buttons changed by an edit: sent again (/status) with those, a
press on them as on the first."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let* (pressed
           (handle (agent-workspace-telegram-bot-send "Which?" :buttons '((("main" . main)) (("next" . next)))
                                          :callback (lambda (value _about) (push value pressed)))))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-bot-message-id handle)) "its id")
      (agent-workspace-telegram-bot-edit handle "Which? main" :buttons '((("✓ main" . main)) (("next" . next))))
      (agent-workspace-telegram-bot-resend handle)
      (agent-workspace-telegram-test-bot--wait-sent 2)
      (let* ((sent (agent-workspace-telegram-test-bot-last-sent))
             (buttons (apply #'append (plist-get (plist-get sent :reply_markup) :inline_keyboard))))
        (should (equal (plist-get sent :text) "Which? main"))
        (should (equal (mapcar (lambda (b) (plist-get b :text)) buttons) '("✓ main" "next")))
        (agent-workspace-telegram-test-bot-press (plist-get (nth 1 buttons) :callback_data) (plist-get sent :message_id))
        (agent-workspace-telegram-test-wait (lambda () pressed) "the press")
        (should (equal pressed '(next)))))))

(ert-deftest agent-workspace-telegram-bot/not-set-up ()
  (agent-workspace-telegram-test-with
    (should-error (agent-workspace-telegram-bot-send "Hi") :type 'user-error)))

;; ====== A MESSAGE IN SEVERAL PARTS ======

(defun agent-workspace-telegram-test-bot--lines (n)
  "N numbered lines, 26 characters each with its newline."
  (mapconcat (lambda (k) (format "line %4d of a long text." k)) (number-sequence 1 n) "\n"))

(defun agent-workspace-telegram-test-bot--shown (chat)
  "What CHAT (an id) shows of the bot's messages, the oldest first.
Each (ID TEXT LABELS), LABELS its buttons': as sent, then as edited, the
refused edits and the deleted messages left out."
  (let (shown)
    (dolist (sent (agent-workspace-telegram-test-bot-sent-to chat))
      (push (list (plist-get sent :message_id) (or (plist-get sent :text) (plist-get sent :caption))
                  (plist-get sent :reply_markup))
            shown))
    (pcase-dolist (`(,method . ,params) (reverse agent-workspace-telegram-test-bot-calls))
      (when-let* (((string-prefix-p "editMessage" method))
                  ((not (agent-workspace-telegram-test-bot--too-long params)))
                  (message (assoc (plist-get params :message_id) shown)))
        (when-let* ((text (or (plist-get params :text) (plist-get params :caption))))
          (setf (nth 1 message) text))
        (setf (nth 2 message) (plist-get params :reply_markup))))
    (mapcar (pcase-lambda (`(,id ,text ,markup))
              (list id text (mapcar (lambda (button) (plist-get button :text))
                                    (apply #'append (plist-get markup :inline_keyboard)))))
            (seq-remove (lambda (message) (member (cons chat (car message)) agent-workspace-telegram-test-bot-deleted))
                        (nreverse shown)))))

(defun agent-workspace-telegram-test-bot--delivered (handle)
  "Wait until Telegram has HANDLE's message, each of its parts."
  (let (ids)
    (agent-workspace-telegram-bot--when-sent handle (lambda (all) (setq ids all)))
    (agent-workspace-telegram-test-wait (lambda () ids) "each part sent")
    ids))

(ert-deftest agent-workspace-telegram-bot/parts-answered-in-any-order ()
  "Telegram's answers slower for the first parts than for the last: a press
on the last part, the one with the buttons, reaches the callback."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let* ((delay 0.3) pressed handle
           (respond (symbol-function 'agent-workspace-telegram-test-bot--respond)))
      (cl-letf (((symbol-function 'agent-workspace-telegram-test-bot--respond)
                 (lambda (callback answer)
                   (if (not (plist-get (plist-get answer :result) :message_id))
                       (funcall respond callback answer)
                     (run-at-time delay nil callback answer)
                     (setq delay (max 0 (- delay 0.15)))))))
        (setq handle (agent-workspace-telegram-bot-send (agent-workspace-telegram-test-bot--lines 400)
                                            :buttons '((("Yes" . yes)))
                                            :callback (lambda (value _about) (push value pressed))))
        (agent-workspace-telegram-test-bot--wait-sent 3)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-bot-message-id handle)) "its id")
        (agent-workspace-telegram-test-settle 0.4))
      (let ((sent (agent-workspace-telegram-test-bot-last-sent)))
        (should (plist-get sent :reply_markup))
        (should (equal (agent-workspace-telegram-bot-message-id handle) (plist-get sent :message_id)))
        (agent-workspace-telegram-test-bot-press (format "%d:0" handle) (plist-get sent :message_id))
        (agent-workspace-telegram-test-bot-handled)
        (should (equal pressed '(yes)))))))

(ert-deftest agent-workspace-telegram-bot/parts-one-after-the-other ()
  "Each part sent once Telegram has the one before, also after a 429."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((text (agent-workspace-telegram-test-bot--lines 400)) handle)
      (push '("sendMessage" . (:ok nil :error_code 429 :description "Too Many Requests" :parameters (:retry_after 0.2)))
            agent-workspace-telegram-test-bot-replies)
      (setq handle (agent-workspace-telegram-bot-send text :buttons '(("Yes"))))
      ;; The first refused for now: the second waits for it.
      (agent-workspace-telegram-test-settle 0.1)
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) 1))
      (agent-workspace-telegram-test-bot--delivered handle)
      (let ((shown (agent-workspace-telegram-test-bot--shown 4242)))
        (should (equal (mapconcat #'cadr shown "\n") text))
        (should (equal (mapcar #'caddr shown) '(nil nil ("Yes"))))))))

(ert-deftest agent-workspace-telegram-bot/parts-settled ()
  "A message in parts settled: said under its last, each of the others as it
was, its buttons gone; asked before Telegram had it all too."
  (dolist (early '(nil t))
    (agent-workspace-telegram-test-with
      (agent-workspace-telegram-test-bot-paired)
      (let* ((text (agent-workspace-telegram-test-bot--lines 400))
             (handle (agent-workspace-telegram-bot-send text :buttons '(("Yes")))))
        (unless early (agent-workspace-telegram-test-bot--delivered handle))
        (agent-workspace-telegram-bot-settled handle "Yes")
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageText")) "the edit")
        (agent-workspace-telegram-test-settle 0.1)
        (let ((shown (agent-workspace-telegram-test-bot--shown 4242)))
          (should (= (length shown) 3))
          (should (equal (mapconcat #'cadr shown "\n") (concat text "\n\n✓ Yes")))
          (should-not (delq nil (mapcar #'caddr shown)))
          ;; Only what changed is edited.
          (should (= (length (agent-workspace-telegram-test-bot-calls-of "editMessageText")) 1)))))))

(ert-deftest agent-workspace-telegram-bot/parts-edited-to-more-or-fewer ()
  "Edited to a longer text: the parts it lacks sent, without a notification,
its buttons under the last, working; to a shorter one: those too many
deleted, all its ids still known."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let* (pressed
           (long (agent-workspace-telegram-test-bot--lines 400))
           (handle (agent-workspace-telegram-bot-send "Short" :buttons '((("Yes" . yes)))
                                          :callback (lambda (value _about) (push value pressed)))))
      (agent-workspace-telegram-test-bot--delivered handle)
      (agent-workspace-telegram-bot-edit handle long :buttons '((("No" . no))))
      (let ((ids (agent-workspace-telegram-test-bot--delivered handle))
            (shown (agent-workspace-telegram-test-bot--shown 4242)))
        (should (equal (mapcar #'car shown) ids))
        (should (equal (mapconcat #'cadr shown "\n") long))
        (should (equal (mapcar #'caddr shown) '(nil nil ("No"))))
        (should (plist-get (agent-workspace-telegram-test-bot-last-sent) :disable_notification))
        (agent-workspace-telegram-test-bot-press (format "%d:0" handle) (car (last ids)))
        (agent-workspace-telegram-test-bot-handled)
        (should (equal pressed '(no)))
        (agent-workspace-telegram-bot-edit handle "Done")
        (agent-workspace-telegram-test-wait (lambda () (= (length agent-workspace-telegram-test-bot-deleted) 2)) "two deleted")
        (should (equal (agent-workspace-telegram-test-bot--shown 4242) (list (list (car ids) "Done" nil))))
        (should (equal (agent-workspace-telegram-test-bot--delivered handle) (list (car ids))))))))

(ert-deftest agent-workspace-telegram-bot/a-part-too-many-not-deletable ()
  "A part too many, too old to delete: left as a dash, its buttons gone."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((handle (agent-workspace-telegram-bot-send (agent-workspace-telegram-test-bot--lines 200) :buttons '(("Yes")))))
      (agent-workspace-telegram-test-bot--delivered handle)
      (push '("deleteMessage" . (:ok nil :error_code 400 :description "Bad Request: message can't be deleted"))
            agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-bot-edit handle "Done")
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "editMessageText")) 2)) "both edited")
      (should (equal (mapcar #'cdr (agent-workspace-telegram-test-bot--shown 4242)) '(("Done" nil) ("—" nil)))))))

(ert-deftest agent-workspace-telegram-bot/parts-sent-again ()
  "A message in parts sent again: in parts, within the limit, its buttons
working; the first copy's gone, said there; settled, only the new one is."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let* (pressed
           (text (agent-workspace-telegram-test-bot--lines 400))
           (handle (agent-workspace-telegram-bot-send text :buttons '((("Yes" . yes)))
                                          :callback (lambda (value _about) (push value pressed))))
           (first (agent-workspace-telegram-test-bot--delivered handle)))
      (agent-workspace-telegram-bot-resend handle)
      (let ((again (seq-difference (agent-workspace-telegram-test-bot--delivered handle) first))
            (shown (agent-workspace-telegram-test-bot--shown 4242)))
        (should (= (length again) 3))
        (should (equal (mapconcat #'cadr (seq-take shown 3) "\n") (concat text "\n\n(asked again below)")))
        (should (equal (mapconcat #'cadr (seq-drop shown 3) "\n") text))
        (should (equal (mapcar #'caddr shown) '(nil nil nil nil nil ("Yes"))))
        (agent-workspace-telegram-test-bot-press (format "%d:0" handle) (car (last again)))
        (agent-workspace-telegram-test-bot-handled)
        (should (equal pressed '(yes)))
        (agent-workspace-telegram-bot-settled handle "Yes")
        (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "editMessageText")) 2)) "settled")
        (should (equal (mapconcat #'cadr (seq-drop (agent-workspace-telegram-test-bot--shown 4242) 3) "\n")
                       (concat text "\n\n✓ Yes")))))))

(ert-deftest agent-workspace-telegram-bot/a-file-s-caption-edited ()
  "A file with a long caption and buttons, settled: its caption stays one,
the rest's part edited, its buttons gone; a short one's own caption edited."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let* ((log (agent-workspace-telegram-test-file "telegram/build.log" "error\n"))
           (text (agent-workspace-telegram-test-bot--lines 60))
           (long (agent-workspace-telegram-bot-send text :file log :buttons '(("Yes"))))
           (short (agent-workspace-telegram-bot-send "This?" :photo log :buttons '(("Yes")))))
      (mapc #'agent-workspace-telegram-test-bot--delivered (list long short))
      (agent-workspace-telegram-bot-settled long "Yes")
      (agent-workspace-telegram-bot-settled short "Yes")
      (agent-workspace-telegram-test-wait (lambda () (and (agent-workspace-telegram-test-bot-calls-of "editMessageText")
                                               (agent-workspace-telegram-test-bot-calls-of "editMessageCaption")))
                           "both edited")
      (let ((shown (agent-workspace-telegram-test-bot--shown 4242)))
        (should (= (length shown) 3))
        (should-not (delq nil (mapcar #'caddr shown)))
        (should (equal (mapconcat #'cadr (seq-remove (lambda (message) (string-prefix-p "This?" (cadr message))) shown) "\n")
                       (concat text "\n\n✓ Yes")))
        (should (member "This?\n\n✓ Yes" (mapcar #'cadr shown))))
      (should-not agent-workspace-telegram-test-bot-unknown))))

;; ====== THE RATE ======

(ert-deftest agent-workspace-telegram-bot/the-rate ()
  "At most agent-workspace-telegram-bot-rate in its window: the rest wait their
turn; Telegram's 429: again after its retry_after."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((agent-workspace-telegram-bot-rate 2) (agent-workspace-telegram-bot-rate-window 0.3))
      (dotimes (n 3) (agent-workspace-telegram-bot-send (format "message %d" n)))
      (agent-workspace-telegram-test-settle 0.1)
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) 2))
      (agent-workspace-telegram-test-bot--wait-sent 3))
    (push '("sendMessage" . (:ok nil :error_code 429 :description "Too Many Requests" :parameters (:retry_after 0)))
          agent-workspace-telegram-test-bot-replies)
    (agent-workspace-telegram-bot-send "again")
    ;; The call refused (429), then the same again.
    (agent-workspace-telegram-test-wait (lambda () (= (length (seq-filter (lambda (text) (equal text "again"))
                                                          (agent-workspace-telegram-test-bot--sent-texts)))
                                       2))
                         "sent again after its 429")))

;; ====== TELEGRAM OUT OF REACH ======

(defmacro agent-workspace-telegram-test-bot-retrying (&rest body)
  "BODY with the bot paired, a call without an answer tried again at once.
SAID the lines said in Emacs, WARNED its warnings, the latest first."
  (declare (indent 0))
  `(agent-workspace-telegram-test-with
     (agent-workspace-telegram-test-bot-paired)
     (let ((agent-workspace-telegram-bot-retries '(0.03 0.06)) said warned)
       (ignore said warned)
       (cl-letf (((symbol-function 'message)
                  (lambda (format &rest args) (when format (push (apply #'format format args) said))))
                 ((symbol-function 'display-warning)
                  (lambda (_type text &rest _) (push text warned))))
         ,@body))))

(defun agent-workspace-telegram-test-bot--refuse (method predicate reply)
  "Each call of METHOD whose params PREDICATE takes answered REPLY."
  (push (cons method (lambda (params)
                       (if (funcall predicate params) reply
                         (agent-workspace-telegram-test-bot--answer method params))))
        agent-workspace-telegram-test-bot-replies))

(defconst agent-workspace-telegram-test-bot--refused
  '(:ok nil :error_code 400 :description "Bad Request: can't parse entities")
  "Telegram refusing a message for good.")

(defun agent-workspace-telegram-test-bot--long ()
  "A text of two parts: \"line 1 of a long one\"..."
  (mapconcat (lambda (n) (format "line %d of a long one" n)) (number-sequence 1 300) "\n"))

(defun agent-workspace-telegram-test-bot--press-first (params)
  "The first button of the message PARAMS sent pressed."
  (agent-workspace-telegram-test-bot-press
   (plist-get (caar (plist-get (plist-get params :reply_markup) :inline_keyboard)) :callback_data)
   (plist-get params :message_id)))

(ert-deftest agent-workspace-telegram-bot/out-of-reach-asked-once-it-answers ()
  "What waits for you, no answer from Telegram twice, then a server error:
sent once it answers, once, its buttons working; said once in Emacs."
  (agent-workspace-telegram-test-bot-retrying
    (let (pressed)
      (setq agent-workspace-telegram-test-bot-replies
            (list (cons "sendMessage" 'network-error) (cons "sendMessage" 'network-error)
                  (cons "sendMessage" '(:ok nil :error_code 502 :description "Bad Gateway"))))
      (agent-workspace-telegram-bot-send "Allow?" :buttons '(("Yes")) :still (lambda () t)
                                         :callback (lambda (value _about) (push value pressed)))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-last-sent "sent")
      (agent-workspace-telegram-test-settle 0.2)
      (should (= (length agent-workspace-telegram-test-bot-sent) 1))
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) 4))
      (should (= (length said) 1))
      (agent-workspace-telegram-test-bot--press-first (agent-workspace-telegram-test-bot-last-sent))
      (agent-workspace-telegram-test-wait (lambda () pressed) "the press")
      (should (equal pressed '("Yes"))))))

(ert-deftest agent-workspace-telegram-bot/out-of-reach-answered-meanwhile ()
  "Answered, or no longer asked, while it's tried again: not sent."
  (agent-workspace-telegram-test-bot-retrying
    (let ((waits t))
      (setq agent-workspace-telegram-test-bot-replies
            (list (cons "sendMessage" 'network-error) (cons "sendMessage" 'network-error)))
      (let ((handle (agent-workspace-telegram-bot-send "Allow?" :buttons '(("Yes")) :still (lambda () t))))
        (agent-workspace-telegram-bot-send "Which?" :buttons '(("main")) :still (lambda () waits))
        (agent-workspace-telegram-bot-answered handle "answered in Emacs")
        (setq waits nil))
      (agent-workspace-telegram-test-settle 0.3)
      (should-not agent-workspace-telegram-test-bot-sent)
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) 2)))))

(ert-deftest agent-workspace-telegram-bot/waiting-its-turn-answered-meanwhile ()
  "Answered while it waits for the rate: not sent."
  (agent-workspace-telegram-test-bot-retrying
    (let ((agent-workspace-telegram-bot-rate 1) (agent-workspace-telegram-bot-rate-window 0.2))
      (agent-workspace-telegram-bot-send "first")
      (agent-workspace-telegram-bot-answered
       (agent-workspace-telegram-bot-send "Allow?" :buttons '(("Yes")) :still (lambda () t))
       "answered in Emacs")
      (agent-workspace-telegram-bot-send "last")
      (agent-workspace-telegram-test-bot--wait-sent 2)
      (agent-workspace-telegram-test-settle 0.3)
      (should (equal (agent-workspace-telegram-test-bot--sent-texts) '("first" "last"))))))

(ert-deftest agent-workspace-telegram-bot/out-of-reach-nothing-asked ()
  "What asks nothing (an answer, a message whose :still says no): not tried
again, its sender told why."
  (agent-workspace-telegram-test-bot-retrying
    (let (whys)
      (setq agent-workspace-telegram-test-bot-replies
            (list (cons "sendMessage" 'network-error) (cons "sendMessage" 'network-error)))
      (agent-workspace-telegram-bot-send "Done" :sent (lambda (why) (push why whys)))
      (agent-workspace-telegram-bot-send "Short" :buttons '(("More")) :still #'ignore :sent (lambda (why) (push why whys)))
      (agent-workspace-telegram-test-wait (lambda () (cdr whys)) "told")
      (should (seq-every-p #'stringp whys))
      (agent-workspace-telegram-test-settle 0.2)
      (should-not agent-workspace-telegram-test-bot-sent))))

(ert-deftest agent-workspace-telegram-bot/refused-in-short ()
  "What waits for you refused for good: its short form instead, plain, no
buttons; answered, that one says so."
  (agent-workspace-telegram-test-bot-retrying
    (agent-workspace-telegram-test-bot--refuse
     "sendMessage" (lambda (params) (plist-get params :parse_mode)) agent-workspace-telegram-test-bot--refused)
    (let ((handle (agent-workspace-telegram-bot-send "Allow <it>?" :buttons '(("Yes")) :still (lambda () t)
                                                     :short "ada <3 asks: answer in Emacs.")))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-last-sent "in short")
      (agent-workspace-telegram-test-settle)
      (let ((sent (agent-workspace-telegram-test-bot-last-sent)))
        (should (equal (plist-get sent :text) "ada <3 asks: answer in Emacs."))
        (should-not (plist-get sent :reply_markup))
        (should-not warned)
        (should (equal (agent-workspace-telegram-bot-message-id handle) (plist-get sent :message_id)))
        (agent-workspace-telegram-bot-answered handle "answered in Emacs")
        (let ((edit (agent-workspace-telegram-test-wait
                     (lambda () (car (agent-workspace-telegram-test-bot-calls-of "editMessageText"))) "edited")))
          (should (equal (plist-get edit :message_id) (plist-get sent :message_id)))
          (should (equal (plist-get edit :text)
                         (agent-workspace-telegram-bot-html "ada <3 asks: answer in Emacs.\n\n— answered in Emacs"))))))))

(ert-deftest agent-workspace-telegram-bot/refused-in-short-too ()
  "Its short form refused too, or none: a warning in Emacs, no more tries."
  (agent-workspace-telegram-test-bot-retrying
    (agent-workspace-telegram-test-bot--refuse
     "sendMessage" #'identity agent-workspace-telegram-test-bot--refused)
    (agent-workspace-telegram-bot-send "Allow?" :still (lambda () t) :short "ada asks: answer in Emacs.")
    (agent-workspace-telegram-test-wait (lambda () warned) "a warning")
    (should (string-search "ada asks: answer in Emacs." (car warned)))
    (should (string-search "can't parse entities" (car warned)))
    (agent-workspace-telegram-bot-send "Which?" :still (lambda () t))
    (agent-workspace-telegram-test-wait (lambda () (cdr warned)) "a warning without a short form")
    (agent-workspace-telegram-test-settle 0.2)
    (should (= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) 3))
    (should (= (length warned) 2))))

(ert-deftest agent-workspace-telegram-bot/a-part-out-of-reach-completed ()
  "A long one, no answer to its first part: that part sent again, the next
after it, its buttons working; each part its own, to delete."
  (agent-workspace-telegram-test-bot-retrying
    (push (cons "sendMessage" 'network-error) agent-workspace-telegram-test-bot-replies)
    (let* (pressed ids
           (handle (agent-workspace-telegram-bot-send (agent-workspace-telegram-test-bot--long)
                                                      :buttons '(("Yes")) :still (lambda () t)
                                                      :callback (lambda (value _about) (push value pressed)))))
      (agent-workspace-telegram-bot--when-sent handle (lambda (all) (setq ids all)))
      (agent-workspace-telegram-test-wait (lambda () ids) "all sent")
      (should (= (length ids) 2))
      (should (= (length agent-workspace-telegram-test-bot-sent) 2))
      (agent-workspace-telegram-test-bot--press-first
       (seq-find (lambda (params) (plist-get params :reply_markup)) agent-workspace-telegram-test-bot-sent))
      (agent-workspace-telegram-test-wait (lambda () pressed) "the press"))))

(ert-deftest agent-workspace-telegram-bot/a-part-out-of-reach-answered-meanwhile ()
  "A long one answered while its last part is tried again: that part not
sent, the one there says it's answered, and is its own to delete."
  (agent-workspace-telegram-test-bot-retrying
    (agent-workspace-telegram-test-bot--refuse
     "sendMessage" (lambda (params) (plist-get params :reply_markup)) 'network-error)
    (let (ids (handle (agent-workspace-telegram-bot-send (agent-workspace-telegram-test-bot--long)
                                                         :buttons '(("Yes")) :still (lambda () t))))
      (agent-workspace-telegram-bot--when-sent handle (lambda (all) (setq ids all)))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-last-sent "its first part")
      (agent-workspace-telegram-bot-answered handle "answered in Emacs")
      (agent-workspace-telegram-test-wait (lambda () ids) "done with")
      (should (equal ids (list (plist-get (agent-workspace-telegram-test-bot-last-sent) :message_id))))
      (should (= (length agent-workspace-telegram-test-bot-sent) 1))
      (should (equal (plist-get (car (agent-workspace-telegram-test-bot-calls-of "editMessageText")) :message_id)
                     (car ids))))))

(ert-deftest agent-workspace-telegram-bot/a-later-part-out-of-reach-in-order ()
  "A long one, no answer twice to its second part: the third waits for it,
all in order, a press on the last working."
  (agent-workspace-telegram-test-bot-retrying
    (let* ((text (agent-workspace-telegram-test-bot--lines 400)) (left 2) pressed
           (second (lambda (params) (and (string-prefix-p "line  154 " (plist-get params :text))
                                         (>= (cl-decf left) 0)))))
      (agent-workspace-telegram-test-bot--refuse "sendMessage" second 'network-error)
      (let* ((handle (agent-workspace-telegram-bot-send text :buttons '(("Yes")) :still (lambda () t)
                                                        :callback (lambda (value _about) (push value pressed))))
             (ids (agent-workspace-telegram-test-bot--delivered handle))
             (shown (agent-workspace-telegram-test-bot--shown 4242)))
        (should (< left 0))
        (should (equal (mapcar #'car shown) ids))
        (should (equal (mapconcat #'cadr shown "\n") text))
        (should (equal (mapcar #'caddr shown) '(nil nil ("Yes"))))
        (agent-workspace-telegram-test-bot--press-first (agent-workspace-telegram-test-bot-last-sent))
        (agent-workspace-telegram-test-wait (lambda () pressed) "the press")
        (should (equal pressed '("Yes")))))))

(ert-deftest agent-workspace-telegram-bot/parts-left-out-how-it-was-answered ()
  "A long one answered while its second part is tried again: its first says
how, within Telegram's limit, its last lines left out; edited again, only
that changes."
  (agent-workspace-telegram-test-bot-retrying
    (agent-workspace-telegram-test-bot--refuse
     "sendMessage" (lambda (params) (string-prefix-p "line  154 " (plist-get params :text))) 'network-error)
    (let* ((text (agent-workspace-telegram-test-bot--lines 400))
           (handle (agent-workspace-telegram-bot-send text :buttons '(("Yes")) :still (lambda () t)))
           (ended (lambda (ending)
                    (agent-workspace-telegram-test-wait
                     (lambda () (string-suffix-p (concat "\n…\n\n" ending)
                                                 (or (cadar (agent-workspace-telegram-test-bot--shown 4242)) "")))
                     ending))))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-last-sent "its first part")
      (agent-workspace-telegram-bot-settled handle "Yes")
      (funcall ended "✓ Yes")
      (agent-workspace-telegram-bot-edit handle (concat text "\n\n✓ Yes\n\ndeleted soon"))
      (funcall ended "✓ Yes\n\ndeleted soon")
      (let ((shown (agent-workspace-telegram-test-bot--shown 4242)))
        (should (= (length shown) 1))
        (should (string-prefix-p "line    1 " (cadar shown)))
        (should-not (caddar shown))))))

(ert-deftest agent-workspace-telegram-bot/a-part-refused-replaced ()
  "A long one, a part refused for good: the parts there deleted, those after
it not sent, its short form instead, the only one of its own; settled, that
one says so."
  (dolist (refused '("line    1 " "line  154 " "line  307 "))
    (agent-workspace-telegram-test-bot-retrying
      (agent-workspace-telegram-test-bot--refuse
       "sendMessage" (lambda (params) (string-prefix-p refused (plist-get params :text)))
       agent-workspace-telegram-test-bot--refused)
      (let* ((handle (agent-workspace-telegram-bot-send (agent-workspace-telegram-test-bot--lines 400)
                                                        :buttons '(("Yes")) :still (lambda () t)
                                                        :short "ada asks: answer in Emacs."))
             (ids (agent-workspace-telegram-test-bot--delivered handle)))
        (agent-workspace-telegram-test-settle)
        (pcase-let ((`(,short . ,parts) agent-workspace-telegram-test-bot-sent))
          (should (= (length parts) (seq-position '("line    1 " "line  154 " "line  307 ") refused)))
          (should (equal ids (list (plist-get short :message_id))))
          (should (equal (sort (mapcar #'cdr agent-workspace-telegram-test-bot-deleted) #'<)
                         (sort (mapcar (lambda (part) (plist-get part :message_id)) parts) #'<)))
          (agent-workspace-telegram-bot-settled handle "Yes")
          (agent-workspace-telegram-test-wait
           (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageText")) "settled")
          (should (equal (agent-workspace-telegram-test-bot--shown 4242)
                         (list (list (car ids) "ada asks: answer in Emacs.\n\n✓ Yes" nil)))))))))

(ert-deftest agent-workspace-telegram-bot/a-file-refused-replaced ()
  "A photo or a file refused for good, or the rest of its long caption: its
short form instead, a text; settled, edited as one."
  (let ((file (agent-workspace-telegram-test-file "telegram/shot.png" "png")))
    (pcase-dolist (`(,key ,method ,refused)
                   '((:photo "sendPhoto" "sendPhoto") (:file "sendDocument" "sendDocument")
                     (:photo "sendPhoto" "sendMessage")))
      (agent-workspace-telegram-test-bot-retrying
        (agent-workspace-telegram-test-bot--refuse
         refused (lambda (params) (or (plist-get params :photo) (plist-get params :document)
                                      (plist-get params :reply_markup)))
         agent-workspace-telegram-test-bot--refused)
        (let* ((handle (agent-workspace-telegram-bot-send (agent-workspace-telegram-test-bot--lines 60)
                                                          key file :buttons '(("Yes")) :still (lambda () t)
                                                          :short "ada asks: answer in Emacs."))
               (ids (agent-workspace-telegram-test-bot--delivered handle)))
          (should (= (length (agent-workspace-telegram-test-bot-calls-of method)) 1))
          (agent-workspace-telegram-bot-settled handle "Yes")
          (agent-workspace-telegram-test-wait
           (lambda () (agent-workspace-telegram-test-bot-calls-of "editMessageText")) "settled")
          (agent-workspace-telegram-test-settle)
          (should-not (agent-workspace-telegram-test-bot-calls-of "editMessageCaption"))
          (should (equal (agent-workspace-telegram-test-bot--shown 4242)
                         (list (list (car ids) "ada asks: answer in Emacs.\n\n✓ Yes" nil)))))))))

(ert-deftest agent-workspace-telegram-bot/asked-again-below-refused ()
  "Sent again at the bottom, refused for good: its short form there; that
refused too: a warning, the earlier copy says how it was answered."
  (dolist (short-too '(nil t))
    (agent-workspace-telegram-test-bot-retrying
      (let* ((handle (agent-workspace-telegram-bot-send "Allow?" :buttons '(("Yes")) :still (lambda () t)
                                                        :short "ada asks: answer in Emacs."))
             (first (car (agent-workspace-telegram-test-bot--delivered handle))))
        (agent-workspace-telegram-test-bot--refuse
         "sendMessage" (lambda (params) (or short-too (plist-get params :parse_mode)))
         agent-workspace-telegram-test-bot--refused)
        (agent-workspace-telegram-bot-resend handle)
        (agent-workspace-telegram-test-bot--delivered handle)
        (should (eq (and warned t) short-too))
        (agent-workspace-telegram-bot-settled handle "Yes")
        (agent-workspace-telegram-test-wait
         (lambda () (cdr (agent-workspace-telegram-test-bot-calls-of "editMessageText"))) "settled")
        (let ((shown (agent-workspace-telegram-test-bot--shown 4242)))
          (should (= (caar shown) first))
          (should (equal (mapcar #'cadr shown)
                         (if short-too '("ada asks: answer in Emacs.\n\n✓ Yes")
                           '("Allow?\n\n(asked again below)" "ada asks: answer in Emacs.\n\n✓ Yes")))))))))

(ert-deftest agent-workspace-telegram-bot/out-of-reach-the-queue-cleared ()
  "The queue cleared (the bot forgotten): not tried again, whether it waits
to be or its answer is still to come."
  (agent-workspace-telegram-test-bot-retrying
    (agent-workspace-telegram-test-bot--refuse "sendMessage" #'identity 'network-error)
    (agent-workspace-telegram-bot-send "Allow?" :still (lambda () t))
    (agent-workspace-telegram-bot--clear-queue)
    (agent-workspace-telegram-test-settle 0.2)
    (should (= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) 1))
    (agent-workspace-telegram-bot-send "Which?" :still (lambda () t))
    (agent-workspace-telegram-test-wait
     (lambda () (>= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) 3)) "tried again")
    (agent-workspace-telegram-bot--clear-queue)
    (let ((calls (length (agent-workspace-telegram-test-bot-calls-of "sendMessage"))))
      (agent-workspace-telegram-test-settle 0.2)
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "sendMessage")) calls)))))

(ert-deftest agent-workspace-telegram-bot/asked-again-below-out-of-reach ()
  "Sent again at the bottom (/status), no answer: tried again, its buttons
working there."
  (agent-workspace-telegram-test-bot-retrying
    (let* (pressed
           (handle (agent-workspace-telegram-bot-send "Allow?" :buttons '(("Yes")) :still (lambda () t)
                                                      :callback (lambda (value _about) (push value pressed)))))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-bot-message-id handle)) "sent")
      (push (cons "sendMessage" 'network-error) agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-bot-resend handle)
      (agent-workspace-telegram-test-wait (lambda () (cdr agent-workspace-telegram-test-bot-sent)) "sent again")
      (agent-workspace-telegram-test-settle)
      (agent-workspace-telegram-test-bot--press-first (agent-workspace-telegram-test-bot-last-sent))
      (agent-workspace-telegram-test-wait (lambda () pressed) "the press"))))

(ert-deftest agent-workspace-telegram-bot/a-message-to-delete-gone-already ()
  "A message to delete that's gone already (deleted by hand in Telegram):
nothing said, its caller told. Another failure still said."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let (said answers)
      (push '("deleteMessage" . (:ok nil :error_code 400 :description "Bad Request: message to delete not found"))
            agent-workspace-telegram-test-bot-replies)
      (push '("editMessageText" . (:ok nil :error_code 400 :description "Bad Request: message to edit not found"))
            agent-workspace-telegram-test-bot-replies)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (agent-workspace-telegram-bot--enqueue "deleteMessage" (list :chat_id 1 :message_id 7) (lambda (answer) (push answer answers)))
        (agent-workspace-telegram-bot--enqueue "editMessageText" (list :chat_id 1 :message_id 8 :text "x") #'ignore)
        (agent-workspace-telegram-test-wait (lambda () (and answers said)) "both answered"))
      (should (equal (plist-get (car answers) :description) "Bad Request: message to delete not found"))
      (should (equal said '("Telegram bot: editMessageText failed: Bad Request: message to edit not found"))))))

(ert-deftest agent-workspace-telegram-bot/a-topic-so-already ()
  "A topic to reopen, close or edit that's so already (TOPIC_NOT_MODIFIED):
nothing said, its caller told.  Another failure of the same still said."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((unmodified '(:ok nil :error_code 400 :description "Bad Request: TOPIC_NOT_MODIFIED"))
          said answers)
      ;; The first reopenForumTopic gets the last pushed.
      (push (cons "reopenForumTopic" '(:ok nil :error_code 400 :description "Bad Request: TOPIC_ID_INVALID"))
            agent-workspace-telegram-test-bot-replies)
      (dolist (method '("reopenForumTopic" "closeForumTopic" "editForumTopic"))
        (push (cons method unmodified) agent-workspace-telegram-test-bot-replies))
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (dolist (method '("reopenForumTopic" "closeForumTopic" "editForumTopic" "reopenForumTopic"))
          (agent-workspace-telegram-bot--enqueue method (list :chat_id 1 :message_thread_id 7)
                                     (lambda (answer) (push (cons method answer) answers))))
        (agent-workspace-telegram-test-wait (lambda () (= (length answers) 4)) "all answered"))
      (should (equal (reverse answers)
                     (list (cons "reopenForumTopic" unmodified) (cons "closeForumTopic" unmodified)
                           (cons "editForumTopic" unmodified)
                           (cons "reopenForumTopic" '(:ok nil :error_code 400 :description "Bad Request: TOPIC_ID_INVALID")))))
      (should (equal said '("Telegram bot: reopenForumTopic failed: Bad Request: TOPIC_ID_INVALID"))))))

(ert-deftest agent-workspace-telegram-bot/quiet-refused-not-said ()
  "A request queued quiet, refused: nothing said, its caller told; after a
429 and its retry too.  The same not quiet: said."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((refused '(:ok nil :error_code 400 :description "Bad Request: message can't be deleted"))
          said answers)
      ;; The first deleteMessage gets the last pushed.
      (push (cons "deleteMessage" refused) agent-workspace-telegram-test-bot-replies)
      (push (cons "deleteMessage" refused) agent-workspace-telegram-test-bot-replies)
      (push '("deleteMessage" . (:ok nil :error_code 429 :description "Too Many Requests: retry after 0"
                                     :parameters (:retry_after 0)))
            agent-workspace-telegram-test-bot-replies)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (agent-workspace-telegram-bot--enqueue "deleteMessage" (list :chat_id 1 :message_id 7)
                                   (lambda (answer) (push (cons 'quiet answer) answers))
                                   t)
        (agent-workspace-telegram-bot--enqueue "deleteMessage" (list :chat_id 1 :message_id 8)
                                   (lambda (answer) (push (cons 'said answer) answers)))
        (agent-workspace-telegram-test-wait (lambda () (= (length answers) 2)) "both answered"))
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 3))
      (should (equal (alist-get 'quiet answers) refused))
      (should (equal (alist-get 'said answers) refused))
      (should (equal said '("Telegram bot: deleteMessage failed: Bad Request: message can't be deleted"))))))

;; ====== FORGETTING IT ======

(ert-deftest agent-workspace-telegram-bot/forgotten ()
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t))
              ((symbol-function 'message) #'ignore))
      (agent-workspace-telegram-bot-forget))
    (should-not (agent-workspace-telegram-bot-polling-p))
    (should-not (agent-workspace-telegram-test--keyring-get :host "api.telegram.org" :user "stand_in_emacs_bot"))
    (should-not (file-exists-p agent-workspace-telegram-bot-file))
    (should-not (agent-workspace-telegram-bot-paired-p))))

(ert-deftest agent-workspace-telegram-bot/its-token-kept-where-its-options-say ()
  "This config keeps the token in its keyring, asked for as the keyring
asks; other functions given, the bot asks, keeps, reads and deletes it
through them alone, the keyring untouched."
  (agent-workspace-telegram-test-with
    (let* ((kept nil)
           (asked nil)
           (agent-workspace-telegram-bot-token-get-function
            (cl-function (lambda (&key host user) (cdr (assoc (list host user) kept)))))
           (agent-workspace-telegram-bot-token-save-function
            (cl-function (lambda (&key host user secret) (push (cons (list host user) secret) kept) t)))
           (agent-workspace-telegram-bot-token-delete-function
            (cl-function (lambda (&key host user) (setq kept (assoc-delete-all (list host user) kept)))))
           (agent-workspace-telegram-bot-token-read-function
            (lambda (prompt confirm) (push (list prompt confirm) asked) agent-workspace-telegram-test-bot-token)))
      (should (equal (eval (cadr (interactive-form #'agent-workspace-telegram-bot-setup)) t) (list agent-workspace-telegram-test-bot-token)))
      (should (string-prefix-p "Your bot's token" (car (car asked))))
      (agent-workspace-telegram-test-bot-setup-code)
      (should (equal kept (list (cons '("api.telegram.org" "stand_in_emacs_bot") agent-workspace-telegram-test-bot-token))))
      (should-not agent-workspace-telegram-test-keyring)
      (setq agent-workspace-telegram-bot--token nil)
      (should (equal (agent-workspace-telegram-bot--token-get) agent-workspace-telegram-test-bot-token))
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t))
                ((symbol-function 'message) #'ignore))
        (agent-workspace-telegram-bot-forget))
      (should-not kept))))

(ert-deftest agent-workspace-telegram-bot/its-token-in-auth-source-by-default ()
  "agent-workspace-telegram-bot.el's own keeping (its options' defaults):
auth-source, the token saved in a file of `auth-sources' (port 443), read from
it; one kept already stays, said; deleting it, which a file can't, said."
  (require 'auth-source)
  (let* ((file (make-temp-file (agent-workspace-telegram-test-tmp-file "telegram/authinfo-")))
         (auth-sources (list file))
         (auth-source-save-behavior t)
         (auth-source-netrc-use-gpg-tokens 'never)
         (inhibit-message t)
         (warned nil))
    (cl-letf (((symbol-function 'display-warning) (lambda (_type text &rest _) (push text warned))))
      (should (agent-workspace-telegram-bot-auth-source-save :host "api.telegram.org" :user "my_bot" :secret "123:abc"))
      (should (string-search "machine api.telegram.org login my_bot port 443 password 123:abc"
                             (with-temp-buffer (insert-file-contents file) (buffer-string))))
      (should (equal (agent-workspace-telegram-bot-auth-source-get :host "api.telegram.org" :user "my_bot") "123:abc"))
      (should-not (agent-workspace-telegram-bot-auth-source-get :host "api.telegram.org" :user "other_bot"))
      (should-error (agent-workspace-telegram-bot-auth-source-save :host "api.telegram.org" :user "my_bot" :secret "456:def")
                    :type 'user-error)
      (should (equal (agent-workspace-telegram-bot-auth-source-get :host "api.telegram.org" :user "my_bot") "123:abc"))
      (should-not warned)
      (should-not (agent-workspace-telegram-bot-auth-source-delete :host "api.telegram.org" :user "my_bot"))
      (should (string-search file (car warned))))))

(ert-deftest agent-workspace-telegram-bot/its-token-never-saved-in-macos-keychain ()
  "auth-source can't write macOS's Keychain (its create is a TODO calling
`debug'): left out of `auth-sources' when saving; none left that can
write, not kept, said."
  (require 'auth-source)
  (let ((auth-sources '(macos-keychain-internet macos-keychain-generic "~/no-such-authinfo"))
        (created nil))
    (cl-letf (((symbol-function 'auth-source-search)
               (lambda (&rest spec)
                 (when (plist-get spec :create)
                   (push auth-sources created))
                 nil)))
      (should-error (agent-workspace-telegram-bot-auth-source-save :host "api.telegram.org" :user "my_bot" :secret "123:abc")
                    :type 'user-error))
    (should (equal created '(("~/no-such-authinfo"))))))

;; ====== WHEN IT RUNS ======

(defun agent-workspace-telegram-test-bot--stopped ()
  "Wait until the bot is stopped, its lock released."
  (agent-workspace-telegram-test-wait (lambda () (not (agent-workspace-telegram-bot-polling-p))) "stopped")
  (should-not (file-exists-p (agent-workspace-telegram-bot--lock-file))))

(ert-deftest agent-workspace-telegram-bot/no-poll-without-a-crew ()
  "The mode on, paired, no crew open: no getUpdates, however long Emacs is
idle; no timer waits to start it."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-bot-stop)
    (setq agent-workspace-telegram-test-crew-open nil
          agent-workspace-telegram-test-bot-calls nil)
    (let ((timer-idle-list nil))
      (agent-workspace-telegram-mode 1)
      (agent-workspace-telegram-test-settle 0.1)
      (should-not timer-idle-list))
    (should-not (agent-workspace-telegram-bot-polling-p))
    (should-not (agent-workspace-telegram-test-bot-calls-of "getUpdates"))))

(ert-deftest agent-workspace-telegram-bot/runs-from-the-first-crew-to-the-last ()
  "Started as a crew opens, once for all its agents; one of two closed, it
goes on; the last one's last agent gone, it stops."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-bot-stop)
    (let ((crews '("/proj/" "/other/"))
          (starts 0)
          (ada (agent-workspace-telegram-test-crew-agent "ada")))
      (cl-letf (((symbol-function 'agent-workspace-crews) (lambda () crews)))
        (add-hook 'agent-workspace-telegram-bot-started-functions (lambda () (cl-incf starts)))
        (unwind-protect
            (progn
              (agent-workspace-telegram-test-crew-opens)
              ;; Not at the first agent's: the others are still to come.
              (should-not (agent-workspace-telegram-bot-polling-p))
              (agent-workspace-telegram-test-wait #'agent-workspace-telegram-bot-polling-p "started")
              (setq crews '("/other/"))
              (run-hook-with-args 'agent-workspace-change-functions ada 'closed)
              (agent-workspace-telegram-test-settle 0.5)
              (should (agent-workspace-telegram-bot-polling-p))
              (should (= starts 1))
              (setq crews nil)
              (run-hook-with-args 'agent-workspace-change-functions ada 'forgotten)
              (agent-workspace-telegram-test-bot--stopped))
          (setq agent-workspace-telegram-bot-started-functions
                (seq-filter #'symbolp agent-workspace-telegram-bot-started-functions)))))))

(ert-deftest agent-workspace-telegram-bot/mode-on-with-a-crew-open ()
  "The mode turned on with a crew open: started at once."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-bot-stop)
    (agent-workspace-telegram-mode 1)
    (agent-workspace-telegram-test-wait #'agent-workspace-telegram-bot-polling-p "started")))

(ert-deftest agent-workspace-telegram-bot/stops-once-the-closing-is-sent ()
  "A crew closing with more to send than the rate lets go at once: the bot
stops once Telegram has all of it, each agent's topic closed."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (agent-workspace-telegram-bot--crews-look)
    (let ((agent-workspace-telegram-bot-rate 1)
          (agent-workspace-telegram-bot-rate-window 0.3))
      (agent-workspace-telegram-test-crew-closes)
      (agent-workspace-telegram-test-bot--stopped)
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "closeForumTopic")) 2))
      (should-not agent-workspace-telegram-bot--queue))))

(ert-deftest agent-workspace-telegram-bot/stops-after-a-while-whatever-is-left ()
  "Telegram out of reach: the bot stops all the same, past its limit."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (agent-workspace-telegram-bot-need 'crews)
    (agent-workspace-telegram-test-settle)
    (cl-incf agent-workspace-telegram-bot--under-way)
    (agent-workspace-telegram-bot-release 'crews)
    (agent-workspace-telegram-test-settle 0.5)
    (should (agent-workspace-telegram-bot-polling-p))
    (agent-workspace-telegram-bot--finish-look (- (float-time) 1))
    (agent-workspace-telegram-test-bot--stopped)))

(ert-deftest agent-workspace-telegram-bot/opened-again-nothing-twice ()
  "Closed and opened again in one Emacs, twice, its Agents topic on: polling
each time, one message an agent, each agent's topic made once.  Opened
again before it stopped: it goes on."
  (agent-workspace-telegram-test-crew
    (let ((agent-workspace-telegram-crew-agents t)
          (agent-workspace-telegram-crew-activity t)
          (agent-workspace-telegram-crew-requests t)
          (chat (plist-get agent-workspace-telegram-test-group :id)))
      (agent-workspace-telegram-test-crew-link)
      (agent-workspace-telegram-test-presence-set 'away)
      (agent-workspace-telegram-bot--crews-look)
      (agent-workspace-telegram-test-settle 0.3)
      (let ((sent (length (agent-workspace-telegram-test-bot-sent-to chat)))
            (topics (length (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))
            (agent-workspace-telegram-bot-rate 1000))
        (should (> sent 0))
        (dotimes (_ 2)
          (agent-workspace-telegram-test-crew-closes)
          (agent-workspace-telegram-test-bot--stopped)
          (agent-workspace-telegram-test-crew-opens)
          (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-polling-p "polling again")
          (agent-workspace-telegram-test-settle 0.3)
          (should (= (length (agent-workspace-telegram-test-bot-sent-to chat)) sent))
          (should (= (length (agent-workspace-telegram-test-bot-calls-of "createForumTopic")) topics)))
        (agent-workspace-telegram-test-crew-closes)
        (agent-workspace-telegram-test-crew-opens)
        (agent-workspace-telegram-test-settle 0.6)
        (should (agent-workspace-telegram-bot-polling-p))
        (should (agent-workspace-telegram-test-bot-polling-p))
        (should (= (length (agent-workspace-telegram-test-bot-sent-to chat)) sent))))))

(ert-deftest agent-workspace-telegram-bot/needed-again-at-its-last-call ()
  "Needed again while it makes its last call: it polls on, not stopped."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (agent-workspace-telegram-bot-need 'crews)
    (agent-workspace-telegram-test-settle)
    (agent-workspace-telegram-bot-release 'crews)
    (agent-workspace-telegram-bot--finish-look (+ (float-time) 60))
    (should agent-workspace-telegram-bot--finish-last)
    (should (agent-workspace-telegram-bot-need 'crews))
    (agent-workspace-telegram-test-settle 0.5)
    (should (agent-workspace-telegram-bot-polling-p))
    (should (agent-workspace-telegram-test-bot-polling-p))))

(ert-deftest agent-workspace-telegram-bot/a-poll-called-off-stops-its-curl ()
  "Stopped, the curl waiting at Telegram is stopped too."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (agent-workspace-telegram-bot-stop)
    (let* ((process (make-process :name "stand-in-curl" :command '("sleep" "30") :noquery t))
           (agent-workspace-telegram-bot-http-function (lambda (&rest _) process)))
      (agent-workspace-telegram-bot-start)
      (should (process-live-p process))
      (agent-workspace-telegram-bot-stop)
      (should-not (process-live-p process)))))

(ert-deftest agent-workspace-telegram-bot/its-lock-not-made ()
  "Its lock can't be made: not started, why said; without curl, that error
is its own."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (agent-workspace-telegram-bot-stop)
    (let ((said nil))
      (cl-letf (((symbol-function 'agent-workspace-telegram-bot--lock-take)
                 (lambda () (signal 'file-error '("Making lock" "Read-only file system"))))
                ((symbol-function 'message) (lambda (format &rest args) (push (apply #'format format args) said))))
        (should-not (agent-workspace-telegram-bot-start)))
      (should (string-search "Read-only file system" (car said))))
    (let ((agent-workspace-telegram-bot-http-function
           (lambda (&rest _) (signal 'file-missing '("Searching for program" "No such file or directory" "curl")))))
      (should-error (agent-workspace-telegram-bot-start) :type 'file-missing))))

(ert-deftest agent-workspace-telegram-bot/pairing-without-a-crew ()
  "No crew open: it runs until you're paired, then stops, what you sent
forgotten by Telegram; with one open by then, it goes on."
  (agent-workspace-telegram-test-with
    (let ((code (agent-workspace-telegram-test-bot-setup-code))
          (inhibit-message t))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-test-bot-polling-p "polling")
      (agent-workspace-telegram-test-bot-message (concat "/start " code))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-bot-paired-p "paired")
      (agent-workspace-telegram-test-bot--stopped)
      (should-not agent-workspace-telegram-test-bot-updates)
      (should (equal (length (agent-workspace-telegram-test-bot--sent-texts)) 1))))
  (agent-workspace-telegram-test-crew
    (let ((code (agent-workspace-telegram-test-bot-setup-code)))
      (agent-workspace-telegram-test-bot-message (concat "/start " code))
      (agent-workspace-telegram-test-wait #'agent-workspace-telegram-bot-paired-p "paired")
      (agent-workspace-telegram-test-settle 0.5)
      (should (equal agent-workspace-telegram-bot--needs '(crews)))
      (should (agent-workspace-telegram-bot-polling-p)))))

(ert-deftest agent-workspace-telegram-bot/pairing-given-up ()
  "No one sent the code in its 10 minutes: dropped, the bot stopped."
  (agent-workspace-telegram-test-with
    (let ((inhibit-message t))
      (agent-workspace-telegram-test-bot-setup-code)
      (should (agent-workspace-telegram-bot-polling-p))
      (agent-workspace-telegram-bot--code-expired agent-workspace-telegram-bot--code)
      (should-not agent-workspace-telegram-bot--code)
      (agent-workspace-telegram-test-bot--stopped))))

;; ====== WHAT YOU WROTE WHILE IT DIDN'T RUN ======

(ert-deftest agent-workspace-telegram-bot/written-before-it-started ()
  "A message and a command from before the start: neither passed on nor run,
told once in each place, with what they said; written after, handled.
Started once more: not told again."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (agent-workspace-telegram-bot-stop)
    (let* ((chat (plist-get agent-workspace-telegram-test-group :id))
           (thread (agent-workspace-telegram-test-crew-thread "ada"))
           (before (list :date (- (floor (float-time)) 3600)))
           (told (lambda ()
                   (seq-filter (lambda (params) (string-prefix-p "Not delivered" (or (plist-get params :text) "")))
                               (reverse agent-workspace-telegram-test-bot-sent)))))
      ;; EXTRA comes after the stand-in's own date: put first here.
      (cl-letf (((symbol-function 'agent-workspace-telegram-test-bot--now) (lambda () (plist-get before :date))))
        (agent-workspace-telegram-test-bot-message "deploy **it** now" :chat agent-workspace-telegram-test-group :thread thread)
        (agent-workspace-telegram-test-bot-message "/sleep" :chat agent-workspace-telegram-test-group :thread thread)
        (agent-workspace-telegram-test-bot-message nil :voice 3)
        ;; In a group not linked: a command alone.
        (agent-workspace-telegram-test-bot-message "lunch?" :chat agent-workspace-telegram-test-other-group)
        (agent-workspace-telegram-test-bot-message "/link" :chat agent-workspace-telegram-test-other-group))
      (agent-workspace-telegram-bot-start)
      (agent-workspace-telegram-test-bot-handled)
      (agent-workspace-telegram-test-wait (lambda () (= (length (funcall told)) 3)) "told")
      (should-not (assq 'send agent-workspace-telegram-test-crew-done))
      (should-not (assq 'sleep agent-workspace-telegram-test-crew-done))
      (should-not (agent-workspace-telegram-test-bot-calls-of "getFile"))
      (pcase-let ((`(,topic ,yours ,other) (funcall told)))
        (should (equal (plist-get topic :chat_id) chat))
        (should (equal (plist-get topic :message_thread_id) thread))
        (should (string-search "• deploy **it** now\n• /sleep\n" (plist-get topic :text)))
        (should (string-search "Send it again" (plist-get topic :text)))
        (should (equal (plist-get yours :chat_id) 4242))
        (should (string-search "• a voice note" (plist-get yours :text)))
        (should (string-search "• /link\n" (plist-get other :text)))
        (should-not (string-search "lunch" (plist-get other :text))))
      (agent-workspace-telegram-test-bot-message "and now?" :chat agent-workspace-telegram-test-group :thread thread)
      (agent-workspace-telegram-test-wait (lambda () (assq 'send agent-workspace-telegram-test-crew-done)) "to ada")
      (agent-workspace-telegram-bot-stop)
      (agent-workspace-telegram-bot-start)
      (agent-workspace-telegram-test-settle 0.1)
      (should (= (length (funcall told)) 3)))))

(ert-deftest agent-workspace-telegram-bot/a-hundred-written-before-told-once ()
  "More of them than an answer holds: told once all the same, cut short."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let ((late (lambda (n)
                  (list :ok t
                        :result (cl-loop for i from 1 to n
                                         collect (list :update_id i
                                                       :message (list :message_id i :from agent-workspace-telegram-test-you
                                                                      :chat '(:id 4242 :type "private") :date 1 :text "hi")))))))
      (agent-workspace-telegram-bot--polled (funcall late 100))
      (should agent-workspace-telegram-bot--late)
      (agent-workspace-telegram-bot--polled (funcall late 5))
      (agent-workspace-telegram-test-bot--wait-sent 1)
      (agent-workspace-telegram-test-settle 0.1)
      (should (= (length (agent-workspace-telegram-test-bot--sent-texts)) 1))
      (should (string-search "• and 85 more" (car (agent-workspace-telegram-test-bot--sent-texts)))))))

(ert-deftest agent-workspace-telegram-bot/written-while-out-of-reach-delivered ()
  "Written while the network is down, the bot running: passed on."
  (agent-workspace-telegram-test-with
    (agent-workspace-telegram-test-bot-paired)
    (let* ((agent-workspace-telegram-bot-retries '(0.05))
           (got nil)
           (agent-workspace-telegram-bot-message-functions
            (list (lambda (message _about) (push (plist-get message :text) got) t))))
      (agent-workspace-telegram-bot--poll-end)
      (push '("getUpdates" . network-error) agent-workspace-telegram-test-bot-replies)
      (push '("getUpdates" . network-error) agent-workspace-telegram-test-bot-replies)
      (setq agent-workspace-telegram-test-bot--polling nil)
      (agent-workspace-telegram-test-bot-message "still there?")
      (agent-workspace-telegram-bot--poll)
      (agent-workspace-telegram-test-wait (lambda () got) "delivered")
      (should (equal got '("still there?"))))))

;; ====== CURL ======

(ert-deftest agent-workspace-telegram-bot/curl-reads-its-configuration-on-stdin ()
  "curl's command line: -K - alone (the token never there); its stdin: the
URL with the token, the body as JSON; its answer parsed; no answer: nil.
The token in nothing said."
  (let* ((dir (file-name-as-directory (make-temp-file (agent-workspace-telegram-test-tmp-file "telegram/curl-") t)))
         (curl (expand-file-name "curl" dir))
         (agent-workspace-telegram-bot-curl-program curl)
         (agent-workspace-telegram-bot--token "123:SECRET-TOKEN"))
    (with-temp-file curl
      (insert "#!/bin/sh\n"
              "echo \"$*\" > \"$(dirname \"$0\")/args\"\n"
              "cat > \"$(dirname \"$0\")/config\"\n"
              "printf '{\"ok\":true,\"result\":{\"message_id\":7,\"text\":\"hi\"}}'\n"))
    (set-file-modes curl #o755)
    (let (answer)
      (agent-workspace-telegram-bot--curl "sendMessage" '(:chat_id 4242 :text "He said \"hi\"") (lambda (a) (setq answer (or a :none))))
      (agent-workspace-telegram-test-wait (lambda () answer) "curl's answer")
      (should (equal answer '(:ok t :result (:message_id 7 :text "hi")))))
    (let ((args (with-temp-buffer (insert-file-contents (expand-file-name "args" dir)) (buffer-string)))
          (config (with-temp-buffer (insert-file-contents (expand-file-name "config" dir)) (buffer-string))))
      (should (equal (string-trim args) "-K -"))
      (should (string-search "url = \"https://api.telegram.org/bot123:SECRET-TOKEN/sendMessage\"" config))
      (should (string-search "data-binary = \"{\\\"chat_id\\\":4242,\\\"text\\\":\\\"He said \\\\\\\"hi\\\\\\\"\\\"}\"" config)))
    ;; Failing: no answer.
    (with-temp-file curl (insert "#!/bin/sh\ncat >/dev/null\nexit 6\n"))
    (let (answer (done nil))
      (agent-workspace-telegram-bot--curl "getMe" nil (lambda (a) (setq answer a done t)))
      (agent-workspace-telegram-test-wait (lambda () done) "curl failing")
      (should-not answer))
    (should (equal (agent-workspace-telegram-bot-redact "bot123:SECRET-TOKEN/getMe failed") "bot[redacted]/getMe failed"))))

(ert-deftest agent-workspace-telegram-bot/curl-multipart-for-a-file ()
  "A file: multipart, the file by its path, the other fields as strings."
  (let ((agent-workspace-telegram-bot--token "1:T"))
    (let ((config (agent-workspace-telegram-bot--curl-config "sendDocument" '(:chat_id 4242 :document (:file "/tmp/a.log") :caption "@everyone look") 20)))
      (should (string-search "form = \"document=@/tmp/a.log\"" config))
      (should (string-search "form-string = \"caption=@everyone look\"" config))
      (should (string-search "form-string = \"chat_id=4242\"" config))
      (should-not (string-search "data-binary" config)))))

;;; agent-workspace-telegram-bot-tests.el ends here
