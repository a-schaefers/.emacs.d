;;; init-look.el --- font, theme, mode line, icons (themeit) -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; UI settings through lib/themeit.el; the Aporetic font and the Ef themes
;; (both by Protesilaos Stavrou), moody and minions for the mode line, and
;; nerd-icons in dired.  Icons need their font once:
;; M-x nerd-icons-install-fonts.

;;; Code:

(use-package themeit
  :load-path "lib"
  :ensure nil
  :demand t
  :init
  (setq themeit/font "Aporetic Sans Mono"  ; falls back to Monospace
        themeit/font-size 130
        themeit/theme-builtin nil          ; ef-themes below instead
        themeit/alpha-background 95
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

;; The Ef themes: legible, colorful, built on the Modus themes.
;; M-x ef-themes-select to try another.
(use-package ef-themes
  :ensure t
  :demand t
  :config
  (load-theme 'ef-dream t))

;; An elegant mode line, from the author of Magit.
(use-package moody
  :ensure t
  :demand t
  :config
  (moody-replace-mode-line-front-space)
  (moody-replace-mode-line-buffer-identification)
  (moody-replace-vc-mode))

;; Minor modes folded into one menu in the mode line.
(use-package minions
  :ensure t
  :demand t
  :config
  (minions-mode 1))

;; Icons in dired.
(use-package nerd-icons
  :ensure t
  :defer t)

(use-package nerd-icons-dired
  :ensure t
  :hook (dired-mode . nerd-icons-dired-mode))

(provide 'init-look)
;;; init-look.el ends here
