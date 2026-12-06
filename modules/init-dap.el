;;; init-dap.el --- debug adapters when installed, GUD without -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; F7 debugs this buffer's program.  If a debug adapter for its language
;; is on the machine, the session is dape's (the Debug Adapter
;; Protocol): breakpoints, stepping, locals, watches, the stack and a
;; REPL in side windows, and each variable's value inline as you step.
;; If none is, F7 is GUD as before (init-code): gdb, rust-gdb or pdb.
;; C-u F7 is GUD always.
;;
;; The adapters looked for, in order (`my/dape-adapters'):
;;
;;   C, C++   gdb 14 or newer (gdb --interpreter=dap), lldb-dap
;;   Rust     rust-gdb (gdb with Rust's pretty printers), lldb-dap
;;   Python   debugpy: F7 offers to fetch it (pip, into its own venv in
;;            `dape-adapter-dir') when no Python here has it
;;
;; F7 fills in the command line and lets you edit it, as F5 does: the
;; adapter, the program, how to build it first (make, cc, cargo build),
;; and to stop at main when no breakpoint is set.  RET runs it, and the
;; next F7 in the project offers it again.
;;
;; Keys, under GUD's prefix: dape's are C-x C-a and a letter, GUD's
;; C-x C-a and a control letter, so both work.  repeat-mode: after
;; C-x C-a n, n steps again, s steps in, c continues.
;;
;;   C-x C-a d  debug (as F7)        C-x C-a b  breakpoint here
;;   C-x C-a n  next line            C-x C-a s  step in
;;   C-x C-a o  step out             C-x C-a c  continue
;;   C-x C-a u  run to point         C-x C-a r  restart
;;   C-x C-a x  evaluate             C-x C-a w  watch the expression
;;   C-x C-a e  conditional break    C-x C-a l  log point
;;   C-x C-a <  up the stack         C-x C-a >  down
;;   C-x C-a i  the info windows     C-x C-a R  the REPL
;;   C-x C-a B  remove breakpoints   C-x C-a q  quit

;;; Code:

;; Repeatable command groups: dape's stepping keys, and Emacs's own
;; (C-x o o, C-x u u).
(use-package repeat
  :ensure nil
  :defer 1
  :config
  (repeat-mode 1))

(use-package dape
  :ensure t
  :defer 1
  :preface
  (defvar dape-configs)
  (defvar dape-command)
  (defvar dape-history)
  (defvar dape-key-prefix)
  (defvar dape-global-map)
  (defvar dape-adapter-dir)
  (defvar dape--breakpoints)
  (defvar gud-global-map)
  (defvar my/dape-adapters
    '(((c-mode c-ts-mode c++-mode c++-ts-mode) gdb lldb-dap)
      ((rust-mode rust-ts-mode) rust-gdb lldb-dap)
      ((python-mode python-ts-mode) debugpy))
    "Debug adapters per language: (MODES CONFIGS...), the first usable used.
CONFIGS are names in `dape-configs'; one is usable when its adapter is
installed (its `ensure' passes).")
  (defvar my/dape-commands nil
    "The last F7 command line per project: an alist (ROOT . STRING).")
  (defvar my/debug-prefix-map nil
    "The keymap on C-x C-a: dape's keys, then GUD's.")
  (defvar my/dape-fetch-declined-flag nil
    "Non-nil means F7 does not offer to fetch debugpy again this session.")

;;;; Which adapter

  (defun my/dape-language ()
    "Return this buffer's entry in `my/dape-adapters', or nil."
    (seq-find (lambda (entry) (apply #'derived-mode-p (car entry)))
              my/dape-adapters))
  (defun my/dape-adapter ()
    "Return the dape config to debug this buffer with, or nil if none is usable."
    (require 'dape)
    (seq-find (lambda (name)
                (when-let* ((config (alist-get name dape-configs)))
                  (dape--config-ensure config)))
              (cdr (my/dape-language))))

;;;; Python: debugpy, fetched if need be

  (defun my/dape-debugpy-directory ()
    "Return the directory of the debugpy that F7 fetches."
    (expand-file-name "debugpy" dape-adapter-dir))
  (defun my/dape-debugpy-python ()
    "Return the Python that runs debugpy: the fetched one, else python3."
    (let ((fetched (expand-file-name "bin/python" (my/dape-debugpy-directory))))
      (if (file-executable-p fetched)
          fetched
        (or (executable-find "python3") "python"))))
  (defun my/dape-project-python ()
    "Return the Python to run the program with: the project's venv's, else python3."
    (let ((root (dape-command-cwd)))
      (or (seq-find #'file-executable-p
                    (mapcar (lambda (venv)
                              (expand-file-name (concat venv "/bin/python") root))
                            '(".venv" "venv")))
          (executable-find "python3")
          "python")))
  (defun my/dape-fetch-debugpy ()
    "Fetch debugpy, Python's debug adapter, for dape.
pip installs it in a virtual environment of its own in
`dape-adapter-dir', away from the system's Python and the projects'."
    (interactive)
    (require 'dape)
    (let* ((python (or (executable-find "python3")
                       (user-error "No python3 on PATH")))
           (venv (my/dape-debugpy-directory))
           (default-directory (expand-file-name "~/"))
           (buffer (compilation-start
                    (format "%s -m venv %s && %s -m pip install --upgrade debugpy"
                            (shell-quote-argument python)
                            (shell-quote-argument venv)
                            (shell-quote-argument
                             (expand-file-name "bin/python" venv)))
                    nil (lambda (_mode) "*fetch debugpy*"))))
      (with-current-buffer buffer
        (add-hook 'compilation-finish-functions
                  (lambda (_buffer status)
                    (message (if (string-prefix-p "finished" status)
                                 "debugpy fetched: F7 debugs Python with dape"
                               "Fetching debugpy failed (see *fetch debugpy*)")))
                  nil t))))
  (defun my/dape-offer-fetch ()
    "Offer to fetch debugpy where Python has none; return t if fetching.
Asked once a session: a no means pdb from then on."
    (when (and (derived-mode-p 'python-mode 'python-ts-mode)
               (not my/dape-fetch-declined-flag)
               (executable-find "python3"))
      (if (y-or-n-p (format "No debugpy for dape: fetch it with pip into %s? \
(no: pdb) "
                            (abbreviate-file-name (my/dape-debugpy-directory))))
          (progn (my/dape-fetch-debugpy) t)
        (setq my/dape-fetch-declined-flag t)
        nil)))

;;;; The command line F7 offers

  (defun my/dape-c-options ()
    "Return dape options to build and debug this C or C++ file's program.
A Makefile in the project builds it with make; otherwise every source
file of this one's language in its directory, compiled with -g -O0."
    (let* ((root (dape-command-cwd))
           (name (file-name-base buffer-file-name))
           (program (file-relative-name (expand-file-name name) root))
           (dir (file-relative-name default-directory root))
           (makefile (seq-some (lambda (file)
                                 (file-exists-p (expand-file-name file root)))
                               '("GNUmakefile" "makefile" "Makefile"))))
      (list :program (if (file-name-directory program)
                         program
                       (concat "./" program))
            'compile (if makefile
                         "make"
                       (format "%s -g -O0 -Wall -o %s %s*.%s"
                               (if (derived-mode-p 'c++-mode 'c++-ts-mode)
                                   "c++"
                                 "cc")
                               program
                               (if (equal dir "./") "" dir)
                               (file-name-extension buffer-file-name))))))
  (defun my/dape-cargo-root ()
    "Return the Cargo package's directory, for dape, or signal an error."
    (or (when-let* ((root (my/cargo-root))) (expand-file-name root))
        (user-error "Not in a Cargo package")))
  (defun my/dape-cargo-binary ()
    "Return the Cargo package's debug binary, for dape."
    (or (my/cargo-binary (my/dape-cargo-root))
        (user-error "No binary target in this Cargo package")))
  (defun my/dape-options (name)
    "Return the options F7 offers for the dape config NAME in this buffer.
Each stops at the start of the program when no breakpoint is set (on a
line or a function; exception filters do not count)."
    (let ((stop (not (seq-some (lambda (breakpoint)
                                 (or (dape--source-breakpoint-p breakpoint)
                                     (dape--function-breakpoint-p breakpoint)))
                               dape--breakpoints))))
      (pcase name
        ('gdb (append (my/dape-c-options)
                      (list :stopAtBeginningOfMainSubprogram stop)))
        ('lldb-dap (if (derived-mode-p 'rust-mode 'rust-ts-mode)
                       (list :program (my/dape-cargo-binary)
                             'compile "cargo build"
                             'command-cwd (my/dape-cargo-root))
                     (my/dape-c-options)))
        ('rust-gdb (list :program (my/dape-cargo-binary)
                         'compile "cargo build"
                         :stopAtBeginningOfMainSubprogram stop))
        ('debugpy (list :program (dape-buffer-default)
                        :python (my/dape-project-python)
                        :stopOnEntry stop)))))
  (defun my/dape-remembered (name)
    "Return the last F7 command for config NAME in this project, as dape's.
The value is (NAME . OPTIONS), for `dape-command'; nil if there is none."
    (when-let* ((string (cdr (assoc (dape-command-cwd) my/dape-commands)))
                (form (ignore-errors (car (read-from-string
                                           (concat "(" string ")")))))
                ((eq (car form) name))
                ((cl-evenp (length (cdr form)))))
      form))
  (defun my/dape-compile-done (buffer)
    "Close the build BUFFER that succeeded, and its window, for `dape-compile-hook'."
    (quit-windows-on buffer t))
  (defun my/dape-start (name)
    "Start dape with config NAME, its command line filled in to edit."
    (let ((root (dape-command-cwd))
          (dape-command (or (my/dape-remembered name)
                            (cons name (my/dape-options name)))))
      (call-interactively #'dape)
      (when (car dape-history)
        (setf (alist-get root my/dape-commands nil nil #'equal)
              (car dape-history)))))

;;;; GUD, without an adapter

  (defun my/gud-start ()
    "Debug this buffer's program in GUD: gdb, rust-gdb or pdb."
    (cond ((derived-mode-p 'rust-mode 'rust-ts-mode)
           (call-interactively #'my/rust-gdb))
          ((derived-mode-p 'python-mode 'python-ts-mode)
           (call-interactively #'pdb))
          (t (call-interactively #'gdb))))
  (defun my/debug (&optional gud)
    "Debug this buffer's program: in dape when an adapter is installed.
Without one, or with GUD (\\[universal-argument]), in GUD: gdb, rust-gdb
or pdb.  Where Python has no debugpy, offer to fetch it first."
    (interactive "P")
    (let ((name (and (not gud) (my/dape-language) (my/dape-adapter)))
          (mode major-mode)
          (names (cdr (my/dape-language))))
      (cond
       (name (my/dape-start name))
       ((and (not gud) (my/dape-offer-fetch)))
       (t
        (my/gud-start)
        (unless gud
          (message "Debugging in GUD: no debug adapter here for %s%s"
                   mode
                   (if names
                       (format " (dape looks for %s)"
                               (mapconcat #'symbol-name names ", "))
                     "")))))))
  :bind ("<f7>" . my/debug)
  :config
  ;; GUD and dape both take C-x C-a, and the last loaded wins: bind it
  ;; to both maps, dape's first, so C-x C-a C-b breaks in GUD and C-x C-a
  ;; b in dape.  Composed, not parented: dape's map is also its repeat
  ;; map, and GUD's C-n there would steal next-line after C-x C-a b.
  (require 'gud)
  (setq my/debug-prefix-map
        (make-composed-keymap (list dape-global-map gud-global-map)))
  (when dape-key-prefix
    (global-set-key dape-key-prefix my/debug-prefix-map))
  (keymap-set dape-global-map "d" #'my/debug)
  ;; A build that succeeds gets out of the way, window and all (a failed
  ;; one stays; warnings are in the code anyway, from the server).
  (add-hook 'dape-compile-hook #'my/dape-compile-done)
  ;; Rust through gdb's own adapter, with Rust's pretty printers.
  (setf (alist-get 'rust-gdb dape-configs)
        `(modes (rust-mode rust-ts-mode)
          ensure ,(plist-get (alist-get 'gdb dape-configs) 'ensure)
          command "rust-gdb"
          command-args ("--interpreter=dap")
          command-cwd my/dape-cargo-root
          compile "cargo build"
          :request "launch"
          :program my/dape-cargo-binary
          :args []
          :stopAtBeginningOfMainSubprogram nil))
  ;; debugpy from the fetched copy when there is one.
  (dolist (name '(debugpy debugpy-module))
    (when-let* ((config (alist-get name dape-configs)))
      (setf (alist-get name dape-configs)
            (plist-put (copy-sequence config)
                       'command #'my/dape-debugpy-python)))))

(provide 'init-dap)

;;; init-dap.el ends here
