;;; agent-workspace-telegram-stand-in-tests.el --- Tests for Agent workspace Telegram: the tests' stand-in Telegram  -*- lexical-binding: t; -*-

;;; Commentary:

;; The test helper's stand-in Bot API works as the other tests rely on:
;; its calls answered later, getUpdates held until an update is fed, a
;; message sent given an id that a reply and a press carry, errors on
;; demand, an unknown method failing the test.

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

(ert-deftest agent-workspace-telegram-stand-in/bot-long-polling ()
  "getUpdates waits for an update; fed, it's answered with it; an offset
past it, never again."
  (agent-workspace-telegram-test-with
    (let (response)
      (funcall agent-workspace-telegram-bot-http-function "getUpdates" '(:offset 0 :timeout 50)
               (lambda (r) (setq response r)))
      (agent-workspace-telegram-test-settle)
      (should-not response)
      (should (agent-workspace-telegram-test-bot-polling-p))
      (let ((update (agent-workspace-telegram-test-bot-message "hello")))
        (agent-workspace-telegram-test-wait (lambda () response))
        (should (equal (plist-get response :result) (list update)))
        (should (equal (plist-get (plist-get (car (plist-get response :result)) :message) :text) "hello"))
        (setq response nil)
        (agent-workspace-telegram-test-bot-message "again")
        (should (equal (mapcar (lambda (u) (plist-get (plist-get u :message) :text))
                               (plist-get (agent-workspace-telegram-test-stand-in--call
                                           "getUpdates" (list :offset (1+ (plist-get update :update_id))))
                                          :result))
                       '("again")))))))

(ert-deftest agent-workspace-telegram-stand-in/bot-sends-replies-and-presses ()
  "A message sent gets an id; a reply to it, a button pressed on it, carry
it."
  (agent-workspace-telegram-test-with
    (let* ((sent (plist-get (agent-workspace-telegram-test-stand-in--call
                             "sendMessage" '(:chat_id 4242 :text "Allow?"
                                                      :reply_markup (:inline_keyboard [[(:text "Yes" :callback_data "y")]])))
                            :result))
           (id (plist-get sent :message_id)))
      (should (integerp id))
      (should (equal (plist-get (agent-workspace-telegram-test-bot-last-sent) :text) "Allow?"))
      (let ((reply (agent-workspace-telegram-test-bot-message "no" :reply-to id))
            (press (agent-workspace-telegram-test-bot-press "y" id)))
        (should (equal (plist-get (plist-get (plist-get reply :message) :reply_to_message) :message_id) id))
        (should (equal (plist-get (plist-get press :callback_query) :data) "y"))
        (should (equal (plist-get (plist-get (plist-get press :callback_query) :message) :message_id) id))))))

(ert-deftest agent-workspace-telegram-stand-in/bot-errors-on-demand ()
  "A reply set for a method: once (a revoked token), or always (a function);
the network down: no response."
  (agent-workspace-telegram-test-with
    (push '("getMe" . (:ok nil :error_code 401 :description "Unauthorized")) agent-workspace-telegram-test-bot-replies)
    (should (equal (plist-get (agent-workspace-telegram-test-stand-in--call "getMe") :error_code) 401))
    (should (plist-get (agent-workspace-telegram-test-stand-in--call "getMe") :ok))
    (push '("getMe" . network-error) agent-workspace-telegram-test-bot-replies)
    (should-not (agent-workspace-telegram-test-stand-in--call "getMe"))))

(ert-deftest agent-workspace-telegram-stand-in/bot-unknown-method-fails-the-test ()
  (let ((result (ert-run-test (make-ert-test :body (lambda ()
                                                     (agent-workspace-telegram-test-with
                                                       (agent-workspace-telegram-test-stand-in--call "launchRocket")))))))
    (should (ert-test-failed-p result))))

;;; agent-workspace-telegram-stand-in-tests.el ends here
