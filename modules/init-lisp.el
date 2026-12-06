;;; init-lisp.el --- SLIME, paredit and crux -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Common Lisp through SLIME, structural editing with paredit, and crux for
;; ten years of muscle memory.  README.org has the same cheat sheet, longer.

;;; Code:

;; SLIME + paredit cheat sheet (SLIME 2.32, paredit 27)
;;
;; Start: M-x slime (runs sbcl)    Quit: ,quit in the REPL
;; Evaluate (in a .lisp buffer)
;;   C-x C-e     eval sexp before point   C-c C-p     ...pretty-printed
;;   C-M-x       eval top-level form      C-c C-r     eval region
;;   C-c :       eval what you type       C-c C-b     interrupt
;; Compile
;;   C-c C-c     compile top-level form   C-c C-k     compile + load file
;;   C-c M-k     compile file only        C-c C-l     load a file
;;   M-n / M-p   next / prev note         C-c M-c     clear the notes
;; Find your way around
;;   M-. / M-,   definition / go back     M-_         find uses (M-? is paredit)
;;   C-c C-w c   who calls this           C-c C-w w   what this calls
;;   C-c C-w r   who references var       C-c C-w s   who sets it
;;   C-c <       list callers             C-c >       list callees
;; Documentation and completion
;;   C-c C-d d   describe symbol          C-c C-d f   describe function
;;   C-c C-d a   apropos                  C-c C-d p   apropos in package
;;   C-c C-d h   HyperSpec for symbol     C-c C-d ~   format directives
;;   C-M-i       complete symbol          C-c C-s     fill in arguments
;; Macros, inspecting, tracing
;;   C-c C-m     macroexpand once         C-c M-m     macroexpand all
;;   C-c M-e     macrostep, in place      C-c I       inspect a value
;;   C-c C-t     toggle trace             C-c M-d     disassemble
;;   C-c C-u     undefine function
;; REPL (C-c C-z jumps there)
;;   RET         send input               C-RET       close parens, send
;;   M-p / M-n   prev / next input        M-r         search history
;;   C-c C-c     interrupt                C-c M-o     clear the REPL
;;   ,           shortcuts: ,quit ,restart-inferior-lisp ,change-package ...
;; Debugger (SLDB, opens on an error)
;;   0 1 2 ...   pick a restart           a / q       abort / quit
;;   n / p       down / up a frame        t           frame's locals
;;   v           frame's source           e / i       eval / inspect
;;   r / R       restart / return frame   C           inspect condition
;;   s / x / o   step in / over / out     c           continue
;; Inspector
;;   RET         open thing at point      l           back
;;   e           eval with * = object     . / d       source / describe
;;   q           quit
;; Threads and connections
;;   C-c C-x t   list threads             C-c C-x c   list connections
;;
;; Paredit (Emacs Lisp and Common Lisp; parens always stay balanced)
;;   C-M-f / b   forward / back a sexp    C-M-SPC     mark the sexp
;;   C-M-u / d   up back / down forward   C-M-n / p   up fwd / down back
;;   C-M-a / e   start / end of defun
;;   C-<right>   slurp next sexp in       C-<left>    barf last sexp out
;;   C-M-<left>  slurp from the left      C-M-<right> barf to the left
;;   M-(         wrap in parens           M-"         wrap in a string
;;   M-s         splice (drop parens)     M-r         raise over parent
;;   M-<up>      splice, kill before      M-<down>    splice, kill after
;;   M-S / M-J   split / join sexps       M-?         convolute
;;   C-k         kill to end, balanced    C-M-k       kill the sexp
;;   M-;         comment dwim             M-q         reindent the defun
;; .cl is Common Lisp too; Emacs knows .lisp, .lsp, .l, .ml and .asd
(use-package lisp-mode
  :ensure nil
  :mode ("\\.cl\\'" . lisp-mode))

(use-package slime
  :ensure t
  :defer t
  :preface
  ;; Emacs's own cl-indent lines every loop clause up under the first;
  ;; SLIME's indents the ones that continue another (for ... thereis,
  ;; when ... collect), as Common Lisp code is written.
  (defun my/slime-cl-indent ()
    "Indent Common Lisp as SLIME does, with or without a running Lisp."
    (unless (boundp 'lisp-loop-indent-subclauses)
      (load (expand-file-name "contrib/slime-cl-indent"
                              (file-name-directory (locate-library "slime")))
            nil t))
    (add-hook 'post-command-hook #'my/lisp-indent-finished-line nil t))
  ;; A loop clause's indentation hangs on its own keyword, which is not
  ;; typed yet when RET indents the new line; paredit's RET never goes
  ;; back to the line it finished, as electric-indent would.
  (defun my/lisp-indent-finished-line ()
    "Indent the line RET just finished again, then the new one.
For `post-command-hook'."
    (when (memq this-command '(paredit-RET newline))
      (save-excursion
        (forward-line -1)
        (unless (nth 8 (syntax-ppss (line-beginning-position)))
          (lisp-indent-line)))
      (lisp-indent-line)))
  :hook (lisp-mode . my/slime-cl-indent)
  :init (setq inferior-lisp-program "sbcl"))

;; C-c C-d d (or C-c C-d C-d): the documentation for the symbol at point,
;; as SLIME has it, in Emacs Lisp too (init-code gives it to C, C++,
;; Python and Rust).
(use-package elisp-mode
  :ensure nil
  :preface
  (defun my/describe-symbol-at-point ()
    "Describe the symbol at point, as \\[describe-symbol] would.
Without asking, like the other languages' C-c C-d d; with no known
symbol at point, ask for one."
    (interactive)
    (let ((symbol (symbol-at-point)))
      (if (and symbol (or (fboundp symbol) (boundp symbol) (facep symbol)
                          (get symbol 'variable-documentation)))
          (describe-symbol symbol)
        (call-interactively #'describe-symbol))))
  :bind (:map emacs-lisp-mode-map
         ("C-c C-d d"   . my/describe-symbol-at-point)
         ("C-c C-d C-d" . my/describe-symbol-at-point)
         :map lisp-interaction-mode-map
         ("C-c C-d d"   . my/describe-symbol-at-point)
         ("C-c C-d C-d" . my/describe-symbol-at-point)))

(use-package ielm
  :ensure nil
  :defer t
  :bind (:map ielm-map
         ("C-c C-d d"   . my/describe-symbol-at-point)
         ("C-c C-d C-d" . my/describe-symbol-at-point)))

;; Structural editing, just in case: Emacs Lisp and Common Lisp only.
(use-package paredit
  :ensure t
  :defer t
  :init
  ;; emacs lisp
  (add-hook 'emacs-lisp-mode-hook                  #'enable-paredit-mode)
  (add-hook 'eval-expression-minibuffer-setup-hook #'enable-paredit-mode)
  (add-hook 'ielm-mode-hook                        #'enable-paredit-mode)
  (add-hook 'lisp-interaction-mode-hook            #'enable-paredit-mode)
  ;; common lisp
  (add-hook 'lisp-mode-hook                        #'enable-paredit-mode))

;; Ten years of muscle memory.
(use-package crux
  :ensure t
  :defer t
  :bind (("C-g"     . crux-keyboard-quit-dwim)
         ("C-a"     . crux-move-beginning-of-line)

         ("C-o"     . crux-smart-open-line)

         ("C-<tab>" . crux-other-window-or-switch-buffer)
         ("C-x C-o" . crux-other-window-or-switch-buffer)
         ("C-c C-o" . crux-other-window-or-switch-buffer)

         ("C-c d"   . crux-duplicate-current-line-or-region)
         ("C-c D"   . crux-duplicate-and-comment-current-line-or-region)

         ("C-c k"   . crux-kill-whole-line)
         ("C-c C-k" . crux-kill-whole-line)))

(provide 'init-lisp)
;;; init-lisp.el ends here
