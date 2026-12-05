;;; init-review.el --- Magit, project.el and shells -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; We're code reviewers now: Magit is the IDE, project.el finds the repos,
;; better-shell-lite gives a shell where I am.

;;; Code:

(defvar my/projects "~/repos"
  "Where my repositories live, for Magit and project.el.")

;; We're code reviewers now; this is the IDE.
(use-package magit
  :ensure t
  :defer t
  :commands (magit-status)
  :init
  (setq magit-repository-directories `((,my/projects . 1))))

;; Built-in project.el: C-x p, also on C-c p.  It learns every repo in
;; my/projects the first time it loads.
(use-package project
  :ensure nil
  :defer t
  :init
  (keymap-global-set "C-c p" project-prefix-map)
  :config
  (project-remember-projects-under my/projects))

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
