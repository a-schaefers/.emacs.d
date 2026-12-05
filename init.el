;;; init.el --- Emacs as a Lisp machine -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; One file, read top to bottom.  How it thinks:
;;
;;   - The AI writes the code; I review it in Magit.  It drives this Emacs
;;     over MCP (emacs-os-mcp), so it sees what I see.
;;   - When the AI needs to see more, we build an MCP tool, not install
;;     another package.  SLIME's tools were the first.
;;   - A Lisp machine, not an IDE: no LSP, no tree-sitter, no linters.
;;     For Lisp the REPL is the IDE (SLIME, paredit).
;;   - Built-ins first (project.el, transient, modus, rcirc).  A package has
;;     to earn its place, or be ten years of muscle memory (crux).
;;   - Everything is a use-package form, deferred unless it has to load at
;;     startup.
;;   - Emacs is where I live: mail, IRC, music, video and the web.
;;
;; Layout:
;;   early-init.el  package.el off for Elpaca; Elpaca's Emacs 31 date fix
;;   init.el        this file; the ";;;;" headings fold with outline-minor-mode
;;   lib/           small local libraries, loaded with :load-path "lib":
;;                  better-defaults (technomancy's), themeit (UI),
;;                  env-manager (env vars, PATH), better-shell-lite (shells)
;;
;; Every package is a use-package form.  :ensure t means Elpaca installs
;; it; :ensure nil means it ships with Emacs or lives in lib/.

;;; Code:

;;;; Defaults

;; technomancy's better-defaults first, so everything below can override it.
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
    "Open init.el."
    (interactive)
    (find-file (expand-file-name "init.el" user-emacs-directory)))
  :init
  (setq use-short-answers t                ; y/n, never "yes"/"no"
        ;; minibuffer, as the Vertico README recommends
        enable-recursive-minibuffers t
        read-extended-command-predicate #'command-completion-default-include-p
        minibuffer-prompt-properties '(read-only t cursor-intangible t face minibuffer-prompt))
  (add-hook 'minibuffer-setup-hook #'cursor-intangible-mode)
  (global-auto-revert-mode 1)              ; show files the AI edits on disk
  (recentf-mode 1)                         ; for my/recentf-vertico below
  ;; $EDITOR is emacsclient (see Environment), so serve it
  (require 'server)
  (unless (server-running-p) (server-start))
  :bind (("C-c i"     . my/edit-init-file)
         ("<f5>"      . compile)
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

;;;; Package manager: Elpaca

;; Elpaca's installer, verbatim from its README (version 0.12).  Replace the
;; whole block when upgrading rather than editing it.
(defvar elpaca-installer-version 0.12)
(defvar elpaca-directory (expand-file-name "elpaca/" user-emacs-directory))
(defvar elpaca-builds-directory (expand-file-name "builds/" elpaca-directory))
(defvar elpaca-sources-directory (expand-file-name "sources/" elpaca-directory))
(defvar elpaca-order '(elpaca :repo "https://github.com/progfolio/elpaca.git"
                              :ref nil :depth 1 :inherit ignore
                              :files (:defaults "elpaca-test.el" (:exclude "extensions"))
                              :build (:not elpaca-activate)))
(let* ((repo  (expand-file-name "elpaca/" elpaca-sources-directory))
       (build (expand-file-name "elpaca/" elpaca-builds-directory))
       (order (cdr elpaca-order))
       (default-directory repo))
  (add-to-list 'load-path (if (file-exists-p build) build repo))
  (unless (file-exists-p repo)
    (make-directory repo t)
    (when (<= emacs-major-version 28) (require 'subr-x))
    (condition-case-unless-debug err
        (if-let* ((buffer (pop-to-buffer-same-window "*elpaca-bootstrap*"))
                  ((zerop (apply #'call-process `("git" nil ,buffer t "clone"
                                                  ,@(when-let* ((depth (plist-get order :depth)))
                                                      (list (format "--depth=%d" depth) "--no-single-branch"))
                                                  ,(plist-get order :repo) ,repo))))
                  ((zerop (call-process "git" nil buffer t "checkout"
                                        (or (plist-get order :ref) "--"))))
                  (emacs (concat invocation-directory invocation-name))
                  ((zerop (call-process emacs nil buffer nil "-Q" "-L" "." "--batch"
                                        "--eval" "(byte-recompile-directory \".\" 0 'force)")))
                  ((require 'elpaca))
                  ((elpaca-generate-autoloads "elpaca" repo)))
            (progn (message "%s" (buffer-string)) (kill-buffer buffer))
          (error "%s" (with-current-buffer buffer (buffer-string))))
      ((error) (warn "%s" err) (delete-directory repo 'recursive))))
  (unless (require 'elpaca-autoloads nil t)
    (require 'elpaca)
    (elpaca-generate-autoloads "elpaca" repo)
    (let ((load-source-file-function nil)) (load "./elpaca-autoloads"))))
(add-hook 'after-init-hook #'elpaca-process-queues)
(elpaca `(,@elpaca-order))

;; Let use-package's :ensure go through Elpaca.
(elpaca elpaca-use-package
  (elpaca-use-package-mode))

;; Not part of Elpaca's installer, and deliberate: at the end of init, block
;; until everything queued is installed and loaded.  This fixed real startup
;; races in this config; keep it.
(add-hook 'after-init-hook #'elpaca-wait)

;;;; Look

(use-package themeit
  :load-path "lib"
  :ensure nil
  :demand t
  :init
  (setq themeit/font "Monospace"
        themeit/font-size 130
        themeit/theme-builtin t
        themeit/theme 'modus-vivendi
        themeit/alpha-background nil
        themeit/startup-screen nil
        themeit/kill-scratch t
        themeit/line-numbers nil
        themeit/hl-line t
        themeit/blink-cursor t
        themeit/context-menu nil
        themeit/minimal-ui t
        themeit/frame-size t
        themeit/frame-width 150
        themeit/frame-height 40
        themeit/scratch-mode 'fundamental-mode
        themeit/silent-bell t
        themeit/scroll-step 1))

;;;; Environment and PATH

;; env-manager applies these once, when it loads.
(use-package env-manager
  :load-path "lib"
  :ensure nil
  :demand t
  :init
  (setq my/env '((EDITOR . "emacsclient")
                 (VISUAL . "$EDITOR")
                 (PAGER  . "cat"))
        my/path-insert '("~/bin"
                         "~/.local/bin"
                         "~/.cargo/bin"
                         "~/go/bin")
        my/path-append '()))

;;;; Minibuffer completion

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

;;;; Projects, Git and shells

(defvar my/projects "~/repos"
  "Where my repositories live, for Magit and project.el.")

;; We're code reviewers now; this is the IDE.
(use-package magit
  :ensure t
  :defer t
  :commands (magit-status)
  :init
  (setq magit-repository-directories `((,my/projects . 1))))

;; Built-in project.el: C-x p, also on C-c p.  It learns every repo in
;; my/projects the first time it loads.
(use-package project
  :ensure nil
  :defer t
  :init
  (keymap-global-set "C-c p" project-prefix-map)
  :config
  (project-remember-projects-under my/projects))

;; C-<return>: a shell in this buffer's directory, reusing one if it exists.
(use-package better-shell-lite
  :load-path "lib"
  :ensure nil
  :defer t
  :bind ("C-<return>" . better-shell-for-current-dir)
  :config
  (setq comint-scroll-to-bottom-on-output t
        comint-scroll-show-maximum-output t))

;;;; Lisp and editing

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
(use-package slime
  :ensure t
  :defer t
  :init (setq inferior-lisp-program "sbcl"))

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

;;;; Mail and IRC: M-x wl, M-x irc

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

;;;; Media and web: EMMS, Jellyfin, embr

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

;;;; AI: emacs-os-mcp

;; Lets Claude Code / OpenCode drive this Emacs over MCP.
;; Set up a client with M-x emacs-os-mcp-claude-code-setup or
;; M-x emacs-os-mcp-opencode-setup.
(use-package emacs-os-mcp
  ;; :ensure (:host github :repo "emacs-os/emacs-os-mcp")
  ;; :ensure (:repo "~/repos/emacs-os-mcp")
  ;; Trying the SLIME tools: the slime-tools branch's worktree.
  :ensure (:repo "~/repos/emacs-os-mcp-slime")
  :defer t
  :hook (elpaca-after-init . emacs-os-mcp-mode))

;;; init.el ends here
