---
name: jujutsu-jj
description: jj (Jujutsu 0.42+) command guide and git→jj translation. Use whenever running jj.
---
# jj 0.42 — Haiku (Layers A + B + C ≈ full)

Haiku is ~37% first-try-clean: it defaults to git command names and invents
subcommands. It needs the full git→jj map plus the basics and advanced traps.

## git → jj (Haiku's most common reflexes — these git names DON'T exist in jj)
| you typed | use instead |
|-----------|-------------|
| `jj checkout REV` / `jj co` / `jj switch` / `jj goto` / `jj update` | `jj edit REV` (edit it) or `jj new REV` (new change on it) |
| `jj branch` / `jj branches` | `jj bookmark` (list: `jj bookmark list`) |
| `jj cat FILE` | `jj file show -r REV path` |
| `jj move` | `jj rebase` (move a commit) or `jj squash` (move changes) |
| `jj push` / `jj fetch` / `jj pull` / `jj clone` / `jj init` | `jj git push` / `jj git fetch` / (fetch+`jj rebase`) / `jj git clone` / `jj git init` |
| `jj merge` | `jj new A B` (commit with 2+ parents) |
| `jj stash` | `jj new @-` (shelve) or `jj edit CHANGE` (resume) |
| `jj reset` / `jj revert FILE` | `jj restore <paths>` ; `git reset --soft` → `jj squash --from @-` |
| `jj clean` | plain `rm` (no jj command) |
| `jj files` / `jj publish` / `jj pointer` | `jj file list` / `jj git push` / `jj bookmark` |

## `jj log` basics (Haiku errors here 59×)
- `jj log` (graph), `jj log -r 'all()'` (NO `--all`), `jj log -r REVSET`.
- Limit: `jj log --limit N` (NOT `-1` / `-n`). Custom format: `-T 'commit_id.short() ++ "\n"'`.
- No `--oneline`.

## Basics (Layer B)
- Branches = `jj bookmark` (no `jj branch`). Read file = `jj file show` (no `jj cat`).
- Resolve conflicts by editing the file + snapshot (no `jj resolve` TTY; or `--tool :ours`).
  Rebase doesn't halt on conflict — no `--continue`/`--abort`.

## Advanced traps (Layer A)
- **Messages go through the shell** — single-quote `-m`, or `jj describe --stdin <<'MSG'`.
- **Author:** `jj metaedit --author "N <e>"` (not `describe --author`/`--reset-author`).
- **Bookmark backward:** `jj bookmark set|move -B/--allow-backwards`.
- **Push new bookmark:** no flag (no `--allow-new`); delete `--deleted`.
- **Revset string is a glob** → `description(substring:"x")`. Paths: `'root:path'`.
- **`jj evolog -T`:** `commit.commit_id()`. **Config git diff:** `ui.diff-formatter=":git"`;
  store a bool/number-looking string quoted: `jj config set k '"true"'`.
- **Follow a remote:** `jj bookmark track NAME@origin` (not `create`). **Rebase that
  empties a commit:** add `--skip-emptied`. **Squash keep dest message:** `jj squash -u`.
  **Abandon a range:** `jj abandon 'X::Y'`. **Resolve a conflict in place** (edit file +
  snapshot; don't add a child commit).
- **Undo a commit:** `jj revert -r X -d @` then `jj new <revert>` (move `@` onto the
  reverse commit). No `jj backout`. **Tags:** `jj tag set NAME -r REV`.
- **Recovery:** `jj op log` then `jj undo`/`jj redo`/`jj op restore <id>` (no `jj op undo`).
- Pager is off (`ui.paginate=never`; else prefix `JJ_PAGER=cat`).

---
_jj 0.42 · **v2** (2026-06-25) · every line earned by a measured first-try failure + treatment flip; see `~/jj-experiment/docs/13-treatment-proof.md`._
