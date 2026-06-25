---
name: jujutsu-jj
description: jj (Jujutsu 0.42+) quick corrections for the few first-try traps. Use when running jj.
---
# jj 0.42 — Opus (terse, Layer A)

Opus is ~85% first-try-clean on jj 0.42; these are its measured misses. Everything
else (bookmarks, init, rebase/squash/split/absorb, conflicts, remotes, recovery via
`jj op log`+`jj undo`) it already gets right — no notes needed.

- **Messages go through the shell.** `jj describe -m "..."` / `jj commit -m "..."`
  with backticks/`$`/quotes is silently mangled. Single-quote, or
  `jj describe --stdin <<'MSG'` … `MSG` for special chars / multi-line.
- **Author:** `jj metaedit --author "Name <email>"` (or `--update-author`). NOT
  `jj describe/commit --author` or `--reset-author` (removed).
- **Move a bookmark backward/sideways:** `jj bookmark set|move -B/--allow-backwards`.
- **Push:** a new bookmark needs no flag (`--allow-new` removed); delete with `--deleted`.
- **Revset string is a glob** → `description(substring:"fix")`. git-tracking ref = `name@git`.
- **Templates:** `jj evolog -T` / `jj file annotate -T` use `commit.commit_id()`
  (the bare `commit_id` keyword only works in `jj log`).
- **Paths are cwd-relative even with `-R`** → `jj file show -r REV 'root:path'`.
- **Config git diff:** `ui.diff-formatter = ":git"` (leading colon; old `ui.diff.format` gone).
- **Undo a commit's effect:** `jj revert -r X -d @` makes a reverse commit, then
  `jj new <revert>` to put your working copy on it (the file stays in `@` until you
  move onto the revert). No `jj backout`.
- **Tags ARE creatable:** `jj tag set <name> -r <rev>`.
- **Stay non-interactive:** `jj resolve` opens a TTY — resolve conflicts by editing
  the file + snapshot. Pager is off (`ui.paginate=never`; else `JJ_PAGER=cat`).

---
_jj 0.42 · **v2** (2026-06-25) · every line earned by a measured first-try failure + treatment flip; see `~/jj-experiment/docs/13-treatment-proof.md`._
