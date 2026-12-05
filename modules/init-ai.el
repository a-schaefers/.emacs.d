;;; init-ai.el --- emacs-os-mcp: the AI drives this Emacs -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; The MCP server that lets Claude Code and OpenCode drive this Emacs.  Future
;; MCP tool configuration goes here too.

;;; Code:

;; Lets Claude Code / OpenCode drive this Emacs over MCP.
;; Set up a client with M-x emacs-os-mcp-claude-code-setup or
;; M-x emacs-os-mcp-opencode-setup.
;;
;; Several Emacsen share one client entry: each registers under a name
;; (automatic, or launch with
;;   emacs --eval '(setq emacs-os-mcp-instance-name "mail")'
;; or M-x emacs-os-mcp-rename-instance), and whichever holds port 8731
;; forwards calls to the others.
(use-package emacs-os-mcp
  ;; :ensure (:host github :repo "emacs-os/emacs-os-mcp")
  :ensure (:repo "~/repos/emacs-os-mcp")
  :defer t
  :hook (elpaca-after-init . emacs-os-mcp-mode))

(provide 'init-ai)
;;; init-ai.el ends here
