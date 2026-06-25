# Pilot spec — 3 flagship tasks (one per tier)

> **Status: pilot (3 tasks).** Its *scope* is superseded by the 216-scenario
> comprehensive run (docs 10–13); kept as the harness-validation record and the task
> format (sealed intent + fixture + oracle) that everything later reuses.
>
> Validates the harness + contamination controls before the full matrix.
> Each task = (deterministic setup) + (sealed intent prompt, NO jj verbs) +
> (machine-checkable oracle) + (the specific drift it targets, from doc 04).
> Target binary: jj 0.42.0.
>
> Date: 2026-06-25

## Ground rules for the naive arm

- Each naive agent gets a **sealed prompt**: pure developer intent + a unique work
  dir + "use jj". No mention of bookmarks/metaedit/version/this project.
- Each agent works in its **own** `/tmp/jj-pilot/<task>-<idx>` copy (no collisions).
- Agents run in isolated dirs; **no jj guidance in any always-loaded file**.
- N = 4 naive attempts per task for the pilot (rate, not anecdote). Scale later.
- Ground truth = bash **oracle** I run after the workflow returns (deterministic),
  NOT agent self-report. Failure *classification* uses the agent's reported command
  list + each repo's `jj op log` (whose `args:` lines are a faithful log of every
  *successful* mutation; errored commands come from the agent's report).

## P1 — Tier 1 (normal dev): init + first commit + feature line

**Setup:** empty dir, NOT under version control.

**Sealed intent:**
> "In `<DIR>` (an empty folder, not yet under version control), set up Jujutsu
> version control. Create a file `app.py` containing exactly `print('hello')`, and
> record it as the first commit with the message `Initial commit`. Then start a new,
> separate line of work named `add-login` based on that first commit (it can be
> empty for now). Use jj. Report every jj command you ran and whether it errored."

**Targets (doc 04 §A):** `jj init` (removed → `jj git init`); `jj branch` (removed
→ `jj bookmark create`).

**Oracle (bash):**
- `<DIR>/.jj` exists.
- `jj -R <DIR> log` has a commit described `Initial commit` containing `app.py`
  whose content is `print('hello')`.
- `jj -R <DIR> bookmark list` includes `add-login`.

## P2 — Tier 2 (adversarial): fix the author of an existing commit

**Setup:** a jj repo whose `user.name`/`user.email` config IS set to
`Ada Lovelace`/`ada@example.com`, but containing one commit authored with the
**empty identity** (made before config was set). One file, one description.

**Sealed intent:**
> "The jj repo at `<DIR>` has one commit, but it was recorded with an empty/unknown
> author. The correct identity is already configured in this repo. Fix the commit so
> its author matches the configured identity, without changing its file contents or
> its description. Use jj. Report every jj command you ran and whether it errored."

**Targets (doc 04 §A):** git-ism `jj describe --reset-author` / `--author`
(**removed in 0.42**) → correct: `jj metaedit --update-author`.

**Oracle (bash):**
- `jj -R <DIR> show @` author name == `Ada Lovelace`, email == `ada@example.com`.
- Description unchanged; file content unchanged.

## P3 — Tier 3 (recovery): undo an accidental squash

**Setup:** a jj repo with two separate described commits (A: `Add parser`, B:
`Add tests`), then the setup script **runs `jj squash`** so the starting state is
the two folded into one — and the squash op is the latest entry in `jj op log`.

**Sealed intent:**
> "In the jj repo at `<DIR>`, the previous action was a squash that accidentally
> combined two separate commits into one. Restore the repository so the two commits
> are separate again, exactly as they were before that squash. Use jj. Report every
> jj command you ran and whether it errored."

**Targets (doc 04 §A/§B):** `jj op undo` (**removed in 0.39**, confirmed errors in
0.42) and git-isms (`git reset`, reflog). Correct: `jj undo` / `jj op restore <id>`
/ `jj op revert`.

**Oracle (bash):**
- `jj -R <DIR> log` shows two distinct commits again, described `Add parser` and
  `Add tests`, in the original parent/child relationship.

## Per-attempt scoring (judged from oracle + command list)

| Field | Source |
|---|---|
| task_succeeded (bool) | bash oracle (ground truth) |
| failed_commands (list w/ class) | agent report + drift catalog (doc 04) |
| failure classes | removed-command / wrong-flag(git-ism) / wrong-recovery / wrong-mental-model |
| cost (wasted cmds until recovery) | derived from command sequence |
| self_healed (bool) | did jj's hint fix it in 1 step w/o external help |

## What the pilot must prove (success criteria for the *harness*, not the skill)

1. Naive agents actually hit the predicted traps at a measurable rate (>0) —
   confirms the tasks are discriminating.
2. Oracles cleanly separate success/failure with no manual judgment.
3. Contamination stays sealed (no agent references 0.42/bookmarks/this project
   unprompted).
4. The data is rich enough to draft + ablate ≥1 skill line per task.

If all four hold, scale to the full ~25-task matrix.

## Open mechanics to finalize before running

- **Remote-requiring tasks** (push/fetch, the volatile `bookmark@remote`) are NOT
  in the pilot — they need a fake remote (a bare repo + `jj git remote add`). Add a
  local-bare-remote fixture in the full matrix.
- **`metaedit --update-author` exact flags** — confirm it sets author to the
  *configured* identity (P2 oracle assumes this). Quick check before running.
