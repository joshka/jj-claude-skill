# Cross-model first-try comparison (Opus vs Sonnet vs Haiku)

> Same 216-scenario no-help first-try harness, run per model via agent model
> override. Goal: do the models need DIFFERENT skills? (User hypothesis: yes,
> depending on failure modes / knowledge recall.)
> Runs: Opus wcmlcil6z, Sonnet wxo9uhy8k, Haiku w4o13j2v3. Date: 2026-06-25.

## Headline: YES — the models need different skills

| model | first-try CLEAN | latency traps | gaps | character of failures |
|-------|-----------------|---------------|------|------------------------|
| **Opus 4.8** | **181/212 (85%)** | 22 | ~3 real | narrow, ADVANCED traps only |
| **Sonnet 4.6** | **129/212 (61%)** | 72 | ~5 real | broad + BASIC (reaches for removed/git commands) |
| Haiku 4.5 | **78/212 (37%)** | 103 | ~31 | broad git-reflex; invents commands |

Opus has internalized jj's renames and idioms; Sonnet has **weaker/staler jj recall**
and falls back to git-isms and removed commands Opus never touches. So this is mostly
a **capability/recall** gap, not necessarily a knowledge-cutoff gap — but the practical
effect is that Sonnet needs a bigger skill.

## What trips each model (first-wrong-command signatures)

**Opus — narrow & advanced** (these are the SKILL.md lines):
`jj bookmark set` backward (`--allow-backwards`), `jj file` path quoting, push
`--allow-new`/`--allow-deletes`, `--author`/`--reset-author`, `evolog` template
scope, `config` key, revset `substring:`. ~9 distinct, all advanced.

**Sonnet — Opus's set PLUS basic renamed/git-ism reflexes Opus doesn't make:**
| Sonnet trap | hits | correct form | Opus makes it? |
|-------------|------|--------------|----------------|
| **`jj log --all`** | **30** | `jj log -r 'all()'` | no |
| **`jj branch`** | 4–9 | `jj bookmark` (removed in 0.36) | **no** |
| **`jj cat`** | 4–6 | `jj file show` (no `jj cat`) | **no** |
| `jj log --oneline` | 1 | `jj log` / `-T` template | no |
| `jj restore` / `jj diff` / `jj op` / `jj sparse` misuse | 2–4 each | (various) | rarely |
| `--allow-new`, `--author`, `backout`, `--interactive` | 1–2 | (same as Opus) | yes (shared) |

The standouts (`jj log --all`, `jj branch`, `jj cat`) are the tell: **Sonnet reaches
for git/old-jj command names Opus has replaced with the current jj forms.** A Sonnet
skill must teach these basics; an Opus skill would waste context on them.

## Implication for the deliverable (ablation strategy)

Three tiers emerge naturally:
- **Opus skill** = the current SKILL.md (advanced traps only). Smallest.
- **Sonnet skill** = Opus's lines + a "basics" block: `jj log -r 'all()'` not `--all`;
  `jj bookmark` not `branch`; `jj file show` not `cat`; no `--oneline`; + the shared
  advanced traps it also hits more often.
- **Haiku skill** = (pending) — expected to need the most, possibly the full reference.

A single **superset skill** (the original/full version) covers all three and is the
right choice for **Codex / unknown-model** use; the per-model terse versions are
ablations of it down to each model's measured failure set.

## The ablation: failures form clean capability LAYERS (errored-cmd matrix)

Tier = the strongest model that still fails it → everyone weaker also needs it.

**Layer A — ALL models (Opus already fails):**
`jj bookmark set` backward (`--allow-backwards`), `jj describe --author`/`--reset-author`,
`jj file` path quoting (`root:`), push `--allow-new`/`--allow-deletes`→`--deleted`,
`jj evolog -T` (`commit.commit_id()`), `jj squash --interactive`/direction, `jj rebase`
nuance, message shell-escaping. (~9 lines = current Opus skill.)

**Layer B — Sonnet + Haiku (Opus clean, weaker models fail):**
| trap | son | haiku | fix |
|------|-----|-------|-----|
| `jj log --all` | 30 | 20 | `jj log -r 'all()'` |
| `jj branch` | 9 | 29 | `jj bookmark` (removed 0.36) |
| `jj log --oneline` | 1 | 16 | `jj log` / `-T` template |
| `jj cat` | 6 | 5 | `jj file show` |
| `jj resolve` (TTY) | 1 | 11 | edit file + snapshot / `--tool :ours` |
| `jj git push` flags | 4 | 9 | `--bookmark`/`--named`/`--change` |
| `jj restore`/`diff`/`show`/`split`/`tag`/`config`/`sparse`/`op`/`next` misuse | 1–4 | 1–9 | various |

**Layer C — Haiku only (raw git reflexes & invented commands):**
`jj checkout` (18), `jj move` (6), `jj update` (4), `jj goto` (3), `jj branches` (8),
`jj files` (3), `jj log` basics (59 errors: `-1`, bad `-T`, `-n`), `jj push`/`jj fetch`
without `git`, `jj init`, `jj co`, `jj publish`, `jj pointer`. Haiku defaults to git
command names and needs the full git→jj translation table.

## Deliverable (the 3 versions + the original)
- `SKILL.md` (full superset = A+B+C) → **original, for Codex / unknown model**.
- `SKILL-opus.md` = **Layer A** (terse).
- `SKILL-sonnet.md` = **Layer A + B**.
- `SKILL-haiku.md` = **Layer A + B + C** (≈ the full reference; Haiku needs it all).

Insight: the full skill is sized for the *weakest* model; stronger models use
progressively smaller subsets. Knowledge cutoffs look similar (all reach for
0.42-era ideas in places); the differentiator is **recall/capability** — weaker
models fall back to git command names.

## Optional next: treatment-arm proof
Re-run each model's failing scenarios WITH its skill prepended to confirm the lines
flip them to first-try-clean (true ablation proof). Not yet done.
