;;; init-completion.el --- minibuffer completion: vertico, orderless, consult -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Vertico for the minibuffer UI, Orderless for matching, Consult for
;; searches that update as you type.

;;; Code:

(use-package vertico
  :ensure t
  :defer t
  :preface
  (defun my/recentf-vertico ()
    "Pick a file from `recentf-list' using `completing-read'."
    (interactive)
    (unless (bound-and-true-p recentf-mode)
      (user-error "recentf-mode is not enabled"))
    (find-file
     (completing-read "Recent file: " recentf-list nil t)))
  :init (vertico-mode 1))

;; Ships inside the vertico package.
(use-package vertico-directory
  :ensure nil
  :defer t
  :after vertico
  :bind (:map vertico-map
         ("RET"   . vertico-directory-enter)
         ("DEL"   . vertico-directory-delete-char)
         ("M-DEL" . vertico-directory-delete-word))
  :hook (rfn-eshadow-update-overlay . vertico-directory-tidy))

;; History across sessions (savehist-mode) is on via better-defaults.

(use-package orderless
  :ensure t
  :defer t
  :custom
  ;; Prefix/exact matches first, then Orderless: words in any order,
  ;; each literal, regexp or flex (fuzzy).
  (completion-styles '(basic orderless))
  (completion-category-defaults nil)
  (completion-category-overrides '((file (styles partial-completion))))
  (orderless-matching-styles '(orderless-literal orderless-regexp orderless-flex)))

;; Consult: searches that update as you type, in vertico.
;;
;;   C-s / C-r   search this buffer (consult-line), every matching line
;;               previewed as you move; in it, C-s / C-r go to the next /
;;               previous match, and C-s on an empty prompt brings back
;;               the last search (isearch is still on C-M-s / C-M-r)
;;   C-c f f     find a file in the project, fuzzy as you type (ripgrep's
;;               file list; outside a project, this directory's)
;;   C-c p f     the same through project.el (C-c p is its prefix)
;;   C-c p s g   search the project's contents, live (consult-ripgrep;
;;               the key is in init-review, with project.el's)
(use-package consult
  :ensure t
  :defer t
  :preface
  (defun my/consult-line-next ()
    "Go to the next match, or bring back the last search if none is typed."
    (interactive)
    (if (string-empty-p (minibuffer-contents))
        (previous-history-element 1)
      (vertico-next)))
  (defvar-keymap my/consult-line-map
    :doc "Keys in `consult-line', for isearch habits."
    "C-s" #'my/consult-line-next
    "C-r" #'vertico-previous)
  (defun my/find-file-rg ()
    "Find a file in the current project, matching as you type.
Ripgrep lists the files (rg --files: hidden ones too, not what .gitignore
excludes), from the project root, or `default-directory' outside one."
    (interactive)
    (let* ((project (project-current))
           (default-directory (if project
                                  (project-root project)
                                default-directory))
           (files (process-lines "rg" "--files" "--hidden" "--glob" "!.git/")))
      (find-file
       (expand-file-name
        (completing-read (format "Find file in %s: "
                                 (abbreviate-file-name default-directory))
                         files nil t)))))
  :bind (("C-s"     . consult-line)
         ("C-r"     . consult-line)
         ("C-c f f" . my/find-file-rg))
  :config
  (consult-customize consult-line :keymap my/consult-line-map)
  ;; Searching text is not fuzzy: words in any order, each literal or a
  ;; regexp, but no flex, which lets "intern" match "with ... the form,
  ;; `:init'".  Files and M-x keep flex.
  (require 'orderless)
  (orderless-define-completion-style my/orderless-no-flex
    "Orderless without flex matching, for searching text."
    (orderless-matching-styles '(orderless-literal orderless-regexp)))
  (add-to-list 'completion-category-overrides
               '(consult-location (styles my/orderless-no-flex))))

(provide 'init-completion)
;;; init-completion.el ends here
