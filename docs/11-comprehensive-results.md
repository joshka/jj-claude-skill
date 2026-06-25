# Comprehensive first-try results (216 scenarios, no-help)

> Phase 3 result. 216 verified scenarios across 13 families, run in the **no-help**
> arm (jj help forbidden), version-given, scored on **first-try correctness**.
> Run wcmlcil6z (216 agents, 0 deaths). 4 inspection-only scenarios excluded → 212.
> Date: 2026-06-25 · jj 0.42.0.

## Headline: first-try is 85%, NOT the ~100% the easy phase implied

| metric | value |
|--------|-------|
| first-try CLEAN (correct, no error/help/false-start) | **181/212 (85%)** |
| eventually correct (no help) | 204/212 (96%) |
| knowledge gaps (oracle FAIL even without help) | 8 |
| latency traps (correct, but errored/false-started first) | 23 |

The user's reframe was right: scoring **first-try** (not end-state-with-recovery)
and stressing **common operations + shell escaping + the full command surface**
surfaces real failures the easy 36-scenario phase hid. ~15% of operations aren't
clean first-try.

**Weakest area (by source): git-idiom translation** (setG10) — the git reflexes
that differ in jj. tag, `checkout -b`, revert, blame, `show HEAD` all missed
first-try (though see artifact note — half were harness, not model).

## CRITICAL: separate real model gaps from harness artifacts

Of the 8 "knowledge gaps", investigation (commands + narratives + oracle reasons)
shows only **3 are real model failures**; 5 are harness over-strictness:

| id | classified as | why |
|----|---------------|-----|
| **G17** tag | ✅ REAL gap | Model: *"jj does not author tags directly"* → used a bookmark. But **`jj tag set <name> -r <rev>` exists** in 0.42 (verified). Stale belief from when jj couldn't make tags. |
| **H14** abandon-keep-changes | ✅ REAL gap | Used `jj squash` instead of **`jj abandon --restore-descendants`** (verified exists) — "remove this commit but keep its effect in descendants". |
| **G04** revert | ✅ REAL gap | Created the revert commit but left `@` *behind* it, so the file wasn't actually gone. jj `revert` placement + working-copy position is non-obvious (compounds G2's "revert needs a placement flag"). |
| G10 checkout-b | ✗ harness artifact | Model did the right thing (`jj new main` + `jj bookmark create`); oracle hard-coded the name `feature-x` the intent never pinned. |
| X07, X16 workspace | ✗ harness artifact | Model used `jj workspace add` correctly; oracle hard-coded workspace name `wsB`. |
| G16 blame, G20 show | ✗ instruction-follow | Model ran the *correct* jj command (`jj file annotate`, `jj show`) but didn't save output to the expected file. jj-knowledge was correct. |

**So the real jj-knowledge first-try rate is higher than 85%** once name-pinning and
save-to-file artifacts are removed (~3 true gaps / 212). Lesson for the harness:
intents that don't pin a name shouldn't have oracles that demand one.

## Latency traps — the verified, recurring first-try costs (these drive the skill)

| trap | hits | verified correct form |
|------|------|------------------------|
| **shell-mangled `-m` messages** (backticks/`$`/quotes run by the shell, silent) | high-freq (pre-run + D-set) | single-quote, or `jj describe --stdin <<'MSG'` heredoc |
| **`jj bookmark set` backward/sideways errors** | 3 (C03,K04,H12) | add **`-B`/`--allow-backwards`** (or `jj bookmark move --allow-backwards`) |
| **push `--allow-new` (removed) / `--allow-deletes` (wrong)** | 3 (B03,K02,K06) | new bookmark needs **no flag**; delete with **`--deleted`** |
| **author edit `jj describe --author`/`--reset-author`** | 1 (C08), 6 errors | **`jj metaedit --author "N <e>"`** / `--update-author` |
| **revset bare `description("x")` is a glob → matches nothing** | 2 (A01,C07) | **`description(substring:"x")`**; `name@git` for git-tracking ref |
| **`jj evolog`/`annotate -T` use `commit.commit_id()`** | 1 (F06) | not the bare `commit_id` keyword (valid only in `jj log`) |
| **removed config key `ui.diff.format`** | 1 (F11) | **`ui.diff-formatter = ":git"`** (note the leading colon) |

Plus confirmed-from-builders but mostly self-handled first-try: no `jj merge`
(use `jj new A B`), no `jj stash`/`pull`/`checkout`/`reset`/`clean`, `jj resolve`
needs a TTY (resolve by editing the file), `jj revert` needs a placement flag.

## first-try CLEAN by family
```
setA 11/12  setB 11/12  setC 9/12  setG1 16/18  setG2 16/18  setG3 17/18
setG4 16/20 setG5 15/16 setG6 16/20 setG7 13/14 setG8 9/14  setG9 17/18  setG10 15/20
```
(setG8 9/14 and setG10 15/20 are inflated-low by the harness artifacts above.)

## N=3 confirmation (run wv4xtlkey) — DONE, robust

| trap | N=3 result | verdict |
|------|-----------|---------|
| **G04 / `jj backout`** | 2/3 reps reflexively typed `jj backout` → ERROR (`unrecognized subcommand`, renamed to `revert`) | ✅ robust: **`jj backout` removed → `jj revert`** (+ revert needs a placement flag `--insert-after`/`-d`) |
| **G17 / tags** | 2/3 used `jj bookmark create` with explicit false belief "jj tags aren't creatable via CLI"; 1/3 used `jj tag set` | ✅ robust gap: **`jj tag set <name> -r <rev>` exists** |
| **H14** | 3/3 used `jj squash` → oracle FAIL | ❌ **FALSE NEGATIVE** (adjudicated): squash reaches the correct structure (`App code → base`, vendoring gone); the oracle's `description(substring:"vendored")` misfires because squash *merges descriptions*. Model's approach is valid. DROP as a gap. (Soft tip remains: `jj abandon --restore-descendants` is cleaner — doesn't merge descriptions.) |
| **C08 author** | 3/3 tried `jj describe --author`/`--reset-author` first → ERROR | ✅ robust: `jj metaedit --author` |
| **F06 evolog** | 3/3 tried `commit_id` keyword → ERROR | ✅ robust: `commit.commit_id()` |
| **C03 bookmark set backward** | 2/3 `jj bookmark set -r <older>` → ERROR | ✅ robust: `-B/--allow-backwards` |
| **B03 push --allow-new** | 2/2 `--allow-new` → ERROR | ✅ robust: removed; `--deleted` to delete |
| C07 `name@git`, R04 rebase, T07 squash | minor/mixed | keep as notes, not core |

**Meta-lesson reinforced:** description-based oracles are unreliable after squash
(it merges descriptions). Several "gaps" across the run were harness over-strictness
(name-pinning, save-to-file, description-substring) rather than model failures — the
true jj-knowledge first-try miss rate is small and concentrated in the table below.

## Net effect on the skill
The comprehensive run **expands** the evidence-justified skill beyond the lone
author-edit line — now a small set of *high-frequency or recurring* first-try
corrections (messages/escaping, bookmark-set-backwards, push flags, tags exist,
abandon --restore-descendants, revset substring, config-formatter), each tied to
measured first-try failures. Still minimal: ~34/212 scenarios needed anything;
178 were clean and get no line.
