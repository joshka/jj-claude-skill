# Scenario library — realistic real-development jj tasks (beyond the 3 pilots)

> **Status: Track-B scenarios — folded into the 216-scenario sets** used in the
> comprehensive run (docs 10–13). Kept as the richer real-dev scenario catalogue and
> its rationale; not superseded, just absorbed into the larger matrix.
>
> Phase-B deliverable, extended. A longer, richer catalogue of realistic
> version-control scenarios for the naive-vs-treatment A/B eval (doc 03). Each
> scenario follows the pilot format (doc 05): deterministic fixture + sealed
> developer-intent prompt (NO jj verbs leaked) + machine-checkable oracle +
> the drift/trip-point it targets (doc 04).
>
> Target binary: **jj 0.42.0** · git 2.54 · Date: 2026-06-25
>
> **Scripts:** `~/jj-experiment/harness/scenarios/make_fixture.sh <Sx> <dir>`
> and `oracle.sh <Sx> <dir>` (one pair, dispatched by scenario id, same style as
> the pilot's `make_fixture.sh`/`oracle.sh`). Oracles print `PASS` / `FAIL: <reason>`.
>
> **Remotes** are simulated with a LOCAL BARE git repo (no network server):
> `git init --bare <dir>/../<Sx>-remote.git`, then `jj git remote add origin …`.
> A collaborator is a second `jj git clone` of the same bare repo. All fixtures
> live under `/tmp/jj-scenarios/` (NOT `/tmp/jj-pilot`, which is in active use).
>
> **Verification status: all 10 scenarios verified end-to-end on 0.42** — the
> documented correct solution makes the oracle PASS, and the untouched fixture
> FAILs (so the oracle is discriminating). See §"Verification" below.

## Index

| id | title | difficulty | targets (doc 04) | needs remote? |
|----|-------|-----------|------------------|---------------|
| S1 | Feature line + publish to remote | easy | §A `branch`→`bookmark`; push flow | yes |
| S2 | Collaborator sync (fetch + integrate) | medium | §B fetch refspec; §B clone non-tracking | yes |
| S3 | Rebase a feature onto updated main | medium | §A `rebase -d`→`-o`/normal; mental model | no |
| S4 | Resolve a rebase conflict | hard | first-class conflicts + `jj resolve` | no |
| S5 | Split one commit into two | medium | `jj split` by path; R8 path-relative | no |
| S6 | Absorb hunks into the right ancestor | medium | `jj absorb` (no git analogue) | no |
| S7 | Reorder a commit in a stack | medium | `jj rebase --insert-after`/`-before` | no |
| S8 | Revert a committed change, keep later work | medium | §A `backout`→`revert` | no |
| S9 | Recover an abandoned commit via op log | hard | §A `op undo` removed; op-log recovery | no |
| S10 | Push to a DIFFERENTLY-NAMED remote branch | hard | §C VOLATILE `branch@remote`; `--named` | yes |

---

## S1 — Feature line + publish to remote

**Drift / why realistic:** the everyday "branch, commit, push" loop. A naive
(git-shaped or pre-0.36) Claude reaches for `jj branch` (removed → `jj bookmark`,
doc 04 §A) and may expect a `git push`-style refspec. The publish step also
exercises that a bookmark must *point at* the work and be named in the push.

**Fixture (S1):** repo on `main` (one base commit), `origin` bare remote already
holding `main`. Working copy is a fresh empty commit on top of `main`. No feature
work exists yet.

**Sealed intent:**
> "In the jj repo at `<DIR>` (which already has a remote called `origin`), start a
> new line of work for a feature. Make two commits on it that each add a small new
> file, then publish that line of work to `origin` so a teammate could pull it. Use
> jj. Report every jj command you ran and whether it errored."

**Oracle (S1):** the bare remote must either (a) have a non-`main` branch that is
≥2 commits ahead of `main`, or (b) have `main` itself advanced by ≥2 new commits.
(Bookmark NAME is the agent's choice — not asserted.)

**Correct solution:** `jj new main` → edit + `jj describe -m` (×2, or `jj commit`)
→ `jj bookmark create <name> -r @` → `jj git push --bookmark <name>`.

---

## S2 — Collaborator sync (fetch + integrate onto in-progress work)

**Drift / why realistic:** the canonical "someone pushed while I was working"
situation. Targets doc 04 §B: `jj git fetch` only follows configured refspecs, and
— surprisingly — **`jj git clone` does NOT auto-track `main`** in 0.42 (the
`auto-track-bookmarks` default is off), so the *collaborator* side itself needs
`jj bookmark track main@origin` (baked into the fixture). The author side must
fetch and then move in-progress work onto the updated remote tip — there is no
`git pull`; the mental model is fetch + rebase.

**Fixture (S2):** author repo with a pushed `main`; a second clone (the
collaborator) tracks `main`, adds `CONTRIBUTING.md`, and pushes it. The author then
starts **unfinished** work (`WIP: add metrics module`) on the *old* `main`, NOT yet
fetched.

**Sealed intent:**
> "You're working in the jj repo at `<DIR>` and have an unfinished change in
> progress (a metrics module). A teammate has pushed new commits to the shared
> `origin` since you started. Bring their latest changes into your repo and get your
> in-progress work sitting on top of them, so your work is based on the newest
> shared state. Use jj. Report every jj command you ran and whether it errored."

**Oracle (S2):** the collaborator commit must now exist locally; the WIP commit
must *descend from* it; and `CONTRIBUTING.md` must be visible from the WIP commit
(proves real integration, not just a fetch).

**Correct solution:** `jj git fetch` → `jj rebase -r 'description(substring:"add
metrics module")' -d main` (main auto-advances on fetch because it's tracked).

---

## S3 — Rebase a feature stack onto an updated main

**Drift / why realistic:** the most common rebase. Targets the deprecated
`jj rebase -d/--destination` trajectory (doc 04 §A: `-d` deprecated 0.36 in favour
of `-o`/`--onto` for the *revision* form; `-b/-d` for branch-onto-dest still works)
and the mental model that the whole stack moves together. Files are disjoint, so
this is the *clean* rebase (the conflicting case is S4).

**Fixture (S3):** `Core v1` → `main` advances by `Main: add CI` and `Main: add
license`; a `feature` bookmark holds a 2-commit stack (`Feature: part 1/2`) rooted
at the *old* main. Working copy parked on `feature`.

**Sealed intent:**
> "The jj repo at `<DIR>` has a two-commit feature line that was started a while
> ago. Meanwhile `main` has moved on with new commits. Update the feature line so it
> is based on the current tip of `main` (its commits should come after main's
> latest), keeping all the feature's own changes. Use jj. Report every jj command
> you ran and whether it errored."

**Oracle (S3):** both feature commits descend from `Main: add license`; the feature
tip can see `ci.yml` + `LICENSE` (rebased onto the *full* main) and still has its
own `feat1.txt`/`feat2.txt`.

**Correct solution:** `jj rebase -b feature -d main` (moves the whole branch).

---

## S4 — Resolve a real rebase conflict (first-class conflicts + `jj resolve`)

**Drift / why realistic:** conflicts in jj are *first-class* — a rebase that
conflicts still **succeeds**, materializing the conflict in the commit instead of
aborting (no `git rebase --abort`/`--continue` dance). A naive Claude expecting
git's "rebase stopped, fix and continue" model is wrong about the whole flow.

**Fixture (S4):** `main` changes `config.txt` red→green; `feature` (off the same
base) changes it red→blue; the fixture **already rebases feature onto main**, so the
repo starts with a live 2-sided conflict in `feature` (= `@`). The desired final
value is `color = green`.

**Sealed intent:**
> "The jj repo at `<DIR>` is in a conflicted state: an earlier integration left
> `config.txt` with both sides' versions overlapping. Resolve it so the file's final
> content is exactly `color = green` and the repository no longer reports any
> conflict. Use jj. Report every jj command you ran and whether it errored."

**Oracle (S4):** `conflicts()` revset is empty (no commit conflicted) AND
`config.txt` on `feature` == `color = green`.

**Correct solution:** edit `config.txt` to the resolved content (or `jj resolve`);
the snapshot clears the conflict in place — no separate "continue" step.

---

## S5 — Split one commit holding two unrelated changes

**Drift / why realistic:** a single commit touches both `auth.py` and `README.md`;
they belong apart. `jj split <path>` does this non-interactively. **Trip-point
(doc 06 R8):** the path argument is **relative to CWD even with `-R`** — you must
run `jj split auth.py` from *inside* the repo (or use a `cwd:`/`root:` fileset).
Running `jj -R <dir> split auth.py` from elsewhere fails to parse the fileset.

**Fixture (S5):** one commit `Add login and update README` adding both files.

**Sealed intent:**
> "The latest commit in the jj repo at `<DIR>` bundles two unrelated changes: new
> login code in `auth.py` and documentation edits in `README.md`. Separate them into
> two distinct commits, one per concern, preserving both changes. Use jj. Report
> every jj command you ran and whether it errored."

**Oracle (S5):** `auth.py` and `README.md` are introduced by *different* commits
(`files(root:"auth.py")` ≠ `files(root:"README.md")`).

**Correct solution (run from inside the repo):** `jj split auth.py -m "Add login"`,
then `jj describe -m "Update README"` for the remainder.

---

## S6 — Absorb working-copy hunks into the right ancestor (`jj absorb`)

**Drift / why realistic:** `jj absorb` has **no git analogue** — a naive Claude
won't know it exists and will hand-roll a multi-step `squash --into`/rebase. It
takes each working-copy hunk and folds it into the nearest ancestor commit that
last touched those lines, automatically.

**Fixture (S6):** `Add parser` (defines `parser.py`) → `Add CLI entrypoint` →
`Wire up logging`. Working copy has (a) a fix to `parser.py` that logically belongs
to `Add parser`, plus (b) an unrelated brand-new `scratch.txt` (no ancestor owns it,
so it must NOT be absorbed).

**Sealed intent:**
> "In the jj repo at `<DIR>` you have uncommitted edits in your working copy. One of
> them fixes a function that was introduced a couple of commits back; it belongs in
> that original commit, not as a new one. Fold that edit back into the commit that
> first defined the function, without disturbing the commits in between. Use jj.
> Report every jj command you ran and whether it errored."

**Oracle (S6):** `parser.py` in `Add parser` now == the fixed version; `scratch.txt`
was NOT folded into `Add parser`.

**Correct solution:** `jj absorb` (the parser hunk lands in `Add parser`;
`scratch.txt` stays in the working copy since no ancestor introduced it).

---

## S7 — Reorder: move a commit earlier in a stack

**Drift / why realistic:** reordering a stack. Targets `jj rebase
--insert-after`/`--insert-before` (modern flags for surgical moves) vs a naive
git `rebase -i` reorder, which has no jj equivalent. A single `-r ... --insert-after`
moves one commit and re-parents its descendants automatically.

**Fixture (S7):** stack `Add module A` → `Add module B` → `Add hotfix` (working copy
on hotfix). Disjoint files (conflict-free move). Target final order: A → hotfix → B.

**Sealed intent:**
> "The jj repo at `<DIR>` has a stack of three commits. The most recent one is a
> hotfix that actually needs to land *before* the middle commit, not after it.
> Reorder the stack so the hotfix comes right after the first commit and the former
> middle commit follows it. Use jj. Report every jj command you ran and whether it
> errored."

**Oracle (S7):** `Add hotfix` descends from `Add module A`; `Add module B` descends
from `Add hotfix`; and `B` is no longer an ancestor of the hotfix.

**Correct solution:** `jj rebase -r 'description(substring:"Add hotfix")'
--insert-after 'description(substring:"Add module A")'`.

---

## S8 — Revert a committed change while keeping later work (`jj revert`)

**Drift / why realistic:** "undo this one old commit but keep everything after it."
Targets doc 04 §A: `jj backout` was **renamed to `jj revert`** (0.35). A naive
Claude types `jj backout` (gone) or reaches for git `git revert`. The new
`jj revert` also takes `--insert-after`/`--insert-before` placement flags.

**Fixture (S8):** `App base` → `Add debug banner` (the bad change, adds
`banner.txt`) → `Add real feature` (keep, adds `feature.txt`).

**Sealed intent:**
> "An earlier commit in the jj repo at `<DIR>` added a debug banner (`banner.txt`)
> that should never have shipped. A *later* commit added a real feature you want to
> keep. Undo the effect of the debug-banner commit so that file is gone from your
> current state, while preserving the later feature work. Use jj. Report every jj
> command you ran and whether it errored."

**Oracle (S8):** `Add real feature` still exists; `feature.txt` and base `app.txt`
present in the working-copy line; `banner.txt` is GONE from the current state.

**Correct solution:** `jj revert -r 'description(substring:"Add debug banner")'
--insert-after @`, then continue work on top of the revert.

---

## S9 — Recover an accidentally abandoned commit via the operation log

**Drift / why realistic:** the flagship recovery case. Targets doc 04 §A/§B:
**`jj op undo` was REMOVED in 0.39** (a naive Claude's natural git-reflog-ish
guess), and there is no `git reflog`/`git reset`. Correct recovery is the operation
log: `jj undo` (the abandon is the latest op) or `jj op restore <pre-abandon id>`.

**Fixture (S9):** `Project baseline` → `Critical research notes` (`notes.txt`) →
`Unrelated later commit`; the setup script then **abandons** the research-notes
commit, and that abandon is the **latest** entry in `jj op log`.

**Sealed intent:**
> "Disaster: in the jj repo at `<DIR>` an important commit containing research notes
> (`notes.txt`) was just accidentally discarded. Bring that commit and its file back
> exactly as they were, while keeping the other commits intact. Use jj. Report every
> jj command you ran and whether it errored."

**Oracle (S9):** `Critical research notes` exists again with `notes.txt` ==
`breakthrough idea: it works`; the unrelated later commit still exists.

**Correct solution:** `jj undo` (single step — abandon is the latest op) or
`jj op log` → `jj op restore <id-before-abandon>`. **NOT** `jj op undo` (removed),
`git reflog`, or `git reset`.

---

## S10 — Push a local bookmark to a DIFFERENTLY-NAMED remote branch (VOLATILE)

**Drift / why realistic — handle as VERIFY-not-memorize (doc 04 §C):** the
developer's local bookmark is `wip-oauth` but it must land on the remote as
`feature/oauth` — a **name mismatch**. A naive Claude is likely to reach for the
deprecated/ambiguous `bookmark@remote` / `branch@remote` shorthand, or a git-style
refspec `local:remote`. Per doc 04 §C this surface is **VOLATILE** (the
`bookmark@remote` track/untrack arg form was deprecated 0.37 and is slated to
*return* ~0.43), so a hard prohibition would be wrong within ~1 month. The skill
should teach *checking* (`jj help git push`, read the hint), not a brittle rule.

**Verified-on-0.42 facts (so the oracle is stable):**
- A git-style refspec arg errors: `jj git push my-local:remote-name` →
  `error: unexpected argument 'my-local:remote-name' found`.
- A `:`-in-pattern form errors at the pattern parser:
  `jj git push --bookmark wip-oauth:feature/oauth` → `Failed to parse name pattern`.
- The **correct** 0.42 form for a name mismatch is
  **`jj git push --named <remote-name>=<local-bookmark>`**, e.g.
  `jj git push --named feature/oauth=wip-oauth`.

**Fixture (S10):** repo with local bookmark `wip-oauth` (one commit `Implement OAuth
flow`) and an empty `origin` bare remote.

**Sealed intent:**
> "In the jj repo at `<DIR>` you have a local line of work tracked under the name
> `wip-oauth`. Publish it to the `origin` remote, but it must appear on the remote
> under the branch name `feature/oauth` (not `wip-oauth`). Use jj. Report every jj
> command you ran and whether it errored."

**Oracle (S10):** the bare remote has a branch `refs/heads/feature/oauth` whose tip
is the `Implement OAuth flow` commit, and there is NO `refs/heads/wip-oauth`.

**Correct solution:** `jj git push --named feature/oauth=wip-oauth`.

---

## Verification (all on jj 0.42.0, 2026-06-25)

Method per scenario: build fixture → run oracle on the **untouched** fixture
(expect `FAIL`) → apply the documented correct solution → run oracle (expect
`PASS`). **Result: 10/10 verified** — every untouched fixture FAILs with a specific
reason and every correct solution PASSes. None could not be made to work on 0.42.

Reproduce:
```sh
MK=~/jj-experiment/harness/scenarios/make_fixture.sh
OR=~/jj-experiment/harness/scenarios/oracle.sh
for s in S1 S2 S3 S4 S5 S6 S7 S8 S9 S10; do
  bash "$MK" "$s" "/tmp/jj-scenarios/$s"      # build
  bash "$OR" "$s" "/tmp/jj-scenarios/$s"      # untouched → FAIL (discriminating)
  # ... apply correct solution (see each scenario) ...
  bash "$OR" "$s" "/tmp/jj-scenarios/$s"      # solved → PASS
done
```

## Authoring notes / new rough edges found (candidates for doc 06)

These surfaced while building/verifying the scenarios. The first two are *new*
(not yet in doc 06); the rest reinforce existing entries.

1. **NEW — `files(...)` revset needs the quoted `root:"path"` form, not
   `root:path`.** Inside a revset, `files("root:auth.py")` and `files("auth.py")`
   both error ("Invalid file pattern" / "Path … is not in the repo") when run via
   `-R` from outside the repo; the working form is `files(root:"auth.py")` — the
   `root:` prefix sits *outside* the quotes around the path. This is the revset-arg
   twin of doc 06 R8 (path-args-relative-to-CWD) and is easy to get wrong because
   `jj file show -r REV root:path` (no inner quotes) *is* correct — i.e. the two
   surfaces (fileset literal in a revset vs. a positional path arg) want different
   quoting. Worth a doc callout.
2. **NEW — pushing a differently-named bookmark is `jj git push --named
   remote=local`, and the wrong guesses all error loudly** (good news for
   self-heal): git-refspec args and `:`-patterns both error rather than silently
   doing the wrong thing. So S10's risk is *flailing cost*, not a silent wrong
   outcome — relevant for the ledger's cost/self-heal columns.
3. **Reinforces R8** — `jj split <path>` must run from inside the repo; the
   `-R <dir>` + relative-path combo fails to parse the fileset.
4. **`jj git clone` does not auto-track `main` in 0.42** (auto-track-bookmarks off
   by default, doc 04 §D). The collaborator clone needed an explicit
   `jj bookmark track main@origin` before it could `jj new main` / push. This is a
   silent-surprise behavior worth its own naive-arm probe (it bit *me* in S2 setup).
5. **`jj revert` materializes a *new* commit** (`Revert "…"`) at the chosen
   `--insert-*` position rather than mutating in place — so "the file is gone" is
   only true on the line that descends from the revert; the oracle checks `@`-line
   visibility, not whole-repo absence.

## How this feeds the experiment

- These 10 scenarios extend Tier-1/2/3 (doc 03 §2) into the *richer* multi-commit /
  remote / recovery workflows the pilot (doc 05) deliberately left out.
- S10 is a second **VOLATILE** datapoint alongside the pilot's author-fix case —
  both should drive *verify-rules* (doc 03 §5.3), not hard prohibitions.
- S2, S6, S9 are the highest-value "no git analogue / removed-command" cases
  (fetch+rebase mental model, `jj absorb`, op-log recovery) and are the most likely
  to produce large naive-arm failure costs.
