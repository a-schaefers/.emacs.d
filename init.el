;;; init.el --- Emacs as a Lisp machine -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; The module manifest: modules/NAME.el, loaded in order.  A module that
;; fails is logged and skipped so the rest still boots.  Personal settings
;; (name, accounts, servers) live outside the repository, in
;; `boot-personal-file', loaded first.  See README.org.

;;; Code:

;;;; Boot

(defvar boot-modules-directory (locate-user-emacs-file "modules/")
  "Directory holding the modules, init-NAME.el each.")

(defvar boot-personal-file "~/.personal.el"
  "File of personal settings, loaded before the modules when it exists.
It holds what is yours rather than the config's: your name, accounts,
servers, local clones.  See personal-example.el.")

(defvar boot-log nil
  "Modules loaded by `boot', in order.
Each element is (MODULE SECONDS ERROR); ERROR is nil when MODULE loaded.")

(defvar boot--after-load nil
  "Alist of (MODULE . FUNCTIONS) that MODULE added to `after-load-alist'.
`boot-reload' removes them before it evaluates MODULE again.")

(defun boot--file (module)
  "Return the file name, without extension, of MODULE.
The module `personal' is `boot-personal-file'."
  (if (eq module 'personal)
      (file-name-sans-extension (expand-file-name boot-personal-file))
    (expand-file-name (symbol-name module) boot-modules-directory)))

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

(defun boot--load (module)
  "Load MODULE, recording it in `boot-log'."
  (boot--record module (lambda () (require module (boot--file module)))))

(defun boot-personal ()
  "Load `boot-personal-file' when it exists, logged as `personal'.
It loads before Elpaca, so it only sets variables and hooks: no
`use-package' with `:ensure'.  The modules leave its variables alone."
  (when (file-exists-p boot-personal-file)
    (boot--record 'personal
                  (lambda () (load (boot--file 'personal) nil t)))))

(defmacro boot (&rest modules)
  "Load MODULES, symbols naming modules/MODULE.el, in order.
Each module's queued Elpaca forms run before the next module loads."
  `(progn ,@(mapcar (lambda (m) `(boot--load ',m)) modules)))

(defun boot-reload (module)
  "Evaluate MODULE, a symbol naming modules/MODULE.el, again.
MODULE `personal' is `boot-personal-file'.  What happens, tested in the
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
      init-ai)

;;; init.el ends here
