;;; init-completion.el --- minibuffer completion: vertico, orderless -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Vertico for the minibuffer UI, Orderless for matching.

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

(provide 'init-completion)
;;; init-completion.el ends here
