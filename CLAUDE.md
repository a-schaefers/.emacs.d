# CLAUDE.md

Guidance for AI assistants working in this Emacs configuration. The
repository is public.

## What this is

A personal Emacs 31 configuration: Emacs as a Lisp machine. The AI writes the
code, the owner reviews it in Magit, and the AI drives the running Emacs over
MCP (emacs-os-mcp). `README.org` states the philosophy; read it.

Layout:

- `early-init.el` -- turns off package.el for Elpaca; must stay separate.
- `init.el` -- the `boot` macro, `boot-reload`, the module manifest, and
  the switches for what loads (below).
- `modules/` -- the configuration, one file per concern
  (`init-defaults.el`, `init-elpaca.el`, `init-look.el`, `init-env.el`,
  `init-completion.el`, `init-review.el`, `init-code.el`, `init-web.el`,
  `init-langs.el`, `init-lsp.el`, `init-dap.el`, `init-lisp.el`,
  `init-comms.el`, `init-media.el`, `init-ai.el`, and `init-evil.el`, which
  is optional and off unless enabled); `use-package` forms only.
- `personal-example.el` -- template for `~/.personal.el` (below).
- `user-defaults.el` -- template for the user's `lisp.d/user.el` (below).
- `lib/` -- small local libraries (code, not configuration) loaded with
  `:load-path "lib"`:
  `better-defaults.el` (vendored from technomancy), `themeit.el`,
  `env-manager.el`, `better-shell-lite.el`, `house-style.el` (F6: the
  house indentation style or Emacs's defaults), `eglot-autostart.el`
  (starts Eglot when a language server is on PATH, in trusted content).

The startup buffer, the emacs-os commander (a comint REPL to the Workbench
orchestrator), is its own package in `~/repos/emacs-os-commander`, loaded
from `init-ai.el` like emacs-os-mcp.

Personal settings never go in the repository. Passwords and tokens live
in `~/.authinfo`; a package's own init file holds its account where it has
one (Wanderlust's `~/.wl`); everything else personal (name, nick, servers,
GPG key ids, local clones) goes in `~/.personal.el` (`boot-personal-file`),
loaded before the modules and logged in `boot-log` as `personal`. It loads
before Elpaca, so it only sets variables and hooks. Modules must not set
the variables it owns (not even with `:custom` or a `setq` in `:config`,
which would override it); a new personal setting gets a line in
`personal-example.el` instead.

What loads is the user's call, in `~/.personal.el`: `boot-disabled-modules`
skips modules of the manifest, `boot-disabled-packages` turns `use-package`
forms off by name (a default `:if` that `boot-disable-packages` adds to
`use-package-defaults`; Elpaca still installs an `:ensure`d one), and
`boot-enabled-modules` turns on the modules in `boot-optional-modules`
(`init-evil`). `boot-skipped` lists what did not load; `boot-loaded-p`
asks whether a module did.

The user has the last word: every `.el` file in `lisp.d/`
(`boot-lisp-directory`, untracked) loads after all the modules, in
alphabetical order, logged in `boot-log` as `lisp.d/NAME` and reloadable
with `boot-reload`. On the first start `user-defaults.el` is copied to
`lisp.d/user.el`; after an update `M-x boot-user-file-diff` compares the
two. Taste that a user may well not share (crux's takeover of `C-g`,
`C-a`, `C-o` and friends) goes in `user-defaults.el`, not in a module, and
anything there must work when the user deletes it. A change to
`user-defaults.el` reaches existing users only through that diff: say so
when you make one.

A language's house indentation style is a mode hook function named
`my/MODE-style` plus indent options set in `:custom` (names containing
"indent"). Keep to that: `house-style` finds them by those names, so F6
can switch every language to Emacs's defaults and back.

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
`elpaca` may use `:ensure`. An optional module goes at the end of the
manifest and in `boot-optional-modules`.

## Working here (MANDATORY)

- Propose changes first; edit only after the owner approves. When the owner
  gives a direct instruction ("add it", "drop X"), do exactly that.
- Never commit or push unless asked.
- The repository is public. No secrets in tracked files: passwords and tokens
  live in `~/.authinfo` (read through auth-source), never in the config.
- Test in a throwaway `emacs -Q --batch`, never by evaluating in the live
  session unless asked. Do not start a second Emacs server on the real
  socket; use a test `server-name`.

## Using the live Emacs (emacs-os-mcp)

How to drive the owner's live Emacs over emacs-os-mcp (the server, the
tools, the habits, env-manager) is in the owner's global
`~/.claude/CLAUDE.md`, since every project uses it. For this config:

- emacs-os-mcp is loaded from `~/repos/emacs-os-mcp` in
  `modules/init-ai.el`.
- Config changes go into the module on disk (after approval). Evaluating a
  changed form in the live session, or reloading a module, only when the
  owner asks. The environment (env-manager, `modules/init-env.el`) is the
  exception: change it and apply it live without asking, as the global file
  says.

## Direction

- Language servers and linters are optional layers, never requirements
  (`init-lsp`). Eglot starts only when a server is on PATH
  (`eglot-autostart-servers`) and the file is in `trusted-content`: a
  server may run project code. A linter runs only when it is on PATH, and
  only one that never runs project code runs outside `trusted-content`.
  Every code key works with and without a server: it dispatches to Eglot
  when the server has the capability and falls back to tags, ripgrep, the
  language's manual, query-replace or indentation otherwise. A new key
  goes in `my/code-keys` with both paths. Nothing in the echo area: the
  server's docs go in eldoc-box, diagnostics on their line (sideline).
- Debug adapters are the same kind of optional layer (`init-dap`): F7
  starts dape when an adapter for the language is installed
  (`my/dape-adapters`), offers to fetch a missing one
  (`my/dape-fetchers`, into `dape-adapter-dir`,
  `~/.emacs.d/debug-adapters`, untracked), and otherwise runs the
  language's plain debugger (`my/debug-plain-debuggers`: GUD's gdb, pdb,
  jdb, or node inspect, bash -x, ...); C-u F7 is the plain one always. A
  new language gets a line in each of the three.
- No lsp-mode, no IDE packages (dap-mode, treemacs, projectile and the
  like). Do not propose them.
- Tree-sitter is on, built in (`init-code`): `treesit-enabled-modes` t and
  grammars installed by Emacs itself, pinned, into
  `~/.emacs.d/tree-sitter`. Never rely on distro grammars or treesit-auto.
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
         modules/init-code.el \
         modules/init-web.el \
         modules/init-langs.el \
         modules/init-lsp.el \
         modules/init-dap.el \
         modules/init-lisp.el \
         modules/init-comms.el \
         modules/init-media.el \
         modules/init-ai.el \
         modules/init-evil.el \
         personal-example.el \
         user-defaults.el; do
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
  (crux's `C-g` remap in `user-defaults.el` is the owner's choice).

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
