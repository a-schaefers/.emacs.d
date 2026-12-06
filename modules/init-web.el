;;; init-web.el --- JSON, YAML, JavaScript, TypeScript, HTML and CSS -*- lexical-binding: t; no-byte-compile: t; -*-

;;; Commentary:
;;
;; The web languages, indented as Prettier writes them: 2 spaces a level,
;; as Claude writes them by default.  Proven like the others, by typing
;; demo files in Emacs until identical to Prettier's.  The tree-sitter
;; modes and grammars come from init-code; HTML needed nothing.

;;; Code:

;; JavaScript: 2 spaces, not js.el's 4.  A method chain one level in
;; from the line it starts on, as TypeScript's own rule does, not lined
;; up past `return'; and a block's body one level in from its { line.
;; In both, the first line under an opener not yet closed (an object
;; literal, a constructor's body, parameters) is a parse error no rule
;; finds; bracket depth places it, after every rule of the mode's own.
(use-package js
  :ensure nil
  :defer t
  :preface
  (defun my/treesit-append-indent-rules (language rules)
    "Put RULES after LANGUAGE's tree-sitter indent rules, in this buffer."
    (setq-local treesit-simple-indent-rules
                (cons (cons language
                            (append (alist-get language
                                               treesit-simple-indent-rules)
                                    rules))
                      (assq-delete-all language (copy-sequence
                                                 treesit-simple-indent-rules)))))
  (defun my/js-brace-level-offset (_node _parent bol)
    "Return the column for the line at BOL: its bracket depth.
An OFFSET for `treesit-simple-indent-rules'."
    (my/brace-level-column bol js-indent-level))
  (defun my/js-ts-style ()
    "Indent JavaScript as Prettier does, in this buffer."
    (my/treesit-prepend-indent-rules
     'javascript
     '(((parent-is "member_expression") parent-bol js-indent-level)
       ((and (parent-is "statement_block") (node-is "}")) parent-bol 0)
       ((parent-is "statement_block") parent-bol js-indent-level)))
    (my/treesit-append-indent-rules
     'javascript '((catch-all column-0 my/js-brace-level-offset))))
  :custom
  (js-indent-level 2)
  :hook (js-ts-mode . my/js-ts-style))

;; TypeScript: a callback's body one level in from the line its { is on
;; (.filter((x) => {), not from the statement the chain began; bracket
;; depth for a line in an opener not yet closed, as in JavaScript.
(use-package typescript-ts-mode
  :ensure nil
  :defer t
  :preface
  (defun my/typescript-brace-level-offset (_node _parent bol)
    "Return the column for the line at BOL: its bracket depth.
An OFFSET for `treesit-simple-indent-rules'."
    (my/brace-level-column bol typescript-ts-mode-indent-offset))
  (defun my/typescript-ts-style ()
    "Indent TypeScript as Prettier does, in this buffer."
    (let ((language (if (derived-mode-p 'tsx-ts-mode) 'tsx 'typescript)))
      (my/treesit-prepend-indent-rules
       language
       '(((and (parent-is "statement_block") (node-is "}")) parent-bol 0)
         ((parent-is "statement_block") parent-bol
          typescript-ts-mode-indent-offset)))
      (my/treesit-append-indent-rules
       language '((catch-all column-0 my/typescript-brace-level-offset)))))
  :hook ((typescript-ts-mode tsx-ts-mode) . my/typescript-ts-style))

;; JSON: indentation is the bracket depth, nothing else, so it is
;; counted from the brackets.  json-ts-mode's rules find no line in an
;; object still being typed: until its } exists the parse is an error.
(use-package json-ts-mode
  :ensure nil
  :defer t
  :preface
  (defun my/json-brace-level-offset (_node _parent bol)
    "Return the column for the line at BOL: its bracket depth.
An OFFSET for `treesit-simple-indent-rules'."
    (my/brace-level-column bol json-ts-mode-indent-offset))
  (defun my/json-ts-style ()
    "Indent JSON by bracket depth, in this buffer."
    (my/treesit-prepend-indent-rules
     'json '((catch-all column-0 my/json-brace-level-offset))))
  :hook (json-ts-mode . my/json-ts-style))

;; CSS: 2 spaces, not css-mode's 4, counted from the brackets as in JSON
;; (an @media block being typed is a parse error too), and one level more
;; for a value continued from a prop: line, as Prettier breaks them:
;;   box-shadow:
;;     0 1px 2px black,
;;     0 4px 8px gray;
(use-package css-mode
  :ensure nil
  :defer t
  :preface
  (defun my/css-continuation-p (bol base)
    "Return t if the line at BOL continues a value; BASE is its depth.
So it does after a line ending in a colon, or after a continued line
ending in a comma."
    (save-excursion
      (goto-char bol)
      (and (not (looking-at-p "[ \t]*}"))
           (re-search-backward "^[ \t]*[^ \t\n]" nil t)
           (let ((indentation (current-indentation)))
             (end-of-line)
             (skip-chars-backward " \t")
             (or (eq (char-before) ?:)
                 (and (eq (char-before) ?,) (> indentation base)))))))
  (defun my/css-brace-level-offset (_node _parent bol)
    "Return the column for the line at BOL: bracket depth, or a level more.
An OFFSET for `treesit-simple-indent-rules'."
    (let ((base (my/brace-level-column bol css-indent-offset)))
      (if (my/css-continuation-p bol base)
          (+ base css-indent-offset)
        base)))
  (defun my/css-ts-style ()
    "Indent CSS by bracket depth, in this buffer."
    (my/treesit-prepend-indent-rules
     'css '((catch-all column-0 my/css-brace-level-offset))))
  :custom
  (css-indent-offset 2)
  :hook (css-ts-mode . my/css-ts-style))

;; HTML (.html opens in mhtml-ts-mode, html-ts-mode with CSS and JS in
;; it): while <html> or <body> is still open, the whole page is a parse
;; error and no rule finds a line.  Until it parses, a line follows the
;; one above it: a level in after a line that opens a tag it does not
;; close, a level out at a closing tag, as Prettier lays them out.
(use-package html-ts-mode
  :ensure nil
  :defer t
  :preface
  (defvar my/html-void-elements
    '("area" "base" "br" "col" "embed" "hr" "img" "input" "link" "meta"
      "source" "track" "wbr")
    "HTML elements that have no closing tag.")
  (defun my/treesit-in-error-p (node parent _bol)
    "Return t if NODE, or PARENT where there is none, is in a parse error.
A MATCHER for `treesit-simple-indent-rules'."
    (let ((start (or node parent)))
      (and start
           (treesit-parent-until
            start (lambda (n) (equal (treesit-node-type n) "ERROR")) t)
           t)))
  (defun my/html-line-opens-p ()
    "Return t if this line opens more tags than it closes."
    (let ((depth 0)
          (end (line-end-position)))
      (save-excursion
        (beginning-of-line)
        (while (re-search-forward
                "<\\(/\\)?\\([a-zA-Z][a-zA-Z0-9-]*\\)[^>]*?\\(/\\)?>" end t)
          (cond ((match-beginning 1) (setq depth (1- depth)))
                ((or (match-beginning 3)
                     (member (downcase (match-string 2)) my/html-void-elements)))
                (t (setq depth (1+ depth))))))
      (> depth 0)))
  (defun my/html-error-offset (_node _parent bol)
    "Return the column for the line at BOL from the line above it.
An OFFSET for `treesit-simple-indent-rules'."
    (save-excursion
      (goto-char bol)
      (let ((closes (looking-at-p "[ \t]*</"))
            (column 0))
        (when (re-search-backward "^[ \t]*[^ \t\n]" nil t)
          (setq column (+ (current-indentation)
                          (if (my/html-line-opens-p) html-ts-mode-indent-offset 0))))
        (max 0 (if closes (- column html-ts-mode-indent-offset) column)))))
  (defun my/html-ts-style ()
    "Indent HTML being typed as Prettier lays it out, in this buffer."
    (my/treesit-prepend-indent-rules
     'html '((my/treesit-in-error-p column-0 my/html-error-offset))))
  :hook ((html-ts-mode mhtml-ts-mode) . my/html-ts-style))

;; YAML: Emacs's yaml-ts-mode has no indentation at all.  Indentation is
;; YAML's syntax, as in Python, so a line keeps the one it has: RET
;; starts the next line where it most likely goes (one level in after a
;; key that opens a block or a "- key:" item), and DEL in the indentation
;; goes back a level.
(use-package yaml-ts-mode
  :ensure nil
  :defer t
  :preface
  (defvar my/yaml-indent-offset 2
    "Columns of one YAML indentation level.")
  (defun my/yaml-new-line-column ()
    "Return the column a new line here most likely starts at.
The previous line's indentation, one level deeper after a key that
opens a block (key:, key: |, key: >, key: &anchor) or an item with a
key (- key: v)."
    (save-excursion
      (beginning-of-line)
      (if (not (re-search-backward "^[ \t]*[^ \t\n#]" nil t))
          0
        (back-to-indentation)
        (let ((column (current-column))
              (opens (looking-at-p "- [^ \n]+:\\( \\|$\\)")))
          (end-of-line)
          (skip-chars-backward " \t")
          (+ column
             (if (or opens
                     (looking-back ":\\(?: &[^ \t\n]+\\)?\\(?: [|>][-+0-9]*\\)?"
                                   (line-beginning-position)))
                 my/yaml-indent-offset
               0))))))
  (defun my/yaml-indent-line ()
    "Indent a blank line to where it most likely goes; keep the others.
Only a line deeper than any could be is brought back.  For
`indent-line-function'."
    (let ((column (my/yaml-new-line-column)))
      (when (or (> (current-indentation) column)
                (save-excursion (beginning-of-line) (looking-at-p "[ \t]*$")))
        (indent-line-to column))))
  (defun my/yaml-dedent-backspace (n)
    "Delete N characters backward; in the indentation, a level instead."
    (interactive "p")
    (if (and (= n 1) (not (use-region-p)) (> (current-column) 0)
             (save-excursion (skip-chars-backward " ") (bolp)))
        (delete-region (save-excursion
                         (move-to-column (* my/yaml-indent-offset
                                            (/ (1- (current-column))
                                               my/yaml-indent-offset)))
                         (point))
                       (point))
      (backward-delete-char-untabify n)))
  (defun my/yaml-ts-style ()
    "Indent YAML as typed, a level at a time, in this buffer."
    (setq-local indent-tabs-mode nil
                indent-line-function #'my/yaml-indent-line
                indent-region-function #'indent-region-line-by-line))
  :hook (yaml-ts-mode . my/yaml-ts-style)
  :bind (:map yaml-ts-mode-map
         ("DEL" . my/yaml-dedent-backspace)))

(provide 'init-web)
;;; init-web.el ends here
