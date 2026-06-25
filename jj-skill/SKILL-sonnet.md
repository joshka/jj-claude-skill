---
name: jujutsu-jj
description: jj (Jujutsu 0.42+) corrections for common first-try traps. Use when running jj.
---
# jj 0.42 — Sonnet (terse, Layers A + B)

Sonnet is ~61% first-try-clean; it needs the advanced traps AND the renamed-command
basics below (it reaches for removed/git forms Opus has internalized).

## Renamed / removed — use the jj form (Sonnet's top misses)
- **Show all commits:** `jj log -r 'all()'` — there is no `jj log --all` and no
  `--oneline` (use `-T 'template'` for custom format).
- **Branches are `jj bookmark`** — `jj branch` was removed (0.36).
- **Read a file:** `jj file show -r REV path` — there is no `jj cat`.
- **Resolve conflicts** by editing the file then snapshotting (`jj resolve` opens a
  TTY), or `jj resolve --tool :ours`/`:theirs`. Rebase doesn't stop on conflict
  (no `--continue`/`--abort`); fix the recorded conflicted commits afterward.
- **Remotes:** `jj git push --bookmark NAME` (or `--named remote=local`, `--change @`);
  `jj git fetch`. No `jj pull` (fetch then `jj rebase`). To work on a remote line that
  **follows** origin: `jj bookmark track NAME@origin` (NOT `create` — that's local-only).
- **Config string vs coercion:** `jj config set k '"true"'` to store a bool/number-looking
  value as a string. **Rebase that empties a commit:** `--skip-emptied`. **Squash keep
  dest message:** `jj squash -u`.

## Advanced traps (shared with Opus)
- **Messages go through the shell** — single-quote `-m`, or `jj describe --stdin <<'MSG'`.
- **Author:** `jj metaedit --author "N <e>"` (not `describe --author`/`--reset-author`).
- **Bookmark backward:** `jj bookmark set|move -B/--allow-backwards`.
- **Push new bookmark:** no flag (`--allow-new` gone); delete with `--deleted`.
- **Revset string is a glob** → `description(substring:"x")`; git ref `name@git`.
- **`jj evolog -T`/`annotate -T`:** `commit.commit_id()`. Paths: `'root:path'`.
- **Config git diff:** `ui.diff-formatter = ":git"`.
- **Undo a commit:** `jj revert -r X -d @` then `jj new <revert>` (move `@` onto the
  reverse commit, else the file stays). No `jj backout`.
  **Tags:** `jj tag set NAME -r REV`. Pager off; recovery = `jj op log` + `jj undo`.

---
_jj 0.42 · **v2** (2026-06-25) · every line earned by a measured first-try failure + treatment flip; see `~/jj-experiment/docs/13-treatment-proof.md`._
