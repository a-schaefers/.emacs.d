;;; eglot-autostart.el --- Start Eglot when a language server is on PATH  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Adam Schaefers

;; Author: Adam Schaefers
;; Keywords: languages, tools
;; URL: https://github.com/a-schaefers/.emacs.d

;; Permission is hereby granted, free of charge, to any person obtaining a copy
;; of this software and associated documentation files (the "Software"), to deal
;; in the Software without restriction, including without limitation the rights
;; to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
;; copies of the Software, and to permit persons to whom the Software is
;; furnished to do so, subject to the following conditions:

;; The above copyright notice and this permission notice shall be included in all
;; copies or substantial portions of the Software.

;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
;; IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
;; FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
;; AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
;; LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
;; OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
;; SOFTWARE.

;;; Commentary:

;; A file opens, and if a language server for its mode is installed,
;; Eglot starts; if none is, nothing happens and nothing complains.
;; `eglot-autostart-servers' lists, per major mode, the servers to look
;; for, in order of preference; the first one found on PATH is used.
;; PATH is looked at when the file opens, so a server installed later,
;; or a PATH changed in the running Emacs, counts at once.
;;
;; Restored from eglot-autostart-when-on-path.el (2025), which looked
;; once at startup and knew one server per mode.
;;
;;   (use-package eglot-autostart
;;     :load-path "lib"
;;     :demand t
;;     :config (eglot-autostart-mode 1))
;;
;; \\[eglot-autostart-list] shows which modes have a server here.
;; Loading this file changes nothing.

;;; Code:

(require 'seq)

(declare-function eglot-ensure "eglot" ())
(declare-function eglot-managed-p "eglot" ())
(defvar eglot-server-programs)

(defgroup eglot-autostart nil
  "Start Eglot when a language server is on PATH."
  :group 'eglot
  :prefix "eglot-autostart-")

(defcustom eglot-autostart-servers
  '(((c-ts-mode c++-ts-mode c-mode c++-mode) ("clangd") ("ccls"))
    ((rust-ts-mode rust-mode) ("rust-analyzer"))
    ((go-ts-mode go-mode) ("gopls"))
    ((python-ts-mode python-mode)
     ("basedpyright-langserver" "--stdio") ("pyright-langserver" "--stdio")
     ("pylsp") ("jedi-language-server") ("ruff" "server"))
    ((lua-ts-mode lua-mode) ("lua-language-server"))
    ((bash-ts-mode sh-mode) ("bash-language-server" "start"))
    ((js-ts-mode typescript-ts-mode tsx-ts-mode js-mode)
     ("typescript-language-server" "--stdio"))
    ((html-ts-mode mhtml-ts-mode mhtml-mode html-mode)
     ("vscode-html-language-server" "--stdio"))
    ((css-ts-mode css-mode) ("vscode-css-language-server" "--stdio"))
    ((json-ts-mode js-json-mode) ("vscode-json-language-server" "--stdio"))
    ((yaml-ts-mode yaml-mode) ("yaml-language-server" "--stdio"))
    ((java-ts-mode java-mode) ("jdtls"))
    ((csharp-ts-mode csharp-mode)
     ("csharp-ls") ("OmniSharp" "-lsp") ("omnisharp" "-lsp"))
    ((ruby-ts-mode ruby-mode) ("ruby-lsp") ("solargraph" "stdio"))
    ((elixir-ts-mode heex-ts-mode elixir-mode)
     ("expert" "--stdio") ("elixir-ls") ("language_server.sh") ("lexical"))
    ((clojure-ts-mode clojure-mode) ("clojure-lsp"))
    ((terraform-ts-mode terraform-mode) "terraform-ls")
    ((dockerfile-ts-mode dockerfile-mode) ("docker-langserver" "--stdio")))
  "Language servers to start Eglot with, per major mode.
Each entry is (MODES . SERVERS).  MODES is a major mode or a list of
them; a mode derived from one of them matches too.  SERVERS are tried
in order and the first whose program is on PATH is used.  A server is
either a list (PROGRAM ARGS...), which Eglot is told to run for the
mode, or a string PROGRAM, which only needs to be found: Eglot's own
`eglot-server-programs' says how to run it.  The first entry that
matches the mode is the only one used."
  :type '(repeat (cons (choice symbol (repeat symbol))
                       (repeat (choice string (repeat sexp))))))

(defcustom eglot-autostart-remote-flag nil
  "Non-nil means start Eglot for remote files too, with a remote server.
The server is then looked for on the remote host's PATH."
  :type 'boolean)

(defun eglot-autostart--entry (mode)
  "Return the entry of `eglot-autostart-servers' for MODE, or nil."
  (seq-find (lambda (entry)
              (let ((modes (car entry)))
                (apply #'provided-mode-derived-p mode
                       (if (listp modes) modes (list modes)))))
            eglot-autostart-servers))

(defun eglot-autostart--program (server)
  "Return the program of SERVER, a string or a list (PROGRAM ARGS...)."
  (if (stringp server) server (car server)))

(defun eglot-autostart-server (&optional mode remote)
  "Return the server to start for MODE, or nil if none is installed.
MODE defaults to the current major mode.  Non-nil REMOTE looks on the
PATH of the host of `default-directory'."
  (seq-find (lambda (server)
              (executable-find (eglot-autostart--program server) remote))
            (cdr (eglot-autostart--entry (or mode major-mode)))))

(defun eglot-autostart--register (mode server)
  "Make Eglot run SERVER for MODE, unless SERVER is a bare program name."
  (when (consp server)
    (require 'eglot)
    (let ((current (assoc mode eglot-server-programs)))
      (unless (equal (cdr current) server)
        (setq eglot-server-programs
              (cons (cons mode server)
                    (delq current eglot-server-programs)))))))

(defun eglot-autostart-maybe ()
  "Start Eglot in this buffer if its mode has a server on PATH.
Only in buffers visiting a file, and not in remote ones unless
`eglot-autostart-remote-flag' is non-nil."
  (let ((remote (and buffer-file-name (file-remote-p buffer-file-name))))
    (when (and buffer-file-name
               (or (not remote) eglot-autostart-remote-flag)
               (not (and (fboundp 'eglot-managed-p) (eglot-managed-p))))
      (let ((server (eglot-autostart-server major-mode remote)))
        (when server
          (eglot-autostart--register major-mode server)
          (eglot-ensure))))))

;;;###autoload
(define-minor-mode eglot-autostart-mode
  "Start Eglot in each file whose mode has a language server on PATH.
See `eglot-autostart-servers'."
  :global t
  (if eglot-autostart-mode
      (add-hook 'after-change-major-mode-hook #'eglot-autostart-maybe)
    (remove-hook 'after-change-major-mode-hook #'eglot-autostart-maybe)))

;;;###autoload
(defun eglot-autostart-list ()
  "Show each entry's modes and the server found for them, if any."
  (interactive)
  (with-help-window "*eglot-autostart*"
    (princ "Language servers on this machine (eglot-autostart-servers):\n\n")
    (dolist (entry eglot-autostart-servers)
      (let* ((modes (car entry))
             (mode (if (listp modes) (car modes) modes))
             (server (eglot-autostart-server mode)))
        (princ (format "  %-22s %s\n" mode
                       (if server
                           (format "%s (%s)"
                                   (eglot-autostart--program server)
                                   (executable-find
                                    (eglot-autostart--program server)))
                         (format "none: looks for %s"
                                 (mapconcat #'eglot-autostart--program
                                            (cdr entry) ", ")))))))))

(provide 'eglot-autostart)
;;; eglot-autostart.el ends here
