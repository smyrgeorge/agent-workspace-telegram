;;; agent-workspace-telegram-crew-topics-tests.el --- Tests for Agent workspace Telegram: crew-topics  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-topics.el, on the stand-in Telegram and crew
;; (the test helper): a topic per agent in its crew's group, made
;; as the group is linked (named by its name and role, its colour's icon)
;; and as an agent joins; given again, not made again; asked twice while
;; made, made once; renamed with a new name or role; closed when it leaves
;; or the crew closes, reopened when it's back, after Emacs restarts too;
;; gone in Telegram, made again; refused, said once; a crew not linked,
;; nothing.

;;; Code:

(require 'agent-workspace-telegram-test-helper)

(defconst agent-workspace-telegram-test-crew-topics--group (plist-get agent-workspace-telegram-test-group :id))

(defun agent-workspace-telegram-test-crew-topics--made ()
  "The topics made (createForumTopic): (NAME ICON-COLOR) each, oldest first."
  (mapcar (lambda (params) (list (plist-get params :name) (plist-get params :icon_color)))
          (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))

(defun agent-workspace-telegram-test-crew-topics--topic (agent)
  "AGENT's topic, waited for: (CHAT THREAD)."
  (let (got)
    (agent-workspace-telegram-crew-topic agent (lambda (chat thread) (setq got (list chat thread))))
    (agent-workspace-telegram-test-wait (lambda () got) "its topic")
    got))

(ert-deftest agent-workspace-telegram-crew-topics/linked-a-topic-per-agent ()
  "Linked: a topic for each agent, its name and role, its colour's icon,
kept with the link; given again, not made again."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (should (equal (agent-workspace-telegram-test-crew-topics--made) '(("ada · builder" 7322096) ("ken · reviewer" 13338331))))
    (should (equal (mapcar (lambda (params) (plist-get params :chat_id)) (agent-workspace-telegram-test-bot-calls-of "createForumTopic"))
                   (list agent-workspace-telegram-test-crew-topics--group agent-workspace-telegram-test-crew-topics--group)))
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada")))
      (should (equal (agent-workspace-telegram-test-crew-topics--topic ada) (list agent-workspace-telegram-test-crew-topics--group (agent-workspace-telegram-test-crew-thread "ada")))))
    (should (= (length (agent-workspace-telegram-test-crew-topics--made)) 2))
    (should (equal (agent-workspace-telegram-crew-topic-agent agent-workspace-telegram-test-crew-topics--group (agent-workspace-telegram-test-crew-thread "ken"))
                   (agent-workspace-telegram-test-crew-agent "ken")))
    (should-not (agent-workspace-telegram-crew-topic-agent agent-workspace-telegram-test-crew-topics--group 1))))

(ert-deftest agent-workspace-telegram-crew-topics/an-agent-joining ()
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((eve (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'waking)))
      (setq agent-workspace-telegram-test-crew-agents (append agent-workspace-telegram-test-crew-agents (list eve)))
      (run-hook-with-args 'agent-workspace-change-functions eve 'created)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-thread "eve")) "eve's topic"))
    (should (equal (car (last (agent-workspace-telegram-test-crew-topics--made))) '("eve · tester" 9367192)))))

(ert-deftest agent-workspace-telegram-crew-topics/asked-twice-made-once ()
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-groups--link "/proj/" agent-workspace-telegram-test-group nil)
    (let ((eve (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'desk))
          got)
      (agent-workspace-telegram-crew-topic eve (lambda (_chat thread) (push thread got)))
      (agent-workspace-telegram-crew-topic eve (lambda (_chat thread) (push thread got)))
      (agent-workspace-telegram-test-wait (lambda () (= (length got) 2)) "both told")
      (should (equal (car got) (cadr got)))
      (should (= (seq-count (lambda (made) (equal (car made) "eve · tester")) (agent-workspace-telegram-test-crew-topics--made)) 1)))))

(ert-deftest agent-workspace-telegram-crew-topics/renamed ()
  "A new name: its topic follows it, renamed; a new role: renamed."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (plist-put ada :name "ava")
      (run-hook-with-args 'agent-workspace-renamed-functions ada "ada")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "editForumTopic")) "renamed")
      (should (equal (agent-workspace-telegram-test-crew-thread "ava") thread))
      (should-not (agent-workspace-telegram-test-crew-thread "ada"))
      (plist-put ada :role "lead")
      (run-hook-with-args 'agent-workspace-change-functions ada 'role)
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "editForumTopic")) 2)) "renamed again")
      (should (equal (mapcar (lambda (params) (list (plist-get params :message_thread_id) (plist-get params :name)))
                             (agent-workspace-telegram-test-bot-calls-of "editForumTopic"))
                     (list (list thread "ava · builder") (list thread "ava · lead")))))))

(ert-deftest agent-workspace-telegram-crew-topics/closed-and-reopened ()
  "Gone from the crew: closed; back: reopened, the same topic; its crew
closed, every topic closed; Emacs started again: the same topics,
reopened as the crew comes back."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (ken (agent-workspace-telegram-test-crew-agent "ken"))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (run-hook-with-args 'agent-workspace-change-functions ada 'forgotten)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "closeForumTopic")) "closed")
      (should (plist-get (cdr (assoc "ada" (agent-workspace-telegram-group-topics "/proj/"))) :closed))
      (run-hook-with-args 'agent-workspace-change-functions ada 'created)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "reopenForumTopic")) "reopened")
      (agent-workspace-telegram-test-wait (lambda () (not (plist-get (cdr (assoc "ada" (agent-workspace-telegram-group-topics "/proj/"))) :closed)))
                           "open")
      (should (equal (agent-workspace-telegram-test-crew-thread "ada") thread))
      (dolist (agent (list ada ken))
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "closeForumTopic")) 3)) "all closed")
      ;; Emacs started again: read from the file.
      (setq agent-workspace-telegram-groups--read nil agent-workspace-telegram-groups--links nil)
      (run-hook-with-args 'agent-workspace-change-functions ken 'created)
      (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "reopenForumTopic")) 2)) "ken's reopened")
      (should (= (length (agent-workspace-telegram-test-crew-topics--made)) 2)))))

(ert-deftest agent-workspace-telegram-crew-topics/gone-in-telegram-made-again ()
  "Its topic deleted in Telegram: a message there refused, sent to General
instead; its next topic a new one. Reopening one gone: a new one."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (push '("sendMessage" . (:ok nil :error_code 400 :description "Bad Request: message thread not found"))
            agent-workspace-telegram-test-bot-replies)
      (agent-workspace-telegram-bot-send "hello" :chat agent-workspace-telegram-test-crew-topics--group :thread thread)
      (agent-workspace-telegram-test-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :text) "hello"))
                                                (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-topics--group)))
                           "sent to General")
      (should-not (plist-get (seq-find (lambda (params) (equal (plist-get params :text) "hello"))
                                       (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-topics--group))
                             :message_thread_id))
      (should-not (agent-workspace-telegram-test-crew-thread "ada"))
      (should-not (equal (cadr (agent-workspace-telegram-test-crew-topics--topic ada)) thread))
      (should (= (length (agent-workspace-telegram-test-crew-topics--made)) 3))
      (let ((ken (agent-workspace-telegram-test-crew-agent "ken")))
        (run-hook-with-args 'agent-workspace-change-functions ken 'forgotten)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "closeForumTopic")) "closed")
        (push '("reopenForumTopic" . (:ok nil :error_code 400 :description "Bad Request: TOPIC_ID_INVALID"))
              agent-workspace-telegram-test-bot-replies)
        (run-hook-with-args 'agent-workspace-change-functions ken 'created)
        (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-crew-topics--made)) 4)) "ken's made again")))))

(ert-deftest agent-workspace-telegram-crew-topics/refused-said-once ()
  "Telegram refusing to make topics: said once, in General and in Emacs;
those waiting get no topic."
  (agent-workspace-telegram-test-crew
    (push (cons "createForumTopic" (lambda (_) '(:ok nil :error_code 400 :description "Bad Request: not enough rights to create a topic")))
          agent-workspace-telegram-test-bot-replies)
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (push (apply #'format format args) said))))
        (agent-workspace-telegram-groups--link "/proj/" agent-workspace-telegram-test-group nil)
        (agent-workspace-telegram-test-wait (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "createForumTopic")) 2)) "both tried")
        (agent-workspace-telegram-test-settle 0.1)
        (should (equal (cadr (agent-workspace-telegram-test-crew-topics--topic (agent-workspace-telegram-test-crew-agent "ada"))) nil)))
      (should (= (seq-count (lambda (text) (string-search "I can't make a topic" text))
                            (mapcar (lambda (params) (plist-get params :text)) (agent-workspace-telegram-test-bot-sent-to agent-workspace-telegram-test-crew-topics--group)))
                 1))
      (should (seq-some (lambda (line) (string-search "no topic for ada" line)) said))
      (should-not (agent-workspace-telegram-group-topics "/proj/")))))

(ert-deftest agent-workspace-telegram-crew-topics/a-crew-not-linked-nothing ()
  (agent-workspace-telegram-test-crew
    (let (got)
      (agent-workspace-telegram-crew-topic (agent-workspace-telegram-test-crew-agent "ada") (lambda (&rest args) (setq got args)))
      (run-hook-with-args 'agent-workspace-change-functions (agent-workspace-telegram-test-crew-agent "ada") 'created)
      (agent-workspace-telegram-test-settle 0.1)
      (should-not got)
      (should-not (agent-workspace-telegram-test-bot-calls-of "createForumTopic")))))

;;; agent-workspace-telegram-crew-topics-tests.el ends here
