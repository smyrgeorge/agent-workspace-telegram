;;; agent-workspace-telegram.el --- A crew of coding agents in a Telegram group  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Yorgos S.

;; Author: Yorgos S.  <https://github.com/smyrgeorge>
;; Assisted-by: Claude:claude-opus-5-5
;; URL: https://github.com/smyrgeorge/agent-workspace-telegram
;; Version: 0.1.0
;; Package-Requires: ((emacs "29.1") (agent-workspace "0.1.0"))
;; Keywords: tools, convenience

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

;; An Agent workspace crew in a Telegram group: a bot of yours, run by
;; Emacs, through which the crew's agents reach you on your phone, each in
;; a topic of its own, and you talk to them, answer their raised hands and
;; follow the crew's work.  Built on Agent workspace's public interface
;; (github.com/smyrgeorge/agent-workspace).
;;
;; The package is at its start: this file is its entry point, and its
;; parts come next.

;;; Code:

(require 'agent-workspace)

(provide 'agent-workspace-telegram)

;;; agent-workspace-telegram.el ends here
