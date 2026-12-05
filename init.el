;;; init.el --- Emacs as a Lisp machine -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; The module manifest: modules/init-NAME.el, loaded in order.  A module
;; that fails is logged and skipped so the rest still boots.  See README.txt.

;;; Code:

(defvar boot-log nil
  "Each module's (NAME SECONDS ERROR), in load order.")

(defmacro boot (&rest modules)
  "Load modules/init-MODULE.el for each of MODULES, logging failures."
  `(dolist (m ',modules)
     (let ((start (float-time)) err)
       (condition-case e
           (load (locate-user-emacs-file (format "modules/init-%s" m)) nil t)
         (error (setq err e)
                (display-warning 'boot (format "Module %s failed: %S" m e) :error)))
       (setq boot-log (append boot-log (list (list m (- (float-time) start) err)))))))

(boot defaults elpaca look env completion review lisp comms media ai)

;;; init.el ends here
