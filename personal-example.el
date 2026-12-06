;;; personal-example.el --- personal settings, outside the repository -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; Copy this to ~/.personal.el (`boot-personal-file') and fill it in.
;; init.el loads it before the modules when it exists, and the modules
;; leave these variables alone, so what you set here wins.  Every setting
;; is optional: without the file, Emacs boots with neutral defaults.
;;
;; It loads before Elpaca: set variables and hooks here, no `use-package'
;; with `:ensure'.  It decides what loads; what you change after the
;; modules goes in lisp.d/ instead, starting with lisp.d/user.el (see
;; user-defaults.el), which loads last and has the last word.  Passwords and tokens never go here; they go in
;; ~/.authinfo, which the modules read through auth-source.
;;
;; Mail has its own file, as Gnus has ~/.gnus.el: Wanderlust loads ~/.wl
;; at M-x wl.  A ~/.wl for an IMAP account:
;;
;;   (setq elmo-imap4-default-server "imap.example.com"
;;         elmo-imap4-default-port 993
;;         elmo-imap4-default-stream-type 'ssl
;;         elmo-imap4-default-authenticate-type 'clear ; plain, inside TLS
;;         elmo-imap4-default-user "you"
;;         wl-smtp-posting-server "smtp.example.com"
;;         wl-smtp-posting-port 587
;;         wl-smtp-connection-type 'starttls
;;         wl-smtp-authenticate-type "plain"
;;         wl-smtp-posting-user "you@example.com"
;;         wl-from "Your Name <you@example.com>"
;;         wl-default-folder "%INBOX"
;;         wl-draft-folder "%Drafts"
;;         wl-trash-folder "%Trash"
;;         wl-fcc "%Sent")

;;; Code:

;;;; What loads

;; Modules of init.el's manifest to skip, for example mail and media:
;; (setq boot-disabled-modules '(init-comms init-media))

;; Packages to skip: their `use-package' forms do nothing (Elpaca still
;; installs one that a form `:ensure's).  The name is the form's:
;; (setq boot-disabled-packages '(minuet spacious-padding))

;; Optional modules to load.  init-evil gives Vim keys with a SPC leader
;; (see modules/init-evil.el); it also drops crux from the user file.
;; (setq boot-enabled-modules '(init-evil))

;;;; Who you are

(setq user-full-name "Your Name"
      user-mail-address "you@example.com")

;;;; IRC (rcirc)

(setq rcirc-default-nick "you"
      rcirc-default-user-name "you"
      rcirc-default-full-name user-full-name
      rcirc-server-alist '(("irc.libera.chat"
                            :port 6697
                            :encryption tls
                            :channels ("#emacs"))))

;;;; Media and the web

(setq jellyfin-server-url "https://jellyfin.example.com"
      embr-passwd-encrypt-to "YOUR-GPG-KEY-ID")

;;;; Repositories

;; Where your repositories live, for Magit and project.el.
(setq my/projects "~/repos")

;;;; Trusted code

;; Directories whose code may be run to check it.  Language servers start
;; by themselves nowhere else (rust-analyzer runs a crate's build scripts,
;; others load what a project brings), and neither do rubocop, luacheck,
;; clippy, gcc and the Emacs Lisp byte-compiler (shellcheck, ruff and
;; pyflakes only read, and run everywhere).  Only your own code: a server
;; or a checker runs what a stranger's repository says.  Without this
;; line nothing is trusted, and C-c l l asks before it starts a server.
;; (setq trusted-content '("~/repos/" "~/.emacs.d/"))

;;;; Local clones

;; Build these packages from your own checkouts in ~/repos/NAME instead of
;; GitHub, when the checkout exists.  Name each clone without ".el": Elpaca
;; strips that suffix from a local :repo.
(defvar my/local-clones-directory "~/repos/"
  "Directory holding the local clones in `my/local-clones'.")

(defvar my/local-clones '("emacs-os-mcp" "emacs-os-commander" "jellyfin"
                          "jellyfin-emms-mpv" "mpv-canvas" "embr")
  "Packages Elpaca builds from `my/local-clones-directory'.")

(defun my/local-clone-recipe (recipe)
  "Return a :repo for RECIPE's package when it has a local clone.
For `elpaca-recipe-functions': the result is merged into RECIPE."
  (let* ((package (plist-get recipe :package))
         (dir (concat my/local-clones-directory package)))
    (when (and (member package my/local-clones)
               (file-directory-p dir))
      (list :repo dir))))

(add-hook 'elpaca-recipe-functions #'my/local-clone-recipe)

;;; personal-example.el ends here
