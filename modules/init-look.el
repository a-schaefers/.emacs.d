;;; init-look.el --- the look: fonts, themes, layout, mode and header lines -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; A modern editor's look, kept in one place.  Layout ideas from NANO
;; Emacs (room to breathe, no chrome, quiet lines), colors from
;; Protesilaos Stavrou's Ef themes and type from his Aporetic fonts.
;;
;;   F8          dark (ef-dream) <-> light (ef-reverie); the old theme is
;;               disabled completely before the new one loads
;;   M-x ef-themes-select   try another Ef theme
;;
;; Icons need their font once; it is fetched on first use when missing
;; (M-x nerd-icons-install-fonts does it by hand).

;;; Code:

;;;; Frame, type and theme

(use-package themeit
  :load-path "lib"
  :ensure nil
  :demand t
  :init
  (setq themeit/font "Aporetic Sans Mono"  ; falls back to Monospace
        themeit/font-size 120
        themeit/theme-builtin nil          ; the Ef themes below instead
        themeit/alpha-background nil      ; opaque: video and recordings
        themeit/startup-screen nil      ; the emacs-os commander (init-ai) instead
        themeit/kill-scratch t
        themeit/line-numbers nil
        themeit/hl-line t
        themeit/blink-cursor t
        themeit/context-menu nil
        themeit/minimal-ui t            ; spacious-padding brings fringes back
        themeit/frame-size t
        themeit/frame-width 150
        themeit/frame-height 40
        themeit/scratch-mode 'fundamental-mode
        themeit/silent-bell t
        themeit/scroll-step 1))

;; Type: a thin bar cursor, a little air between lines, Aporetic Sans for
;; prose (the Ef themes keep code, tables and code blocks in the mono),
;; and color emoji from Noto Color Emoji.
(use-package faces
  :ensure nil
  :demand t
  :preface
  (defun my/look-fonts (&rest _)
    "Set the code, prose and fixed-pitch font families.
Run again after each theme loads, since a theme recomputes faces."
    (when (find-font (font-spec :name themeit/font))
      (set-face-attribute 'default nil
                          :family themeit/font :height themeit/font-size))
    (set-face-attribute 'variable-pitch nil :family "Aporetic Sans")
    (set-face-attribute 'fixed-pitch nil :family "Aporetic Sans Mono"))
  (defun my/prose-pitch ()
    "Use the proportional font in prose buffers, never in YAML and kin."
    (when (derived-mode-p '(org-mode markdown-mode markdown-ts-mode
                            message-mode wl-draft-mode mime-view-mode))
      (variable-pitch-mode 1)))
  (defun my/prose-pitch-in-text-mode ()
    "Use the proportional font in plain `text-mode' only."
    (when (eq major-mode 'text-mode)
      (variable-pitch-mode 1)))
  :init
  (setq-default cursor-type '(bar . 2)
                line-spacing 0.12)
  (my/look-fonts)
  (set-fontset-font t 'emoji (font-spec :family "Noto Color Emoji") nil
                    'prepend)
  (add-hook 'enable-theme-functions #'my/look-fonts)
  :hook (((org-mode markdown-mode markdown-ts-mode message-mode
           wl-draft-mode mime-view-mode) . my/prose-pitch)
         (text-mode . my/prose-pitch-in-text-mode)))

;; The Ef themes: legible, colorful, built on the Modus themes.  Dark is
;; the default; F8 switches to the light sibling and back.
(use-package ef-themes
  :ensure t
  :demand t
  :bind ("<f8>" . my/theme-toggle)
  :init
  (defvar my/theme-dark 'ef-dream
    "The dark theme, loaded at startup.")
  (defvar my/theme-light 'ef-reverie
    "The light theme \\[my/theme-toggle] switches to.")
  :config
  ;; The Ef themes read the Modus options: code, tables and code blocks
  ;; stay in the mono font where prose is proportional.
  (setq modus-themes-mixed-fonts t)
  (defun my/theme-load (theme)
    "Disable every enabled theme, then load THEME.
Nothing of the old theme is left to mix with the new one."
    (mapc #'disable-theme custom-enabled-themes)
    (load-theme theme t))
  (defun my/theme-toggle ()
    "Switch between `my/theme-dark' and `my/theme-light'."
    (interactive)
    (my/theme-load (if (memq my/theme-dark custom-enabled-themes)
                       my/theme-light
                     my/theme-dark))
    (message "Theme: %s" (car custom-enabled-themes)))
  (my/theme-load my/theme-dark))

;; Room to breathe, as NANO does: padding at the frame's edge and around
;; the mode and header lines, thin 1px lines between windows, and slim
;; fringes for the diff-hl gutter.
(use-package spacious-padding
  :ensure t
  :demand t
  :custom
  (spacious-padding-widths '( :internal-border-width 24
                              :header-line-width 4
                              :mode-line-width 4
                              :custom-button-width 3
                              :tab-width 4
                              :right-divider-width 1
                              :scroll-bar-width 8
                              :fringe-width 8))
  :config
  (spacious-padding-mode 1))

;; The window title: the buffer and the app, without the hostname.
(use-package frame
  :ensure nil
  :custom
  (frame-title-format '("%b - Emacs"))
  (icon-title-format '("%b - Emacs")))

;;;; Motion

;; Smooth, pixel-precise scrolling with momentum, PageUp/PageDown too.
(use-package pixel-scroll
  :ensure nil
  :demand t
  :custom
  (pixel-scroll-precision-use-momentum t)
  (pixel-scroll-precision-interpolate-page t)
  :config
  (pixel-scroll-precision-mode 1))

;; Flash the line the cursor lands on: after jumps, searches, window
;; switches and whatever the AI does over MCP, so it is easy to follow.
(use-package pulsar
  :ensure t
  :demand t
  :custom
  (pulsar-pulse-on-window-change t)
  :hook ((next-error xref-after-jump xref-after-return consult-after-jump
          imenu-after-jump) . pulsar-pulse-line)
  :config
  (pulsar-global-mode 1))

;;;; Code

;; All of tree-sitter's highlighting: function calls, properties,
;; operators and brackets get their own colors, as in modern editors.
(use-package treesit
  :ensure nil
  :defer t
  :custom
  (treesit-font-lock-level 4))

;; Changed lines in the gutter, as thin bars: added, changed, deleted
;; since the last commit, updated as you type and after Magit acts; in
;; dired, each file's state.  Review starts in the buffer.
(use-package diff-hl
  :ensure t
  :hook ((elpaca-after-init . global-diff-hl-mode)
         (global-diff-hl-mode . diff-hl-flydiff-mode)
         (dired-mode . diff-hl-dired-mode)
         (magit-post-refresh . diff-hl-magit-post-refresh))
  :custom
  (diff-hl-draw-borders nil)
  (diff-hl-fringe-bmp-function #'my/diff-hl-bar)
  :preface
  (defun my/diff-hl-bar (_type _pos)
    "Return the fringe bitmap for every diff-hl change: a thin bar."
    'my/diff-hl-bar)
  :config
  (define-fringe-bitmap 'my/diff-hl-bar [#b11100000] nil nil '(center t)))

;;;; Tab bar

;; Workspaces, as a modern app's top bar: each tab keeps its own window
;; layout, named after its project (or its buffer), with an icon.  Tabs
;; on the left; on the right the global status the mode line used to
;; carry (the commander's unseen replies, the playing track) and a clock.
;;
;;   C-x t p p        open a project in a new tab
;;   C-x t t KEYS     run any command in a new tab (C-x t t C-x g: review
;;                    in Magit, then C-x t 0 puts the old layout back)
;;   C-<next>/<prior>     next / previous tab, as in browsers
;;   C-S-<next>/<prior>   move the tab right / left
;;   C-x t r          rename it; C-x t 0 close it; C-x t RET pick one
;;   C-x t 2          new tab
;;
;; With the mouse: + after the tabs opens one, x on a tab (or
;; a middle click on any tab) closes it, the wheel goes through them and
;; dragging a tab moves it.
;;   C-c <left>/<right>   undo / redo window layout changes in this tab
(use-package tab-bar
  :ensure nil
  :demand t
  :bind (("C-<next>"    . tab-next)
         ("C-<prior>"   . tab-previous)
         ("C-S-<next>"  . tab-bar-move-tab)
         ("C-S-<prior>" . tab-bar-move-tab-backward))
  :custom
  (tab-bar-show t)
  (tab-bar-close-button-show t)
  (tab-bar-tab-hints nil)
  (tab-bar-separator "")                ; tabs side by side, no gap
  (tab-bar-new-tab-to 'rightmost)
  (tab-bar-auto-width-max '((200) 20))
  (tab-bar-format '(tab-bar-format-tabs my/tab-bar-format-add-tab
                    tab-bar-format-align-right tab-bar-format-global))
  (tab-bar-tab-name-function #'my/tab-bar-name)
  ;; The close button comes last, so tab-bar widens a tab before it and
  ;; the button sits at the tab's right end.
  (tab-bar-tab-name-format-functions '(my/tab-bar-pad
                                       tab-bar-tab-name-format-close-button
                                       my/tab-bar-look))
  :preface
  (defvar-local my/tab-bar--project nil
    "This buffer's project name for the tab bar, as (DIRECTORY . NAME).")
  (defun my/tab-bar--project-name ()
    "Return the current buffer's project name, or nil; cached per directory."
    (unless (equal (car my/tab-bar--project) default-directory)
      (setq my/tab-bar--project
            (cons default-directory
                  (when-let* ((project (project-current nil)))
                    (project-name project)))))
    (cdr my/tab-bar--project))
  (defun my/tab-bar-name ()
    "Name the current tab after its project, else after its buffer."
    (with-current-buffer (window-buffer (or (minibuffer-selected-window)
                                            (selected-window)))
      (let ((project (my/tab-bar--project-name)))
        (concat (cond ((not (fboundp 'nerd-icons-icon-for-buffer)) "")
                      (project (concat (nerd-icons-octicon "nf-oct-repo") " "))
                      (t (concat (nerd-icons-icon-for-buffer) " ")))
                (or project (buffer-name))))))
  (defun my/tab-bar-buttons ()
    "Draw the close and new tab buttons as icons, once icons can load."
    (when (require 'nerd-icons nil t)
      (setq tab-bar-close-button
            (propertize (concat " " (nerd-icons-codicon "nf-cod-close"
                                                         :height 0.6)
                                " ")
                        'close-tab t :help "Close tab")
            tab-bar-new-button
            (concat "  " (nerd-icons-codicon "nf-cod-add" :height 0.9) "  "))))
  (defun my/tab-bar-format-add-tab ()
    "Return the new tab button, on the bar, as tall as the tabs."
    (when tab-bar-new-button
      `((add-tab menu-item
                 ,(propertize (concat " " (my/tab-bar-strut) tab-bar-new-button)
                              'face `(:background ,(face-background 'tab-bar nil t)))
                 tab-bar-new-tab :help "New tab"))))
  (defvar my/tab-bar-height 2.0
    "Height of the tab bar, in lines of its font; the mode line's.")
  (defun my/tab-bar-strut ()
    "Return an invisible, zero-width space as tall as the tab bar.
It makes the bar tall without a box, whose border would not match the
tab's color in a translucent frame, with the text centered in it."
    (if-let* ((font (face-font 'tab-bar))  ; none in a terminal
              (info (font-info font)))
        (let* ((extra (* (aref info 3) (- my/tab-bar-height 1) 0.5))
               (ascent (/ (+ (aref info 8) extra)
                          (* (aref info 3) my/tab-bar-height))))
          (propertize " " 'display `(space :width 0 :height ,my/tab-bar-height
                                           :ascent ,(round (* 100 ascent)))))
      ""))
  (defun my/tab-bar-pad (name _tab _i)
    "Pad NAME, a tab's name, so tabs read as buttons, and make it tall.
The strut is not first: tab-bar widens a tab with copies of its first
character."
    (concat " " (my/tab-bar-strut) " " name " "))
  (defun my/tab-bar-look (name tab _i)
    "Give NAME the look of TAB: the current tab stands out.
The current tab takes the buffer's background, bold; the others are
dim on the bar.  No hover highlight: Emacs redraws a highlighted tab
in one face, which would draw its icons in the text font and widen it.
The look lives in the name rather than in the tab
faces, which spacious-padding and the theme box, and follows the theme
as it is drawn."
    (add-face-text-property
     0 (length name)
     (if (eq (car tab) 'current-tab)
         `(:background ,(face-background 'default nil t)
           :foreground ,(face-foreground 'default nil t)
           :weight bold)
       `(:background ,(face-background 'tab-bar nil t)
         :foreground ,(face-foreground 'shadow nil t)))
     t name)
    name)
  :hook (elpaca-after-init . my/tab-bar-buttons)
  :config
  ;; Some modes track the mouse; moving it over the bar would then
  ;; complain that <tab-bar> <mouse-movement> is undefined.
  (keymap-set tab-bar-map "<mouse-movement>" #'ignore)
  (tab-bar-mode 1)
  (tab-bar-history-mode 1))

;; The clock at the right of the tab bar.
(use-package time
  :ensure nil
  :demand t
  :custom
  (display-time-format "%a %e %b  %H:%M")
  (display-time-default-load-average nil)
  (display-time-mail-string "")
  :config
  (display-time-mode 1))

;;;; Mode and header lines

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

;; Breadcrumbs in the header line of a file's buffer, as IDEs show them:
;; project > dir > dir > file > function.  The function comes from
;; which-func, which updates when Emacs is idle, never per keystroke.
(use-package which-func
  :ensure nil
  :demand t
  :custom
  (which-func-display 'none)         ; shown in the breadcrumbs instead
  :preface
  (defvar my/breadcrumbs-depth 3
    "How many directories above the file the breadcrumbs show.")
  (defvar-local my/breadcrumbs--cache nil
    "The breadcrumbs path of this buffer, as (FILE . STRING).")
  (defun my/breadcrumbs-path ()
    "Return the breadcrumbs of the current file: its project and path.
Computed once per file name, not at each redisplay."
    (unless (equal (car my/breadcrumbs--cache) buffer-file-name)
      (setq my/breadcrumbs--cache
            (cons buffer-file-name (my/breadcrumbs--compute))))
    (cdr my/breadcrumbs--cache))
  (defun my/breadcrumbs--compute ()
    "Compute the breadcrumbs path of the current file."
    (let* ((file buffer-file-name)
           (project (project-current))
           (root (if project (project-root project) default-directory))
           (dirs (butlast (file-name-split (file-relative-name file root))))
           (shown (last dirs my/breadcrumbs-depth))
           (separator (propertize " \u203a " 'face 'shadow)))
      (concat (when project
                (concat (propertize (file-name-nondirectory
                                     (directory-file-name root))
                                    'face 'shadow)
                        separator))
              (when (> (length dirs) (length shown))
                (concat (propertize "\u2026" 'face 'shadow) separator))
              (mapconcat (lambda (dir)
                           (concat (propertize dir 'face 'shadow) separator))
                         shown)
              (when (fboundp 'nerd-icons-icon-for-file)
                (concat (nerd-icons-icon-for-file file) " "))
              (propertize (file-name-nondirectory file) 'face 'bold))))
  (defun my/breadcrumbs ()
    "Return the header line: the file's breadcrumbs and its function."
    (let ((function (format-mode-line which-func-current)))
      (concat " " (my/breadcrumbs-path)
              (unless (string-empty-p function)
                (concat (propertize " \u203a " 'face 'shadow)
                        (propertize function
                                    'face 'font-lock-function-name-face))))))
  (defun my/breadcrumbs-maybe ()
    "Show breadcrumbs in the header line when this buffer visits a file."
    (when (and buffer-file-name (null header-line-format))
      (setq header-line-format '(:eval (my/breadcrumbs)))))
  :hook ((prog-mode conf-mode text-mode) . my/breadcrumbs-maybe)
  :config
  ;; Nothing, rather than "n/a", outside a function.  (Set here: given
  ;; to `:custom', this one keeps its default.)
  (setq which-func-unknown "")
  (which-function-mode 1))

;;;; Icons

(use-package nerd-icons
  :ensure t
  :defer t
  :config
  ;; Fetch the icon font the first time icons are wanted without it.
  (when (and (display-graphic-p)
             (not (find-font (font-spec :name nerd-icons-font-family))))
    (nerd-icons-install-fonts t)))

;; Icons in dired.
(use-package nerd-icons-dired
  :ensure t
  :hook (dired-mode . nerd-icons-dired-mode))

;;;; Completion

;; Notes beside each candidate: a command's key and docstring, a file's
;; size and date, a buffer's mode.  With icons, as in dired.
(use-package marginalia
  :ensure t
  :demand t
  :config
  (marginalia-mode 1))

(use-package nerd-icons-completion
  :ensure t
  :after marginalia
  :demand t                         ; :hook alone would defer it forever
  ;; marginalia-mode is already on when this loads: turn icons on here,
  ;; and let the hook follow marginalia-mode from then on.
  :hook (marginalia-mode . nerd-icons-completion-marginalia-setup)
  :config
  (nerd-icons-completion-mode 1))

;; A command palette: prompts open in a floating box at the frame's
;; center.  Searches that preview in the buffer (C-s, ripgrep) keep the
;; minibuffer at the bottom, so the box never hides what they show.
;;
;; Declared once vertico has loaded: init-completion declares vertico,
;; and Elpaca refuses a package during init that something else has
;; already queued as a dependency.
(use-package vertico
  :ensure nil
  :defer t
  :config
  (use-package vertico-posframe
    :ensure t
    :preface
    (defun my/vertico-posframe-size (_buffer)
      "Return the palette's size: most of the frame, at most 120 columns.
Wide enough for marginalia's notes beside each candidate."
      (let ((width (min 120 (round (* 0.8 (frame-width))))))
        (list :width width :min-width width :min-height (1+ vertico-count))))
    :custom
    (vertico-posframe-size-function #'my/vertico-posframe-size)
    (vertico-posframe-border-width 1)
    (vertico-posframe-parameters '((left-fringe . 12) (right-fringe . 12)))
    (vertico-multiform-commands '((consult-line (:not posframe))
                                  (consult-line-multi (:not posframe))
                                  (consult-ripgrep (:not posframe))
                                  (consult-grep (:not posframe))
                                  (consult-imenu (:not posframe))
                                  (t posframe)))
    :config
    (vertico-multiform-mode 1)))

;;;; Prose

;; Org without the clutter: clean headings, bullets, tables, tags and
;; code blocks (README.org too).
(use-package org-modern
  :ensure t
  :hook ((org-mode . org-modern-mode)
         (org-agenda-finalize . org-modern-agenda)))

;; README.org's table of contents (the heading tagged :TOC_4_gh:): saving
;; the file writes it again, and its links, GitHub's #anchors, are
;; followed here too.
(use-package toc-org
  :ensure t
  :hook (org-mode . toc-org-mode))

(provide 'init-look)
;;; init-look.el ends here
