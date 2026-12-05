;;; early-init.el --- Early Initialization file for Emacs -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Disable package.el as early as possible for elpaca
;;

;;; Code:

(setq package-enable-at-startup nil)

(unless emacs-build-time
  (setq emacs-build-time (current-time)))

;;; early-init.el ends here
