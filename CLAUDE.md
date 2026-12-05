# CLAUDE.md

Guidance for AI assistants working in this Emacs configuration. The
repository is public.

## What this is

A personal Emacs 31 configuration: Emacs as a Lisp machine. The AI writes the
code, the owner reviews it in Magit, and the AI drives the running Emacs over
MCP (emacs-os-mcp). `README.txt` states the philosophy; read it.

Layout:

- `early-init.el` -- turns off package.el for Elpaca; must stay separate.
- `init.el` -- the `boot` macro, `boot-reload` and the module manifest.
- `modules/` -- the configuration, one file per concern
  (`init-defaults.el`, `init-elpaca.el`, `init-look.el`, `init-env.el`,
  `init-completion.el`, `init-review.el`, `init-lisp.el`, `init-comms.el`,
  `init-media.el`, `init-ai.el`); `use-package` forms only.
- `lib/` -- small local libraries (code, not configuration) loaded with
  `:load-path "lib"`:
  `better-defaults.el` (vendored from technomancy), `themeit.el`,
  `env-manager.el`, `better-shell-lite.el`.

The startup buffer, the emacs-os commander (a comint REPL to the Workbench
orchestrator), is its own package in `~/repos/emacs-os-commander`, loaded
from `init-ai.el` like emacs-os-mcp.

`boot` loads the modules in manifest order. A module that fails is logged and
skipped, so the rest still boots. `boot-log` holds (MODULE SECONDS ERROR) for
each module: check it over MCP (`eval boot-log`) instead of guessing from
*Messages*. To reload one module in the running Emacs, `M-x boot-reload`; its
docstring says exactly what a reload does and does not do.

Modules: `init-NAME.el` provides `init-NAME`, with the standard header
(lexical-binding, `no-byte-compile`), Commentary, Code, `provide` and footer.
A change goes in the module for that concern; a new concern gets a new module
and a line in the manifest. Order matters: `defaults` loads before `elpaca`
(so later modules can override better-defaults), and only modules after
`elpaca` may use `:ensure`.

## Working here (MANDATORY)

- Propose changes first; edit only after the owner approves. When the owner
  gives a direct instruction ("add it", "drop X"), do exactly that.
- Never commit or push unless asked.
- The repository is public. No secrets in tracked files: passwords and tokens
  live in `~/.authinfo` (read through auth-source), never in the config.
- Drive the live Emacs through the emacs-os-mcp tools. Use `emacsclient` only
  when the owner explicitly allows it for a specific job.
- Test in a throwaway `emacs -Q --batch`, never by evaluating in the live
  session unless asked. Do not start a second Emacs server on the real
  socket; use a test `server-name`.

## Using the live Emacs (emacs-os-mcp)

The owner's running Emacs is an MCP server, named `emacs` in Claude Code (tools
appear as `mcp__emacs__*`). `emacs-os-mcp-mode` starts it on
`elpaca-after-init`; it listens on `127.0.0.1:8731` with a bearer token in
`~/.emacs.d/emacs-os-mcp-token` (a secret: never print or commit it). The
package is loaded from `~/repos/emacs-os-mcp-slime` (branch `slime-tools`)
while the SLIME tools are being tried; see `modules/init-ai.el`.

If the tools are missing or refuse to connect, Emacs is probably not running
or started after this session did. Ask the owner to start Emacs, then run
`/mcp` to reconnect. The tool list is read once at connect, so after changing
the server's code Emacs must restart and the client reconnect.

Tools:

- Look: `state` (frames, windows, buffers, the minibuffer, recent events;
  start here), `screenshot`, `buffer_list`, `buffer_read`.
- Act like a person: `run_command` (`M-x`, with answers for its prompts),
  `send_keys`, `type_text`, `minibuffer` (answer, pick or cancel a prompt),
  `wait` (until Emacs settles or something happens).
- Edit: `file_open`, `buffer_edit`, `buffer_insert`, `buffer_save`,
  `buffer_kill`.
- Ask Emacs: `eval`, `describe`, `apropos`, `find_source`, `info`.
- Common Lisp through SLIME: `lisp_status` (start here), `lisp_eval`,
  `lisp_compile`, `lisp_debugger`, `lisp_xref`, `lisp_describe`,
  `lisp_macroexpand`. They need `M-x slime` running; if it is not, say so
  rather than starting it. Ask before loading a project's systems.

Habits:

- Call `state` before acting and read what each result reports back (every
  result carries the events since the last call).
- Prefer acting through commands and keys, so hooks, undo and prompts behave
  as they do for the owner. Use `eval` to inspect, or when no command fits.
- This is the owner's live session: nothing destructive (killing modified
  buffers, `kill-emacs`, reverting unsaved work) without asking.
- Password prompts are the owner's. The tools never answer them; tell the
  owner and wait.
- Config changes go into the module on disk (after approval). Evaluating a
  changed form in the live session, or reloading a module, only when the owner
  asks.
- Working on emacs-os-mcp itself: follow that repository's `CLAUDE.md`.
  Never test the server against this live Emacs; use a disposable
  `emacs -Q` on a spare port.

## Direction

- No LSP, no tree-sitter, no linters, no IDE packages. Do not propose them.
- When the AI needs more visibility into Emacs or a runtime, propose a tool in
  emacs-os-mcp (`~/repos/emacs-os-mcp`) instead of a package here.
- Built-ins first. A third-party package must earn its place.
- Every package is a `use-package` form, deferred unless it must load at
  startup. `:ensure t` installs through Elpaca; `:ensure nil` is built in or
  in `lib/`.
- `(add-hook 'after-init-hook #'elpaca-wait)` is deliberate (it fixed startup
  races). Keep it. The Elpaca installer block stays verbatim from upstream's
  README; replace it whole when upgrading.

## Checks before handing back a change

```sh
# init.el and every module parse (the modules in manifest order; a new
# module gets a line here too)
for f in init.el \
         modules/init-defaults.el \
         modules/init-elpaca.el \
         modules/init-look.el \
         modules/init-env.el \
         modules/init-completion.el \
         modules/init-review.el \
         modules/init-lisp.el \
         modules/init-comms.el \
         modules/init-media.el \
         modules/init-ai.el; do
  emacs -Q --batch --eval "(with-temp-buffer (insert-file-contents \"$f\") (emacs-lisp-mode) (check-parens))"
done

# a lib/ file byte-compiles cleanly (write the .elc somewhere temporary)
emacs -Q --batch -L lib -f batch-byte-compile lib/FILE.el
```

`lib/better-defaults.el` has three known free-variable warnings from upstream;
leave them. `lib/env-manager.el` is marked `no-byte-compile`.

Verify key bindings, commands and variables against the installed packages
(`elpaca/builds/`) in batch rather than from memory.

## Emacs Lisp standards (MANDATORY)

All code follows the GNU Coding Standards and the Emacs Lisp conventions:

- GNU Coding Standards: https://www.gnu.org/prep/standards/
- Emacs Lisp Tips and Conventions:
  https://www.gnu.org/software/emacs/manual/html_node/elisp/Tips.html

Where this config differs from package conventions, it says so below.

### Naming

- Own functions and variables in modules use the `my/` prefix (the existing
  convention). Each `lib/` file keeps its own prefix (`themeit/`,
  `better-shell-`, ...); follow the file you are in.
- Predicates: one-word names end in `p` (`framep`), multi-word in `-p`
  (`frame-live-p`).
- Boolean variables: `-flag` suffix or `is-foo`, not `-p`.
- Function-storing variables end in `-function`; hooks follow hook naming.
- File and directory variables use `file`, `file-name` or `directory`, never
  `path` (reserved for search paths).
- No `*var*` naming.

### Code

- Lexical binding in every file.
- `#'function` for function references, not `'function`.
- `(provide 'feature)` at the end of each `lib/` file.
- `require` for hard dependencies; `(eval-when-compile (require 'bar))` for
  macro-only ones. Prefer autoloads and deferred loading.
- `cl-lib`, never `cl`.
- No `defadvice`. In modules, use use-package's `:config`, `:init`, `:hook`
  and `:bind` instead of `with-eval-after-load` or `eval-after-load`.
- Never redefine or advise Emacs primitives.
- A new library in `lib/` must not change behavior just by loading, unless it
  is a configuration library by design (`themeit`, `env-manager` and
  `better-defaults` are).
- Default indentation; never put closing parens on their own line.
- No trailing whitespace; `?\s` for a space character; UTF-8 source.
- Decompose long functions into smaller documented ones.

### Key bindings

- The modules are the user's configuration, so `C-c LETTER` and F5 to F9 are
  fine there.
- Libraries in `lib/` must not bind `C-c LETTER` or F5 to F9.
- `C-c CTRL-CHAR`, `C-c DIGIT` and `C-c { } < > : ;` are for major modes;
  `C-c` plus other punctuation is for minor modes.
- Never bind `C-h` after a prefix, or sequences ending in `ESC` or `C-g`
  (crux's `C-g` remap in `init-lisp` is the owner's choice).

### Docstrings

- Every function and variable defined here gets a docstring.
- First line: a complete sentence, imperative, capitalized, ending with a
  period, at most 74 characters. "Return X.", not "Returns X."
- Arguments in UPPERCASE ("Evaluate FORM and return its value.").
- Symbols as `` `lambda' ``; `t` and `nil` unquoted.
- Predicates start with "Return t if"; boolean variables with "Non-nil
  means".
- User options in libraries use `defcustom`.
- Use `\\[command]` for key bindings, not literal keys.
- Do not indent continuation lines to align with the first line; no leading
  or trailing whitespace.

### Comments

- `;` inline, right of code. `;;` at code level, describing what follows.
- `;;;` at the left margin for file sections; `;;;;` for sub-sections
  (`init.el` uses `;;;;` headings).
- Standard sections: `;;; Commentary:`, `;;; Code:`, `;;; FILE ends here`.
- Comments say why, briefly. Key cheat sheets live as comments above the
  package they describe.

### File headers (lib/)

```elisp
;;; foo.el --- Description  -*- lexical-binding: t; -*-
;; Copyright, Author, Keywords, URL headers
;; License boilerplate
;;; Commentary:
;;; Code:
;; ... code ...
(provide 'foo)
;;; foo.el ends here
```

### Programming tips

- `forward-line`, not `next-line` or `previous-line`.
- In programs, do not call `beginning-of-buffer`, `end-of-buffer`,
  `replace-string`, `replace-regexp`, `insert-file` or `insert-buffer`.
- `message` for the echo area, not `princ`.
- `error` or `signal` for errors (not `message`, `throw`, `sleep-for`,
  `beep`). Error messages: capitalized, no trailing period.
- Prompts: questions end with `?`; defaults shown as `(default VALUE)`.
- Progress messages: "Operating..." then "Operating...done".
- Lists over vectors; iteration over recursion; `memq`, `member`, `assq`,
  `assoc` over hand-written loops.
- No polling loops; use timers, sentinels and hooks.

### Compiler warnings

- `(defvar foo)` for free variables, `declare-function` for functions defined
  elsewhere, `with-no-warnings` only as a last resort.

## Testing

Only when a `lib/` file grows real logic. Use ERT. A test explains a contract,
a decision or a "why"; skip getter/setter round-trips, default-value checks
and feature-provided checks.

## Writing style

No Unicode em-dashes, en-dashes or emojis in `CLAUDE.md` or code comments.
Use `--` with spaces, or rewrite.
