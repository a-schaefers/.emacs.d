;;; init-comms.el --- mail and IRC: Wanderlust, rcirc -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; M-x wl for mail, M-x irc for IRC.  Accounts and names live outside
;; the repository: ~/.wl for mail, ~/.personal.el for IRC.

;;; Code:

;; Wanderlust.  The account (servers, user, From, folders) goes in ~/.wl,
;; Wanderlust's own init file, which it loads at M-x wl; this sets only
;; how it behaves.  Passwords come from ~/.authinfo:
;;   machine IMAP-HOST login USERNAME port 993 password PASSWORD
;;   machine SMTP-HOST login USERNAME port 587 password PASSWORD
(use-package wl
  :ensure wanderlust
  :defer t
  :init
  (setq elmo-passwd-storage-type 'auth-source
        wl-fcc-force-as-read t
        wl-stay-folder-window nil
        wl-auto-select-first t
        ;; prefer the plain-text part of a message
        mime-view-type-subtype-score-alist '(((text . plain) . 4)
                                             ((text . html) . 0))
        ;; fetch and prefetch whole messages without asking
        elmo-message-fetch-confirm nil
        elmo-message-fetch-threshold nil
        wl-prefetch-confirm nil
        wl-prefetch-threshold nil))

;; rcirc.  The servers, nick and names go in ~/.personal.el (rcirc has no
;; init file of its own); without them it joins Libera's #emacs and #rcirc
;; over TLS as your login name.  NickServ identifies you when ~/.authinfo
;; has the account:
;;   machine irc.libera.chat login NICK port 6697 password PASSWORD
(use-package rcirc
  :ensure nil
  :defer t
  :config
  (defun my/rcirc-libera-authinfo ()
    "Return an `rcirc-authinfo' entry for Libera from auth-source, or nil.
Nil when ~/.authinfo has no password: a nil one would be sent to
NickServ as \"nil\"."
    (when-let* ((entry (car (auth-source-search :host "irc.libera.chat"
                                                :require '(:user :secret)
                                                :max 1)))
                (secret (plist-get entry :secret)))
      (list "libera\\.chat" 'nickserv (plist-get entry :user)
            (if (functionp secret) (funcall secret) secret))))

  (when-let* ((libera (my/rcirc-libera-authinfo)))
    (add-to-list 'rcirc-authinfo libera)))

(provide 'init-comms)
;;; init-comms.el ends here
