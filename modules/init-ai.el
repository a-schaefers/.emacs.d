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

;; The emacs-os commander: the startup buffer, a comint REPL whose other
;; end is the Workbench orchestrator, running in ~/repos/emacs-os-commander
;; (the package's own repo; its CLAUDE.md tells the orchestrator how to
;; answer).  Built for Workbench: https://github.com/a-schaefers/workbench
;;
;;   F12      show or hide it from anywhere (selects it if in another window)
;;   `        drop it down from the top of the frame, Quake-style, and back
;;            up (C-u ` types a real backtick)
;;            a reply peeks in the same way without the focus; ` goes in
;;   RET      send the line            M-p / M-n  history
;;   C-c C-c  interrupt it (Escape too, while it thinks)
;;   C-c C-a  answer its question or permission prompt (/answer)
;;   /help    its own commands
;;   /start   launch the orchestrator in tmux; the header line ends with
;;            the parachute: tmux attach -t emacs-os-commander
;;   /model /effort /mode    what it runs with (alone: pick with completion)
;;   /usage /compact [TEXT]  context and rate limits; compact, keeping TEXT
;;   /new [TEXT] /resume     another conversation here; switch between them
;;   /away /back             its questions go to the phone, or come back
;;   /save [FILE]            the conversation as text or Org
;;   M-x emacs-os-commander-send-region, -send-buffer, -send-file  from any
;;            buffer; hidden, the mode line counts unseen replies
;;
;; Token: "machine localhost port 8090 login emacs-os-commander password
;; ..." in ~/.authinfo (wb server token add emacs-os-commander --repo
;; ~/repos/emacs-os-commander).  /answer, /new, /resume, /away, /back and
;; bypass mode also need a delegate token, which only the owner can make:
;; wb server token add emacs-os-commander-as-user --as-user, saved as login
;; emacs-os-commander-as-user; and wb server answers on for /answer.
(use-package emacs-os-commander
  ;; :ensure (:host github :repo "emacs-os/emacs-os-commander")
  :ensure (:repo "~/repos/emacs-os-commander")
  :commands (emacs-os-commander emacs-os-commander-buffer
             emacs-os-commander-start-orchestrator
             emacs-os-commander-drop-down)
  :preface
  (defun my/commander-drop-down-or-backtick (arg)
    "Drop the emacs-os commander down, or with ARG insert a backtick.
Bare backtick is the Quake key: it runs `emacs-os-commander-drop-down'.
With a prefix argument it types a real backtick instead."
    (interactive "P")
    (if arg
        (insert "`")
      (emacs-os-commander-drop-down)))
  :bind (("<f12>" . emacs-os-commander-toggle)
         ("`" . my/commander-drop-down-or-backtick))
  :custom
  ;; A reply slides the drop-down in without taking the focus; no
  ;; desktop notifications (emacs-os-commander-notify stays mode-line).
  (emacs-os-commander-drop-down-on-reply t)
  :init
  (setq initial-buffer-choice #'emacs-os-commander-buffer))

(provide 'init-ai)
;;; init-ai.el ends here
