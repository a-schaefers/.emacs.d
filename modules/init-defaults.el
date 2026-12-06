;;; init-defaults.el --- better-defaults, built-ins, global keys, server -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; technomancy's better-defaults first, then the built-in settings it doesn't
;; cover and my global keys.  Loads before Elpaca so everything after it can
;; override it.

;;; Code:

;; technomancy's better-defaults first, so everything after can override it.
;; It turns on ido unless vertico is already active, and Elpaca only starts
;; vertico after init, so turn ido straight back off: vertico is the UI.
(use-package better-defaults
  :load-path "lib"
  :ensure nil
  :demand t
  :config (ido-mode -1))

;; Built-in settings better-defaults doesn't cover, and my global keys.
(use-package emacs
  :ensure nil
  :preface
  (defun my/edit-init-file ()
    "Open init.el, the module manifest."
    (interactive)
    (find-file (expand-file-name "init.el" user-emacs-directory)))
  (defvar org-return-follows-link)
  (defun my/readme ()
    "Show README.org, the manual of this configuration, read-only.
In it, RET follows a link, and \\[my/readme] puts back the buffer it
was called from."
    (interactive)
    (let ((file (expand-file-name "README.org" user-emacs-directory)))
      (if (and buffer-file-name (file-equal-p buffer-file-name file))
          (quit-window)
        (find-file-read-only file)
        (setq-local org-return-follows-link t))))
  :init
  (setq use-short-answers t                ; y/n, never "yes"/"no"
        ;; packages' native-compile warnings go to the log, not a window
        native-comp-async-report-warnings-errors 'silent
        ;; minibuffer, as the Vertico README recommends
        enable-recursive-minibuffers t
        read-extended-command-predicate #'command-completion-default-include-p
        minibuffer-prompt-properties '(read-only t cursor-intangible t face minibuffer-prompt)
        ;; a file keeps the ending it has: better-defaults would add a
        ;; final newline, and some modes copy the mode- variable
        require-final-newline nil
        mode-require-final-newline nil
        ;; Elpaca builds symlink into ~/repos: open the real file, no asking
        vc-follow-symlinks t
        ;; refuse bad TLS certificates instead of warning and connecting
        gnutls-verify-error t
        gnutls-min-prime-bits 2048
        ;; bigger reads from processes (the commander's stream, MCP, comint)
        read-process-output-max (* 1024 1024)
        ;; sudo and TRAMP passwords are remembered for the session
        password-cache-expiry nil
        ;; ! in Dired opens the file in its desktop application
        dired-guess-shell-alist-user '(("" "xdg-open &")))
  (add-hook 'minibuffer-setup-hook #'cursor-intangible-mode)
  (global-auto-revert-mode 1)              ; show files the AI edits on disk
  (recentf-mode 1)                         ; for my/recentf-vertico (init-completion)
  (delete-selection-mode 1)                ; typing replaces the selection
  (global-goto-address-mode 1)             ; URLs are clickable everywhere
  (electric-pair-mode 1)                   ; close brackets (paredit's own in Lisp)
  ;; $EDITOR is emacsclient (see init-env), so serve it.  The first Emacs
  ;; takes the usual socket; another gets its own, and points emacsclient in
  ;; its own shells at it, so files open in the Emacs you are in.  An
  ;; Emacs already serving keeps its socket when this module is loaded
  ;; again: the server answering is then its own, and a new name would
  ;; cut off every shell and tool that holds the old one.
  (require 'server)
  (unless (process-live-p server-process)
    (when (server-running-p)
      (setq server-name (format "server-%d" (emacs-pid))))
    (server-start))
  (setenv "EMACS_SOCKET_NAME" (expand-file-name server-name server-socket-dir))
  :bind (("<f1>"      . my/readme)        ; help stays on C-h
         ("C-c i"     . my/edit-init-file)
         ;; windows: C-x 1/2/3/0 on one key
         ("C-1"       . delete-other-windows)
         ("C-2"       . split-window-below)
         ("C-3"       . split-window-right)
         ("C-0"       . delete-window)
         ;; resize with Shift + arrows
         ("S-<right>" . enlarge-window-horizontally)
         ("S-<left>"  . shrink-window-horizontally)
         ("S-<down>"  . shrink-window-vertically)
         ("S-<up>"    . enlarge-window-vertically)))

(provide 'init-defaults)
;;; init-defaults.el ends here
