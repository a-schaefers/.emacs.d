;;; init-media.el --- EMMS, Jellyfin, elcava, eww and the embr browser -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; Music and video through EMMS and mpv, my Jellyfin library; eww for
;; links and documentation, embr for pages that need a real browser.

;;; Code:

;; EMMS plays audio through mpv.
(use-package emms
  :ensure t
  :defer t
  :config
  (require 'emms-setup)
  (emms-all)
  ;; A visible playlist buffer name (EMMS's default starts with a space,
  ;; which hides it from C-x b).
  (setq emms-playlist-buffer-name "*EMMS Playlist*"
        emms-player-list '(emms-player-mpv)
        emms-player-mpv-parameters '("--no-video")))

;; Jellyfin API client (used by jellyfin-emms-mpv).
;; ~/.authinfo:
;;   machine blackpearl.tilapia-koi.ts.net login USERNAME password PASSWORD
;; Local clones are named without ".el": Elpaca strips that suffix from a
;; local :repo, so a clone named foo.el would be looked for as foo.
(use-package jellyfin
  ;; :ensure (:host github :repo "emacs-os/jellyfin.el")
  :ensure (:repo "~/repos/jellyfin")
  :defer t)

;; mpv inside an Emacs buffer (canvas images, Emacs 32).  Builds its C
;; module from native/ on first use and whenever the source changes.
;; In the video buffer mpv's own keys apply: SPC pause, LEFT/RIGHT 5 s,
;; UP/DOWN 1 min, j subtitles, # audio track, q quit.
(use-package mpv-canvas
  ;; :ensure (:host github :repo "emacs-os/mpv-canvas"
  ;;          :files ("*.el" "native/*.c" "native/Makefile"))
  :ensure (:repo "~/repos/mpv-canvas"
           :files ("*.el" "native/*.c" "native/Makefile"))
  :defer t)

;; M-x jellyfin-*: browse and play my Jellyfin library through EMMS and mpv.
;; Movies and shows play inside Emacs where canvas images exist (Emacs 32),
;; in an mpv window otherwise (`jellyfin-video-player', default auto).
(use-package jellyfin-emms-mpv
  ;; :ensure (:host github :repo "emacs-os/jellyfin-emms-mpv.el")
  :ensure (:repo "~/repos/jellyfin-emms-mpv")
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

;; Links open in eww: plain, fast, and good for documentation (rustdoc,
;; Python's, the Emacs manuals online).  A page that needs JavaScript goes
;; to embr: M-x embr-browse.
(use-package browse-url
  :ensure nil
  :defer t
  :custom
  (browse-url-browser-function #'eww-browse-url))

;; embr: a real browser (Chromium) rendered inside Emacs, for pages that
;; need one.
(use-package embr
  ;; :ensure (:host github :repo "emacs-os/embr.el" :files ("*.el" "*.py" "*.sh"))
  :ensure (:repo "~/repos/embr" :files ("*.el" "*.py" "*.sh"))
  :defer t
  ;; :hook (embr-mode . embr-vimium-mode)
  :init
  (setq embr-passwd-encrypt-to "389CB015A05696CC") ; GPG key for its password vault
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
