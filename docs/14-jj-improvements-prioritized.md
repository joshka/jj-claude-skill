# jj improvements that would fix the observed errors — bang-for-buck ordered

> For the jj contributor. Synthesis of all measured first-try failures (Opus/Sonnet/
> Haiku, 216 scenarios) into upstream changes, ranked by
> (error volume) × (models affected) × (cheapness of fix) × (how bad the current hint is).
> Date: 2026-06-25, jj 0.42.0.

## The core finding that drives the ranking

Models **self-heal when jj gives a good hand-written hint** (e.g. `jj init` →
"you want `jj git init`"; `bookmark set` backward → "Use --allow-backwards"). The
help-allowed run recovers ~89% of failures. **The failures concentrate where jj
falls back to clap's generic "a similar argument/subcommand exists", which is
frequently MISLEADING** — sending the model to a wrong fix, which is *worse* than no
hint. So the highest-leverage work is curating the error-hint layer for the
high-traffic removed/renamed/git-named surface.

Current behavior probed (jj 0.42), showing the problem:
| you type | current hint | quality |
|---|---|---|
| `jj branch` / `jj checkout` / `jj cat` | "unrecognized subcommand" (no suggestion) | missing |
| `jj op undo` | "similar subcommand: `abandon`" | **misleading** (want `jj undo`/`op revert`) |
| `jj log --all` | "similar argument: `--ignore-all-space`" | **misleading** (want `-r 'all()'`) |
| `jj describe --reset-author` | "similar argument: `--repository`" | **misleading** (want `jj metaedit --author`) |
| `jj git push --allow-new` | "similar argument: `--all`" | **misleading** (no longer needed) |
| `jj bookmark set` backwards | "Use --allow-backwards to allow it" | **good** → model self-heals |
| `jj init` | "You probably want `jj git init`" | **good** → model self-heals |

---

## #1 — Curated "did you mean" for removed/renamed/git-named SUBCOMMANDS
**Biggest volume, cheapest fix, helps weakest models most.**
Observed errors: `jj branch` (38× across son+haiku), `jj checkout`/`co`/`switch`/
`goto`/`update` (~25×), `jj cat` (11×), `jj op undo` (mis-hinted), `jj merge`,
`jj stash`, `jj pull`, `jj reset`, `jj clean`, `jj amend`, `jj backout`, `jj branches`,
`jj files`. These error with a bare "unrecognized subcommand" (no help) or a
*wrong* near-match.
**Fix:** a small static table mapping common git/old-jj names → the jj way, emitted
as a hint (jj already does exactly this for `init`). e.g.
`branch → jj bookmark`, `checkout/switch → jj edit`/`jj new`, `cat → jj file show`,
`merge → jj new <a> <b>`, `pull → jj git fetch` + `jj rebase`, `amend → jj squash`,
`backout → jj revert`, `op undo → jj undo`/`jj op revert`.
**Impact:** converts the single largest error class into one-step self-correction
for all models; Haiku (37% clean) benefits enormously.

## #2 — Replace clap's MISLEADING flag suggestions with curated ones
Current near-match hints actively point the wrong way (table above). A wrong hint
costs more than none — the model chases `--repository`/`--all`/`abandon`.
**Fix:** override the hint for removed/renamed flags:
- `describe/commit --reset-author`/`--author` → "use `jj metaedit --author`".
- `git push --allow-new` → "not needed; new bookmarks are pushed by default" (and
  `--allow-deletes` → "use `--deleted`").
- `op undo` → "use `jj undo`, `jj redo`, or `jj op revert <id>`".
**Impact:** fixes recurring confusions across all three models; cheap.

## #3 — Recognize `jj log --all` / `--oneline` (git-isms; single biggest flag error)
`jj log --all` alone was ~50× (Sonnet 30, Haiku 20); `--oneline` ~17×.
**Fix:** either accept `--all` as sugar for `-r 'all()'`, or a precise hint
("use `-r 'all()'`"); `--oneline` → hint to the default/`-T`. Tiny change, big volume.

## #4 — Warn on SILENT zero-match revsets / fileset glob default
`description("fix")` silently matches nothing (bare string = glob), producing
wrong-but-quiet outcomes (`jj abandon -r 'description("fix")'` → "No revisions").
Hints can't catch silent failures — only a warning at the point of mistake can.
**Fix:** when a user-supplied `description()`/string pattern matches 0 commits, warn
"matched 0 revisions; bare patterns are globs — did you mean `substring:`?".
**Impact:** addresses the dangerous *silent* class (highest cost-per-occurrence).

## #5 — `jj config set` value validation / coercion warning
`jj config set ui.editor true` silently stores a *boolean*, then an unrelated later
command dies with a confusing "Invalid type for ui.editor" far from the cause (R7).
`ui.diff-formatter = "git"` silently runs external `git` and fails oddly (wants `:git`).
**Fix:** at `config set` time, warn when the value's inferred TOML type mismatches
the key's schema, and on unknown keys. jj already has a config schema to check against.
**Impact:** prevents a nasty, hard-to-trace debugging session.

## #6 — `jj resolve` clearer non-interactive behavior
Dies `failed to set up terminal: No such device or address` with no TTY (CI/agents).
**Fix:** detect no-TTY and emit "no terminal for the merge editor; resolve by editing
files then snapshotting, or pass `--tool`". Medium frequency (Haiku 11×).

## #7 — Consistency polish (lower frequency, genuine inconsistencies)
- **Fileset quoting:** `files(root:"x")` works but `files("root:x")` errors, while
  positional path is bare `root:x` — three spellings for one concept (R10). Unify or
  improve the parse error.
- **Template scope:** `commit_id` keyword works in `jj log` but not `jj evolog`/
  `jj file annotate` (need `commit.commit_id()`) (R13). Expose it in those scopes.
- **`jj prev`** (no `--edit`) silently creates a sibling child instead of moving to
  the parent — a silent wrong-outcome; reconsider default or warn.
- **`description(exact:"X")`** never matches because descriptions store a trailing
  newline (R9) — surprising for revset authors.

## Not jj's job (for completeness)
Shell mangling of `jj describe -m "...$x..."` happens in the shell before jj sees it.
Marginal jj help: mention `--stdin` more prominently / hint when a stored message
contains tokens that look unexpanded.

## TL;DR for prioritization
1–3 are the same cheap mechanism (curate the error-hint layer for removed/renamed/
git-named commands & flags) and would eliminate the **majority** of observed
first-try errors — disproportionately for weaker models. 4–5 attack the *silent*
failures that hints can't reach. 6–7 are polish. The experiment shows the model is a
willing self-corrector; jj just needs to point it the right way at the moment of error.
