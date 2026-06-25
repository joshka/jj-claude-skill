# jj × Claude: a measured, ablation-tested skill

An experiment evaluating how well Claude (Opus 4.8, Sonnet 4.6, Haiku 4.5) uses
Jujutsu (jj 0.42) out of the box, and building a minimal per-model skill where every
rule is justified by a measured failure it corrects.

## Results — first-try-correct, with `jj help` forbidden

| model | first-try-clean |
|-------|-----------------|
| Opus 4.8 | 85% |
| Sonnet 4.6 | 61% |
| Haiku 4.5 | 37% |

Failures stratify by capability, not knowledge cutoff:
- **Opus** misses only advanced traps (author edits, `bookmark set --allow-backwards`,
  push `--allow-new` removed, revset `substring:` vs glob).
- **Sonnet** adds renamed-command basics (`jj log --all` → `-r 'all()'`, `jj branch`
  → `bookmark`, `jj cat` → `file show`).
- **Haiku** adds raw git reflexes (`jj checkout`, `jj move`, bare `jj push`/`fetch`)
  and invents subcommands.

Weaker models fall back to git command names the stronger one has internalized.

## What's here

- **`jj-skill/`** — the deliverable. Per-model skills (`SKILL-opus.md`,
  `SKILL-sonnet.md`, `SKILL-haiku.md`), a full superset (`SKILL.md`) for an unknown
  model, and `JUSTIFICATION-LEDGER.md` mapping every rule to its evidence.
- **`docs/`** — writeups in order (start at `docs/README.md`): methodology, results,
  cross-model comparison, the treatment/ablation proof, and prioritized jj
  suggestions (`docs/14-jj-improvements-prioritized.md`).
- **`harness/`** — the reproducible test harness: ~216 scenarios across 13 families,
  each a sealed task + deterministic fixture + machine-checkable oracle, plus the
  scoring scripts (`harness/run2/`).

## Method (short)

Each scenario states a task in developer-intent terms (no jj commands in the prompt),
with a fixture repo and a PASS/FAIL oracle. Runs are "no-help" (`jj help`/`--help`
forbidden) to separate what a model knows from what it recovers via help. Metric =
first-try-correct: right command first, no errors, no help.

Every skill rule is proven by a **treatment arm**: re-run the model's failing
scenarios with the skill prepended and measure the flip to first-try-clean. Rules
that don't flip a failure are cut or fixed (one was — see `docs/13`). Commands the
model already gets right get no rule.

## Caveat

Some early oracles were over-strict — hard-coded a name the task never specified,
demanded output saved to a file, or rejected a valid alternative command — and
mis-scored successes as failures. Fixed; re-scoring moved baselines only ~1–2 points,
so most failures were genuine. Details in `docs/13`.

## Reproduce

Needs jj 0.42 + the scripts under `harness/`. This is research code, not a polished
framework. The jj source was cloned locally for reference and is gitignored.
