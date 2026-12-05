;;; init-comms.el --- mail and IRC: Wanderlust, rcirc -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; M-x wl for mail, M-x irc for Libera.

;;; Code:

;; Wanderlust on iCloud mail, replying from my work address.
;; ~/.authinfo:
;;   machine imap.mail.me.com login USERNAME port 993 password PASSWORD
;;   machine smtp.mail.me.com login USERNAME@icloud.com port 587 password PASSWORD
(use-package wl
  :ensure wanderlust
  :defer t
  :init
  (setq elmo-imap4-default-server "imap.mail.me.com"
        elmo-imap4-default-port 993
        elmo-imap4-default-stream-type 'ssl
        elmo-imap4-default-authenticate-type 'clear ; plain login, inside TLS
        elmo-imap4-default-user "adam.schaefers"
        elmo-passwd-storage-type 'auth-source

        wl-smtp-connection-type 'starttls
        wl-smtp-posting-server "smtp.mail.me.com"
        wl-smtp-posting-port 587
        wl-smtp-authenticate-type "plain"
        wl-smtp-posting-user "adam.schaefers@icloud.com"
        smtp-fqdn "obsidian.local"

        wl-from "Adam Schaefers <adam.schaefers@icloud.com>"
        wl-reply-to "Adam Schaefers <aschaefers@enchant.games>"
        wl-default-folder "%INBOX"
        wl-draft-folder "%Drafts"
        wl-trash-folder "%Deleted Messages"
        wl-fcc "%Sent Messages"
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

;; rcirc straight to Libera over TLS, identifying with NickServ.
;; ~/.authinfo:
;;   machine irc.libera.chat login USERNAME port 6697 password PASSWORD
(use-package rcirc
  :ensure nil
  :defer t
  :custom
  (rcirc-server-alist '(("irc.libera.chat"
                         :nick "aschaefers"
                         :port 6697
                         :encryption tls
                         :channels ("#kisslinux"))))
  (rcirc-default-nick "aschaefers")
  (rcirc-default-user-name "aschaefers")
  (rcirc-default-full-name "Adam Schaefers")
  :config
  ;; Only identify when ~/.authinfo has the password: a nil one would be
  ;; sent to NickServ as "nil".
  (when-let* ((password (auth-source-pick-first-password
                         :host "irc.libera.chat" :user "aschaefers")))
    (setq rcirc-authinfo `(("libera\\.chat" nickserv "aschaefers" ,password)))))

(provide 'init-comms)
;;; init-comms.el ends here
