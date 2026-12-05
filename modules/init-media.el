;;; init-media.el --- EMMS, Jellyfin, elcava and the embr browser -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Music and video through EMMS and mpv, my Jellyfin library, and embr as
;; the browser for links.

;;; Code:

;; EMMS plays audio through mpv.
(use-package emms
  :ensure t
  :defer t
  :config
  (require 'emms-setup)
  (emms-all)
  (setq emms-player-list '(emms-player-mpv)
        emms-player-mpv-parameters '("--no-video")))

;; Jellyfin API client (used by jellyfin-emms-mpv).
;; ~/.authinfo:
;;   machine blackpearl.tilapia-koi.ts.net login USERNAME password PASSWORD
(use-package jellyfin
  ;; :ensure (:host github :repo "emacs-os/jellyfin.el")
  :ensure (:repo "~/repos/jellyfin.el")
  :defer t)

;; M-x jellyfin-*: browse and play my Jellyfin library through EMMS and mpv.
(use-package jellyfin-emms-mpv
  ;; :ensure (:host github :repo "emacs-os/jellyfin-emms-mpv.el")
  :ensure (:repo "~/repos/jellyfin-emms-mpv.el")
  :defer t
  :config
  (setq jellyfin-server-url "https://blackpearl.tilapia-koi.ts.net"
        jellyfin-completing-read-preview t
        jellyfin-preferred-language "eng"
        jellyfin-subtitles t
        jellyfin-emms-cover-art t
        jellyfin-elcava-emms-experimental t))

;; Audio visualizer for EMMS.
(use-package elcava
  :ensure (:host github :repo "emacs-os/elcava")
  :defer t
  :config
  (setq elcava-style 'spectrum))

;; embr: a real browser rendered inside Emacs, and the default for links.
(use-package embr
  ;; :ensure (:host github :repo "emacs-os/embr.el" :files ("*.el" "*.py" "*.sh"))
  :ensure (:repo "~/repos/embr" :files ("*.el" "*.py" "*.sh"))
  :defer t
  ;; :hook (embr-mode . embr-vimium-mode)
  :init
  (setq browse-url-browser-function #'embr-browse ; autoloaded
        embr-passwd-encrypt-to "389CB015A05696CC") ; GPG key for its password vault
  :config
  (setq embr-browser-engine 'cloakbrowser
        embr-hover-rate 60
        embr-viewport-sizing 'dynamic
        embr-screen-width (display-pixel-width)
        embr-screen-height (display-pixel-height)
        embr-color-scheme 'dark
        embr-search-engine 'google
        embr-scroll-method 'instant
        embr-scroll-step 100
        embr-jpeg-quality 80
        embr-frame-source 'screencast
        embr-render-backend 'auto
        embr-display-method 'headed-offscreen
        embr-perf-log nil
        embr-session-restore t
        embr-tab-bar t
        embr-home-url "about:blank"
        ;; .onion through Tor, .i2p through I2P; everything else direct
        embr-proxy-rules '((".onion" socks5 "127.0.0.1:9050")
                           (".i2p"   http   "127.0.0.1:4444")
                           ;; ("*" socks5 "127.0.0.1:9050") ; everything through Tor
                           )))

(provide 'init-media)
;;; init-media.el ends here
