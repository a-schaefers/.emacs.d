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
;;   run their major mode again, so they indent as Emacs does out of the
;;   box.  Files that load later get the standard values too.
;; - On: everything is put back the way it was.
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

(defun house-style--affected-p (hooks)
  "Return t if the current buffer's major mode runs one of HOOKS."
  (and (derived-mode-p '(prog-mode text-mode))
       (seq-some (lambda (mode) (memq (intern (format "%s-hook" mode)) hooks))
                 (derived-mode-all-parents major-mode))
       t))

(defun house-style--reapply (hooks)
  "Run the major mode again in each buffer whose mode runs one of HOOKS.
Return the number of buffers."
  (let ((count 0))
    (dolist (buffer (buffer-list))
      (with-current-buffer buffer
        (when (house-style--affected-p hooks)
          (funcall major-mode)
          (setq count (1+ count)))))
    count))

;;;###autoload
(defun house-style-toggle ()
  "Switch between the house indentation style and Emacs's defaults.
Buffers in the affected modes run their major mode again; their text
is not changed."
  (interactive)
  (let* ((turning-off (not house-style-is-off))
         (hooks (progn
                  (if turning-off
                      (progn
                        (house-style--strip-hooks)
                        (house-style--standard-variables)
                        (add-hook 'after-load-functions
                                  #'house-style--after-load))
                    (remove-hook 'after-load-functions
                                 #'house-style--after-load))
                  (mapcar #'car house-style--hooks))))
    (unless turning-off
      (house-style--restore))
    (setq house-style-is-off turning-off)
    (message "Indentation: %s (%d buffers)"
             (if turning-off "Emacs defaults" "house style")
             (house-style--reapply hooks))))

(provide 'house-style)
;;; house-style.el ends here
