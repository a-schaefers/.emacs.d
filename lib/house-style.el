;;; house-style.el --- Toggle the house indentation style off and on  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Adam Schaefers

;; Author: Adam Schaefers
;; Keywords: convenience, languages
;; URL: https://github.com/a-schaefers/.emacs.d

;; This file is not part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; A configuration's house style for indentation is made of two things:
;; functions on the major mode hooks that install indentation rules, and
;; indentation options set with `use-package' `:custom'.  \\[house-style-toggle]
;; switches between that house style and Emacs's own defaults, without
;; restarting and without editing the configuration:
;;
;; - Off: the house style functions leave every mode hook, the options
;;   go back to their standard values, and buffers in the affected modes
;;   are changed to match, so they indent as Emacs does out of the box.
;;   Files that load later get the standard values too.
;; - On: everything is put back the way it was.
;;
;; An open buffer is changed, not started over: its major mode does not
;; run again.  A fresh buffer of the mode is made before the switch and
;; another after it, and what differs between the two, the buffer-local
;; variables the style sets and the functions it puts on local hooks, is
;; carried over to the open buffers of that mode.  Everything else a
;; buffer holds stays: its minor modes, its language server, a
;; `compile-command' of its own.  So does a variable the file's or the
;; directory's local variables set: that value is the project's.
;;
;; Which functions belong to the house style: those whose names match
;; `house-style-function-regexp', plus `house-style-functions'.  Which
;; options: those `use-package' set (its custom theme holds a value for
;; them) whose names match `house-style-variable-regexp'.
;;
;; The text is never touched; reindent (\\[indent-region]) to see the
;; other style on existing code.  Key bindings a mode's map gets from the
;; configuration stay as they are.
;;
;; Loading this file changes nothing.

;;; Code:

(defgroup house-style nil
  "Toggle the house indentation style off and on."
  :group 'indent)

(defcustom house-style-function-regexp "\\`my/.*-style\\'"
  "Regexp matching the names of mode hook functions in the house style."
  :type 'regexp)

(defcustom house-style-functions nil
  "Further mode hook functions in the house style."
  :type '(repeat function))

(defcustom house-style-variable-regexp "indent"
  "Regexp matching the names of house style options.
Only options set through `use-package' (its custom theme) count."
  :type 'regexp)

(defvar house-style-is-off nil
  "Non-nil means the house style is off: Emacs's defaults are in use.")

(defvar house-style--hooks nil
  "Alist of (HOOK . FUNCTIONS) taken off HOOK while the style is off.")

(defvar house-style--variables nil
  "Alist of (VARIABLE . VALUE): house values while the style is off.")

;;;; Finding the house style

(defun house-style--function-p (function)
  "Return t if FUNCTION, a hook entry, belongs to the house style."
  (and (symbolp function)
       (or (memq function house-style-functions)
           (string-match-p house-style-function-regexp
                           (symbol-name function)))
       t))

(defun house-style--mode-hooks ()
  "Return every bound mode hook variable whose default value is a list."
  (let ((hooks nil))
    (mapatoms
     (lambda (symbol)
       (when (and (boundp symbol)
                  (string-suffix-p "-mode-hook" (symbol-name symbol))
                  (consp (default-value symbol)))
         (push symbol hooks))))
    hooks))

(defun house-style--option (symbol)
  "Return the house style option SYMBOL names, or nil.
SYMBOL names one when `use-package' set it, its name matches
`house-style-variable-regexp' and it is loaded.  The result is the
variable itself, SYMBOL or the one SYMBOL is an alias of."
  (let ((variable (indirect-variable symbol)))
    (and (assq 'use-package (get symbol 'theme-value))
         (string-match-p house-style-variable-regexp (symbol-name symbol))
         (get variable 'standard-value)
         (default-boundp variable)
         variable)))

(defun house-style--set (variable value)
  "Set the default value of option VARIABLE to VALUE, as Custom would."
  (funcall (or (get variable 'custom-set) #'set-default) variable value))

;;;; Off and on

(defun house-style--strip-hooks ()
  "Take the house style functions off the mode hooks; remember them.
Each entry of `house-style--hooks' is (HOOK ORIGINAL . FUNCTIONS):
HOOK's value before the first strip, and the functions taken off."
  (dolist (hook (house-style--mode-hooks))
    (let ((ours (seq-filter #'house-style--function-p (default-value hook))))
      (when ours
        (let ((entry (or (assq hook house-style--hooks)
                         (car (push (list hook (default-value hook))
                                    house-style--hooks)))))
          (dolist (function ours)
            (remove-hook hook function))
          (setcdr (cdr entry) (append (cddr entry) ours)))))))

(defun house-style--standard-variables ()
  "Give the house style options their standard values; remember them."
  (mapatoms
   (lambda (symbol)
     (when-let* ((variable (house-style--option symbol))
                 ((not (assq variable house-style--variables))))
       (push (cons variable (default-value variable)) house-style--variables)
       (house-style--set variable
                         (eval (car (get variable 'standard-value)) t))))))

(defun house-style--after-load (_file)
  "Keep the style off for what a file just loaded defined.
For `after-load-functions' while the house style is off."
  (house-style--strip-hooks)
  (house-style--standard-variables))

(defun house-style--restore-hook (hook original functions)
  "Put FUNCTIONS back on HOOK, whose value was ORIGINAL.
When nothing else changed HOOK meanwhile, ORIGINAL comes back as it
was, order included."
  (if (equal (default-value hook) (seq-difference original functions #'eq))
      (set-default hook original)
    (dolist (function (reverse functions))
      (add-hook hook function))))

(defun house-style--restore ()
  "Put back the hook functions and option values the style had."
  (pcase-dolist (`(,hook ,original . ,functions) house-style--hooks)
    (house-style--restore-hook hook original functions))
  (pcase-dolist (`(,variable . ,value) house-style--variables)
    (house-style--set variable value))
  (setq house-style--hooks nil
        house-style--variables nil))

;;;; Buffers

(defun house-style--styled-hooks ()
  "Return the mode hooks the house style is on, or was before it went off."
  (if house-style-is-off
      (mapcar #'car house-style--hooks)
    (seq-filter (lambda (hook)
                  (seq-some #'house-style--function-p (default-value hook)))
                (house-style--mode-hooks))))

(defun house-style--affected-p (hooks)
  "Return t if the current buffer's major mode runs one of HOOKS."
  (and (derived-mode-p '(prog-mode text-mode))
       (seq-some (lambda (mode) (memq (intern (format "%s-hook" mode)) hooks))
                 (derived-mode-all-parents major-mode))
       t))

(defun house-style--affected-buffers (hooks)
  "Return the buffers whose major mode runs one of HOOKS."
  (seq-filter (lambda (buffer)
                (with-current-buffer buffer
                  (house-style--affected-p hooks)))
              (buffer-list)))

(defun house-style--fresh-locals (mode)
  "Return the buffer-local variables of a fresh buffer in major mode MODE.
An alist of (VARIABLE . VALUE): what MODE and its hooks set up, the
house style among them when it is on.  Only variables with a value and
an interned name: `add-hook' keeps a hook's depths in a variable of no
name, which it looks after itself.  Return the symbol `failed' if MODE
signals an error there."
  (with-temp-buffer
    (condition-case nil
        ;; quietly: what a mode says as it starts is about no file
        (progn (let ((inhibit-message t)
                     (message-log-max nil))
                 (funcall mode))
               (seq-filter (lambda (entry)
                             (and (consp entry)
                                  (eq (car entry)
                                      (intern-soft (symbol-name (car entry))))))
                           (buffer-local-variables)))
      (error 'failed))))

(defun house-style--fresh (modes)
  "Return an alist of (MODE . LOCALS) for MODES: `house-style--fresh-locals'."
  (mapcar (lambda (mode) (cons mode (house-style--fresh-locals mode))) modes))

(defconst house-style--per-buffer-types
  '(buffer marker overlay window frame process hash-table timer
    treesit-parser treesit-node treesit-compiled-query)
  "Types of objects a buffer makes its own of, never `equal' to another's.")

(defun house-style--same-p (a b)
  "Return t if A and B are `equal' but for objects each buffer makes anew.
Two parsers, two compiled queries, two markers count as the same
wherever they stand in A and B (`house-style--per-buffer-types'): two
fresh buffers differ in them whatever the style."
  (cond ((equal a b) t)
        ((not (eq (type-of a) (type-of b))) nil)
        ((memq (type-of a) house-style--per-buffer-types) t)
        ((consp a)
         ;; along the list, not down the stack
         (let ((same t))
           (while (and same (consp a) (consp b))
             (setq same (house-style--same-p (car a) (car b))
                   a (cdr a)
                   b (cdr b)))
           (and same (house-style--same-p a b))))
        ((or (vectorp a) (recordp a) (closurep a))
         (let ((same (= (length a) (length b)))
               (i 0))
           (while (and same (< i (length a)))
             (setq same (house-style--same-p (aref a i) (aref b i))
                   i (1+ i)))
           same))))

(defun house-style--hook-p (variable value)
  "Return t if VARIABLE, whose value is VALUE, is a hook."
  (and (listp value)
       (string-match-p "-\\(?:hook\\|functions\\)\\'" (symbol-name variable))
       t))

(defun house-style--switch-hook (hook old new)
  "Carry this buffer's local HOOK from the functions in OLD to those in NEW.
OLD and NEW are HOOK's local values in a fresh buffer before and after
the switch.  Take off the functions only OLD has and add those only NEW
has, after the global ones when NEW has them there; whatever else is on
HOOK in this buffer stays.  Only named functions are moved."
  (dolist (function old)
    (when (and (symbolp function) (not (eq function t))
               (not (memq function new)))
      (remove-hook hook function t)))
  (dolist (function new)
    (when (and (symbolp function) (not (eq function t))
               (not (memq function old)))
      (add-hook hook function (if (memq function (memq t new)) 90 0) t))))

(defun house-style--switch-variable (variable new)
  "Give VARIABLE in this buffer what a fresh buffer has now.
NEW is (VARIABLE . VALUE) there, or nil when it has no local value.
Not when the file's or the directory's local variables set VARIABLE
here: that value is the project's, whatever the style."
  (unless (assq variable file-local-variables-alist)
    (if new
        (set (make-local-variable variable) (cdr new))
      (kill-local-variable variable))))

(defun house-style--switch-buffer (old new)
  "Carry this buffer over from the fresh-buffer locals OLD to NEW.
Each variable whose value differs between the two is switched, a hook
function by function; the rest of the buffer is left alone, and so
are the differences any two fresh buffers have (`house-style--same-p').
When a fresh buffer could not be made, run the major mode again
instead, and with it the file's and the directory's local variables."
  (if (or (eq old 'failed) (eq new 'failed))
      (progn (funcall major-mode)
             (hack-local-variables 'no-mode))
    (dolist (variable (delete-dups (mapcar #'car (append old new))))
      (let ((was (assq variable old))
            (now (assq variable new)))
        (unless (and was now (house-style--same-p (cdr was) (cdr now)))
          (if (house-style--hook-p variable (cdr (or now was)))
              (house-style--switch-hook variable (cdr was) (cdr now))
            (house-style--switch-variable variable now)))))))

;;;###autoload
(defun house-style-toggle ()
  "Switch between the house indentation style and Emacs's defaults.
Buffers in the affected modes take the other style's buffer-local
variables and hook functions; their major mode does not run again, so
their other state stays, and their text is not changed."
  (interactive)
  (let* ((turning-off (not house-style-is-off))
         (buffers (house-style--affected-buffers (house-style--styled-hooks)))
         (modes (delete-dups (mapcar (lambda (buffer)
                                       (buffer-local-value 'major-mode buffer))
                                     buffers)))
         (old (house-style--fresh modes)))
    (if turning-off
        (progn
          (house-style--strip-hooks)
          (house-style--standard-variables)
          (add-hook 'after-load-functions #'house-style--after-load))
      (remove-hook 'after-load-functions #'house-style--after-load)
      (house-style--restore))
    (setq house-style-is-off turning-off)
    (let ((new (house-style--fresh modes)))
      (dolist (buffer buffers)
        (with-current-buffer buffer
          (house-style--switch-buffer (alist-get major-mode old)
                                      (alist-get major-mode new)))))
    (message "Indentation: %s (%d buffers)"
             (if turning-off "Emacs defaults" "house style")
             (length buffers))))

(provide 'house-style)
;;; house-style.el ends here
