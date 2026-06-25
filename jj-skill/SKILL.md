---
name: jujutsu-jj
description: Using the Jujutsu (jj) VCS on version 0.42+ — committing, messages with special characters, rebasing, squashing, splitting, bookmarks, remotes, tags, conflicts, workspaces, recovery, and git-to-jj idiom translation. Use when running jj commands or when a jj command errors or behaves unexpectedly.
---

# Working with jj (Jujutsu) 0.42+

Tiny by design. Measured across ~210 realistic first-try tasks on jj 0.42, ~85% of
operations needed no guidance — the model's defaults plus jj's error hints handle
them. What follows is the ~15% where a stale or git-shaped reflex actually costs a
wrong command. Each item below corresponds to a measured first-try failure.

## 1. Commit messages: the shell mangles `-m` (high-frequency, SILENT)

`jj describe -m "..."` / `jj commit -m "..."` pass the message through bash first.
Backticks run as commands, `$x`/`$(...)` expand, and quotes get stripped — storing
the WRONG description with **no error**.
- Prefer **single quotes**: `jj describe -m 'Fix `parse()` for $HOME ("urgent") 100%'`.
- For single quotes / multi-line / arbitrary bytes, use **`--stdin` + a quoted heredoc**
  (the shell expands nothing inside `<<'MSG'`):
  ```sh
  jj describe --stdin <<'MSG'
  Fix `parse()` and don't expand 'this' or "$that"
  MSG
  ```
- Repeated `-m` become blank-line-separated paragraphs. A message starting with `-`
  needs the glued form `-m='--whatever'` (a bare `-m '--x'` is parsed as a flag).
- jj keeps trailing whitespace verbatim.

## 2. Confirmed first-try corrections (each wasted a command in testing)

- **Change a commit's author:** `jj metaedit --author "Name <email>"` (specific) or
  `jj metaedit --update-author` (your configured identity). `jj describe/commit
  --author` and `--reset-author` were **removed** in 0.42 and error.
- **Undo a committed change's effect:** `jj revert -r X -d @` makes a reverse commit,
  then `jj new <revert>` to move your working copy onto it (the change won't leave
  `@` until you do). There is **no `jj backout`** (renamed to `revert`); `jj revert`
  also *requires* a placement flag (`-d`/`--insert-after`/`--insert-before`).
- **Create a tag:** `jj tag set <name> -r <rev>` — jj **can** author tags now (don't
  fall back to a bookmark thinking it can't).
- **Move a bookmark backward/sideways:** add `-B` / `--allow-backwards`
  (`jj bookmark set/move -r <older-rev>` errors without it).
- **Push:** a new bookmark needs **no** flag (`--allow-new` was removed); delete a
  remote bookmark with **`--deleted`** (not `--allow-deletes`). Pushing a rewritten
  commit needs no force.
- **Revsets:** a bare string is a **glob**, so `description("fix")` can match nothing.
  Use `description(substring:"fix")`. The git-tracking ref is `name@git`.
- **Templates:** in `jj evolog -T` and `jj file annotate -T`, use
  `commit.commit_id()` — the bare `commit_id` keyword only exists in `jj log`.
- **Config:** git-style diffs are `ui.diff-formatter = ":git"` (leading colon; the
  old `ui.diff.format` was removed). `jj config set` coerces `true`/`42` to bool/int —
  to store a string that *looks* boolean/numeric, quote it as TOML: `jj config set
  k '"true"'`.
- **Follow a remote line:** `jj bookmark track NAME@origin` — `jj bookmark create`
  alone makes a local-only bookmark that does NOT follow the remote.
- **Rebase that empties a commit:** add `--skip-emptied` to drop the now-redundant
  commit (else an empty one is left behind).
- **Squash without merging messages:** `jj squash -u` keeps the destination's
  description (plain `jj squash` concatenates both descriptions).
- **Abandon several commits at once:** `jj abandon 'X::Y'` (a revset range), not one
  at a time.

## 3. git reflexes that differ in jj

> Weaker/unknown models reach for git or removed-jj command *names* far more than
> stronger ones. The full list below is the superset (sized for the weakest model).

- **Show all commits:** `jj log -r 'all()'` — there is no `jj log --all` / `--oneline`
  (custom format: `-T 'template'`; limit: `--limit N`, not `-1`/`-n`).
- **Branches are `jj bookmark`** (`jj branch`/`jj branches` were removed). **Read a
  file is `jj file show`** (no `jj cat`). **List files: `jj file list`** (no `jj files`).
- No `jj checkout`/`switch`/`co`/`goto`/`jj update` → `jj edit REV` or `jj new REV`.
- No bare `jj push`/`fetch`/`pull`/`clone`/`init` → `jj git push`/`fetch`/`clone`/`init`.
- `git merge` → `jj new A B` (a commit with multiple parents). No `jj merge`.
- `git stash` → `jj new @-` to shelve, or `jj edit <change>` to resume. No `jj stash`.
- `git pull` → `jj git fetch` then `jj rebase`. No `jj pull`.
- `git checkout <branch>` → `jj new <bookmark>` / `jj edit`; `git checkout -b X` →
  `jj bookmark create X` + `jj new`. No `jj checkout`/`switch`.
- `git cherry-pick` → `jj duplicate <rev> --onto <dest>` (copies; `rebase` would MOVE).
- `git commit --amend` → `jj squash` (content) or `jj describe @-` (message only).
- `git reset --hard/--soft` → `jj restore` / `jj squash --from @-`. No `jj reset`.
- `git blame` → `jj file annotate`. `git clean` → plain `rm` (no `jj clean`).
- A fresh `jj git clone` does **not** auto-track `main`: `jj bookmark track main@origin`
  before working from it.

## 4. Stay non-interactive

- jj is configured `ui.paginate = never`; if unsure, prefix `JJ_PAGER=cat`.
- Avoid editors/TUIs: use `-m`/`--stdin`; path-based `jj split <paths>` and
  `jj squash <paths>` instead of interactive `-i`; and **resolve conflicts by editing
  the file then snapshotting** — `jj resolve` opens a TUI that needs a terminal.
- jj's conflicts are first-class: a conflicting `rebase`/`merge` does **not** stop.
  There is no `--continue`/`--abort`; you resolve the recorded conflicted commits
  afterward (descendants often auto-simplify once the first is fixed).

## 5. Recovery (no `jj op undo`)

- Undo the last operation: `jj undo`; redo: `jj redo`; inspect: `jj op log`.
- Target a specific past op: `jj op restore <id>` or `jj op revert <id>`. The removed
  forms are `jj op undo` and `jj undo <op-id>` (positional).
- Look at a past state without changing anything: `jj --at-operation <id> <cmd>`.
- `jj undo` is sequential and undoes the *last* operation — often a working-copy
  snapshot, not the verb you typed; check `jj op log` first.
- A stale second workspace clears with `jj workspace update-stale`.

For everything else — rebase/squash/split/absorb, bookmarks, basic commits — your
defaults are correct on 0.42, and jj's error hints catch the rare miss.

---
_jj 0.42 · **v2** (2026-06-25) · every line earned by a measured first-try failure + treatment flip; see `~/jj-experiment/docs/13-treatment-proof.md`._
