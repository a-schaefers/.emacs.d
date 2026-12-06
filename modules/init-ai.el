;;; init-ai.el --- emacs-os-mcp: the AI drives this Emacs -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; The AI in this Emacs: the MCP server that lets Claude Code and
;; OpenCode drive it (future MCP tool configuration goes here too), the
;; emacs-os commander, and minuet's code completion at point.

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

;; Minuet: AI code completion at point, on demand.  The one IDE-ish
;; package here, on purpose: for writing real code in a pinch (in front
;; of a coworker, say), it is one key and loads only when pressed, with
;; no language server and nothing running in the background.
;;
;;   M-/        complete at point with the current backend
;;   C-u M-/    switch backend: DeepInfra (remote) -> Ollama (local) ->
;;              hippie-expand (offline); remembered between sessions
;;   While a suggestion shows:
;;   TAB        accept it              M-a  accept a line
;;   M-w        accept a word          M-e  dismiss
;;   M-n / M-p  next / previous suggestion
;;
;; Key: "machine api.deepinfra.com login apikey password ..." in
;; ~/.authinfo.  Ollama needs `ollama serve' with mimo-v2.6:9b-q8_0.
(use-package minuet
  :ensure t
  ;; :bind autoloads `my/minuet-complete' from minuet, so the first M-/
  ;; loads minuet and the :config below defines it.
  :bind (("M-/" . my/minuet-complete)
         :map minuet-active-mode-map
         ("TAB" . minuet-accept-suggestion)
         ("M-a" . minuet-accept-suggestion-line)
         ("M-w" . minuet-accept-suggestion-word)
         ("M-e" . minuet-dismiss-suggestion)
         ("M-n" . minuet-next-suggestion)
         ("M-p" . minuet-previous-suggestion))
  :config
  (setq minuet-provider 'openai-compatible
        minuet-n-completions 1
        minuet-context-window 8192)

  (defvar my/minuet-backends '(deepinfra ollama hippie)
    "Completion backends, in the order `my/minuet-complete' cycles them.")

  (defvar my/minuet-backend-file (locate-user-emacs-file "minuet-backend")
    "File that remembers the completion backend between sessions.")

  (defvar my/minuet-backend
    (let ((saved (ignore-errors
                   (with-temp-buffer
                     (insert-file-contents my/minuet-backend-file)
                     (intern (string-trim (buffer-string)))))))
      (if (memq saved my/minuet-backends) saved 'deepinfra))
    "The completion backend in use, one of `my/minuet-backends'.")

  (defun my/minuet-backend-name (backend)
    "Return a readable name for BACKEND."
    (pcase backend
      ('deepinfra "DeepSeek V4.1 Flash (remote)")
      ('ollama "MiMo V2.6 9B Q8 (local)")
      ('hippie "Hippie Expand (native)")))

  (defun my/minuet-deepinfra-key ()
    "Return the DeepInfra API key from auth-source (~/.authinfo)."
    (auth-source-pick-first-password :host "api.deepinfra.com"))

  (defun my/minuet-use (name end-point api-key model timeout optional)
    "Point minuet's OpenAI-compatible provider at NAME.
END-POINT is its chat completions URL, API-KEY a function returning the
key, MODEL the model, TIMEOUT seconds per request and OPTIONAL the
extra request parameters."
    (setq minuet-request-timeout timeout)
    (setf (plist-get minuet-openai-compatible-options :name) name
          (plist-get minuet-openai-compatible-options :end-point) end-point
          (plist-get minuet-openai-compatible-options :api-key) api-key
          (plist-get minuet-openai-compatible-options :model) model
          (plist-get minuet-openai-compatible-options :optional) optional))

  (defun my/minuet-configure-backend ()
    "Point minuet at `my/minuet-backend'; hippie-expand needs nothing."
    (pcase my/minuet-backend
      ;; Fast and cheap: no reasoning, short and nearly deterministic.
      ('deepinfra
       (my/minuet-use "DeepInfra"
                      "https://api.deepinfra.com/v1/openai/chat/completions"
                      #'my/minuet-deepinfra-key
                      "deepseek-ai/DeepSeek-V4.1-Flash-1017"
                      15
                      '(:reasoning_effort "none" :max_tokens 256
                        :temperature 0.1)))
      ;; Local, so slower to answer; Ollama ignores the key.
      ('ollama
       (my/minuet-use "Ollama"
                      "http://localhost:11434/v1/chat/completions"
                      (lambda () "ollama")
                      "mimo-v2.6:9b-q8_0"
                      60
                      '(:max_tokens 128 :temperature 0.1)))))

  (defun my/minuet-next-backend ()
    "Switch to the next backend in `my/minuet-backends' and remember it."
    (setq my/minuet-backend
          (or (cadr (memq my/minuet-backend my/minuet-backends))
              (car my/minuet-backends)))
    (my/minuet-configure-backend)
    (with-temp-file my/minuet-backend-file
      (insert (symbol-name my/minuet-backend)))
    (message "Completion: %s" (my/minuet-backend-name my/minuet-backend)))

  (defun my/minuet-complete (arg)
    "Complete at point with the current backend.
With prefix argument ARG, switch to the next backend instead."
    (interactive "P")
    (cond (arg (my/minuet-next-backend))
          ((eq my/minuet-backend 'hippie)
           ;; Pose as `hippie-expand', so pressing M-/ again cycles its
           ;; expansions like a plain M-/ would.
           (setq this-command 'hippie-expand)
           (hippie-expand nil))
          (t (minuet-show-suggestion))))

  (my/minuet-configure-backend))

(provide 'init-ai)
;;; init-ai.el ends here
