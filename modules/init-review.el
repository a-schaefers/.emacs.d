;;; init-review.el --- Magit, ediff, project.el and shells -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; We're code reviewers now: Magit is the IDE, project.el finds the repos,
;; eat gives a terminal where I am, better-shell-lite a shell.

;;; Code:

(defvar my/projects "~/repos"
  "Directory holding your repositories, for Magit and project.el.
Set it in `boot-personal-file' when yours live elsewhere.")

;; We're code reviewers now; this is the IDE.
(use-package magit
  :ensure t
  :defer t
  :commands (magit-status)
  :init
  (setq magit-repository-directories `((,my/projects . 1))))

;; Built-in project.el: C-x p, also on C-c p.  It learns every repo in
;; my/projects the first time it loads.  C-c p is C-x p plus my own keys:
;;
;;   C-c p s g   search the project's contents, live (consult-ripgrep)
;;               (C-x p s is still the project shell)
(use-package project
  :ensure nil
  :defer t
  :init
  (defvar-keymap my/project-map
    :doc "C-x p's project commands, plus my own keys, for C-c p."
    :parent project-prefix-map
    "s g" #'consult-ripgrep)
  (keymap-global-set "C-c p" my/project-map)
  :config
  (project-remember-projects-under my/projects))

;; ediff, Magit's too (e on a file), shows the two sides next to each
;; other.
(use-package ediff
  :ensure nil
  :defer t
  :custom
  (ediff-split-window-function #'split-window-horizontally))

;; A terminal where I am, for full-screen programs (htop, less, top, ...):
;;
;;   C-<return>      eat, a terminal in this buffer's directory
;;   C-u C-<return>  a shell there instead (better-shell-lite, below)
(use-package eat
  :ensure t
  :defer t
  :preface
  (defun my/terminal (arg)
    "Open eat, a terminal, in this buffer's directory.
With prefix argument ARG, open a shell there instead, reusing one
\(`better-shell-for-current-dir')."
    (interactive "P")
    (if arg
        (better-shell-for-current-dir)
      ;; A real terminal pages: the environment's PAGER is cat, for comint.
      (let ((process-environment (cons "PAGER=less" process-environment)))
        (eat))))
  :bind ("C-<return>" . my/terminal))

;; A shell in this buffer's directory, reusing one if it exists
;; (C-u C-<return>).
(use-package better-shell-lite
  :load-path "lib"
  :ensure nil
  :defer t
  :commands better-shell-for-current-dir
  :config
  (setq comint-scroll-to-bottom-on-output t
        comint-scroll-show-maximum-output t))

(provide 'init-review)
;;; init-review.el ends here
