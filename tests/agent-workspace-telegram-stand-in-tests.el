;;; agent-workspace-telegram-stand-in-tests.el --- Tests for Agent workspace Telegram: the tests' stand-in Telegram  -*- lexical-binding: t; -*-

;;; Commentary:

;; The test helper's stand-in Bot API works as the other tests rely on, where
;; none of them would show it: its calls answered later, an unknown method
;; failing the test.  The bot's tests show the rest.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defun agent-workspace-telegram-test-stand-in--call (method &optional params)
  "Call METHOD with PARAMS through the Bot API's function; its response."
  (let (response (done nil))
    (funcall agent-workspace-telegram-bot-http-function method params
             (lambda (r) (setq response r done t)))
    (agent-workspace-telegram-test-wait (lambda () done) method)
    response))

;; ====== THE BOT API ======

(ert-deftest agent-workspace-telegram-stand-in/bot-answers-later ()
  "Answered after the call returns (as curl's would), recorded."
  (agent-workspace-telegram-test-with
    (let (response)
      (funcall agent-workspace-telegram-bot-http-function "getMe" nil (lambda (r) (setq response r)))
      (should-not response)
      (agent-workspace-telegram-test-wait (lambda () response))
      (should (equal response (list :ok t :result agent-workspace-telegram-test-bot-me)))
      (should (equal agent-workspace-telegram-test-bot-calls '(("getMe")))))))

(ert-deftest agent-workspace-telegram-stand-in/bot-unknown-method-fails-the-test ()
  (let ((result (ert-run-test (make-ert-test :body (lambda ()
                                                     (agent-workspace-telegram-test-with
                                                       (agent-workspace-telegram-test-stand-in--call "launchRocket")))))))
    (should (ert-test-failed-p result))))

;;; agent-workspace-telegram-stand-in-tests.el ends here
