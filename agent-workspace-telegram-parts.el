;;; agent-workspace-telegram-parts.el --- Every part of Agent workspace Telegram, in order  -*- lexical-binding: t; -*-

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

;; Every part of Agent workspace Telegram, in order: each can use what the ones
;; before it define.  Required as `agent-workspace-telegram-mode' starts, not
;; with Emacs.
;;
;; Found in their own folder first, as Agent workspace's parts: in a long
;; `load-path', finding each one takes longer than loading some of them.

;;; Code:

(let ((load-path (cons (file-name-directory (or load-file-name buffer-file-name))
                       load-path)))
  (require 'agent-workspace-telegram)
  (require 'agent-workspace-telegram-bot-http)
  (require 'agent-workspace-telegram-bot-lock)
  (require 'agent-workspace-telegram-bot)
  (require 'agent-workspace-telegram-crews)
  (require 'agent-workspace-telegram-crew-questions)
  (require 'agent-workspace-telegram-groups)
  (require 'agent-workspace-telegram-crew-link)
  (require 'agent-workspace-telegram-crew-topics)
  (require 'agent-workspace-telegram-crew-talk)
  (require 'agent-workspace-telegram-voice)
  (require 'agent-workspace-telegram-files)
  (require 'agent-workspace-telegram-crew-board)
  (require 'agent-workspace-telegram-crew-cards)
  (require 'agent-workspace-telegram-crew-live)
  (require 'agent-workspace-telegram-crew-listing)
  (require 'agent-workspace-telegram-crew-pause)
  (require 'agent-workspace-telegram-crew-agents)
  (require 'agent-workspace-telegram-crew-monitors)
  (require 'agent-workspace-telegram-crew-room)
  (require 'agent-workspace-telegram-crew-requests)
  (require 'agent-workspace-telegram-crew-coordinator)
  (require 'agent-workspace-telegram-crew-issues)
  (require 'agent-workspace-telegram-crew-pulse)
  (require 'agent-workspace-telegram-crew-commands)
  (require 'agent-workspace-telegram-crew-modes)
  (require 'agent-workspace-telegram-crew-threads)
  (require 'agent-workspace-telegram-commands)
  (require 'agent-workspace-telegram-agent))

(provide 'agent-workspace-telegram-parts)

;;; agent-workspace-telegram-parts.el ends here
