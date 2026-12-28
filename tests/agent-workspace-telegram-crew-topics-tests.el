;;; agent-workspace-telegram-crew-topics-tests.el --- Tests for Agent workspace Telegram: crew-topics  -*- lexical-binding: t; -*-

;;; Commentary:

;; agent-workspace-telegram-crew-topics.el, on the stand-in Telegram and crew
;; (the test helper): a topic per agent in its crew's group, made
;; as the group is linked (named by its name and role, its colour's icon)
;; and as an agent joins; given again, not made again; asked twice while
;; made, made once; renamed with a new name or role; closed when it leaves
;; or the crew closes, reopened when it's back, after Emacs restarts too;
;; the bot's own lines for closing and reopening one deleted (one sent as
;; Emacs quit too), a refused deletion not said, the others left; gone in
;; Telegram, made again; refused, said once; a crew not linked, nothing.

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

(ert-deftest agent-workspace-telegram-crew-topics/a-worker-s-keeps-its-name ()
  "A worker's topic: made \"bob · worker\", with an issue or none; taking
and finishing issues calls nothing; a new name renames it."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((bob (agent-workspace-telegram-test-crew-worker "bob"))
          (eve (agent-workspace-telegram-test-crew-worker "eve")))
      (plist-put eve :role "builder")
      (dolist (worker (list bob eve))
        (run-hook-with-args 'agent-workspace-change-functions worker 'created)
        (agent-workspace-telegram-test-wait
         (lambda () (agent-workspace-telegram-test-crew-thread (plist-get worker :name))) "its topic"))
      (should (equal (mapcar #'car (last (agent-workspace-telegram-test-crew-topics--made) 2)) '("bob · worker" "eve · worker")))
      (agent-workspace-telegram-test-settle 0.2)
      (let ((made (length (agent-workspace-telegram-test-crew-topics--made))))
        (agent-workspace-telegram-test-crew-takes bob "builder" "proj-1")
        (agent-workspace-telegram-test-crew-takes bob nil nil)
        (agent-workspace-telegram-test-crew-takes bob "reviewer" "proj-2")
        (agent-workspace-telegram-test-settle 0.3)
        (should (= (length (agent-workspace-telegram-test-crew-topics--made)) made))
        (should (= (length (agent-workspace-telegram-test-bot-calls-of "editForumTopic")) 0)))
      (plist-put bob :name "rob")
      (run-hook-with-args 'agent-workspace-renamed-functions bob "bob")
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-of "editForumTopic")) "renamed")
      (should (equal (mapcar (lambda (params) (plist-get params :name)) (agent-workspace-telegram-test-bot-calls-of "editForumTopic"))
                     '("rob · worker"))))))

(ert-deftest agent-workspace-telegram-crew-topics/a-name-used-again-by-a-worker ()
  "A worker named as an agent that left: its topic, reopened, is renamed a
worker's, once; back again, only reopened."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (setq agent-workspace-telegram-test-crew-agents (remq ada agent-workspace-telegram-test-crew-agents))
      (run-hook-with-args 'agent-workspace-change-functions ada 'forgotten)
      (let ((worker (agent-workspace-telegram-test-crew-worker "ada")))
        (dotimes (i 2)
          (run-hook-with-args 'agent-workspace-change-functions worker 'created)
          (agent-workspace-telegram-test-wait
           (lambda () (= (length (agent-workspace-telegram-test-bot-calls-of "reopenForumTopic")) (1+ i))) "reopened")
          (agent-workspace-telegram-test-settle 0.2)
          (should (equal (mapcar (lambda (params) (list (plist-get params :message_thread_id) (plist-get params :name)))
                                 (agent-workspace-telegram-test-bot-calls-of "editForumTopic"))
                         (list (list thread "ada · worker"))))
          (run-hook-with-args 'agent-workspace-change-functions worker 'closed)
          (agent-workspace-telegram-test-settle 0.1))))))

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

(defun agent-workspace-telegram-test-crew-topics--line (thread kind &rest message)
  "Feed Telegram's line KIND (:forum_topic_closed...) in topic THREAD, by
the bot in the crew's group, or as MESSAGE says (:from, :chat): its id."
  (plist-get (plist-get (agent-workspace-telegram-test-bot-message
                         nil
                         :from (or (plist-get message :from) agent-workspace-telegram-test-bot-me)
                         :chat (or (plist-get message :chat) agent-workspace-telegram-test-group)
                         :thread thread :extra (list kind nil))
                        :message)
             :message_id))

(defun agent-workspace-telegram-test-crew-topics--deleted-p (id)
  "Non-nil if the bot deleted message ID of the crew's group."
  (member (cons agent-workspace-telegram-test-crew-topics--group id) agent-workspace-telegram-test-bot-deleted))

(ert-deftest agent-workspace-telegram-crew-topics/its-closed-and-reopened-lines-deleted ()
  "Telegram's line for the bot closing an agent's topic, and for its
reopening it: deleted. Left: one for a topic you closed, its other lines,
one in a topic no agent's, one in a group not linked."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((ada (agent-workspace-telegram-test-crew-agent "ada"))
          (thread (agent-workspace-telegram-test-crew-thread "ada")))
      (run-hook-with-args 'agent-workspace-change-functions ada 'forgotten)
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-on "closeForumTopic" thread)) "closed")
      (let ((closed (agent-workspace-telegram-test-crew-topics--line thread :forum_topic_closed)))
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-topics--deleted-p closed)) "its closing's line deleted")
        (run-hook-with-args 'agent-workspace-change-functions ada 'created)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-on "reopenForumTopic" thread)) "reopened")
        (let ((reopened (agent-workspace-telegram-test-crew-topics--line thread :forum_topic_reopened)))
          (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-topics--deleted-p reopened))
                               "its reopening's line deleted")
          (agent-workspace-telegram-test-crew-topics--line (agent-workspace-telegram-test-crew-thread "ken") :forum_topic_closed
                                               :from agent-workspace-telegram-test-you)
          (agent-workspace-telegram-test-crew-topics--line thread :forum_topic_edited)
          (agent-workspace-telegram-test-crew-topics--line 1 :forum_topic_closed)
          (agent-workspace-telegram-test-crew-topics--line thread :forum_topic_closed :chat agent-workspace-telegram-test-other-group)
          (agent-workspace-telegram-test-bot-handled)
          (agent-workspace-telegram-test-settle 0.1)
          (should (equal (agent-workspace-telegram-test-bot-calls-of "deleteMessage")
                         (list (list :chat_id agent-workspace-telegram-test-crew-topics--group :message_id closed)
                               (list :chat_id agent-workspace-telegram-test-crew-topics--group :message_id reopened)))))))))

(ert-deftest agent-workspace-telegram-crew-topics/a-line-sent-as-emacs-quit-deleted ()
  "Telegram's line for the bot closing an agent's topic as Emacs quit,
among the first updates the bot gets as Emacs starts again (the crew
not open yet): deleted."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada")))
      (dolist (agent agent-workspace-telegram-test-crew-agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-bot-calls-on "closeForumTopic" thread)) "closed")
      ;; Emacs quit, then started again: the links read from their file,
      ;; the crew not open yet.
      (agent-workspace-telegram-bot-stop)
      (setq agent-workspace-telegram-test-bot--polling nil
            agent-workspace-telegram-test-crew-agents nil
            agent-workspace-telegram-groups--read nil
            agent-workspace-telegram-groups--links nil)
      (let ((closed (agent-workspace-telegram-test-crew-topics--line thread :forum_topic_closed)))
        (agent-workspace-telegram-bot-start)
        (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-topics--deleted-p closed)) "deleted")))))

(ert-deftest agent-workspace-telegram-crew-topics/a-line-not-deleted-not-said ()
  "Telegram refusing to delete the bot's line (it can't delete messages
there, or the line is over 48 hours old): nothing said in Emacs; the next
one deleted all the same."
  (agent-workspace-telegram-test-crew
    (agent-workspace-telegram-test-crew-link)
    (let ((thread (agent-workspace-telegram-test-crew-thread "ada"))
          said)
      (push '("deleteMessage" . (:ok nil :error_code 400 :description "Bad Request: message can't be deleted"))
            agent-workspace-telegram-test-bot-replies)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (agent-workspace-telegram-test-crew-topics--line thread :forum_topic_closed)
        (let ((reopened (agent-workspace-telegram-test-crew-topics--line thread :forum_topic_reopened)))
          (agent-workspace-telegram-test-wait (lambda () (agent-workspace-telegram-test-crew-topics--deleted-p reopened)) "the next deleted")
          (agent-workspace-telegram-test-settle 0.1)))
      (should (= (length (agent-workspace-telegram-test-bot-calls-of "deleteMessage")) 2))
      (should-not said))))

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
