;;; init-evil.el --- Vim keys with Evil, optional -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Modal editing for those who come from Vim, Spacemacs or Doom.  This
;; module is optional: it loads only when ~/.personal.el says
;;
;;   (setq boot-enabled-modules '(init-evil))
;;
;; and then a restart.  What it brings:
;;
;; - Evil, Vim's keys and states, with undo through Emacs's own
;;   `undo-redo' (u and C-r).  C-u stays Emacs's universal argument,
;;   which this configuration's keys rely on (C-u F5, C-u F7, C-u M-/);
;;   scroll up with C-b.  C-z switches between Vim and Emacs keys.
;; - evil-collection: Vim keys in Magit, Dired, help, the minibuffer, the
;;   shells and most other built-in and popular modes.
;; - evil-commentary (gc), evil-surround (ys, cs, ds; S in visual) and
;;   evil-matchit (% between tags and keywords, not only brackets).
;; - A leader key, SPC in normal, visual and motion states, with
;;   which-key naming each prefix.  SPC SPC is M-x.
;;
;;   SPC f  files     f find  r recent  s save  d Dired here
;;   SPC b  buffers   b switch  k kill  i ibuffer
;;   SPC p  project   p switch  f find file  s search  d Dired  c compile
;;   SPC s  search    s this buffer  p the project
;;   SPC w  windows   w other  v split right  s split below  d delete
;;                    o only this one
;;   SPC g  git       g Magit  b blame
;;   SPC t  terminal  t eat here  s a shell here
;;   SPC c  code      c compile (F5)  d debug (F7)  b breakpoint (F9)
;;   SPC h  help      h this manual (F1)  f function  v variable  k key
;;   SPC e  Emacs     u your user file  d diff it with the template
;;                    p your personal file  r reload a module
;;   SPC q  quit      q quit Emacs
;;
;; Everything else keeps its Emacs key: F1 to F12, C-` for the commander,
;; C-c l for the code keys, M-/ for AI completion.  Buffers with keys of
;; their own (the embr browser, the Jellyfin galleries, mpv) start in
;; Emacs keys; C-z switches.  paredit stays on in Lisp buffers and works
;; in insert state.
;;
;; Your own leader keys go in lisp.d/, for example:
;;
;;   (evil-define-key 'normal 'global
;;     (kbd "<leader> o a") #'org-agenda)

;;; Code:

(use-package evil
  :ensure t
  :demand t
  :init
  ;; evil-collection sets the keys of other modes; Evil must leave them.
  (setq evil-want-keybinding nil
        evil-want-integration t
        evil-want-C-u-scroll nil
        evil-want-C-i-jump nil          ; TAB keeps indenting in a terminal
        evil-undo-system 'undo-redo
        evil-respect-visual-line-mode t
        evil-split-window-below t
        evil-vsplit-window-right t)
  :config
  ;; Buffers whose keys are their own.
  (dolist (regexp '("\\`\\*embr" "\\`\\*Jellyfin" "\\`\\*mpv"))
    (add-to-list 'evil-buffer-regexps (cons regexp 'emacs)))
  (evil-mode 1))

(use-package evil-collection
  :ensure t
  :demand t
  :after evil
  :config
  (evil-collection-init))

(use-package evil-commentary
  :ensure t
  :demand t
  :after evil
  :config
  (evil-commentary-mode 1))

(use-package evil-surround
  :ensure t
  :demand t
  :after evil
  :config
  (global-evil-surround-mode 1))

(use-package evil-matchit
  :ensure t
  :demand t
  :after evil
  :config
  (global-evil-matchit-mode 1))

;; The leader key, with which-key (built in) naming its prefixes.
(use-package which-key
  :ensure nil
  :demand t
  :after evil
  :preface
  (defvar my/evil-leader-keys
    '((" " execute-extended-command)
      ("f" "files")
      ("ff" find-file) ("fr" consult-recent-file) ("fs" save-buffer)
      ("fd" dired-jump)
      ("b" "buffers")
      ("bb" consult-buffer) ("bk" kill-current-buffer) ("bi" ibuffer)
      ("p" "project")
      ("pp" project-switch-project) ("pf" project-find-file)
      ("ps" consult-ripgrep) ("pd" project-dired) ("pc" project-compile)
      ("s" "search")
      ("ss" consult-line) ("sp" consult-ripgrep)
      ("w" "windows")
      ("ww" other-window) ("wv" split-window-right)
      ("ws" split-window-below) ("wd" delete-window)
      ("wo" delete-other-windows)
      ("g" "git")
      ("gg" magit-status) ("gb" magit-blame)
      ("t" "terminal")
      ("tt" my/terminal) ("ts" better-shell-for-current-dir)
      ("c" "code")
      ("cc" compile) ("cd" my/debug) ("cb" my/debug-breakpoint)
      ("h" "help")
      ("hh" my/readme) ("hf" describe-function) ("hv" describe-variable)
      ("hk" describe-key)
      ("e" "Emacs")
      ("eu" boot-user-file-edit) ("ed" boot-user-file-diff)
      ("ep" my/evil-personal-file) ("er" boot-reload)
      ("q" "quit")
      ("qq" save-buffers-kill-terminal))
    "The leader's keys: (KEYS COMMAND) or (PREFIX \"which-key name\").")
  (defun my/evil-personal-file ()
    "Visit `boot-personal-file'."
    (interactive)
    (find-file boot-personal-file))
  (defun my/evil-leader-key-names (keys)
    "Return KEYS, a string of characters, as `kbd' key names."
    (mapconcat (lambda (char) (if (eq char ?\s) "SPC" (char-to-string char)))
               keys " "))
  (defun my/evil-leader-setup ()
    "Bind `my/evil-leader-keys' under SPC, and name the prefixes."
    (evil-set-leader '(normal visual motion) (kbd "SPC"))
    (pcase-dolist (`(,keys ,target) my/evil-leader-keys)
      (let ((names (my/evil-leader-key-names keys)))
        (if (stringp target)
            (which-key-add-key-based-replacements (concat "SPC " names) target)
          (evil-define-key* '(normal visual motion) 'global
                            (kbd (concat "<leader> " names)) target)))))
  :config
  (setq which-key-idle-delay 0.3)
  (which-key-mode 1)
  (my/evil-leader-setup))

(provide 'init-evil)
;;; init-evil.el ends here
