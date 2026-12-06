;;; init-code.el --- code in any language: compile, tags, debuggers -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Working on code without a language server: F5 compiles or runs with
;; links from the errors into the code, tags jump to definitions, GUD
;; drives gdb, rust-gdb and pdb, and code is saved clean.  README.md's
;; NAVIGATING CODE section is the user's guide.

;;; Code:

;; F5 compiles or runs: edit the command on the fly (make, cargo run,
;; ./bench.sh); g in *compilation* runs it again, C-u F5 interactively.
;; In its output and in shells, file:line:col is a link into the code
;; (RET or a click; M-g n / M-g p from anywhere).  Emacs 32 reads the
;; links before color codes could be removed, so compilers get TERM=dumb
;; and print none; shells remove theirs first, so they keep color.
(use-package compile
  :ensure nil
  :defer t
  :init
  (setq compilation-environment '("TERM=dumb"))
  (add-hook 'shell-mode-hook #'compilation-shell-minor-mode)
  :bind ("<f5>" . compile))

;; Code is saved without trailing whitespace (not text: Markdown's
;; two-space line breaks), and a file starting with #! turns executable.
(use-package prog-mode
  :ensure nil
  :preface
  (defun my/delete-trailing-whitespace-on-save ()
    "Delete trailing whitespace whenever this buffer is saved.
For `prog-mode-hook'; with `delete-trailing-lines' it also drops blank
lines at the end of the file."
    (add-hook 'before-save-hook #'delete-trailing-whitespace nil t))
  :hook (prog-mode . my/delete-trailing-whitespace-on-save))

(use-package executable
  :ensure nil
  :hook (after-save . executable-make-buffer-file-executable-if-script-p))

;; M-? and C-x p g search with ripgrep, much faster than grep.
(use-package xref
  :ensure nil
  :defer t
  :custom
  (xref-search-program 'ripgrep))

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

(provide 'init-code)
;;; init-code.el ends here
