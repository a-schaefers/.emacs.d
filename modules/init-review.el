;;; init-review.el --- Magit, ediff, project.el and shells -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; We're code reviewers now: Magit is the IDE, project.el finds the repos,
;; better-shell-lite gives a shell where I am.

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

;; C-<return>: a shell in this buffer's directory, reusing one if it exists.
(use-package better-shell-lite
  :load-path "lib"
  :ensure nil
  :defer t
  :bind ("C-<return>" . better-shell-for-current-dir)
  :config
  (setq comint-scroll-to-bottom-on-output t
        comint-scroll-show-maximum-output t))

(provide 'init-review)
;;; init-review.el ends here
