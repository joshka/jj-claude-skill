# Baseline: what Claude's out-of-the-box knowledge believes about jj

> Purpose: capture the *pre-verification* assumptions Claude (Opus 4.8, knowledge
> cutoff Jan 2026) holds about Jujutsu (`jj`), and diff them against reality. This
> is the control sample for the whole experiment — it records what was stale/wrong
> so the eventual skill can correct exactly those gaps.
>
> Date of record: 2026-06-25
>
> **Relates:** this is *pre-verification belief*, not fact — each assumption is checked
> against the real binary in doc 01 (the status column here is updated from that).
> Foundational; not superseded.

## The headline meta-finding

**Claude's out-of-the-box jj knowledge is ~14 months / ~14 minor versions behind
reality, and jj explicitly does not promise stability across that range.**

Treat anything Claude "remembers" about jj commands as **suspect until verified**
against the installed binary (`jj help`) or current docs.

## Version reality vs. recollection (verified against GitHub releases)

Claude's recollection (before checking): "latest is probably ~0.2x, maybe 0.21–0.28."

Reality (from https://github.com/jj-vcs/jj/releases + GitHub API):

| Version | Released    | Note |
|---------|-------------|------|
| v0.28.0 | 2025-04-03  | The version Claude half-guessed was "latest". **Yanked** from crates.io, superseded by v0.28.1. |
| v0.35.0 | 2025-11-06  | |
| v0.36.0 | 2025-12-04  | |
| v0.37.0 | 2026-01-08  | ≈ actual latest at Claude's Jan 2026 cutoff |
| v0.38.0 | 2026-02-05  | post-cutoff |
| v0.39.0 | 2026-03-04  | post-cutoff |
| v0.40.0 | 2026-04-02  | post-cutoff |
| v0.41.0 | 2026-05-07  | post-cutoff |
| v0.42.0 | 2026-06-04  | **current latest** as of record date |

Gap: Claude's guess was off by ~14 versions. 0.28 shipped ~14 months before the
record date; even at Claude's own cutoff jj was already ~0.37.

### Cadence pattern (useful heuristic)

Releases are **clockwork-monthly**, first week of each month, ~one minor version
per month. Rough estimate: `current version ≈ 0.37 + (months since Jan 2026)`.
Still pre-1.0 at 0.42 (matches Claude's one confident belief), but "pre-1.0"
understates how much surface area has changed across 14 monthly releases.

## Claude's confidence-tagged assumptions (TO VERIFY)

Each of these should be checked against the installed binary / docs. Status column
to be filled in as we verify.

| # | Assumption | Confidence | Status |
|---|------------|-----------|--------|
| 1 | "Branches" were renamed to "bookmarks" (`jj branch` → `jj bookmark`), ~0.21–0.23 | medium | ✅ VERIFIED — `jj branch` fully removed (not just deprecated); `jj bookmark` (alias `b`) |
| 2 | Working-copy-is-a-commit model; core verbs `jj new`, `jj describe`, `jj squash`, `jj split`, `jj rebase`, `jj log`, `jj op log` | high | ✅ VERIFIED — all present in 0.42 top-level help |
| 3 | Git backend is default; `jj git init --colocate`, `jj git push`/`jj git fetch` | high | ⚠️ PARTLY — git backend default ✅, BUT `--colocate` is now itself the **default** (see #7) |
| 4 | Revsets query language + fileset syntax exist | high | unverified (next) |
| 5 | `jj init` deprecated in favor of `jj git init` at some point | low | ✅ VERIFIED — `jj init` fully **removed**; errors with hint to `jj git init` |
| 6 | Still pre-1.0 | high | ✅ VERIFIED (0.42 is latest) |
| 7 | **(NEW, not in my prior knowledge)** Colocated git repo is the **default** for `jj git init` | n/a | ✅ VERIFIED — help: "This is the default... unless `git.colocate` config is `false`" |

## Why this matters for the skill

The skill we eventually build should encode the *corrections* to the above table,
plus any workflow steps where Claude reached for a deprecated/wrong command and
had to look up help. The value is in the deltas, not in re-teaching jj from scratch.

## Open method note

Knowledge of fast-moving 0.x tools is fuzzy on exact version boundaries — Claude
cannot reliably distinguish "0.23 vs 0.27" from memory. So the real signal comes
from diffing assumptions against the installed binary + current docs, not from
recollection.
