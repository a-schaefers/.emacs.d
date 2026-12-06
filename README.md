# .emacs.d

![The emacs-os commander at startup, waiting at its λ prompt](screenshots/commander.png)

```txt
                          .emacs.d
                          --------

  emacs-init-time 0.264076 seconds

  Emacs as a Lisp machine

  the AI writes the code, I review it in Magit

  the AI drives this Emacs over MCP (emacs-os-mcp), so it sees what I see

  when the AI needs to see more, we build an MCP tool, not install a package

  no LSP, no linters -- for Lisp the REPL is the IDE; for everything else,
  the AI and minuet write, built-in tree-sitter highlights, ctags
  navigates, Magit and ediff review, and the compilers debug (see
  NAVIGATING CODE)

  prefers builtins (project.el, transient, modus, rcirc); a package has to
  earn its place, or be ten years of muscle memory (crux, paredit)

  everything is use-package wrapped and deferred

  Emacs is where I live: mail, IRC, music, video and the web


STRUCTURE
---------

  early-init.el       disables package.el for Elpaca
  init.el             the boot macro and the module manifest
  modules/            the config, one file per concern, use-package only
  lib/                small local libraries, loaded with :load-path "lib"

  modules (loaded in this order by boot):

    defaults            better-defaults, built-ins, global keys, server
    elpaca              package manager; :ensure works from here on
    look                font, theme, frame (themeit)
    env                 env vars, PATH (env-manager)
    completion          vertico, orderless, consult
    review              magit, ediff, project.el, shells
    code                tree-sitter, compile (F5), tags, debuggers,
                        saving code
    lisp                slime, paredit, crux
    comms               wanderlust, rcirc
    media               emms, jellyfin, elcava, embr
    ai                  emacs-os-mcp, the emacs-os commander, minuet

  a module that fails is logged in boot-log and skipped; the rest still
  boots.  M-x boot-reload reloads one module in the running Emacs.

  lib:

    better-defaults     technomancy's better-defaults, vendored
    themeit             font, theme, frame and UI settings
    env-manager         env vars and PATH
    better-shell-lite   a shell in the current directory


EMACS-OS COMMANDER
------------------

  Emacs starts in *emacs-os commander*, a comint REPL whose other end
  is the Workbench orchestrator (https://github.com/a-schaefers/workbench):
  a Claude Code session in workbench mode in ~/repos/emacs-os-commander,
  the package's own repo, which answers by driving this Emacs over
  emacs-os-mcp.  Each line goes over Workbench's chat API with the agent
  token emacs-os-commander, read from ~/.authinfo:

    machine localhost port 8090 login emacs-os-commander password wba-...

  F12 shows or hides it in a window; ` drops it down over the frame
  like a Quake console (C-u ` types a real backtick); a reply waiting
  shows as a count in the mode line.  /start launches the
  orchestrator in tmux, /status checks that it listens, /help lists the
  rest.  The header line ends with tmux attach -t emacs-os-commander, to
  watch the orchestrator or answer its prompts.  C-c C-c interrupts it;
  M-p / M-n walk the history.


NAVIGATING CODE
---------------

  No LSP, in any language.  Instead:

    highlighting    tree-sitter, built into Emacs: every language with a
                    tree-sitter mode uses it (Rust, Go, TypeScript, C, ...)
    writing         the emacs-os commander (the AI writes the code), and
                    minuet for completion at point, on demand
    navigating      ctags for definitions (M-. M-, M-?), consult and
                    ripgrep to find files and search them
    reviewing       Magit, and ediff when it takes two files side by side
    debugging       mostly the compilers and interpreters themselves,
                    through F5 (compile-command): their errors link
                    straight into the code; gdb, rust-gdb and pdb when
                    it takes stepping through

  Lisp has more: the REPL is the IDE (SLIME, below).

  Tree-sitter grammars:
    The first file of a language fetches and compiles its grammar, at
    the version Emacs pins, into ~/.emacs.d/tree-sitter (a few seconds,
    once; git ignores it).  A new machine needs only git and a C/C++
    compiler.  Don't install grammars from the distro (Arch's
    tree-sitter-* packages): they follow upstream, not what Emacs's modes
    were written for.  If one is installed anyway, Emacs's own is put in
    place over it the first time it's used.

  C and C++: Linux kernel style (tabs, 8 wide).

  Documentation, the same key in every language:
    C-c C-d d       docs for the symbol at point, in another window
                    (C-c C-d C-d too; SLIME's key)
      Emacs Lisp    *Help*, at once (also in IELM)
      Common Lisp   SLIME's own
      C, C++        the man page, section 3 (pacman -S man-pages);
                    std::strlen is strlen(3)
      Python        pydoc
      Go            go doc (go-ts-mode's docstring command: M-x)
      Rust          the local rustdoc (rustup component add rust-docs),
                    in eww: a path opens its page, a bare name the page
                    of that item (it asks when several share the name);
                    C-u first for this project's docs (cargo doc)
      Lua           the reference manual for the installed version,
                    online, at the function

  Links open in eww (browse-url); M-x embr-browse for a page that needs
  a real browser.

  Find a file:
    C-c p f         in the project (project.el, git's file list)
    C-c f f         in the project, or this directory outside one
                    (ripgrep's file list, dotfiles too, not .gitignore's)
                    both match fuzzily as you type: "ut py" or "utpy"
                    finds pkg/util.py

  Search:
    C-s / C-r       this buffer (consult-line): every matching line,
                    previewed as you move; words in any order, each
                    literal or a regexp (not fuzzy)
      C-s / C-r     in it: next / previous match
      C-s           on an empty prompt: the last search again
    C-c p s g       inside every file of the project, live as you type
                    (consult-ripgrep)
    C-x p g         the same, once, into an xref buffer (ripgrep)
    C-M-s / C-M-r   isearch, by regexp

  Definitions (tags; Emacs Lisp and SLIME use their own, smarter M-.):
    M-.             jump to the definition at point
    M-,             back
    M-?             references (a ripgrep search for the name)

    The first M-. in a project tags its files, and every save keeps the
    tags current (etags-regen-mode).  Universal Ctags does the tagging
    when it's installed (pacman -S ctags) and knows JS, TS, shell and
    more; otherwise Emacs's own etags.  The tags files live in the temp
    directory, never in the project.  Tags know names, not types: five
    methods called spin, and M-. asks which.

  Compile or run:
    F5              compile: edit the command on the fly (make, cargo run,
                    gcc -o foo foo.c && ./foo, ./bench.sh); it's remembered
    g               in *compilation*, run it again
    C-u F5          interactive, for a script that reads input
    RET / click     on a file:line:col, jump to the code (in shells too)
    M-g n / M-g p   next / previous error, from any buffer

  Debug (GUD, the built-in debugger front end; the same keys for all):
    M-x gdb         C and C++: build with gcc -g -O0, then gdb -i=mi ./prog
                    opens source, locals, stack, breakpoints and the
                    program's I/O in one layout, at main
    M-x my/rust-gdb Rust: cargo build, then rust-gdb (gdb with Rust's
                    pretty printers: a String shows "hello"), with the
                    Cargo binary filled in
    M-x pdb         Python: python -m pdb script.py

    in the source, while it runs:
      C-x C-a C-b   break here (in gdb also: click the fringe)
      C-x C-a C-d   delete the breakpoint here
      C-x C-a C-n   next line             C-x C-a C-s   step into
      C-x C-a C-f   finish the function   C-x C-a C-r   continue
      C-x C-a C-p   print the expression at point
      hover         a variable's value
    type in the debugger's buffer (*gud-...*) for anything else: run,
    print x, bt; quit ends it, and gdb puts your windows back.  System
    libraries get their symbols from Arch's debuginfod, without asking.

  Review:
    M-x magit       Magit status (also C-x g): stage, commit, diff, log,
                    blame
    e               in Magit, ediff the file at point, side by side
    M-x ediff       compare any two files, side by side

  Write code in a pinch (minuet, an AI completion on demand):
    M-/             complete at point
    C-u M-/         next backend: DeepInfra -> Ollama (local) -> hippie
    TAB / M-a / M-w accept it / a line / a word     M-e  dismiss


SLIME
-----

  M-x slime starts sbcl.  Quit with ,quit in the REPL.

  Evaluate (in a .lisp buffer):
    C-x C-e       eval the sexp before point
    C-c C-p       ...and pretty-print it
    C-M-x         eval the top-level form
    C-c C-r       eval the region
    C-c :         eval an expression you type
    C-c C-b       interrupt

  Compile:
    C-c C-c       compile the top-level form
    C-c C-k       compile and load the file
    C-c M-k       compile the file only
    C-c C-l       load a file
    M-n / M-p     next / previous compiler note
    C-c M-c       clear the notes

  Find your way around:
    M-.           jump to definition
    M-,           jump back
    M-_           find uses (M-? is paredit's convolute in lisp buffers)
    C-c C-w c     who calls this
    C-c C-w w     what this calls
    C-c C-w r     who references this variable
    C-c C-w s     who sets it
    C-c <         list callers
    C-c >         list callees

  Documentation and completion:
    C-c C-d d     describe symbol
    C-c C-d C-d   describe symbol (alternate)
    C-c C-d f     describe function
    C-c C-d a     apropos
    C-c C-d p     apropos in a package
    C-c C-d h     HyperSpec page for the symbol
    C-c C-d ~     HyperSpec: format directives
    C-M-i         complete the symbol
    C-c C-s       fill in a form's arguments

  Macros, inspecting, tracing:
    C-c C-m       macroexpand once
    C-c M-m       macroexpand all the way
    C-c M-e       macrostep: expand step by step in place (q quits)
    C-c I         inspect a value
    C-c C-t       toggle tracing a function
    C-c M-d       disassemble a function
    C-c C-u       undefine a function

  REPL (C-c C-z jumps there):
    RET           send the input
    C-RET         close open parens and send
    M-p / M-n     previous / next input
    M-r           search input history
    C-c C-c       interrupt
    C-c M-o       clear the REPL
    ,             shortcuts: ,quit ,restart-inferior-lisp ,change-package ...

  Debugger (SLDB, opens on an error):
    0 1 2 ...     pick a restart
    a / q         abort / quit to top level
    n / p         down / up a frame
    t             show a frame's locals
    v             the frame's source
    e / i         eval / inspect in the frame
    r / R         restart / return from a frame
    C             inspect the condition
    s / x / o     step into / over / out
    c             continue

  Inspector:
    RET           open the thing at point
    l             back
    e             eval with * bound to the object
    . / d         source / describe
    q             quit

  Threads and connections:
    C-c C-x t     list threads
    C-c C-x c     list connections


PAREDIT
-------

  Structural editing for Emacs Lisp and Common Lisp.  Parens always
  stay balanced.

  Paredit enabled for:

    emacs-lisp  ielm  M-:  lisp

  Moving:
    C-M-f       forward a sexp
    C-M-b       backward a sexp
    C-M-u       up a level, backward
    C-M-d       down a level, forward
    C-M-n       up a level, forward
    C-M-p       down a level, backward
    C-M-a       beginning of defun
    C-M-e       end of defun
    C-M-SPC     mark the sexp

  Changing structure:
    C-right     slurp: pull the next sexp in
    C-left      barf: push the last sexp out
    C-M-left    slurp from the left
    C-M-right   barf to the left
    M-(         wrap in parens
    M-"         wrap in a string
    M-s         splice: drop the enclosing parens
    M-up        splice, killing what's before point
    M-down      splice, killing what's after point
    M-r         raise: replace the parent with this sexp
    M-S         split the sexp
    M-J         join sexps
    M-?         convolute

  Killing and formatting:
    C-k         kill to the end, balanced
    C-M-k       kill the sexp
    M-;         comment dwim
    M-q         reindent the defun


KEYBINDS
--------

  C-c i           edit init.el
  F5              compile
  C-<return>      shell in current dir (better-shell-lite)
  C-c p           project prefix (project.el's C-x p, plus C-c p s g)

  Window management:
    C-1             delete-other-windows
    C-2             split-window-below
    C-3             split-window-right
    C-0             delete-window
    C-<tab>         other-window / switch-buffer (crux)
    S-<right>       enlarge-window-horizontally
    S-<left>        shrink-window-horizontally
    S-<down>        shrink-window-vertically
    S-<up>          enlarge-window-vertically

  Editing (crux):
    C-g             keyboard-quit-dwim
    C-a             move-beginning-of-line-dwim
    C-o             smart-open-line
    C-c d           duplicate line or region
    C-c D           duplicate and comment
    C-c k / C-c C-k kill whole line
```
