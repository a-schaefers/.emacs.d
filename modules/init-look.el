;;; init-look.el --- font, theme, frame and UI (themeit) -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; UI settings through lib/themeit.el.

;;; Code:

(use-package themeit
  :load-path "lib"
  :ensure nil
  :demand t
  :init
  (setq themeit/font "Monospace"
        themeit/font-size 120
        themeit/theme-builtin t
        themeit/theme 'modus-operandi
        themeit/alpha-background nil
        themeit/startup-screen nil      ; the emacs-os commander (init-ai) instead
        themeit/kill-scratch t
        themeit/line-numbers nil
        themeit/hl-line t
        themeit/blink-cursor t
        themeit/context-menu nil
        themeit/minimal-ui t
        themeit/frame-size t
        themeit/frame-width 150
        themeit/frame-height 40
        themeit/scratch-mode 'fundamental-mode
        themeit/silent-bell t
        themeit/scroll-step 1))

(provide 'init-look)
;;; init-look.el ends here
