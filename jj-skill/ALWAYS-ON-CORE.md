# Always-on jj core (for AGENTS.md / CLAUDE.md when the experiment is closed)

> The minimal block to paste into an always-loaded file: only the highest-frequency
> + highest-confidence items. The fuller `SKILL.md` loads on demand for the rest.
> NOT installed yet — keeping always-loaded context jj-free until the experiment is
> done (so future runs stay uncontaminated).

```md
## jj (Jujutsu 0.42+) quick correctness notes
- Commit messages pass through the shell: `jj describe -m "..."` with backticks/`$`/
  quotes is silently mangled. Single-quote it, or use `jj describe --stdin <<'MSG'`.
- Change author: `jj metaedit --author "N <e>"` (not `describe --author`/`--reset-author`).
- Undo a commit's effect: `jj revert -r X -d @` then `jj new <revert>` (no `jj backout`).
- Tags ARE creatable: `jj tag set <name> -r <rev>`.
- Move a bookmark backwards: `jj bookmark set -B/--allow-backwards`.
- Push a NEW bookmark: no flag needed (`--allow-new` is gone); delete: `--deleted`.
- Revset string is a glob: use `description(substring:"x")`.
- No `jj stash`/`pull`/`checkout`/`reset`/`merge`/`clean`; recovery is `jj op log` +
  `jj undo`/`jj op restore` (not `jj op undo`).
- jj moves monthly — when unsure of a flag, trust the error hint over memory; don't
  hard-code deprecations (e.g. `bookmark@remote` is deprecated now, returning ~0.43).
```

Each line maps to a measured first-try failure (see JUSTIFICATION-LEDGER.md). Cost:
~12 always-loaded lines; buys removal of the recurring/high-frequency first-try
errors (messages, author, backout, tags, bookmark-set, push flags, revset glob).
