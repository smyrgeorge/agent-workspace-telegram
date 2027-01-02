;;; agent-workspace-telegram-test-script-tests.el --- Tests for Agent workspace Telegram: its tests' script  -*- lexical-binding: t; -*-

;;; Commentary:

;; scripts/test.sh, which `make test' runs, on a throwaway checkout's test
;; files, a stand-in for Emacs running them (it says ERT's lines, at once):
;; which files it starts first and which it splits, by the times kept from
;; the runs before, in the checkout's .test-times or in the file TEST_TIMES
;; names, shared by several checkouts; what it keeps there after a run of
;; every file, of a few, of one that ended without results, of two at once.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-script--emacs "#!/bin/sh
# Emacs, stood in for: the last file loaded noted in $STARTED, as it starts;
# its tests, a and b, 2 s each it says, one in each part of a file split in
# two; no results for the second part of the file $ENDS names.  It ends once
# $STAY files are noted, the second part once $STAY_B are (20 s at most).
case \"$*\" in
  *'(not (memq'*) tests=a ;;
  *'(memq'*) tests=b ;;
  *) tests='a b' ;;
esac
while [ $# -gt 0 ]; do
  [ \"$1\" != --load ] || file=$2
  shift
done
echo \"$file\" >>\"$STARTED\"
stay=$STAY; [ \"$tests\" != b ] || stay=$STAY_B
n=0
while [ \"$(wc -l <\"$STARTED\")\" -lt \"$stay\" ] && [ $n -lt 200 ]; do sleep 0.1; n=$((n + 1)); done
[ \"$tests $file\" != \"b $ENDS\" ] || exit 3
n=0
for test in $tests; do
  n=$((n + 1))
  echo \"   passed  $n/2  $(basename \"$file\" -tests.el)/$test (2.0 sec)\"
done
echo
echo \"Ran $n tests, $n results as expected, 0 unexpected (2026-01-01 00:00:00+0000, 4.0 sec)\"
"
  "The stand-in for Emacs.")

(defun agent-workspace-telegram-test-script--checkout ()
  "A new checkout: three test files, the first the biggest.  Its folder."
  (let ((dir (file-name-as-directory (make-temp-file "checkout-" t))))
    (make-directory (expand-file-name "tests" dir))
    (dolist (file '(("big" . 3000) ("middle" . 2000) ("small" . 1000)))
      (with-temp-file (expand-file-name (format "tests/%s-tests.el" (car file)) dir)
        (insert (make-string (cdr file) ?\;))))
    (with-temp-file (expand-file-name "emacs" dir) (insert agent-workspace-telegram-test-script--emacs))
    (set-file-modes (expand-file-name "emacs" dir) #o755)
    dir))

(defun agent-workspace-telegram-test-script--command (names)
  "The command running the test files NAMES (default: all three)."
  (append (list (expand-file-name "scripts/test.sh" agent-workspace-telegram-test-root) "./emacs" "--")
          (mapcar (lambda (name) (format "tests/%s-tests.el" name))
                  (or names '("big" "middle" "small")))))

(defun agent-workspace-telegram-test-script--environment (dir times ends &optional stay)
  "The environment of a run in DIR: TIMES its TEST_TIMES (nil: none), ENDS
the file whose second part ends without results (nil: none).
STAY: (FILES . FILES-B), how many files are started before one ends, and
before a file's second part does (nil: it ends at once)."
  (append (list "JOBS=2" (concat "STARTED=" dir "started") (concat "ENDS=" ends)
                (format "STAY=%d" (or (car stay) 0)) (format "STAY_B=%d" (or (cdr stay) 0))
                (if times (concat "TEST_TIMES=" times) "TEST_TIMES"))
          process-environment))

(cl-defun agent-workspace-telegram-test-script--run (dir &key times ends names stay)
  "Run the test files NAMES (default: all) in the checkout DIR, 2 at a time.
Two started together are noted in either order: STAY keeps one going until
the other is.  TIMES, ENDS and STAY: see
`agent-workspace-telegram-test-script--environment'.
A plist: `:status', `:output', `:started' (the files, in order)."
  (let ((default-directory dir)
        (started (expand-file-name "started" dir))
        (process-environment (agent-workspace-telegram-test-script--environment dir times ends stay))
        (command (agent-workspace-telegram-test-script--command names)))
    (when (file-exists-p started) (delete-file started))
    (with-temp-buffer
      (let ((status (apply #'call-process (car command) nil t nil (cdr command))))
        (list :status status :output (buffer-string)
              :started (agent-workspace-telegram-test-script--lines started))))))

(defun agent-workspace-telegram-test-script--lines (file)
  "FILE's lines."
  (with-temp-buffer
    (insert-file-contents file)
    (split-string (buffer-string) "\n" t)))

(defun agent-workspace-telegram-test-script--times (file)
  "The files' times kept in FILE: (NAME . SECONDS) each, by name.
Every line of it reads as a file's or a test's."
  (let (times)
    (dolist (line (agent-workspace-telegram-test-script--lines file))
      (should (string-match
               "\\`\\([0-9.]+\\) tests/\\([a-z]+\\)-tests\\.el\\( [a-z]+/[ab]\\)?\\'" line))
      (unless (match-string 3 line)
        (push (cons (match-string 2 line) (string-to-number (match-string 1 line))) times)))
    (sort times (lambda (a b) (string< (car a) (car b))))))

(defun agent-workspace-telegram-test-script--slow-small (file)
  "Keep in FILE the times of a run before: the smallest file the slowest."
  (make-directory (file-name-directory file) t)
  (with-temp-file file
    (insert "1 tests/big-tests.el\n0.5 tests/big-tests.el big/a\n0.5 tests/big-tests.el big/b\n"
            "2 tests/middle-tests.el\n1 tests/middle-tests.el middle/a\n1 tests/middle-tests.el middle/b\n"
            "90 tests/small-tests.el\n50 tests/small-tests.el small/a\n40 tests/small-tests.el small/b\n")))

(ert-deftest agent-workspace-telegram-test-script/times-of-its-own ()
  "Without TEST_TIMES: no times yet, the biggest files first, none split;
then this run's, kept in the checkout's .test-times."
  (let* ((dir (agent-workspace-telegram-test-script--checkout))
         ;; The first two both noted before one ends, and the last starts.
         (run (agent-workspace-telegram-test-script--run dir :stay '(2 . 2))))
    (should (eql (plist-get run :status) 0))
    (should (string-search "Running 3 test files, 2 at a time" (plist-get run :output)))
    (should (equal (car (last (plist-get run :started))) "tests/small-tests.el"))
    (should (equal (agent-workspace-telegram-test-script--times (expand-file-name ".test-times" dir))
                   '(("big" . 4) ("middle" . 4) ("small" . 4))))))

(ert-deftest agent-workspace-telegram-test-script/times-of-another-checkout ()
  "With TEST_TIMES, a new checkout's first run by the times of the runs
elsewhere: the slowest file split and first, the biggest last.  Its own
kept there, its folder made, none in the checkout."
  (let* ((dir (agent-workspace-telegram-test-script--checkout))
         (times (expand-file-name "shared/times" (make-temp-file "times-" t))))
    (agent-workspace-telegram-test-script--slow-small times)
    ;; The small one's second part goes on until the middle one is noted, in
    ;; its first's place: the big one then starts after it, not beside it.
    (let ((run (agent-workspace-telegram-test-script--run dir :times times :stay '(2 . 3))))
      (should (eql (plist-get run :status) 0))
      (should (string-search "Running 3 test files (tests/small-tests.el in 2 parts), 2 at a time"
                             (plist-get run :output)))
      (should (equal (sort (seq-take (plist-get run :started) 2) #'string<)
                     '("tests/small-tests.el" "tests/small-tests.el")))
      (should (equal (car (last (plist-get run :started))) "tests/big-tests.el")))
    (should (equal (mapcar #'car (agent-workspace-telegram-test-script--times times)) '("big" "middle" "small")))
    (should-not (file-exists-p (expand-file-name ".test-times" dir)))
    (let ((new (expand-file-name "not/there/times" (make-temp-file "times-" t))))
      (should (eql (plist-get (agent-workspace-telegram-test-script--run dir :times new) :status) 0))
      (should (equal (mapcar #'car (agent-workspace-telegram-test-script--times new)) '("big" "middle" "small"))))))

(ert-deftest agent-workspace-telegram-test-script/times-of-the-files-run ()
  "A run of a few files changes their times alone; a file a part of
which ended without results keeps those it had."
  (let ((dir (agent-workspace-telegram-test-script--checkout))
        (times (expand-file-name "times" (make-temp-file "times-" t))))
    (agent-workspace-telegram-test-script--slow-small times)
    (should (eql (plist-get (agent-workspace-telegram-test-script--run dir :times times :names '("middle")) :status) 0))
    (should (equal (agent-workspace-telegram-test-script--times times) '(("big" . 1) ("middle" . 4) ("small" . 90))))
    (should (eql (plist-get (agent-workspace-telegram-test-script--run dir :times times :names '("big" "small")
                                                  :ends "tests/small-tests.el")
                            :status)
                 1))
    (should (equal (agent-workspace-telegram-test-script--times times) '(("big" . 4) ("middle" . 4) ("small" . 90))))))

(ert-deftest agent-workspace-telegram-test-script/two-runs-at-once ()
  "A run ending while another writes the times they share, held there: the
file reads back after each, whole, nothing else left beside it."
  (let* ((folder (make-temp-file "times-" t))
         (times (expand-file-name "times" folder))
         (slow (agent-workspace-telegram-test-script--checkout))
         (held (expand-file-name "held" slow))
         (go (expand-file-name "go" slow))
         (sort (expand-file-name "bin/sort" slow)))
    ;; Longer than what the slow run writes: over it, its end would be left.
    (with-temp-file times (insert "90.123456789 tests/small-tests.el\n"))
    ;; The slow run's sort, writing the times: once told to, 20 s at most.
    (make-directory (file-name-directory sort))
    (with-temp-file sort
      (insert (format "#!/bin/sh
if [ \"$1\" = -k2,2 ]; then
  : >'%s'; n=0
  until [ -e '%s' ] || [ $n -ge 200 ]; do sleep 0.1; n=$((n + 1)); done
fi
exec '%s' \"$@\"
" held go (executable-find "sort"))))
    (set-file-modes sort #o755)
    (let ((run (let ((default-directory slow)
                     (process-environment
                      (cons (concat "PATH=" (file-name-directory sort) ":" (getenv "PATH"))
                            (agent-workspace-telegram-test-script--environment slow times nil))))
                 (make-process :name "test-script" :noquery t
                               :command (agent-workspace-telegram-test-script--command '("small"))))))
      (should (agent-workspace-telegram-test-wait (lambda () (file-exists-p held)) "the run held" 20))
      (should (eql (plist-get (agent-workspace-telegram-test-script--run (agent-workspace-telegram-test-script--checkout)
                                                                :times times :names '("big" "middle"))
                              :status)
                   0))
      (should (equal (mapcar #'car (agent-workspace-telegram-test-script--times times)) '("big" "middle" "small")))
      (with-temp-file go)
      (while (process-live-p run) (accept-process-output run 0.05))
      (should (eql (process-exit-status run) 0)))
    (should (equal (assoc "small" (agent-workspace-telegram-test-script--times times)) '("small" . 4)))
    (should (equal (directory-files folder nil directory-files-no-dot-files-regexp) '("times")))))

(provide 'agent-workspace-telegram-test-script-tests)
;;; agent-workspace-telegram-test-script-tests.el ends here
