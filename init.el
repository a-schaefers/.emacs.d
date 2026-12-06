;;; init.el --- Emacs as a Lisp machine -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; The module manifest: modules/NAME.el, loaded in order.  A module that
;; fails is logged and skipped so the rest still boots.  Three places are
;; yours, outside the repository:
;;
;; - `boot-personal-file' (~/.personal.el), loaded first: who you are,
;;   your accounts and servers, and what loads (`boot-disabled-modules',
;;   `boot-disabled-packages', `boot-enabled-modules').
;; - `boot-lisp-directory' (lisp.d/), loaded last: every .el file in it,
;;   so what you write there has the last word.
;; - `boot-user-file' (lisp.d/user.el), copied from user-defaults.el on
;;   the first start: the configuration's own choices of taste, for you
;;   to keep, change or delete.
;;
;; See README.org.

;;; Code:

;;;; Boot

(defvar boot-modules-directory (locate-user-emacs-file "modules/")
  "Directory holding the modules, init-NAME.el each.")

(defvar boot-personal-file "~/.personal.el"
  "File of personal settings, loaded before the modules when it exists.
It holds what is yours rather than the config's: your name, accounts,
servers, local clones.  See personal-example.el.")

(defvar boot-lisp-directory (locate-user-emacs-file "lisp.d/")
  "Directory of your own Lisp, loaded after every module.
Each .el file in it is loaded in alphabetical order, so what it sets
has the last word.  The directory is outside the repository.")

(defvar boot-user-template (locate-user-emacs-file "user-defaults.el")
  "The template of `boot-user-file', in the repository.")

(defvar boot-user-file (expand-file-name "user.el" boot-lisp-directory)
  "Your user file, copied from `boot-user-template' when missing.
It loads with the rest of `boot-lisp-directory', after the modules.
After an update, \[boot-user-file-diff] compares it with the template.")

(defvar boot-disabled-modules nil
  "Modules of the manifest that `boot' skips, a list of symbols.
Set it in `boot-personal-file', for example to (init-media init-comms).")

(defvar boot-disabled-packages nil
  "Packages whose `use-package' forms do nothing, a list of symbols.
Set it in `boot-personal-file'.  A form for a package in this list is
skipped as if it had `:if' nil: nothing is configured, bound or loaded.
Elpaca still installs a package that the form `:ensure's.")

(defvar boot-optional-modules '(init-evil)
  "Modules of the manifest that load only when asked for.
`boot' skips them unless they are in `boot-enabled-modules'.")

(defvar boot-enabled-modules nil
  "Modules of `boot-optional-modules' to load, a list of symbols.
Set it in `boot-personal-file', for example to (init-evil).")

(defvar boot-skipped nil
  "Modules of the manifest that `boot' did not load, in order.")

(defvar boot-log nil
  "Modules loaded by `boot', in order.
Each element is (MODULE SECONDS ERROR); ERROR is nil when MODULE loaded.")

(defvar boot--after-load nil
  "Alist of (MODULE . FUNCTIONS) that MODULE added to `after-load-alist'.
`boot-reload' removes them before it evaluates MODULE again.")

(defun boot--file (module)
  "Return the file name, without extension, of MODULE.
The module `personal' is `boot-personal-file'; a module named
lisp.d/NAME is NAME.el in `boot-lisp-directory'."
  (let ((name (symbol-name module)))
    (cond ((eq module 'personal)
           (file-name-sans-extension (expand-file-name boot-personal-file)))
          ((string-prefix-p "lisp.d/" name)
           (expand-file-name (substring name (length "lisp.d/"))
                             boot-lisp-directory))
          (t (expand-file-name name boot-modules-directory)))))

(defun boot--after-load-functions ()
  "Return every function waiting in `after-load-alist'."
  (apply #'append (mapcar (lambda (elt) (copy-sequence (cdr elt)))
                          after-load-alist)))

(defun boot--settle ()
  "Run the `use-package' forms Elpaca has queued, once Elpaca is loaded.
With `:ensure', Elpaca queues the whole form, `:init' included, and
would otherwise run it later, from a timer or at the end of init."
  (when (fboundp 'elpaca-wait)
    (elpaca-wait)))

(defun boot--track (module function)
  "Call FUNCTION to evaluate MODULE, then run what it queued in Elpaca.
Record what MODULE added to `after-load-alist' in `boot--after-load'."
  (let ((before (boot--after-load-functions))
        (added nil))
    (unwind-protect
        (progn
          (funcall function)
          (boot--settle))
      (dolist (f (boot--after-load-functions))
        (unless (memq f before)
          (push f added)))
      (setf (alist-get module boot--after-load) added))))

(defun boot--forget (module)
  "Remove from `after-load-alist' what MODULE added there last time.
`eval-after-load' drops only an `equal' duplicate, so without this an
edited `:config' would run in its old and new versions."
  (let ((old (alist-get module boot--after-load)))
    (dolist (elt after-load-alist)
      (let ((keep nil))
        (dolist (f (cdr elt))
          (unless (memq f old)
            (push f keep)))
        (setcdr elt (nreverse keep))))))

(defun boot--defvars (file)
  "Return the variables FILE gives a value with a top-level `defvar'."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((vars nil))
      (condition-case nil
          (while t
            (let ((form (read (current-buffer))))
              (when (and (eq (car-safe form) 'defvar) (cddr form))
                (push (cadr form) vars))))
        (end-of-file nil))
      vars)))

(defun boot--unbind (vars)
  "Make the default values of VARS void and return the old ones.
The result is an alist of (VAR . VALUE) for the VARS that were bound."
  (let ((old nil))
    (with-temp-buffer               ; no buffer-local bindings here
      (dolist (var vars)
        (when (default-boundp var)
          (push (cons var (default-value var)) old)
          (makunbound var))))
    old))

(defun boot--record (module function)
  "Call FUNCTION to load MODULE; record its time and error in `boot-log'.
An error is shown as a warning and does not stop the boot."
  (let ((start (float-time))
        (err nil))
    (condition-case e
        (boot--track module function)
      (error
       (setq err e)
       (display-warning 'boot (format "Module %s failed: %S" module e) :error)))
    (setq boot-log (append boot-log
                           (list (list module (- (float-time) start) err))))))

(defun boot-wanted-p (module)
  "Return t if `boot' should load MODULE.
A module in `boot-disabled-modules' is not wanted, nor one in
`boot-optional-modules' that is missing from `boot-enabled-modules'."
  (and (not (memq module boot-disabled-modules))
       (or (not (memq module boot-optional-modules))
           (memq module boot-enabled-modules))
       t))

(defun boot-loaded-p (module)
  "Return t if MODULE was loaded by `boot' without an error."
  (let ((entry (assq module boot-log)))
    (and entry (null (nth 2 entry)))))

(defun boot--load (module)
  "Load MODULE, recording it in `boot-log', unless it is not wanted.
A module that is not wanted (see `boot-wanted-p') goes to `boot-skipped'."
  (if (boot-wanted-p module)
      (boot--record module (lambda () (require module (boot--file module))))
    (setq boot-skipped (append boot-skipped (list module)))))

(defun boot--package-wanted (name _args)
  "Return the `:if' that skips NAME's form when NAME is disabled.
For `use-package-defaults': see `boot-disabled-packages'."
  `(not (memq ',name boot-disabled-packages)))

(defun boot--no-if-p (_name args)
  "Return t if the `use-package' keyword list ARGS has no `:if'."
  (not (plist-member args :if)))

(defun boot-disable-packages ()
  "Make `use-package' honor `boot-disabled-packages'.
Each form without its own `:if' gets one that tests the list."
  (require 'use-package)
  (add-to-list 'use-package-defaults
               (list :if #'boot--package-wanted #'boot--no-if-p)
               t))

(defun boot-personal ()
  "Load `boot-personal-file' when it exists, logged as `personal'.
It loads before Elpaca, so it only sets variables and hooks: no
`use-package' with `:ensure'.  The modules leave its variables alone."
  (when (file-exists-p boot-personal-file)
    (boot--record 'personal
                  (lambda () (load (boot--file 'personal) nil t)))))

(defun boot--user-file-ensure ()
  "Create `boot-lisp-directory' and `boot-user-file' when missing.
The user file starts as a copy of `boot-user-template'."
  (make-directory boot-lisp-directory t)
  (unless (or (file-exists-p boot-user-file)
              (not (file-exists-p boot-user-template)))
    (copy-file boot-user-template boot-user-file)
    (message "Wrote %s from %s" boot-user-file
             (file-name-nondirectory boot-user-template))))

(defun boot-lisp ()
  "Load every .el file of `boot-lisp-directory', after the modules.
Each is logged in `boot-log' as lisp.d/NAME and can be reloaded with
\[boot-reload].  `boot-user-file' is created first when missing."
  (boot--user-file-ensure)
  (dolist (file (directory-files boot-lisp-directory nil "\\`[^.].*\\.el\\'"))
    (let ((module (intern (concat "lisp.d/" (file-name-sans-extension file)))))
      (boot--record module
                    (lambda () (load (boot--file module) nil t))))))

(defun boot-user-file-edit ()
  "Visit `boot-user-file', creating it from the template when missing."
  (interactive)
  (boot--user-file-ensure)
  (find-file boot-user-file))

(defun boot-user-file-diff ()
  "Compare `boot-user-file' with `boot-user-template' in ediff.
Do it after updating the configuration, to take what is new."
  (interactive)
  (boot--user-file-ensure)
  (ediff-files boot-user-file boot-user-template))

(defmacro boot (&rest modules)
  "Load MODULES, symbols naming modules/MODULE.el, in order.
Each module's queued Elpaca forms run before the next module loads."
  `(progn ,@(mapcar (lambda (m) `(boot--load ',m)) modules)))

(defun boot-reload (module)
  "Evaluate MODULE, a symbol naming modules/MODULE.el, again.
MODULE `personal' is `boot-personal-file', and lisp.d/NAME is a file
of `boot-lisp-directory'.  What happens, tested in the
running Emacs:

- The file is loaded, so its top-level forms run again, in order.
- A top-level `defvar' with a value is reset to it, as \\[eval-defun]
  does.  A `defvar' inside another form, and a `defcustom', keep their
  current values.
- Elpaca queues each `use-package' form with `:ensure', `:init'
  included.  `boot-reload' waits for Elpaca to run them, whether it is
  called with \\[execute-extended-command] or from Lisp, so they are
  done when it returns.
- `:init', `:bind', `:hook' and `:custom' apply again at once.
- `:config' runs again at once when its package is loaded.  When the
  package is not loaded yet, the new `:config' replaces the one MODULE
  queued before and runs once, when the package loads.
- Only MODULE's forms run; the packages' own code is not reloaded.
- Reloading adds and changes, it never removes: a key binding, hook or
  mode deleted from MODULE stays in effect until Emacs restarts."
  (interactive
   (list (intern (completing-read "Reload module: "
                                  (mapcar (lambda (entry) (symbol-name (car entry)))
                                          boot-log)
                                  nil t))))
  (let* ((file (boot--file module))
         (old (boot--unbind (boot--defvars (concat file ".el")))))
    (boot--forget module)
    (unwind-protect
        (boot--track module (lambda () (load file nil nil nil t)))
      ;; A failed load must not leave a variable void.
      (dolist (cell old)
        (unless (default-boundp (car cell))
          (set-default (car cell) (cdr cell)))))
    (message "Reloaded module %s" module)))

;;;; Modules

(boot-personal)
(boot-disable-packages)

(boot init-defaults
      init-elpaca
      init-look
      init-env
      init-completion
      init-review
      init-code
      init-web
      init-langs
      init-lsp
      init-dap
      init-lisp
      init-comms
      init-media
      init-ai
      init-evil)                        ; optional: `boot-enabled-modules'

;;;; Your Lisp, last

(boot-lisp)

;;; init.el ends here
