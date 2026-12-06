;;; early-init.el --- Early Initialization file for Emacs -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Disable package.el as early as possible for elpaca, and raise the
;; garbage collection threshold before init runs.
;;

;;; Code:

(setq package-enable-at-startup nil)

;; Collect garbage after 100 MB instead of 800 KB: fewer pauses, during
;; startup and with the commander's stream and MCP traffic.
(setq gc-cons-threshold (* 100 1000 1000))

;;; early-init.el ends here
