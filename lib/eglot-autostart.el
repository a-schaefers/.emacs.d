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
;; Only in `trusted-content': a language server is handed the project,
;; and many run what it holds (rust-analyzer its build scripts and
;; macros, others its plugins, its build files, the compiler its
;; configuration names).  A file outside it opens without a server, and
;; \\[eglot] starts one there when you decide to.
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
(declare-function project-root "project" (project))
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
entry's modes, or a string PROGRAM, which only needs to be found:
Eglot's own `eglot-server-programs' says how to run it.  The first
entry that matches the mode is the only one used.  One server serves
all of an entry's modes in a project, and each mode keeps the language
id Eglot knows it by."
  :type '(repeat (cons (choice symbol (repeat symbol))
                       (repeat (choice string (repeat sexp))))))

(defcustom eglot-autostart-remote-flag nil
  "Non-nil means start Eglot for remote files too, with a remote server.
The server is then looked for on the remote host's PATH."
  :type 'boolean)

(defcustom eglot-autostart-untrusted-flag nil
  "Non-nil means start Eglot for files outside `trusted-content' too.
A language server is handed the project, and many run what it holds:
rust-analyzer its build scripts and macros, others its plugins, its
build files or the compiler its configuration names.  So a server
starts by itself only for content you trust, as Flymake's checkers do."
  :type 'boolean)

(defvar eglot-autostart--untrusted-told nil
  "Directories already told that no server starts in them, untrusted.")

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

(defun eglot-autostart--mode-specs (modes)
  "Return MODES, the car of an `eglot-server-programs' entry, as a list.
Each element is a mode, or a list (MODE :language-id ID)."
  (if (or (symbolp modes) (keywordp (cadr modes))) (list modes) modes))

(defun eglot-autostart--language-id (mode)
  "Return the language id `eglot-server-programs' gives MODE, or nil.
Eglot calls js-ts-mode \"javascript\" and tsx-ts-mode \"typescriptreact\"
to a server, not the \"js\" and \"tsx\" it would make of their names."
  (seq-some (lambda (entry)
              (seq-some (lambda (spec)
                          (and (eq (car-safe spec) mode)
                               (plist-get (cdr spec) :language-id)))
                        (eglot-autostart--mode-specs (car entry))))
            eglot-server-programs))

(defun eglot-autostart--modes (mode)
  "Return the modes of MODE's entry, as `eglot-server-programs' takes them.
A mode Eglot has a language id for keeps it."
  (let ((modes (car (eglot-autostart--entry mode))))
    (mapcar (lambda (mode)
              (let ((id (eglot-autostart--language-id mode)))
                (if id (list mode :language-id id) mode)))
            (if (listp modes) modes (list modes)))))

(defun eglot-autostart--register (mode server)
  "Make Eglot run SERVER for the modes of MODE's entry, all together.
One server then serves them all in a project, as Eglot's own entries
do.  Nothing when SERVER is a bare program name: Eglot knows it."
  (when (consp server)
    (require 'eglot)
    (let* ((modes (eglot-autostart--modes mode))
           (current (assoc modes eglot-server-programs)))
      (unless (equal (cdr current) server)
        (setq eglot-server-programs
              (cons (cons modes server)
                    (delq current eglot-server-programs)))))))

(defun eglot-autostart-trusted-p ()
  "Return t if a server may start by itself for this buffer's file.
That is in `trusted-content', or anywhere when
`eglot-autostart-untrusted-flag' is non-nil."
  (and (or eglot-autostart-untrusted-flag (trusted-content-p)) t))

(defun eglot-autostart--candidate ()
  "Return the server installed for this buffer's file, trusted or not.
None for a buffer not visiting a file, nor for a remote one unless
`eglot-autostart-remote-flag' is non-nil."
  (let ((remote (and buffer-file-name (file-remote-p buffer-file-name))))
    (and buffer-file-name
         (or (not remote) eglot-autostart-remote-flag)
         (eglot-autostart-server major-mode remote))))

(defun eglot-autostart-server-here ()
  "Return the server `eglot-autostart-mode' starts in this buffer, or nil.
That is the one installed for its mode, when the buffer visits a file
\(a remote one only with `eglot-autostart-remote-flag') that
`eglot-autostart-trusted-p' accepts."
  (and (eglot-autostart-trusted-p) (eglot-autostart--candidate)))

(defun eglot-autostart--tell-untrusted (server)
  "Say once per directory that SERVER did not start: untrusted content."
  (let ((directory (if-let* ((project (project-current)))
                       (project-root project)
                     default-directory)))
    (unless (member directory eglot-autostart--untrusted-told)
      (push directory eglot-autostart--untrusted-told)
      (message "%s not started: %s is not in `trusted-content' (%s)"
               (eglot-autostart--program server)
               (abbreviate-file-name directory)
               (substitute-command-keys "\\[eglot] starts it")))))

(defun eglot-autostart-maybe ()
  "Start Eglot in this buffer if its mode has a server on PATH.
Only in buffers visiting a file, not in remote ones unless
`eglot-autostart-remote-flag' is non-nil, and not outside
`trusted-content' unless `eglot-autostart-untrusted-flag' is: there
the echo area says so, once per project."
  (unless (and (fboundp 'eglot-managed-p) (eglot-managed-p))
    (when-let* ((server (eglot-autostart--candidate)))
      (if (not (eglot-autostart-trusted-p))
          (eglot-autostart--tell-untrusted server)
        (eglot-autostart--register major-mode server)
        (eglot-ensure)))))

;;;###autoload
(define-minor-mode eglot-autostart-mode
  "Start Eglot in each file whose mode has a language server on PATH.
See `eglot-autostart-servers'.  Only in `trusted-content': see
`eglot-autostart-untrusted-flag'."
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
