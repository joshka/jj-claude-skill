# jj rough edges & improvement notes (for a jj contributor)

> The user contributes to jj. This doc tracks friction, inconsistencies,
> asymmetries, and under-documented churn discovered while making Claude use jj.
>
> **Dual-purpose insight:** the experiment's naive-agent failures are not just
> skill-building input — they are a *map of where jj's intuitive command surface
> surprises a competent user who reasons from first principles / git habits*. That
> is direct UX feedback. Every place a smart-but-uninformed agent reaches for the
> "obvious" command and it's wrong is a candidate jj improvement (better alias,
> better hint, better doc, or a naming fix).
>
> Severity tags: [paper-cut] minor; [trap] silently wrong or misleading;
> [doc-gap] behavior fine but under-documented; [naming] inconsistency/asymmetry.
> Date opened: 2026-06-25 (jj 0.42.0).

## Observed so far (from the binary, pre-experiment)

### R1 [trap][naming] Removed `jj op undo` suggests `abandon`, not the real replacement
```
$ jj op undo
error: unrecognized subcommand 'undo'
  tip: a similar subcommand exists: 'abandon'
```
`jj op undo` was removed (0.39) in favor of `jj op revert` / top-level `jj undo`.
The "did you mean" points to `jj op abandon` (string-distance match) — semantically
the *wrong* suggestion. A user who took the hint would do something unrelated.
**Improvement:** special-case the removed `op undo` to hint `jj undo` / `jj op
revert`, the way `jj init` nicely hints `jj git init`.

### R2 [naming] "undo/revert/restore" verbs are split across levels inconsistently
- `jj undo` / `jj redo` — top-level, operate on operations.
- `jj op revert` — operation-level, "revert an operation".
- `jj op restore` — operation-level, restore to a past operation.
- `jj revert` — top-level, reverses a *commit* (replaces old `jj backout`).
So "revert" means *operation* under `jj op` but *commit* at top level, while the
operation-undo verb is `jj undo` (top level) not `jj op undo`. The intuitive guess
`jj op undo` (symmetry with `jj op revert`) is exactly the removed one. This is a
genuine asymmetry that trips first-principles reasoning.
**Improvement candidate:** either keep `jj op undo` as an alias of `jj undo`/`jj op
revert`, or document the verb map prominently.

### R3 [trap] Removed git-ism flag `--reset-author` gives a misleading near-match
```
$ jj describe --reset-author
error: unexpected argument '--reset-author' found
  tip: a similar argument exists: '--repository'
```
The clap suggestion `--repository` is string-distance noise and actively
misleading. The real answer is `jj metaedit --update-author`. git users will hit
`--reset-author` constantly.
**Improvement:** a targeted hint mapping the removed author flags → `jj metaedit
--update-author` (the deprecation period had the right message; post-removal the
generic clap suggestion is worse than the deprecation warning was).

### R4 [RETRACTED — was wrong] "metaedit has no --author flag"
~~Setting an arbitrary author requires env vars, not a flag.~~ **FALSE.** `jj
metaedit --author "<Name> <email>"` exists (alongside `--update-author` for the
configured user, and the `JJ_USER`/`JJ_EMAIL` env-var route). I asserted this from
reading only the first ~40 lines of `jj metaedit --help`; the full help lists
`--author <AUTHOR>`. **Meta-lesson (ironic and important):** the pilot's
help-reading agents got this right while I — reasoning from a partial read — got it
wrong. This is itself the strongest argument for the skill's "read the full `jj
help`, don't trust partial/recalled knowledge" principle. Left here as a cautionary
record rather than deleted.

### R5 [paper-cut] `jj bookmark track <name>` with no remote silently "Nothing changed"
```
$ jj bookmark track main
Nothing changed.
```
For a local-only bookmark, the response gives no hint that tracking applies to
*remote* bookmarks (and that `--remote` is the relevant axis since 0.37). A nudge
("`main` has no remote counterpart to track; see `jj help bookmarks`") would help.

### R6 [doc-gap] Identity-set warning is great, but doesn't offer to fix the WC commit
`jj config set --user user.name ...` correctly warns it only affects future commits
and points to `jj metaedit --update-author`. Good. The asymmetry: the very common
first-run case (empty-identity working-copy commit just created) still requires a
manual second step. Could offer a one-shot "fix current @ too?" path.

## Discovered while building the test harness (jj 0.42)

### R7 [trap] `jj config set` coerces `"true"`/numbers to TOML bool/number
`jj config set --user ui.editor true` writes `editor = true` (a TOML **boolean**),
not the string `"true"`. Every subsequent jj command then dies with a config error
far from the cause:
```
Config error: Invalid type or value for ui.editor
Caused by: data did not match any variant of untagged enum CommandNameAndArgs
```
The error doesn't point back to the offending `config set`, and there's no warning
at set-time that the value was type-coerced. Workaround: pass a value that can't be
coerced (e.g. a path `/usr/bin/true`). **Improvement:** warn when a `config set`
value's inferred type mismatches the schema for that key, or honor explicit quoting.

### R8 [trap, but well-hinted] `-R <repo>` does NOT make path args repo-relative
With `jj -R <repo> file show -r @ app.py`, the path `app.py` is resolved against the
**current working directory**, not the repo root. From outside the repo it errors
(or, if swallowed, yields nothing). The fix is the `root:"app.py"` fileset prefix —
and jj's error message *does* hint this clearly (`Consider using root:"app.py"`).
So this is a sharp edge for scripts/agents that pass `-R` from elsewhere, but jj's
hint quality mitigates it. Worth a doc note next to `-R`.

### R9 [doc-gap] `description(exact:"X")` won't match because descriptions store a trailing newline
A commit described `Initial commit` is stored as `"Initial commit\n"`, so
`description(exact:"Initial commit")` matches nothing — surprising when writing
revsets or test oracles. `substring:` works. Non-obvious; deserves a doc callout
(and interacts with the 0.31/0.36/0.37 description-newline changes).

## Discovered building the scenario library (Track B, jj 0.42)

### R10 [trap] `files()` revset and positional path args want DIFFERENT quoting
Verified empirically from outside the repo (jj 0.42, 2026-06-25):
- **revset:** `files(root:"auth.py")` WORKS; `files("root:auth.py")` ERRORS
  ("Failed to parse revset: In fileset expression"). → `root:` goes *outside* the quotes.
- **positional fileset arg** (e.g. `jj file show -r REV root:auth.py`): bare `root:auth.py`,
  *no* quotes.
So the same "repo-root path" concept is spelled three ways across surfaces
(`root:"x"` in a revset fileset, `root:x` positionally, plain `x` from inside the repo).
Genuinely inconsistent and a reliable trip for scripts/agents.
(Corrects an earlier draft of this entry that had the quoting backwards.)

### R13 [trap][naming] `commit_id` template keyword exists in `jj log` but NOT `jj evolog`
`jj log -T 'commit_id.short()'` works, but `jj evolog -T 'commit_id.short()'` errors:
"Keyword `commit_id` doesn't exist; Did you mean `commit`?". In evolog scope you must
write `commit.commit_id().short()`. Same-looking template language, different scope —
a naive reuse of the `log` template in `evolog` breaks. (Found building setA A12.)

### R11 [trap, loud] Differently-named push syntax is `--named <remote>=<local>`
Pushing local bookmark `wip-oauth` to remote `feature/oauth` is
`jj git push --named feature/oauth=wip-oauth`. The intuitive guesses all **error
loudly** (good): git-refspec `feature/oauth:wip-oauth` → `unexpected argument`;
colon name-patterns → `Failed to parse name pattern`. So the cost here is *flailing
/ help-tax*, not a silent wrong outcome. (Interacts with the VOLATILE `bookmark@remote`
trajectory, doc 04 §C — and `--named` is itself the kind of thing day-to-day users
won't guess, so a named skill line likely pays for itself.)

### R12 [SILENT trap — high value] `jj git clone` does NOT auto-track `main` in 0.42
`remotes.<name>.auto-track-bookmarks` is off by default (doc 04 §D), so after a
fresh `jj git clone` the remote `main` is **not** a local bookmark. Working from it
needs an explicit `jj bookmark track main@origin` first. **No error is produced** —
`jj new main` etc. just behave unexpectedly. This is the dangerous class (help-first
can't save you because nothing errors) and a prime candidate for an explicit
always-on skill line. Bit Track B during S2 setup.

## Phase-3 fleet discoveries (10 builder agents, 216 scenarios) — consolidated

New distinct edges beyond R1–R16 (grouped; ✱ = confirmed silent/wrong-outcome class):

**Rewriting / structure**
- ✱ `jj split <paths>` puts the *named* paths in the NEW LOWER commit (remainder +
  original description stay on top) — opposite of many mental models; silent wrong-side.
- ✱ `jj restore <path>` defaults its source to `@-`, so "restore to before an earlier
  change" silently no-ops when `@-` already has the unwanted version; needs `--from X-`.
- `jj revert` now *requires* a placement flag (`--onto`/`--insert-after`/`--insert-before`);
  bare `jj revert -r X` errors. And `jj backout` is gone (renamed to `revert`).
- ✱ whole-commit `jj squash` concatenates the two descriptions (non-interactive),
  so description-substring checks misfire — use structural checks.
- `jj squash` on a merge commit is refused (`Cannot squash merge commits without a
  specified destination`); route megamerge edits with `jj absorb` (by content).

**Rebase / navigation / divergence**
- `jj rebase -d`/`--destination` is HIDDEN from `--help` (only `--onto` shown) yet still
  silently accepted as a live alias — neither errors nor warns. (Drift catalog §A said
  "removed"; reality in 0.42 is "hidden but live".)
- ✱ bare `jj prev` creates a NEW empty child of the grandparent (sibling of the parent),
  not moving `@` onto the parent — need `jj prev --edit`. (`jj next` without `--edit`
  instead errors when the commit has children — louder.)
- Abandoning a divergent change by change-id prefix errors with a hint to use the
  commit_id or change offset (`<id>/0`, `<id>/1`).

**Remotes / bookmarks**
- `jj bookmark set/move` backward or sideways needs `-B/--allow-backwards` (plain errors).
- `--allow-new` is GONE (pushing a new bookmark just works); `--allow-deletes` is wrong
  (`--deleted` deletes). `jj git push --change @` auto-creates `push-<changeid>`.
- ✱ `jj bookmark forget` ≠ `delete`: forget keeps an untracked `name@origin` and does
  NOT touch the remote; delete + `push --deleted` removes it from origin.
- ✱ fresh `jj git clone` does not auto-track `main` (R12, reconfirmed with a real remote).

**Recovery / workspaces**
- ✱ sequential `jj undo` reverts only the *latest* op — after a bad op + a later legit op,
  one `jj undo` silently leaves the real mistake. `jj undo` also can't reverse a non-latest
  `abandon` (use `jj op revert <abandon-op>`).
- A stale secondary workspace blocks even `jj undo`/`jj status`; only
  `jj workspace update-stale` clears it. `jj workspace add` bases the new workspace at
  ROOT, not `@`, unless `--revision` is given.
- Use `jj --at-operation <id>` to LOOK at a past state (read-only); `jj op restore/revert`
  MUTATE — easy to confuse.

**Config / inspection / interactive**
- ✱ `ui.diff-formatter = "git"` silently breaks (runs an external `git` → "left is not a
  git command"); the built-in value is `:git` (leading colon). Sharper than R7.
- `jj config set` numeric coercion only fires for *valid* TOML numbers (`42`→int, but
  `0042` stays a string) — narrower than R7 implied.
- `jj config get` rejects `--repo` (reads merged config); `jj config set` requires an
  explicit scope (`--repo`/`--user`).
- `jj resolve` opens a builtin merge TUI that needs a TTY and dies non-interactively;
  resolve conflicts by editing the file + snapshot, or `jj resolve --tool :ours`.
- `jj tag set/list/delete` EXIST (jj can author tags now) — a likely stale-knowledge trap
  given jj historically only imported git tags.
- `jj merge`, `jj stash`, `jj pull`, `jj checkout`, `jj switch`, `jj reset`, `jj clean`,
  `jj amend` do not exist (all error) — the git reflexes.

## Churn / documentation observations (the monthly-release tax)

- **Monthly minor releases mean large cumulative drift with thin migration docs.**
  Between Claude's Jan-2026 cutoff (~0.37) and 0.42 there are 5 releases; between a
  naive model's training (~0.28) and now there are ~14. The CHANGELOG is excellent
  and precise, but there is no consolidated "if you knew jj at version X, here's
  what changed" migration view — which is exactly what an LLM (or a returning user)
  needs. See `04-drift-catalog.md` for a hand-built version of this.
- **Silent behavior changes are the highest-risk churn** (doc 04 §B): glob/regex
  pattern-matching defaults, `<name>@<remote>` resolution, `jj abandon` now deleting
  bookmarks. These don't error, so neither users nor LLMs notice until something is
  subtly wrong. Candidate: a "behavior changes" callout distinct from removals.
- **Deprecate→remove→re-introduce thrash** (the `bookmark@remote` track/untrack arg
  form: deprecated 0.37, slated to return ~0.43) is costly for downstream guidance
  and docs. Worth a "stability tier" signal on surfaces likely to churn vs. settled.

## How this doc gets populated further

Each naive-arm failure in the experiment should be triaged: is it (a) Claude's
stale knowledge (→ skill line), (b) a genuine jj rough edge (→ here), or both? Many
will be both — a poor hint both fails the agent AND is fixable in jj. Capture the
(b) cases here with a concrete improvement suggestion so they can feed back upstream.
