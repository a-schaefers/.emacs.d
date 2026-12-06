;;; init-code.el --- code in any language: tree-sitter, compile, tags, debuggers -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Working on code, with or without a language server: tree-sitter
;; highlights and indents, F5 compiles or runs with links from the errors
;; into the code, tags jump to definitions, each language's manual is on
;; C-c C-d m, GUD drives gdb, rust-gdb and pdb, and code is saved clean.
;; A language server, when one is installed, adds to this (init-lsp).
;; README.org's "Navigating code" section is the user's guide.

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
;; Not the whitespace inside a string: the spaces that end a line of a
;; multiline string or a heredoc are the program's data, and a save
;; must not change what it prints.
(use-package prog-mode
  :ensure nil
  :preface
  (defun my/treesit-string-at-p (position)
    "Return t if tree-sitter has POSITION inside a string or a heredoc.
Return nil in a buffer without a parser."
    (and (treesit-available-p)
         (treesit-parser-list)
         (treesit-parent-until
          (treesit-node-on position position)
          (lambda (node)
            (and (string-match-p "string\\|heredoc\\|sigil\\|quoted"
                                 (treesit-node-type node))
                 (< (treesit-node-start node)
                    position
                    (treesit-node-end node))))
          t)
         t))
  (defun my/in-string-p (position)
    "Return t if POSITION is inside a string literal, a heredoc included.
Emacs's syntax scan and the tree-sitter parse are both asked, and
either saying so is enough: each misses strings the other knows."
    (or (and (nth 3 (save-excursion (syntax-ppss position))) t)
        (my/treesit-string-at-p position)))
  (defun my/delete-trailing-whitespace ()
    "Delete trailing whitespace in this buffer, except inside strings.
As `delete-trailing-whitespace' does, the blank lines at the end of the
buffer too (`delete-trailing-lines'), but leave a string's own lines as
they are.  For `before-save-hook'."
    (save-excursion
      (save-match-data
        (goto-char (point-min))
        (while (re-search-forward "[ \t]+$" nil t)
          (let ((start (match-beginning 0))
                (end (match-end 0)))
            (unless (or (my/in-string-p start) (my/in-string-p end))
              (delete-region start end))))
        (when (and delete-trailing-lines
                   ;; really the end of the buffer, not of a narrowing
                   (= (goto-char (point-max)) (1+ (buffer-size)))
                   (<= (skip-chars-backward "\n") -2)
                   (not (my/in-string-p (point))))
          (delete-region (1+ (point)) (point-max))))))
  (defun my/delete-trailing-whitespace-on-save ()
    "Delete trailing whitespace whenever this buffer is saved.
For `prog-mode-hook'; with `delete-trailing-lines' it also drops blank
lines at the end of the file.  Whitespace inside a string stays."
    (add-hook 'before-save-hook #'my/delete-trailing-whitespace nil t))
  ;; For C-c C-d m (below): the name at point, and a command's output.
  (defun my/dotted-name-at-point ()
    "Return the dotted name at point, like os.path.join, or nil."
    (save-excursion
      (skip-chars-backward "[:alnum:]_.")
      (let ((start (point)))
        (skip-chars-forward "[:alnum:]_.")
        (let ((name (string-trim (buffer-substring-no-properties start (point))
                                 "\\.+" "\\.+")))
          (unless (string-empty-p name) name)))))
  (defun my/show-doc-command (title program &rest args)
    "Show the output of PROGRAM with ARGS in another window.
The buffer is called *TITLE* and is read-only."
    (with-current-buffer (get-buffer-create (format "*%s*" title))
      (let ((inhibit-read-only t))
        (erase-buffer)
        (apply #'call-process program nil t nil args)
        (goto-char (point-min)))
      (special-mode)
      (display-buffer (current-buffer))))
  ;; Tree-sitter loses an unfinished block in an error node, so typing
  ;; its body indents at column 0 (C, C++, Rust, Go, Lua); once } or
  ;; end closes it the parse is sound again, and the block is indented
  ;; anew.
  (defun my/top-level-node-at-point ()
    "Return the top-level syntax node around point, or nil."
    (let ((node (treesit-node-at (point))))
      (while (and node (treesit-node-parent (treesit-node-parent node)))
        (setq node (treesit-node-parent node)))
      node))
  (defun my/block-closed-position ()
    "Return a position inside the block just closed, or nil.
That is after typing a } or an end, or a newline after a Lua until
line, whose condition completes the repeat."
    (cond ((eq last-command-event ?})
           ;; inside the }: just after it is past the block
           (1- (point)))
          ((and (eq last-command-event ?d)
                (equal (treesit-node-type (treesit-node-at (1- (point))))
                       "end"))
           (1- (point)))
          ((and (memq last-command-event '(?\n ?\r))
                (save-excursion
                  (forward-line -1)
                  (back-to-indentation)
                  (looking-at-p "until\\_>")))
           (save-excursion (forward-line -1) (back-to-indentation) (point)))))
  (defun my/indent-defun-on-close ()
    "Indent the whole definition around a block just closed.
Outside a definition, indent the top-level statement around it (a Lua
script's for loop).  For `post-self-insert-hook'."
    (when-let* ((position (my/block-closed-position))
                ;; syntax-ppss moves point to the position it is given
                ((not (nth 8 (save-excursion (syntax-ppss position)))))
                (node (save-excursion (goto-char position)
                                      (or (treesit-defun-at-point)
                                          (my/top-level-node-at-point)))))
      (indent-region (treesit-node-start node) (treesit-node-end node))))
  (defun my/brace-level-column (bol offset)
    "Return the column OFFSET in from the line of the bracket around BOL.
At a closing bracket it is that line's column, and outside brackets 0:
the indentation the brackets alone give, for code tree-sitter cannot
parse yet."
    (save-excursion
      (goto-char bol)
      (let ((closes (looking-at-p "\\s)"))
            (open (nth 1 (syntax-ppss bol))))
        (if (not open)
            0
          (goto-char open)
          (+ (current-indentation) (if closes 0 offset))))))
  (defun my/treesit-prepend-indent-rules (language rules)
    "Put RULES ahead of LANGUAGE's tree-sitter indent rules, in this buffer."
    (setq-local treesit-simple-indent-rules
                (cons (cons language
                            (append rules (alist-get language
                                                     treesit-simple-indent-rules)))
                      (assq-delete-all language (copy-sequence
                                                 treesit-simple-indent-rules)))))
  (defun my/treesit-append-indent-rules (language rules)
    "Put RULES after LANGUAGE's tree-sitter indent rules, in this buffer."
    (setq-local treesit-simple-indent-rules
                (cons (cons language
                            (append (alist-get language
                                               treesit-simple-indent-rules)
                                    rules))
                      (assq-delete-all language (copy-sequence
                                                 treesit-simple-indent-rules)))))
  (defun my/open-bracket-ends-line-p (_node _parent bol)
    "Return t if BOL is inside a bracket that ends the line it opens.
As in a hash or argument list laid out one entry a line.  A MATCHER for
`treesit-simple-indent-rules'."
    (save-excursion
      (let ((open (nth 1 (syntax-ppss bol))))
        (and open
             (progn (goto-char (1+ open))
                    (looking-at-p "[ \t]*\\(?:|[^|\n]*|[ \t]*\\)?$"))))))
  (defun my/treesit-in-error-p (node parent _bol)
    "Return t if NODE, or PARENT where there is none, is in a parse error.
A MATCHER for `treesit-simple-indent-rules'."
    (let ((start (or node parent)))
      (and start
           (treesit-parent-until
            start (lambda (n) (equal (treesit-node-type n) "ERROR")) t)
           t)))
  ;; A block still being typed has no closing bracket yet, so the parse
  ;; is an error: no rule finds the line, or one finds it in the wrong
  ;; place (a mode's last catch-all puts it at column 0).
  (defun my/treesit-brace-level-fallback (language offset)
    "Indent by bracket depth what LANGUAGE's rules cannot, in this buffer.
A line in a parse error, or that no rule finds.  OFFSET is a variable
holding the columns of a level.  Rules prepended after this come first."
    (let ((rule `(column-0
                  ,(lambda (_node _parent bol)
                     (my/brace-level-column bol (symbol-value offset))))))
      (my/treesit-prepend-indent-rules language `((my/treesit-in-error-p ,@rule)))
      (my/treesit-append-indent-rules language `((catch-all ,@rule)))))
  (defun my/indent-defuns-on-close ()
    "Make } or end indent anew the definition it closes, in this buffer."
    (add-hook 'post-self-insert-hook #'my/indent-defun-on-close 90 t))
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

;; Without a language server, M-? searches the project's files of this
;; buffer's language, which `semantic-symref' looks up by major mode: it
;; knows python-mode, not python-ts-mode, so M-? failed in every
;; tree-sitter mode.  Teach it each mode as a file of it opens: the
;; patterns of the mode it replaces, else the file's own extension.
(use-package semantic/symref/grep
  :ensure nil
  :defer t
  :preface
  (defvar semantic-symref-filepattern-alist)
  (defun my/symref-patterns (mode)
    "Return the file name patterns the references search knows for MODE."
    (or (cdr (assq mode semantic-symref-filepattern-alist))
        (let (patterns)
          (dolist (entry auto-mode-alist (nreverse patterns))
            (when (and (eq (cdr entry) mode)
                       (string-match "\\\\\\.\\([^\\'>]+\\)\\\\'" (car entry)))
              (push (concat "*." (match-string 1 (car entry))) patterns))))))
  (defun my/symref-learn-mode ()
    "Teach the references search this buffer's mode, if it does not know it.
For `after-change-major-mode-hook'; nothing until the search has loaded."
    (when (and (featurep 'semantic/symref/grep)
               (derived-mode-p 'prog-mode)
               (not (my/symref-patterns major-mode)))
      (when-let* ((patterns
                   (or (when-let* ((from (car (rassq major-mode
                                                     major-mode-remap-alist))))
                         (my/symref-patterns from))
                       (when-let* ((ext (and buffer-file-name
                                             (file-name-extension
                                              buffer-file-name))))
                         (list (concat "*." ext))))))
        (push (cons major-mode patterns) semantic-symref-filepattern-alist))))
  (defun my/symref-learn-open-modes ()
    "Teach the references search the mode of every open buffer."
    (dolist (buffer (buffer-list))
      (with-current-buffer buffer
        (my/symref-learn-mode))))
  :hook (after-change-major-mode . my/symref-learn-mode)
  :config
  (my/symref-learn-open-modes))

;; M-. M-, M-? in any language without a language server: the first M-.
;; in a project tags its files, and saves keep the tags current.  The tags
;; files go to the temp directory, not into the projects: to a directory
;; of your own there, closed to everyone else, since a tags file holds
;; lines of the source and the temp directory is shared.  Universal Ctags,
;; when installed, does the tagging: it knows more languages than etags.
(use-package etags-regen
  :ensure nil
  :demand t
  :preface
  (defun my/tags-directory ()
    "Return the directory the tags files go in, making it if need be.
It is in the temp directory and this user's alone (mode 700).  A
directory of that name that is someone else's, or a link, is an error
and not used."
    (let ((directory (expand-file-name (format "emacs-tags-%d/" (user-uid))
                                       temporary-file-directory)))
      (with-file-modes #o700
        (make-directory directory t))
      (let ((attributes (file-attributes directory 'integer)))
        ;; `file-attributes' does not follow a link: its type is t only
        ;; for a real directory.
        (unless (and (eq (file-attribute-type attributes) t)
                     (eql (file-attribute-user-id attributes) (user-uid)))
          (error "Tags directory %s is not yours" directory)))
      (unless (zerop (logand #o077 (file-modes directory 'nofollow)))
        (set-file-modes directory #o700))
      directory))
  (defun my/etags-regen-tags-file (root)
    "Return the tags file for the project at ROOT, in `my/tags-directory'.
This keeps TAGS files out of the projects and their git status.  A
reboot clears them; the next \\[xref-find-definitions] makes them again."
    (let ((root (file-name-as-directory (expand-file-name root))))
      (expand-file-name (md5 root) (my/tags-directory))))
  ;; Emacs's own bug (etags-regen.el, still there in 32.0.50): after a
  ;; save it hands the file's name to the shell unquoted, so in a
  ;; directory with a space in its name the file's tags are dropped and
  ;; never made again.  Quote the name on its way in; a name that needs
  ;; no quoting passes as it is.  To go when Emacs quotes it itself.
  (defun my/etags-regen-quote-file-names (file-names)
    "Return FILE-NAMES quoted for the shell, local parts only.
A `:filter-args' advice for `etags-regen--append-tags'."
    (mapcar (lambda (file) (shell-quote-argument (file-local-name file)))
            file-names))
  (defun my/universal-ctags-p ()
    "Return t if the ctags on PATH is Universal Ctags."
    (and (executable-find "ctags")
         (string-match-p "Universal Ctags"
                         (shell-command-to-string "ctags --version"))
         t))
  :custom
  (etags-regen-tags-file #'my/etags-regen-tags-file)
  :config
  (advice-add 'etags-regen--append-tags :filter-args
              #'my/etags-regen-quote-file-names)
  (when (my/universal-ctags-p)
    (setq etags-regen-program "ctags -e")
    ;; the default list is etags's languages; these are ctags's too
    (setq etags-regen-file-extensions
          (append etags-regen-file-extensions
                  '("js" "jsx" "mjs" "ts" "sh" "bash" "zsh"
                    "kt" "kts" "ex" "exs" "jl" "ml" "mli" "clj" "cljs"))))
  (etags-regen-mode 1))

;; Debuggers through GUD, the built-in debugger front end: what F7 starts
;; when no debug adapter is installed (init-dap), and C-u F7 always.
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
  (defun my/cargo-metadata (root)
    "Return `cargo metadata' for the Cargo package at ROOT, as an alist."
    (let ((default-directory root))
      (ignore-errors
        (json-parse-string
         (mapconcat #'identity
                    (process-lines "cargo" "metadata" "--no-deps"
                                   "--format-version" "1")
                    "")
         :object-type 'alist :array-type 'list))))
  (defun my/cargo-binary (root)
    "Return the debug binary of the Cargo package at ROOT, or nil.
The path is relative to ROOT; it is where `cargo build' puts it."
    (let* ((meta (my/cargo-metadata root))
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

;; Tree-sitter, built in since Emacs 31: highlighting and indentation for
;; every language that has a tree-sitter mode, server or not.  The first
;; file of a language fetches and compiles its grammar (git and a C
;; compiler) at the commit Emacs pins, into ~/.emacs.d/tree-sitter, which
;; git ignores: a new machine needs only this config.  A grammar that loads
;; from anywhere else, say a distro package, is a version these modes were
;; not written for, so Emacs's own is installed over it once.
(use-package treesit
  :ensure nil
  :demand t
  :preface
  (defvar my/treesit-grammar-directory
    (expand-file-name "tree-sitter" user-emacs-directory)
    "Where Emacs installs and finds its own tree-sitter grammars.")
  (defvar my/treesit-replaced-languages nil
    "Languages whose grammar from elsewhere was replaced this session.")
  (defun my/treesit-own-grammar-p (language)
    "Return t if LANGUAGE's grammar is Emacs's own, not from elsewhere."
    (let ((file (treesit-grammar-location language)))
      (and file (file-in-directory-p file my/treesit-grammar-directory) t)))
  (defun my/treesit-replace-foreign-grammars ()
    "Install Emacs's own grammar over any loaded here from elsewhere.
For `after-change-major-mode-hook'.  Once per language and session, and
only when Emacs knows the grammar's source; new buffers then use it."
    (when (treesit-available-p)
      (dolist (language (delete-dups (mapcar #'treesit-parser-language
                                             (treesit-parser-list))))
        (unless (or (memq language my/treesit-replaced-languages)
                    (not (assq language treesit-language-source-alist))
                    (my/treesit-own-grammar-p language))
          (push language my/treesit-replaced-languages)
          (message "Installing Emacs's own %s grammar over %s..."
                   language (treesit-grammar-location language))
          (treesit-install-language-grammar language
                                            my/treesit-grammar-directory)
          (message "Installing Emacs's own %s grammar...done" language)))))
  ;; Paredit's keys, where Emacs has the command.  A tree-sitter mode
  ;; teaches the sexp and list commands its grammar, so C-M-f C-M-b C-M-u
  ;; C-M-d C-M-a C-M-e C-M-SPC C-M-k and M-q already act as paredit's do;
  ;; this map adds the rest that Emacs can do: C-M-n up and out forward,
  ;; C-M-p down backward, M-( and M-" wrap the next sexp, M-s splice, M-r
  ;; raise.  No slurp, barf, split, join or convolute: Emacs has none.
  (defun my/backward-down-list (&optional n)
    "Move backward down N levels of lists, as paredit's \\`C-M-p' does."
    (interactive "^p")
    (down-list (- (or n 1))))
  ;; Called, not remapped: Python remaps `up-list' to its own, by blocks.
  ;; In Python the grammar's own is no better (a name is a sexp, and it
  ;; leaves only that), so where it stays inside the brackets, they win.
  (defun my/forward-up-list (&optional n)
    "Move forward out of N levels of lists, as paredit's \\`C-M-n' does."
    (interactive "^p")
    (let ((start (point))
          (depth (car (syntax-ppss))))
      (up-list n)
      (when (and (> depth 0)
                 (>= (car (save-excursion (syntax-ppss))) depth))
        (goto-char start)
        (let ((up-list-function nil))
          (up-list n)))))
  ;; The end is found before anything is inserted: an open bracket
  ;; typed first leaves tree-sitter unable to find the end of a sexp.
  (defun my/wrap-sexp (open close arg)
    "Wrap ARG sexps, or the region, in OPEN and CLOSE; point after OPEN."
    (if (use-region-p)
        (insert-pair nil open close)
      (let ((end (save-excursion
                   (forward-sexp (prefix-numeric-value arg))
                   (point-marker))))
        (save-excursion (goto-char end) (insert close))
        (insert open))))
  (defun my/wrap-round (&optional arg)
    "Wrap ARG sexps, the region, or the next sexp in parentheses."
    (interactive "P")
    (my/wrap-sexp ?\( ?\) arg))
  (defun my/wrap-doublequote (&optional arg)
    "Wrap ARG sexps, the region, or the next sexp in double quotes."
    (interactive "P")
    (my/wrap-sexp ?\" ?\" arg))
  (defun my/splice-sexp ()
    "Delete the brackets of the list around point, keeping what is inside."
    (interactive)
    (save-excursion
      (backward-up-list)
      (let ((delete-pair-blink-delay 0))
        (delete-pair))))
  (defvar-keymap my/treesit-paredit-keys-mode-map
    :doc "Paredit's keys for what tree-sitter modes can do."
    "C-M-n" #'my/forward-up-list
    "C-M-p" #'my/backward-down-list
    "M-(" #'my/wrap-round
    "M-\"" #'my/wrap-doublequote
    "M-s" #'my/splice-sexp
    "M-r" #'raise-sexp)
  (define-minor-mode my/treesit-paredit-keys-mode
    "Paredit's keys for the structural commands of a tree-sitter mode."
    :keymap my/treesit-paredit-keys-mode-map)
  (defun my/treesit-paredit-keys-maybe ()
    "Turn on `my/treesit-paredit-keys-mode' if lists follow tree-sitter.
For `prog-mode-hook'."
    (when (eq forward-list-function #'treesit-forward-list)
      (my/treesit-paredit-keys-mode 1)))
  :custom
  (treesit-auto-install-grammar 'always)
  :hook ((after-change-major-mode . my/treesit-replace-foreign-grammars)
         (prog-mode . my/treesit-paredit-keys-maybe))
  :config
  ;; Here, not in :custom: its setter, which treesit defines, is what
  ;; points every mode at its tree-sitter version.
  (customize-set-variable 'treesit-enabled-modes t))

;; C-c C-d m, in each language that has one: its own manual for the
;; symbol at point, in another window: man pages for C and C++, pydoc for
;; Python, go doc for Go, the reference manual for Lua and the local
;; rustdoc for Rust.  C-c C-d d (init-lsp) asks the language server first
;; and falls back to it; init-lisp gives C-c C-d d to Emacs Lisp.

;; C: Linux kernel style, tabs 8 wide.  C++: 4 spaces a level, access
;; labels (public:) at the class's column.  In both, } re-indents the
;; function it closes, and C-c C-d m is the C library's man page,
;; section 3 (pacman -S man-pages).
(use-package c-ts-mode
  :ensure nil
  :defer t
  :preface
  (defun my/c-macro-line-p (_node _parent bol)
    "Return t if the line at BOL continues a macro; an indent matcher.
That is when the line before ends in a backslash: tree-sitter reads a
macro's body as one opaque token, so it cannot indent the lines in it."
    (save-excursion
      (goto-char bol)
      (and (zerop (forward-line -1))
           (looking-at-p ".*\\\\[ \t]*$"))))
  (defun my/c-macro-line-offset (_node _parent bol)
    "Return the column for the macro line at BOL, as Linux writes them.
The first line of the body is one level in from the #define; after
that a line follows the one before it, one level deeper after a { and
one level out at a }."
    (save-excursion
      (goto-char bol)
      (let ((closes (looking-at-p "}")))
        (forward-line -1)
        (back-to-indentation)
        (if (looking-at-p "#")
            c-ts-mode-indent-offset
          (+ (current-indentation)
             (if (looking-at-p ".*{[ \t]*\\\\[ \t]*$") c-ts-mode-indent-offset 0)
             (if closes (- c-ts-mode-indent-offset) 0))))))
  (defun my/c-unparsed-comment-p (_node _parent bol)
    "Return t if BOL is in a /* comment tree-sitter does not see yet.
Until its */ is typed, tree-sitter reads a comment as broken code and
indents its lines a level in; a matcher."
    (and (nth 4 (save-excursion (syntax-ppss bol)))
         (not (equal (treesit-node-type (treesit-node-at bol)) "comment"))))
  (defun my/c-comment-start (_node _parent bol)
    "Return where the comment around BOL starts; an indent anchor."
    (nth 8 (save-excursion (syntax-ppss bol))))
  (defun my/c-preprocessor-line-p (_node _parent bol)
    "Return t if the line at BOL is a preprocessor directive; a matcher."
    (save-excursion (goto-char bol) (looking-at-p "#")))
  (defun my/c-after-directive-p (_node _parent bol)
    "Return t if the line at BOL follows a directive inside braces.
Directives in an enum or an initializer (X-macros) break the parse
around them; a matcher."
    (save-excursion
      (goto-char bol)
      (and (nth 1 (syntax-ppss bol))
           (zerop (forward-line -1))
           (or (looking-at-p "[ \t]*#")
               (and (zerop (forward-line -1))
                    (looking-at-p ".*\\\\[ \t]*$"))))))
  (defun my/c-brace-level-offset (_node _parent bol)
    "Return the column one level in from the { around BOL; an offset."
    (my/brace-level-column bol c-ts-mode-indent-offset))
  (defun my/c-ternary-colon-p (node parent _bol)
    "Return t if NODE is the : of a conditional expression PARENT."
    (and (equal (treesit-node-type node) ":")
         (equal (treesit-node-type parent) "conditional_expression")))
  (defun my/c-ternary-question (_node parent _bol)
    "Return where the ? of the conditional expression PARENT is.
An indent anchor: a : that starts a line lines up under its ?."
    (treesit-node-start
     (seq-find (lambda (child) (equal (treesit-node-type child) "?"))
               (treesit-node-children parent))))
  (defconst my/c-ts-common-rules
    '((my/c-unparsed-comment-p my/c-comment-start 1)
      (my/c-macro-line-p column-0 my/c-macro-line-offset)
      (my/c-preprocessor-line-p column-0 0)
      (my/c-after-directive-p column-0 my/c-brace-level-offset)
      ((and (parent-is "initializer_list")
            (or (node-is "initializer_list") (node-is "}")))
       column-0 my/c-brace-level-offset)
      (my/c-ternary-colon-p my/c-ternary-question 0))
    "Indent rules for C and C++ alike, ahead of the mode's own.
A comment's lines while its */ is not typed yet, macro bodies
continued over lines, directives at column 0 wherever
they are (inside an enum too) and the line after them at its brace's
level, the braced lists in a list from their braces alone (inside a
function not closed yet the tree has them wrong), and a : under its
?.")
  (defun my/c-ts-style ()
    "Indent this buffer with tabs, 8 columns wide, as Linux does."
    (setq-local indent-tabs-mode t
                tab-width 8)
    (my/treesit-prepend-indent-rules 'c my/c-ts-common-rules)
    (my/indent-defuns-on-close))
  (defun my/c++-shift-continuation-p (node parent _bol)
    "Return t if NODE, starting a line, continues a chain of <<.
PARENT is its parent; an indent matcher."
    (and (equal (treesit-node-type node) "<<")
         (equal (treesit-node-type parent) "binary_expression")))
  (defun my/c++-shift-chain-start (_node parent _bol)
    "Return where the first << in PARENT's chain of << starts.
An indent anchor: a continued << lines up under it, as clang-format
does."
    (let ((expr parent))
      (while (when-let* ((left (treesit-node-child-by-field-name expr "left"))
                         ((equal (treesit-node-type left) "binary_expression"))
                         ((equal (treesit-node-type
                                  (treesit-node-child-by-field-name
                                   left "operator"))
                                 "<<")))
               (setq expr left)))
      (treesit-node-start (treesit-node-child-by-field-name expr "operator"))))
  (defun my/c++-namespace-brace (bol)
    "Return the { around BOL if it opens a namespace, or nil."
    (when-let* ((open (nth 1 (save-excursion (syntax-ppss bol)))))
      (save-excursion
        (goto-char open)
        (and (eq (char-after) ?{)
             (progn (back-to-indentation)
                    (looking-at-p "\\(inline[ \t]+\\)?namespace\\_>"))
             open))))
  (defun my/c++-in-namespace-p (_node _parent bol)
    "Return t if BOL is directly inside a namespace; an indent matcher.
It reads the braces, not the tree, so a namespace not closed yet,
which tree-sitter reads as an error, counts too."
    (and (my/c++-namespace-brace bol) t))
  (defun my/c++-namespace-offset (_node _parent bol)
    "Return the column of the namespace line around BOL: no indentation."
    (save-excursion (goto-char (my/c++-namespace-brace bol))
                    (current-indentation)))
  (defun my/c++-operator-continuation-p (node parent _bol)
    "Return t if NODE is a binary operator, other than <<, starting a line.
PARENT is its parent; an indent matcher."
    (and (equal (treesit-node-field-name node) "operator")
         (equal (treesit-node-type parent) "binary_expression")
         (not (equal (treesit-node-type node) "<<"))))
  (defun my/c++-expression-start (_node parent _bol)
    "Return where the binary expression that PARENT is part of starts.
An indent anchor: a line that starts with an operator, as in a ranges
pipeline, lines up under the first operand, as clang-format does."
    (while (equal (treesit-node-type (treesit-node-parent parent))
                  "binary_expression")
      (setq parent (treesit-node-parent parent)))
    (treesit-node-start parent))
  (defun my/c++-lambda-of (parent)
    "Return the lambda whose body is PARENT, or nil."
    (and (equal (treesit-node-type parent) "compound_statement")
         (let ((lambda (treesit-node-parent parent)))
           (and (equal (treesit-node-type lambda) "lambda_expression")
                lambda))))
  (defun my/c++-lambda-in-condition-p (lambda)
    "Return t if LAMBDA is inside the condition of an if or a loop."
    (equal (treesit-node-type
            (treesit-parent-until
             lambda (lambda (node)
                      (member (treesit-node-type node)
                              '("condition_clause" "compound_statement")))))
           "condition_clause"))
  (defun my/c++-lambda-line-operand (lambda)
    "Return where the line of LAMBDA starts, past an operator leading it."
    (save-excursion
      (goto-char (treesit-node-start lambda))
      (back-to-indentation)
      (when (looking-at "[-|&+*/%^<>=!?:]+[ \t]+")
        (goto-char (match-end 0)))
      (point)))
  (defun my/c++-odd-lambda-body-p (_node parent _bol)
    "Return t if PARENT is the body of a lambda clang-format moves.
That is a lambda on a line led by an operator, or in a condition; a
matcher."
    (when-let* ((lambda (my/c++-lambda-of parent)))
      (or (my/c++-lambda-in-condition-p lambda)
          (/= (my/c++-lambda-line-operand lambda)
              (save-excursion (goto-char (treesit-node-start lambda))
                              (back-to-indentation)
                              (point))))))
  (defun my/c++-lambda-body-anchor (_node parent _bol)
    "Return where PARENT's lambda line starts, past a leading operator."
    (my/c++-lambda-line-operand (my/c++-lambda-of parent)))
  (defun my/c++-lambda-body-offset (node parent _bol)
    "Return the offset of NODE in the lambda body PARENT, as clang-format.
One level for the body (none for its }), and one more in a condition,
the continuation of the condition's line."
    (+ (if (equal (treesit-node-type node) "}") 0 c-ts-mode-indent-offset)
       (if (my/c++-lambda-in-condition-p (my/c++-lambda-of parent))
           c-ts-mode-indent-offset
         0)))
  (defun my/c++-first-initializer (_node parent _bol)
    "Return where the first member initializer in PARENT starts."
    (treesit-node-start (treesit-node-child parent 0 t)))
  (defun my/c++-ts-style ()
    "Indent this buffer with spaces, 4 columns a level.
A line that continues a chain of << lines up under its first <<, and
every member of a class is one level in, not only the first after an
access label."
    (setq-local indent-tabs-mode nil
                c-ts-mode-indent-offset 4)
    (my/treesit-prepend-indent-rules
     'cpp (append my/c-ts-common-rules
                  '((my/c++-in-namespace-p column-0 my/c++-namespace-offset)
                    (my/c++-shift-continuation-p my/c++-shift-chain-start 0)
                    (my/c++-operator-continuation-p my/c++-expression-start 0)
                    (my/c++-odd-lambda-body-p my/c++-lambda-body-anchor
                                              my/c++-lambda-body-offset)
                    ((node-is "field_initializer_list")
                     parent-bol c-ts-mode-indent-offset)
                    ((parent-is "field_initializer_list")
                     my/c++-first-initializer 0)
                    ((and (parent-is "field_declaration_list")
                          (not (node-is "access_specifier"))
                          (not (node-is "}")))
                     parent-bol c-ts-mode-indent-offset))))
    (my/indent-defuns-on-close))
  (defun my/man-at-point ()
    "Show the man page, section 3, for the name at point.
A C++ qualified name means its last part: std::strlen is strlen(3),
wherever point is on it."
    (interactive)
    (let ((name (save-excursion
                  (skip-chars-backward "[:alnum:]_:")
                  (let ((start (point)))
                    (skip-chars-forward "[:alnum:]_:")
                    (car (last (split-string
                                (buffer-substring-no-properties start (point))
                                "::" t)))))))
      (unless name
        (user-error "No name at point"))
      (man (format "3 %s" name))))
  :custom
  ;; c++-ts-mode reads these too; my/c++-ts-style narrows the offset
  (c-ts-mode-indent-style 'linux)
  (c-ts-mode-indent-offset 8)
  :hook ((c-ts-mode . my/c-ts-style)
         (c++-ts-mode . my/c++-ts-style))
  :bind (:map c-ts-mode-map
         ("C-c C-d m" . my/man-at-point)
         :map c++-ts-mode-map
         ("C-c C-d m" . my/man-at-point)))

;; Python: C-c C-d m is pydoc for the name at point, dotted names too
;; (os.path.join), from the mode's own interpreter, so a virtualenv's
;; packages are found.  It replaces python-describe-at-point on C-c C-d,
;; which needs a running Python REPL.
(use-package python
  :ensure nil
  :defer t
  :custom
  ;; PEP 8: 4 spaces, always; never guessed from the file at hand
  (python-indent-offset 4)
  (python-indent-guess-indent-offset nil)
  ;; a bracket opened on a def, if or with line: its lines one level in,
  ;; as black does, not two
  (python-indent-def-block-scale 1)
  :preface
  (defun my/pydoc-at-point ()
    "Show pydoc's documentation for the dotted name at point."
    (interactive)
    (let ((name (or (my/dotted-name-at-point)
                    (user-error "No name at point"))))
      (my/show-doc-command (format "pydoc %s" name)
                           python-shell-interpreter "-m" "pydoc" name)))
  ;; python.el re-indents a lone closing bracket only when typing before
  ;; one electric-pair inserted; without pairing it stays where typed.
  (defun my/python-indent-closing-bracket ()
    "Indent the line a closing bracket starts, back to its opener's line.
For `post-self-insert-hook'."
    (when (and (memq last-command-event '(?\) ?\] ?\}))
               (save-excursion (backward-char)
                               (skip-chars-backward " \t")
                               (bolp)))
      (python-indent-line)))
  (defun my/python-style ()
    "Make a closing bracket that starts a line indent it, in this buffer."
    (add-hook 'post-self-insert-hook #'my/python-indent-closing-bracket nil t))
  :hook (python-base-mode . my/python-style)
  :config
  ;; In :config, not :bind: C-c C-d must stop being a command before it
  ;; can be a prefix.
  (keymap-unset python-base-mode-map "C-c C-d" t)
  (keymap-set python-base-mode-map "C-c C-d m" #'my/pydoc-at-point))

;; Rust: C-c C-d m is the local rustdoc, in eww (browse-url).  A path
;; (std::fs::read_to_string) opens its page; a bare name (Vec) the page of
;; the item with that name, asking which when several share it.  The
;; standard library's docs; C-u C-c C-d m looks in the project's instead
;; (its crate and every dependency, once cargo doc has built them).
;; rustdoc's own search page needs JavaScript, which eww lacks, so names
;; are found by their page files.
(use-package rust-ts-mode
  :ensure nil
  :defer t
  :preface
  (defun my/rust-path-at-point ()
    "Return the Rust path at point, like std::fs::read_to_string, or nil."
    (save-excursion
      (skip-chars-backward "[:alnum:]_:")
      (let ((start (point)))
        (skip-chars-forward "[:alnum:]_:")
        (let ((path (string-trim (buffer-substring-no-properties start (point))
                                 ":+" ":+")))
          (unless (string-empty-p path) path)))))
  (defun my/rustup-doc-file (topic)
    "Return rustup's local documentation file for TOPIC, or nil."
    (let ((file (car (last (ignore-errors
                             (process-lines "rustup" "doc" "--path" topic))))))
      (and file (file-exists-p file) file)))
  (defun my/rustdoc-page (path)
    "Return the local rustdoc page for PATH, like std::fs, or nil."
    (and (string-search "::" path) (my/rustup-doc-file path)))
  (defun my/rustdoc-std-directory ()
    "Return the directory of the standard library's local rustdoc, or nil."
    (when-let* ((index (my/rustup-doc-file "std")))
      (file-name-directory (directory-file-name (file-name-directory index)))))
  (defun my/rustdoc-project-directory ()
    "Return this Cargo project's target/doc directory, or nil."
    (when-let* ((root (my/cargo-root))
                (doc (expand-file-name
                      "doc" (alist-get 'target_directory
                                       (my/cargo-metadata root))))
                ((file-directory-p doc)))
      doc))
  (defun my/rustdoc-pages (directory name)
    "Return the rustdoc pages under DIRECTORY for the items called NAME.
The file names are relative to DIRECTORY, std's first.  A core or alloc
page that std re-exports, and a redirect stub, are left out."
    (let* ((pages (mapcar (lambda (file) (file-relative-name file directory))
                          ;; Over 1 KiB: a smaller page is a redirect stub.
                          (ignore-errors
                            (process-lines
                             "find" directory
                             "(" "-name" (format "*.%s.html" name)
                             "-o" "-path" (format "*/%s/index.html" name)
                             ")" "-size" "+1k"))))
           (std (mapcar (lambda (page) (string-remove-prefix "std/" page))
                        (seq-filter (lambda (page)
                                      (string-prefix-p "std/" page))
                                    pages))))
      (sort (seq-remove (lambda (page)
                          (and (string-match "\\`\\(?:core\\|alloc\\)/" page)
                               (member (substring page (match-end 0)) std)))
                        pages)
            :key (lambda (page)
                   (list (if (string-prefix-p "std/" page) 0 1) page)))))
  (defun my/rustdoc-find (path project)
    "Return the rustdoc page for the last name in PATH.
Look in the standard library's docs, or if PROJECT is non-nil in the
project's.  PATH's modules (fs in fs::read_to_string) narrow the pages;
ask which one when several are left."
    (let* ((directory
            (if project
                (or (my/rustdoc-project-directory)
                    (user-error "No project docs yet: cargo doc"))
              (or (my/rustdoc-std-directory)
                  (user-error "No rustdoc: rustup component add rust-docs"))))
           (parts (split-string path "::" t))
           (name (car (last parts)))
           (pages (or (my/rustdoc-pages directory name)
                      (user-error "No rustdoc page for %s" name)))
           ;; fs::read_to_string: only the pages under a fs/ directory
           (module (and (cdr parts)
                        (concat "/" (string-join (butlast parts) "/") "/")))
           (pages (or (and module
                           (seq-filter (lambda (page)
                                         (string-search module
                                                        (concat "/" page)))
                                       pages))
                      pages)))
      (expand-file-name
       (if (cdr pages)
           (completing-read (format-prompt "Rustdoc for %s" (car pages) name)
                            pages nil t nil nil (car pages))
         (car pages))
       directory)))
  (defun my/rustdoc-at-point (&optional project)
    "Show the local rustdoc for the Rust path or name at point.
A standard library path opens its page; otherwise the page of the item
with the path's last name.  With prefix argument PROJECT, look in the
project's docs instead of the standard library's."
    (interactive "P")
    (let* ((path (or (my/rust-path-at-point)
                     (user-error "No name at point")))
           (page (or (and (not project) (my/rustdoc-page path))
                     (my/rustdoc-find path project))))
      (browse-url (concat "file://" page))))
  (defun my/rust-aligned-list-p (node parent _bol)
    "Return t if NODE continues a list whose first element follows its opener.
PARENT is an array, a tuple, or arguments or parameters in parentheses,
and its first element is on the line of its [ or (.  For
`treesit-simple-indent-rules'."
    (and (member (treesit-node-type parent)
                 '("array_expression" "tuple_expression"
                   "arguments" "parameters"))
         (not (member (treesit-node-type node) '(")" "]")))
         (when-let* ((first (treesit-node-child parent 0 t)))
           (and (not (treesit-node-eq first node))
                (= (line-number-at-pos (treesit-node-start parent))
                   (line-number-at-pos (treesit-node-start first)))))))
  (defun my/rust-first-element (_node parent _bol)
    "Return where PARENT's first element starts.
For `treesit-simple-indent-rules'."
    (treesit-node-start (treesit-node-child parent 0 t)))
  (defun my/rust-brace-level-offset (_node _parent bol)
    "Return the column one level in from the bracket around BOL; an offset."
    (my/brace-level-column bol rust-ts-mode-indent-offset))
  (defun my/rust-ts-style ()
    "Indent this buffer with spaces, 4 columns a level, as rustfmt does.
A list continued after its first element lines up under that element.
rust-ts-mode has no rule for a where clause or a { on its own line
after a signature or a condition, and leaves those lines where they
are: where at the item's column, its bounds a level in, and the {
back at the item's column.  A statement the tree cannot place yet (in
a function not closed, after a macro) goes a level in from its brace."
    (setq-local indent-tabs-mode nil)
    (my/treesit-prepend-indent-rules
     'rust '((my/rust-aligned-list-p my/rust-first-element 0)
             ((node-is "where_clause") parent-bol 0)
             ((parent-is "where_clause") parent-bol rust-ts-mode-indent-offset)
             ((and (or (node-is "block") (node-is "declaration_list")
                       (node-is "field_declaration_list"))
                   (or (parent-is "function_item") (parent-is "impl_item")
                       (parent-is "trait_item") (parent-is "struct_item")
                       (parent-is "if_expression") (parent-is "while_expression")
                       (parent-is "for_expression")))
              parent-bol 0)
             ((parent-is "ERROR") column-0 my/rust-brace-level-offset)))
    (my/indent-defuns-on-close))
  :custom
  (rust-ts-mode-indent-offset 4)
  :hook (rust-ts-mode . my/rust-ts-style)
  :bind (:map rust-ts-mode-map
         ("C-c C-d m" . my/rustdoc-at-point)))

;; Go: C-c C-d m is go doc for the name at point (fmt.Println, or a name
;; in this package).  It takes C-c C-d from go-ts-mode-docstring, which
;; stays on M-x.
(use-package go-ts-mode
  :ensure nil
  :defer t
  :preface
  (defun my/go-doc-at-point ()
    "Show go doc's documentation for the name at point."
    (interactive)
    (let ((name (or (my/dotted-name-at-point)
                    (user-error "No name at point"))))
      (my/show-doc-command (format "go doc %s" name) "go" "doc" name)))
  ;; gofmt's own style is go-ts-mode's default: tabs, 8 wide
  :hook (go-ts-mode . my/indent-defuns-on-close)
  :config
  ;; In :config, not :bind: C-c C-d must stop being a command before it
  ;; can be a prefix.
  (keymap-unset go-ts-mode-map "C-c C-d" t)
  (keymap-set go-ts-mode-map "C-c C-d m" #'my/go-doc-at-point))

;; Lua: C-c C-d m opens the reference manual of the installed Lua's
;; version in eww, at the standard function at point (string.format,
;; print).  Online, since Lua ships no local manual.
(use-package lua-ts-mode
  :ensure nil
  :defer t
  :preface
  (defun my/lua-version ()
    "Return the installed Lua's version, like \"5.4\", or nil."
    (let ((line (car (ignore-errors (process-lines "lua" "-v")))))
      (and line
           (string-match "Lua \\([0-9]+\\.[0-9]+\\)" line)
           (match-string 1 line))))
  (defun my/lua-doc-at-point ()
    "Show the Lua reference manual at the standard function at point."
    (interactive)
    (let ((name (or (my/dotted-name-at-point)
                    (user-error "No name at point"))))
      (browse-url (format "https://www.lua.org/manual/%s/manual.html#pdf-%s"
                          (or (my/lua-version)
                              (user-error "No lua on PATH"))
                          name))))
  (defun my/lua-ts-style ()
    "Indent functions and tables passed as arguments from their line.
lua-ts-mode lines a function's body up under the function keyword, as
in html(function() ... end), and the fields of a table that is not the
last argument under its brace, as in setmetatable({ ... }, Class); here
both are one level in from the line the call starts on."
    (setq-local treesit-simple-indent-rules
                (cons (append
                       '(lua
                         ((n-p-gp "field" "table_constructor" "arguments")
                          standalone-parent lua-ts-indent-offset)
                         ((n-p-gp "}" "table_constructor" "arguments")
                          standalone-parent 0)
                         ((or (n-p-gp "block" "function_definition" "arguments")
                              (n-p-gp "block" "function_definition"
                                      "parenthesized_expression"))
                          standalone-parent lua-ts-indent-offset)
                         ((or (n-p-gp "end" "function_definition" "arguments")
                              (n-p-gp "end" "function_definition"
                                      "parenthesized_expression"))
                          standalone-parent 0))
                       (alist-get 'lua treesit-simple-indent-rules))
                      (assq-delete-all 'lua (copy-sequence
                                             treesit-simple-indent-rules))))
    (add-hook 'electric-indent-functions #'my/lua-long-bracket-no-indent nil t)
    (my/indent-defuns-on-close))
  (defun my/lua-open-long-bracket-p ()
    "Return t if point is after a long bracket, [[ or [==[, not yet closed."
    (save-excursion
      (let ((limit (point)) open)
        (goto-char (point-min))
        (while (and (not open) (re-search-forward "\\[\\(=*\\)\\[" limit t))
          (unless (search-forward (concat "]" (match-string 1) "]") limit t)
            (setq open t)))
        open)))
  (defun my/lua-long-bracket-no-indent (_char)
    "Keep the lines of a long comment or string as typed.
Until its ]] is typed, tree-sitter reads --[[ as a line comment and
the lines after it as broken code, which it indents at column 0.  For
`electric-indent-functions'."
    (and (my/lua-open-long-bracket-p) 'no-indent))
  :custom
  ;; 2 spaces a level, as the Lua manual and most Lua code do
  (lua-ts-indent-offset 2)
  :hook (lua-ts-mode . my/lua-ts-style)
  :bind (:map lua-ts-mode-map
         ("C-c C-d m" . my/lua-doc-at-point)))

;; F6 switches every language between the house style above (what Claude
;; writes) and Emacs's own defaults for its tree-sitter mode, and back.
;; The house style is the my/*-style functions on the mode hooks plus the
;; indent options set in `:custom'; open buffers take the switch at once,
;; their text untouched (C-x h TAB reindents).
(use-package house-style
  :load-path "lib"
  :ensure nil
  :bind ("<f6>" . house-style-toggle)
  :custom
  (house-style-functions '(my/indent-defuns-on-close)))

(provide 'init-code)
;;; init-code.el ends here
