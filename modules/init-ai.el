;;; init-ai.el --- emacs-os-mcp: the AI drives this Emacs -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; The MCP server that lets Claude Code and OpenCode drive this Emacs.  Future
;; MCP tool configuration goes here too.

;;; Code:

;; Lets Claude Code / OpenCode drive this Emacs over MCP.
;; Set up a client with M-x emacs-os-mcp-claude-code-setup or
;; M-x emacs-os-mcp-opencode-setup.
(use-package emacs-os-mcp
  ;; :ensure (:host github :repo "emacs-os/emacs-os-mcp")
  ;; :ensure (:repo "~/repos/emacs-os-mcp")
  ;; Trying the SLIME tools: the slime-tools branch's worktree.
  :ensure (:repo "~/repos/emacs-os-mcp-slime")
  :defer t
  :hook (elpaca-after-init . emacs-os-mcp-mode))

(provide 'init-ai)
;;; init-ai.el ends here
