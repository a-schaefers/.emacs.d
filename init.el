;;; init.el --- Emacs as a Lisp machine -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; How it thinks:
;;
;;   - The AI writes the code; I review it in Magit.  It drives this Emacs
;;     over MCP (emacs-os-mcp), so it sees what I see.
;;   - When the AI needs to see more, we build an MCP tool, not install
;;     another package.  SLIME's tools were the first.
;;   - A Lisp machine, not an IDE: no LSP, no tree-sitter, no linters.
;;     For Lisp the REPL is the IDE (SLIME, paredit).
;;   - Built-ins first (project.el, transient, modus, rcirc).  A package has
;;     to earn its place, or be ten years of muscle memory (crux).
;;   - Everything is a use-package form, deferred unless it has to load at
;;     startup.
;;   - Emacs is where I live: mail, IRC, music, video and the web.
;;
;; Layout:
;;   early-init.el  package.el off for Elpaca
;;   init.el        this file: the `boot' macro and the module manifest
;;   modules/       configuration, one file per concern (init-NAME.el),
;;                  use-package forms only
;;   lib/           small local libraries, loaded with :load-path "lib":
;;                  better-defaults (technomancy's), themeit (UI),
;;                  env-manager (env vars, PATH), better-shell-lite (shells)
;;
;; `boot' loads the modules in order.  A module that fails is logged and
;; skipped, so the rest of Emacs still comes up.  `boot-log' records each
;; module's load time and error; M-x boot-reload reloads one module in the
;; running Emacs after an edit.

;;; Code:

;;;; Boot

(defvar boot-modules-directory (locate-user-emacs-file "modules/")
  "Directory holding the init-NAME.el modules.")

(defvar boot-log nil
  "Modules loaded by `boot', in order.
Each element is (MODULE SECONDS ERROR); ERROR is nil when MODULE loaded.")

(defun boot--file (module)
  "Return the file name, without extension, of MODULE."
  (expand-file-name (format "init-%s" module) boot-modules-directory))

(defun boot--load (module)
  "Load MODULE and record its time and any error in `boot-log'.
An error is shown as a warning and does not stop the boot."
  (let ((start (float-time))
        (err nil))
    (condition-case e
        (require (intern (format "init-%s" module)) (boot--file module))
      (error
       (setq err e)
       (display-warning 'boot (format "Module %s failed: %S" module e) :error)))
    (setq boot-log (append boot-log
                           (list (list module (- (float-time) start) err))))))

(defmacro boot (&rest modules)
  "Load MODULES, symbols naming modules/init-MODULE.el, in order."
  `(progn ,@(mapcar (lambda (m) `(boot--load ',m)) modules)))

(defun boot-reload (module)
  "Reload MODULE, a symbol naming modules/init-MODULE.el."
  (interactive
   (list (intern (completing-read "Reload module: "
                                  (mapcar (lambda (entry) (symbol-name (car entry)))
                                          boot-log)
                                  nil t))))
  (load (boot--file module) nil nil nil t)
  (message "Reloaded module %s" module))

;;;; Modules

(boot defaults      ; better-defaults, built-ins, global keys, server
      elpaca        ; package manager; :ensure works from here on
      look          ; font, theme, frame (themeit)
      env           ; env vars, PATH (env-manager)
      completion    ; vertico, orderless
      review        ; magit, project.el, shells
      lisp          ; slime, paredit, crux
      comms         ; wanderlust, rcirc
      media         ; emms, jellyfin, elcava, embr
      ai)           ; emacs-os-mcp

;;; init.el ends here
