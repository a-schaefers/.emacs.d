;;; init-defaults.el --- better-defaults, built-ins, global keys, server -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; technomancy's better-defaults first, then the built-in settings it doesn't
;; cover and my global keys.  Loads before Elpaca so everything after it can
;; override it.

;;; Code:

;; technomancy's better-defaults first, so everything after can override it.
;; It turns on ido unless vertico is already active, and Elpaca only starts
;; vertico after init, so turn ido straight back off: vertico is the UI.
(use-package better-defaults
  :load-path "lib"
  :ensure nil
  :demand t
  :config (ido-mode -1))

;; Built-in settings better-defaults doesn't cover, and my global keys.
(use-package emacs
  :ensure nil
  :preface
  (defun my/edit-init-file ()
    "Open init.el, the module manifest."
    (interactive)
    (find-file (expand-file-name "init.el" user-emacs-directory)))
  (defun my/delete-trailing-whitespace-on-save ()
    "Delete trailing whitespace whenever this buffer is saved.
For `prog-mode-hook'; with `delete-trailing-lines' it also drops blank
lines at the end of the file."
    (add-hook 'before-save-hook #'delete-trailing-whitespace nil t))
  :init
  (setq use-short-answers t                ; y/n, never "yes"/"no"
        ;; packages' native-compile warnings go to the log, not a window
        native-comp-async-report-warnings-errors 'silent
        ;; minibuffer, as the Vertico README recommends
        enable-recursive-minibuffers t
        read-extended-command-predicate #'command-completion-default-include-p
        minibuffer-prompt-properties '(read-only t cursor-intangible t face minibuffer-prompt)
        ;; a file keeps the ending it has: better-defaults would add a
        ;; final newline, and some modes copy the mode- variable
        require-final-newline nil
        mode-require-final-newline nil
        ;; Elpaca builds symlink into ~/repos: open the real file, no asking
        vc-follow-symlinks t
        ;; refuse bad TLS certificates instead of warning and connecting
        gnutls-verify-error t
        gnutls-min-prime-bits 2048
        ;; bigger reads from processes (the commander's stream, MCP, comint)
        read-process-output-max (* 1024 1024)
        ;; ediff (Magit's too) shows the two sides next to each other
        ediff-split-window-function #'split-window-horizontally
        ;; sudo and TRAMP passwords are remembered for the session
        password-cache-expiry nil
        ;; ! in Dired opens the file in its desktop application
        dired-guess-shell-alist-user '(("" "xdg-open &"))
        ;; M-? and C-x p g search with ripgrep, much faster than grep
        xref-search-program 'ripgrep)
  ;; code is saved without trailing whitespace (not text: Markdown's
  ;; two-space line breaks), and a file starting with #! turns executable
  (add-hook 'prog-mode-hook #'my/delete-trailing-whitespace-on-save)
  (add-hook 'after-save-hook #'executable-make-buffer-file-executable-if-script-p)
  ;; in F5's output and in shells, file:line:col is a link into the code
  ;; (RET or a click; M-g n / M-g p from anywhere).  Emacs 32 reads the
  ;; links before color codes could be removed, so compilers get TERM=dumb
  ;; and print none; shells remove theirs first, so they keep color.
  (setq compilation-environment '("TERM=dumb"))
  (add-hook 'shell-mode-hook #'compilation-shell-minor-mode)
  (add-hook 'minibuffer-setup-hook #'cursor-intangible-mode)
  (global-auto-revert-mode 1)              ; show files the AI edits on disk
  (recentf-mode 1)                         ; for my/recentf-vertico (init-completion)
  (delete-selection-mode 1)                ; typing replaces the selection
  (global-goto-address-mode 1)             ; URLs are clickable everywhere
  (electric-pair-mode 1)                   ; close brackets (paredit's own in Lisp)
  ;; $EDITOR is emacsclient (see init-env), so serve it.  The first Emacs
  ;; takes the usual socket; another gets its own, and points emacsclient in
  ;; its own shells at it, so files open in the Emacs you are in.
  (require 'server)
  (when (server-running-p)
    (setq server-name (format "server-%d" (emacs-pid))))
  (server-start)
  (setenv "EMACS_SOCKET_NAME" (expand-file-name server-name server-socket-dir))
  :bind (("C-c i"     . my/edit-init-file)
         ("<f5>"      . compile)
         ;; windows: C-x 1/2/3/0 on one key
         ("C-1"       . delete-other-windows)
         ("C-2"       . split-window-below)
         ("C-3"       . split-window-right)
         ("C-0"       . delete-window)
         ;; resize with Shift + arrows
         ("S-<right>" . enlarge-window-horizontally)
         ("S-<left>"  . shrink-window-horizontally)
         ("S-<down>"  . shrink-window-vertically)
         ("S-<up>"    . enlarge-window-vertically)))

;; M-. M-, M-? in any language without a language server: the first M-.
;; in a project tags its files, and saves keep the tags current.  The tags
;; files go to the temp directory, not into the projects.  Universal Ctags,
;; when installed, does the tagging: it knows more languages than etags.
(use-package etags-regen
  :ensure nil
  :demand t
  :preface
  (defun my/etags-regen-tags-file (root)
    "Return the tags file for the project at ROOT, in the temp directory.
This keeps TAGS files out of the projects and their git status.  A
reboot clears them; the next \\[xref-find-definitions] makes them again."
    (let ((root (file-name-as-directory (expand-file-name root))))
      (expand-file-name (format "emacs-tags-%s" (md5 root))
                        temporary-file-directory)))
  (defun my/universal-ctags-p ()
    "Return t if the ctags on PATH is Universal Ctags."
    (and (executable-find "ctags")
         (string-match-p "Universal Ctags"
                         (shell-command-to-string "ctags --version"))
         t))
  :custom
  (etags-regen-tags-file #'my/etags-regen-tags-file)
  :config
  (when (my/universal-ctags-p)
    (setq etags-regen-program "ctags -e")
    ;; the default list is etags's languages; these are ctags's too
    (setq etags-regen-file-extensions
          (append etags-regen-file-extensions
                  '("js" "jsx" "mjs" "ts" "sh" "bash" "zsh"
                    "kt" "kts" "ex" "exs" "jl" "ml" "mli" "clj" "cljs"))))
  (etags-regen-mode 1))

;; Debuggers, all through GUD, the built-in debugger front end:
;;
;;   M-x gdb          C and C++ (build with -g -O0): source, locals, stack,
;;                    breakpoints and the program's I/O in one layout
;;   M-x my/rust-gdb  Rust (cargo build): rust-gdb, gdb with Rust's pretty
;;                    printers, with the Cargo binary filled in
;;   M-x pdb          Python: python -m pdb FILE.py
;;
;; In the source: C-x C-a C-b break here, C-x C-a C-d delete it (or click
;; the fringe in gdb), C-x C-a C-n next, C-x C-a C-s step, C-x C-a C-f
;; finish, C-x C-a C-r continue, C-x C-a C-p print the expression at point;
;; hover over a variable to see its value.  quit in the debugger's own
;; buffer (*gud-...*) ends it, and gdb puts your windows back.
(use-package gdb-mi
  :ensure nil
  :defer t
  :custom
  (gdb-many-windows t)                     ; the whole layout, not a console
  (gdb-show-main t)                        ; open the source at main
  (gdb-restore-window-configuration-after-quit t)
  ;; symbols and sources for system libraries (libc, ...) from
  ;; DEBUGINFOD_URLS, without asking every session
  (gdb-debuginfod-enable-setting t))

(use-package gud
  :ensure nil
  :defer t
  :commands (my/rust-gdb)
  :preface
  (defvar my/rust-gdb-history nil
    "Command lines given to `my/rust-gdb'.")
  (defun my/cargo-root ()
    "Return the directory of the nearest Cargo.toml, or nil."
    (locate-dominating-file default-directory "Cargo.toml"))
  (defun my/cargo-binary (root)
    "Return the debug binary of the Cargo package at ROOT, or nil.
The path is relative to ROOT; it is where `cargo build' puts it."
    (let* ((default-directory root)
           (meta (ignore-errors
                   (json-parse-string
                    (mapconcat #'identity
                               (process-lines "cargo" "metadata" "--no-deps"
                                              "--format-version" "1")
                               "")
                    :object-type 'alist :array-type 'list)))
           (package (seq-find
                     (lambda (p)
                       (file-equal-p (file-name-directory
                                      (alist-get 'manifest_path p))
                                     root))
                     (alist-get 'packages meta)))
           (bin (seq-find (lambda (target)
                            (member "bin" (alist-get 'kind target)))
                          (alist-get 'targets package))))
      (when bin
        (file-relative-name
         (expand-file-name (concat "debug/" (alist-get 'name bin))
                           (alist-get 'target_directory meta))
         root))))
  (defun my/rust-gdb (command-line)
    "Debug a Rust program with rust-gdb, in gdb's windows.
rust-gdb is gdb with Rust's pretty printers, so a String or a Vec shows
its contents.  It runs from the Cargo package's directory; COMMAND-LINE
defaults to its debug binary (build it with cargo build first)."
    (interactive
     (let* ((root (or (my/cargo-root) default-directory))
            (binary (my/cargo-binary root)))
       (list (read-from-minibuffer
              "Run rust-gdb (like this): "
              (concat "rust-gdb -i=mi " binary)
              nil nil 'my/rust-gdb-history))))
    (let ((default-directory (or (my/cargo-root) default-directory)))
      (gdb command-line)))
  :config
  (gud-tooltip-mode 1))

(provide 'init-defaults)
;;; init-defaults.el ends here
