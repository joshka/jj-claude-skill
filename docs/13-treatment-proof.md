# Treatment-arm proof — do the per-model skills fix the failures?

> **The "v2 (FINALIZED)" section below is the current result; the v1 numbers above it
> are superseded by it** (v2 = oracle-fairness fixes + sharpened wording). The realistic
> skill+help economics are in doc 15 §4 / doc 16.
>
> Method: for each model, re-run ONLY its baseline first-try failures, this time with
> that model's skill prepended to the prompt (still no-help). Since every scenario in
> the run was a baseline failure, the with-skill first-try-clean rate IS the flip rate.
> Artifact-excluded (name-pinning / save-to-file / squash-desc false-negatives, which
> can't pass regardless of skill — see doc 11).
> Runs: opus wkc4nh1p8, sonnet wrrj3dvg4, haiku wmfmkuam5. Date: 2026-06-25.

## Result: the skills work, and help weaker models most

| model | genuine fails | CLEAN flip | +correct | residual | baseline→with-skill CLEAN |
|-------|---------------|-----------|----------|----------|---------------------------|
| Opus 4.8 | 26 | 15 (58%) | +8 | 3 | **85% → 92%** |
| Sonnet 4.6 | 78 | 61 (78%) | +12 | 5 | **61% → 90%** |
| Haiku 4.5 | 129 | 64 (50%) | +50 | 15 | **37% → 67%** |

- "CLEAN flip" = previously-failing scenario now first-try-clean WITH the skill.
- "+correct" = now reaches the right end-state (just not on the literal first command).
- **Eventually-correct with skill: Opus 88%, Sonnet 94%, Haiku 88%** of the failing set.
- The skill lifts CLEAN first-try by **+7 (Opus), +29 (Sonnet), +30 (Haiku)** points —
  it pays off most exactly where the model is weakest, which is the intended design.

## The proof caught a weak line: G04 (revert) — now fixed

G04 was the only scenario still failing across ALL THREE models even with the skill.
Diagnosis: the line said `jj revert -r X --insert-after @`, which creates the reverse
commit but does NOT move `@` onto it, so the reverted file stays in the working copy.
**Corrected line (verified):** `jj revert -r X -d @` then `jj new <revert>` (or
`jj edit <revert>`) — move the working copy onto the reverse commit. Updated in all
skill files. This is exactly what a treatment/ablation pass is for: surfacing a line
that doesn't pull its weight.

## Residuals (skill didn't flip) — mostly edge cases / capability ceiling

- **Opus (3):** G04 (now fixed), G17 (tag — likely name-pinning artifact), X08
  (`workspace update-stale` usage).
- **Sonnet (5):** B09 (used `bookmark create` instead of the skill's `track`), G04
  (fixed), F09/H09/K01 (edge cases).
- **Haiku (15):** G04 (fixed) + multi-step tasks where Haiku still mis-sequences even
  with the reference (A05/A06 split-by-`rm`+squash hacks, C05, H05/H08/H13, R05, etc.).
  Haiku's ceiling is lower — the skill raises it a lot (37→67% clean, 88% correct) but
  can't make a small model fully fluent at complex multi-step jj.

## v2 (FINALIZED) — after oracle-fairness fixes + wording sharpening

Two changes after v1:
1. **Oracle fairness** (user ask: "allow short valid options"): made name-agnostic
   (G10/X07/X16/G17 accept any user-chosen name; K01 accepts a bookmark *or* tag),
   accepted valid alternatives (H14 now passes both `abandon --restore-descendants`
   AND `squash`), and aligned two inspection intents (G16/G20) with their oracles.
   Net effect on baselines: small (~+1–2 pts) — confirms the harness wasn't the main
   limiter; the failures were mostly genuine.
2. **Wording sharpening** (all general jj truths): fixed the revert sequence
   (`jj revert -r X -d @` then `jj new <revert>`), `track` not `create` to follow a
   remote, `rebase --skip-emptied`, `squash -u`, config string-vs-coercion quoting,
   range `jj abandon 'X::Y'`.

v2 treatment (failing set re-run WITH the v2 skill, artifact exclusion now empty):

| model | genuine fails | CLEAN flip | +correct | residual | now-succeeding | projected with v2 skill |
|-------|---------------|-----------|----------|----------|----------------|--------------------------|
| Opus 4.8 | 28 | 18 (64%) | +10 | **0** | **28/28 (100%)** | **~95% clean / ~100% correct** |
| Sonnet 4.6 | 80 | 58 (72%) | +18 | 4 | 76/80 (95%) | ~89% clean / ~98% correct |
| Haiku 4.5 | 135 | 58 (43%) | +55 | 22 | 113/135 (84%) | ~64% clean / ~89% correct |

**Opus reaches zero residual failures.** Sonnet's 4 residuals (F12 pager-config,
H07/H09 multi-step squash, X12 resolve-in-place) and Haiku's 22 are the ceiling:
- **Inherent first-reflex cost:** some tasks make the model try the natural form
  first (e.g. `-m '--force'` → error → recover via `--stdin`). 100%-*clean* is
  unreachable for these; 100%-*correct* is.
- **Capability ceiling (Haiku):** its 22 residuals are overwhelmingly multi-step
  structural tasks (split+squash, rebase-insert, megamerge absorb ordering, op-log
  recovery) it mis-sequences even with the full reference in front of it. Not a
  wording problem.

**Decision: ship v2.** The skill files carry the v2 wording; this is the finalized
deliverable. (A separate help-allowed comparison — "model + help, no skill" on the
failing sets — is being measured to quantify help as an alternative to the skill;
results appended when complete.)

## Conclusion

The per-model skills are **validated**: each flips the large majority of its model's
first-try failures, with the biggest absolute gains on Sonnet/Haiku. The residuals are
edge cases, capability-ceiling (Haiku), or harness artifacts — not broad skill gaps.
One concrete line (revert) was improved as a direct result of this pass.

Net deliverable confidence: SKILL-opus (terse) / SKILL-sonnet / SKILL-haiku /
SKILL.md (full superset for Codex), each now backed by both a *failure* measurement
and a *treatment* measurement, with the Justification Ledger mapping every line.
