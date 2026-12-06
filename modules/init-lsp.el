;;; init-lsp.el --- language servers and linters when installed, the same keys without -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; A language server and a linter are used when they are on the machine,
;; and never needed.  Open a file: if its language's server is on PATH
;; and the file is in `trusted-content' (set in ~/.personal.el), Eglot
;; starts (lib/eglot-autostart.el), and the keys below ask it, with
;; completion as you type (corfu) and its documentation in a box above
;; the code as you type (eldoc-box), not in the echo area.  If none is,
;; the same keys fall back to what works anywhere: tags, ripgrep, the
;; language's own manual, query-replace and the indentation rules.
;; Diagnostics come from the server, or from a linter on PATH, and show on
;; their line as you type (sideline): shellcheck and ruff or pyflakes
;; anywhere; rubocop, luacheck and clippy, which run project code, only
;; in `trusted-content'.  A server waits for it too: rust-analyzer runs a
;; crate's build scripts, and others load what a project brings.  In a
;; checkout that is not yours to trust, C-c l l asks, then starts one.
;;
;; The keys, SLIME's where SLIME has one:
;;
;;   M-. M-, M-?  definition, back, references (the server, else tags and
;;                ripgrep); M-_ references too, SLIME's key
;;   C-c C-d d    documentation for the symbol at point (the server, else
;;                the manual); C-c C-d m the language's own manual
;;   C-c C-w c    who calls this    C-c C-w w  what this calls
;;   C-c C-w i    implementations   C-c C-w t  type hierarchy
;;   M-n / M-p    next / previous diagnostic; C-c ! all of them (C-u:
;;                the project's)
;;   C-c l r      rename            C-c l f    format (region or buffer)
;;   C-c l a      code actions      C-c l o    organize imports
;;   C-c l t      type definition   C-c l l    which server, or start one
;;                                             (asks first, outside
;;                                             `trusted-content')
;;   C-c l q      stop the server   C-c l s    restart it
;;   TAB          with a server: indent, or complete when indented;
;;                C-M-i completes anywhere, M-/ asks the AI (init-ai)

;;; Code:

;; Which servers are looked for, per mode: `eglot-autostart-servers';
;; M-x eglot-autostart-list shows what this machine has.
(use-package eglot-autostart
  :ensure nil
  :load-path "lib"
  :demand t
  :config
  ;; rust-analyzer checks with clippy where it is installed, as cargo
  ;; clippy would.
  (when (executable-find "cargo-clippy")
    (push '((rust-ts-mode rust-mode)
            ("rust-analyzer" :initializationOptions (:check (:command "clippy"))))
          eglot-autostart-servers))
  (eglot-autostart-mode 1))

(use-package eglot
  :ensure nil
  :defer t
  :preface
  (defun my/lsp-p ()
    "Return t if a language server manages this buffer."
    (and (fboundp 'eglot-managed-p) (eglot-managed-p) t))
  (defun my/lsp-capable-p (capability)
    "Return t if this buffer's language server has CAPABILITY."
    (and (my/lsp-p) (eglot-server-capable capability) t))
  ;; With a server: its help in the buffer, as you type; the echo area
  ;; is left alone.  When it stops, the buffer is as it was.
  (defun my/lsp-buffer-setup ()
    "Turn on completion and docs at point while a server manages this buffer.
For `eglot-managed-mode-hook', which runs when it starts and stops."
    (if (eglot-managed-p)
        (progn
          (setq-local tab-always-indent 'complete
                      eldoc-idle-delay 0
                      eldoc-display-functions (list #'eldoc-display-in-buffer))
          (when (fboundp 'corfu-mode) (corfu-mode 1))
          (when (fboundp 'eldoc-box-hover-at-point-mode)
            (eldoc-box-hover-at-point-mode 1)))
      (when (bound-and-true-p corfu-mode) (corfu-mode -1))
      (when (bound-and-true-p eldoc-box-hover-at-point-mode)
        (eldoc-box-hover-at-point-mode -1))
      (dolist (variable '(tab-always-indent eldoc-idle-delay
                                            eldoc-display-functions))
        (kill-local-variable variable))))
  :custom
  (eglot-ignored-server-capabilities '(:inlayHintProvider))
  (eglot-autoshutdown t)                ; when its last buffer is killed
  :hook (eglot-managed-mode . my/lsp-buffer-setup)
  :config
  (my/code-keys-set eglot-mode-map))

;; The keys, in every programming buffer (prog-mode-map) and in every
;; buffer a server manages (HTML and YAML are not programming modes).
;; A major mode's own binding of the same key wins: Emacs Lisp keeps its
;; C-c C-d d, and SLIME its own keys.
(use-package prog-mode
  :ensure nil
  :preface
  (defun my/manual-command ()
    "Return the command on \\`C-c C-d m' here, the language's manual, or nil."
    (let ((command (key-binding (kbd "C-c C-d m"))))
      (and (commandp command) command)))
  (defun my/doc-at-point ()
    "Show the documentation for the symbol at point, in another window.
From the language server when one runs, else from the language's own
manual (\\`C-c C-d m': man, pydoc, rustdoc...)."
    (interactive)
    (cond ((my/lsp-p) (eldoc-print-current-symbol-info t))
          ((my/manual-command) (call-interactively (my/manual-command)))
          (t (user-error "No documentation for %s: no language server, no manual"
                         major-mode))))
  (defun my/symbol-at-point ()
    "Return the name of the symbol at point, or signal an error."
    (or (thing-at-point 'symbol t) (user-error "No symbol at point")))
  (defun my/rename-symbol ()
    "Rename the symbol at point everywhere it is used.
Through the language server, which knows scopes and types; without
one, a query-replace of the whole word in every file of the project
(this buffer outside one), each occurrence confirmed."
    (interactive)
    (if (my/lsp-capable-p :renameProvider)
        (call-interactively #'eglot-rename)
      (let* ((name (my/symbol-at-point))
             (regexp (format "\\_<%s\\_>" (regexp-quote name)))
             (new (read-string (format "Rename %s to (no server: query-replace): "
                                       name)
                               name)))
        (if (project-current)
            (project-query-replace-regexp regexp new)
          (save-excursion
            (goto-char (point-min))
            (query-replace-regexp regexp new))))))
  (defun my/format-dwim ()
    "Format the region, or the buffer.
With the language server's formatter when it has one (clang-format,
rustfmt, ...); without, indent with the indentation rules."
    (interactive)
    (cond ((and (use-region-p)
                (my/lsp-capable-p :documentRangeFormattingProvider))
           (eglot-format (region-beginning) (region-end)))
          ;; The buffer, asked for as a whole: a formatter that takes no
          ;; range still formats the document.
          ((and (not (use-region-p))
                (my/lsp-capable-p :documentFormattingProvider))
           (eglot-format-buffer))
          (t
           (if (use-region-p)
               (indent-region (region-beginning) (region-end))
             (indent-region (point-min) (point-max)))
           (message "Indented (no language server formatter)"))))
  (defun my/lsp-only (feature)
    "Signal that FEATURE needs a language server, and how to see why."
    (user-error "%s needs a language server, and none runs for %s (C-c l l)"
                feature major-mode))
  (defun my/code-actions ()
    "Offer the language server's code actions at point or in the region."
    (interactive)
    (if (my/lsp-capable-p :codeActionProvider)
        (call-interactively #'eglot-code-actions)
      (my/lsp-only "Code actions")))
  (defun my/organize-imports ()
    "Sort and prune the imports, as the language server does."
    (interactive)
    (if (my/lsp-capable-p :codeActionProvider)
        (call-interactively #'eglot-code-action-organize-imports)
      (my/lsp-only "Organizing imports")))
  (defun my/find-type-definition ()
    "Jump to the definition of the type of the symbol at point.
Without a language server, to the symbol's own definition."
    (interactive)
    (if (my/lsp-capable-p :typeDefinitionProvider)
        (call-interactively #'eglot-find-typeDefinition)
      (call-interactively #'xref-find-definitions)))
  (defun my/find-implementations ()
    "List the implementations of the interface or method at point.
Without a language server, every use of the name."
    (interactive)
    (if (my/lsp-capable-p :implementationProvider)
        (call-interactively #'eglot-find-implementation)
      (call-interactively #'xref-find-references)))
  (defun my/who-calls ()
    "Show what calls the function at point: the server's call hierarchy.
Without a language server, every use of the name (ripgrep or tags)."
    (interactive)
    (if (my/lsp-capable-p :callHierarchyProvider)
        (eglot-show-call-hierarchy 'incoming)
      (call-interactively #'xref-find-references)))
  (defun my/calls-who ()
    "Show what the function at point calls: the server's call hierarchy."
    (interactive)
    (if (my/lsp-capable-p :callHierarchyProvider)
        (eglot-show-call-hierarchy 'base)    ; base: outgoing
      (my/lsp-only "What a function calls")))
  (defun my/type-hierarchy ()
    "Show the supertypes and subtypes of the type at point."
    (interactive)
    (if (my/lsp-capable-p :typeHierarchyProvider)
        (call-interactively #'eglot-show-type-hierarchy)
      (my/lsp-only "The type hierarchy")))
  (defun my/lsp-status ()
    "Say which language server runs here; start one if it should.
Outside `trusted-content', where none starts by itself, ask first.
When none is found, say which programs this mode looks for."
    (interactive)
    (cond
     ((my/lsp-p)
      (let ((server (eglot-current-server)))
        (message "Language server: %s"
                 (or (ignore-errors
                       (mapconcat #'identity
                                  (process-command (jsonrpc--process server))
                                  " "))
                     (jsonrpc-name server)))))
     ((eglot-autostart-server)
      (let ((server (eglot-autostart-server)))
        ;; Outside `trusted-content' no server starts by itself; here
        ;; the answer is the decision to trust this one.
        (when (or (eglot-autostart-trusted-p)
                  (y-or-n-p
                   (format "%s is not in trusted-content; start %s on it? "
                           (abbreviate-file-name default-directory)
                           (eglot-autostart--program server))))
          (eglot-autostart--register major-mode server)
          (call-interactively #'eglot))))
     (t
      (let ((entry (eglot-autostart--entry major-mode)))
        (message "No language server for %s here%s; the tags, manual and \
indentation keys work without one"
                 major-mode
                 (if entry
                     (format " (looks for %s)"
                             (mapconcat #'eglot-autostart--program
                                        (cdr entry) ", "))
                   ""))))))
  (defun my/lsp-shutdown ()
    "Stop this buffer's language server."
    (interactive)
    (if (my/lsp-p) (call-interactively #'eglot-shutdown) (my/lsp-only "Stopping")))
  (defun my/lsp-reconnect ()
    "Restart this buffer's language server."
    (interactive)
    (if (my/lsp-p) (call-interactively #'eglot-reconnect) (my/lsp-only "Restarting")))
  (defvar my/code-keys
    '(("C-c C-d d"   . my/doc-at-point)
      ("C-c C-d C-d" . my/doc-at-point)
      ("M-_"         . xref-find-references)
      ("C-c C-w c"   . my/who-calls)
      ("C-c C-w w"   . my/calls-who)
      ("C-c C-w i"   . my/find-implementations)
      ("C-c C-w t"   . my/type-hierarchy)
      ("C-c l r"     . my/rename-symbol)
      ("C-c l f"     . my/format-dwim)
      ("C-c l a"     . my/code-actions)
      ("C-c l o"     . my/organize-imports)
      ("C-c l t"     . my/find-type-definition)
      ("C-c l l"     . my/lsp-status)
      ("C-c l q"     . my/lsp-shutdown)
      ("C-c l s"     . my/lsp-reconnect))
    "The code keys: (KEY . COMMAND), the same with or without a server.")
  (defun my/code-keys-set (map)
    "Bind `my/code-keys' in keymap MAP."
    (pcase-dolist (`(,key . ,command) my/code-keys)
      (keymap-set map key command)))
  :config
  (my/code-keys-set prog-mode-map))

;; Diagnostics, from the server, or else from a linter on PATH through
;; the backend Emacs ships for the language (Rust: flymake-clippy, for
;; a Cargo project).  Off where there is neither: no noise, no errors.
(use-package flymake
  :ensure nil
  :defer t
  :preface
  (defvar my/linters
    '((sh-base-mode "shellcheck")
      (python-base-mode "ruff" "pyflakes")
      (ruby-base-mode "rubocop" "ruby")
      (lua-ts-mode "luacheck")
      (rust-ts-mode "cargo-clippy" "clippy-driver"))
    "Linters per major mode: (MODE PROGRAMS...), the first on PATH used.
Only for a mode Emacs, or a package here, has a Flymake backend for.")
  (defun my/linter ()
    "Return the linter program on PATH for this buffer's mode, or nil."
    (let ((entry (seq-find (lambda (entry)
                             (derived-mode-p (car entry)))
                           my/linters)))
      (seq-find #'executable-find (cdr entry))))
  (defun my/sh-shell-from-shebang ()
    "Return the shell this buffer's #! line names, as a `sh-shell' symbol.
Return nil if the buffer has no #! line."
    (save-excursion
      (goto-char (point-min))
      (when (looking-at auto-mode-interpreter-regexp)
        (sh-canonicalize-shell (match-string 2)))))
  (defun my/linter-setup (linter)
    "Point this buffer's Flymake backend at LINTER, a program name."
    (pcase linter
      ;; `bash-ts-mode' says bash whatever the #! line says, and the
      ;; backend passes that to shellcheck; bash-language-server lets
      ;; shellcheck read the #! line, so #!/bin/sh is checked as POSIX sh.
      ("shellcheck" (when-let* ((shell (my/sh-shell-from-shebang)))
                      (setq-local sh-shell shell)))
      ("ruff" (setq-local python-flymake-command
                          '("ruff" "check" "--quiet" "--output-format=concise"
                            "--stdin-filename=stdin" "-")))
      ("pyflakes" (setq-local python-flymake-command '("pyflakes")))
      ("cargo-clippy"
       (if (and (locate-dominating-file default-directory "Cargo.toml")
                (require 'flymake-clippy nil t))
           (progn
             (remove-hook 'flymake-diagnostic-functions #'rust-ts-flymake t)
             (flymake-clippy-setup))
         (setq linter nil))))
    linter)
  (defun my/flymake-maybe ()
    "Turn on Flymake in this file if a linter for its language is on PATH.
For `prog-mode-hook'.  Not where a language server is about to start:
it turns Flymake on itself, with its own diagnostics (bash-language-server
runs shellcheck, rust-analyzer clippy).  Outside `trusted-content' none
does, so the linter it is."
    (when-let* (((and buffer-file-name (not (file-remote-p buffer-file-name))))
                ((not (and (bound-and-true-p eglot-autostart-mode)
                           (eglot-autostart-server-here))))
                (linter (my/linter))
                ((my/linter-setup linter)))
      (flymake-mode 1)))
  (defun my/flymake-show-diagnostics (&optional project)
    "List this buffer's diagnostics; with PROJECT (\\[universal-argument]), the project's."
    (interactive "P")
    (if project
        (flymake-show-project-diagnostics)
      (flymake-show-buffer-diagnostics)))
  :config
  ;; Flymake runs a backend only in `trusted-content', since a checker
  ;; may run the code it checks.  These two only read it (shellcheck;
  ;; ruff or pyflakes, as `my/linter-setup' sets), so they run anywhere.
  ;; The rest wait for `trusted-content' in ~/.personal.el: rubocop and
  ;; luacheck load project config that is code, clippy builds the crate,
  ;; the Emacs Lisp checkers expand its macros.
  (dolist (backend '(sh-shellcheck-flymake python-flymake))
    (put backend 'flymake-always-safe t))
  :hook (prog-mode . my/flymake-maybe)
  :bind (:map flymake-mode-map
         ("M-n"   . flymake-goto-next-error)
         ("M-p"   . flymake-goto-prev-error)
         ("C-c !" . my/flymake-show-diagnostics)))

(use-package flymake-clippy
  :ensure t
  :defer t)

;; Each diagnostic on its line, at the right, as you type: where you
;; look, not in the echo area.
(use-package sideline
  :ensure t
  :defer t
  :preface
  (defun my/sideline-follow-flymake ()
    "Show diagnostics on their lines while Flymake runs in this buffer.
For `flymake-mode-hook'."
    (when (fboundp 'sideline-mode)
      (sideline-mode (if flymake-mode 1 -1))))
  :custom
  (sideline-backends-right '(sideline-flymake))
  :hook (flymake-mode . my/sideline-follow-flymake))

(use-package sideline-flymake
  :ensure t
  :defer t
  :custom
  (sideline-flymake-display-mode 'line)
  (sideline-flymake-max-lines 1))

;; Completion as you type, from the server; only where one runs (see
;; `my/lsp-buffer-setup').  Elsewhere: C-M-i, and M-/ (init-ai).
(use-package corfu
  :ensure t
  :defer t
  :custom
  (corfu-auto t)
  ;; Not 0, which corfu warns sends every key to the server; a . (a
  ;; member, a method) pops it up at once.
  (corfu-auto-delay 0.1)
  (corfu-auto-trigger ".")
  (corfu-auto-prefix 3)
  (corfu-quit-no-match 'separator)
  (corfu-quit-at-boundary 'separator))

;; The server's documentation in a box above the code as you type (a
;; plain move hides it; C-c C-d d shows it then); only where one runs.
(use-package eldoc-box
  :ensure t
  :defer t
  :custom
  (eldoc-box-hover-display-frame-above-point t)
  ;; How soon the box goes when point leaves its symbol.  Never 0: the
  ;; cleanup timer re-arms itself with this interval, and at 0 it never
  ;; rests (a core busy, and MCP starved of its timers).
  (eldoc-box-cleanup-interval 0.25)
  (eldoc-box-only-multi-line nil)
  (eldoc-box-max-pixel-width 640)
  (eldoc-box-max-pixel-height 480)
  (eldoc-box-fringe-use-same-bg t))

(provide 'init-lsp)
;;; init-lsp.el ends here
