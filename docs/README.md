# jj × Claude Code experiment

Goal: discover which workflows/choices work well with `jj` (Jujutsu) and Claude
Code **out of the box**, capture where Claude's stale knowledge or git-habits trip
it up, and build toward a reusable skill (+ AGENTS.md/CLAUDE.md guidance).

Environment: jj **0.42.0** (current latest), git 2.54.0, isolated Docker container
(Claude over SSH). Scratch repo: `../scratch`.

**Memory is OFF** for now (per `~/AGENTS.md`): do not read/write the Claude memory
system. All durable state lives in these docs.

## Authoritative resources (trust these over recalled knowledge)

- **`jj help` / `jj help <cmd>` / `jj help -k <topic>`** — comprehensive,
  version-matched to the installed binary, and self-correcting hints. PRIMARY
  source. Use it to drive how Claude works with jj.
  In-binary topics: `bookmarks, config, filesets, glossary, revsets, templates, tutorial`.
- **jj website / docs:** https://docs.jj-vcs.dev/latest/ (project org is now
  `jj-vcs/jj`; old `martinvonz/jj` refs are stale).
- **Steve Klabnik's jj tutorial:** https://steveklabnik.github.io/jujutsu-tutorial/
  (good narrative onboarding; verify current URL when first used).

## Docs (read in order)

1. [00-baseline-knowledge.md](00-baseline-knowledge.md) — what Claude's
   out-of-the-box knowledge *believed* before checking (the control sample).
   Headline: Claude's jj knowledge is ~14 versions / ~14 months stale.
2. [01-binary-verification.md](01-binary-verification.md) — assumptions diffed
   against the real 0.42 binary. Confirmed: `branch`→`bookmark`, `init`→`git init`,
   colocate-is-default, + a list of new-to-Claude commands.
3. [02-workflow-walkthrough.md](02-workflow-walkthrough.md) — a real end-to-end run
   with the concrete trip-points (T1 `--reset-author`, T2 identity-before-push,
   T3 `jj undo` undoes the last *operation* not the last verb).
4. [03-experiment-design.md](03-experiment-design.md) — the A/B eval design,
   contamination controls, metrics, Justification Ledger, open decisions.
5. [04-drift-catalog.md](04-drift-catalog.md) — changelog-derived map of what
   changed 0.29→0.42 (removed/renamed/silent-behavior/volatile). Adversarial-task seed.
6. [05-pilot-spec.md](05-pilot-spec.md) — 3 flagship tasks (one per tier) with
   sealed prompts + machine-checkable oracles, ready to run.
7. [06-jj-rough-edges.md](06-jj-rough-edges.md) — **contributor-facing**: jj
   friction/inconsistencies/under-doc'd churn + concrete improvement suggestions.
   Populated further from naive-arm failures (triage: stale-knowledge vs jj rough edge).
8. [07-scenario-library.md](07-scenario-library.md) — richer real-dev scenarios
   (remotes via local bare repo, conflicts, rebase, volatile push) — built by Track B.
9. [08-pilot-results.md](08-pilot-results.md) — pilot found the model already
   succeeds (18/18) and self-heals via `jj help`; reframed metric to latency/tax.
10. [09-full-run-results.md](09-full-run-results.md) — 36-scenario A/B (help vs
    no-help): 100% end-state success; cost on ONE scenario. (Superseded by phase 3.)
11. [10-comprehensive-coverage.md](10-comprehensive-coverage.md) — phase-3 plan:
    first-try metric, ~216 scenarios across 13 families, shell-escaping, megamerge,
    git-idioms, pager rule. Sources: jj source clone + Corbrey/Klabnik.
12. [11-comprehensive-results.md](11-comprehensive-results.md) — first-try is 85%
    (not ~100%); real gaps + recurring traps; harness-artifact analysis.
13. [12-cross-model.md](12-cross-model.md) — Opus 85% / Sonnet 61% / Haiku 37%
    first-try; failures form capability LAYERS → per-model skills.
14. [13-treatment-proof.md](13-treatment-proof.md) — **VALIDATION**: per-model skills
    flip the failures (v2: Opus 0 residual, Sonnet 4, Haiku 22); caught & fixed the
    weak revert line.
15. [14-jj-improvements-prioritized.md](14-jj-improvements-prioritized.md) — bang-for-buck
    jj-side fixes (error hints, not aliases), grounded in the observed errors.
16. [15-grounded-writeup.md](15-grounded-writeup.md) — the economics: base version,
    the recovery tax (1.6–2.2× round-trips), and what the skills buy, quantified.
17. [16-findings.md](16-findings.md) — **consolidated findings**: what was measured,
    results, the recovery tax, what the skill fixes (the standalone findings writeup).
18. [17-arguments-and-jj-asks.md](17-arguments-and-jj-asks.md) — **the position/debate**:
    discoverability framing, the narrow jj ask (teach the correct next step, not aliases),
    the steelmanned maintainer case, and where the line falls (jj#9700 vs jj#7389).

## Deliverable: the skill — **v2 FINAL** (per-model, evidence + treatment validated)
> v2 = oracle-fairness fixes (accept valid/short options) + sharpened wording.
> Treatment proof: Opus 0 residual, Sonnet 4, Haiku 22 (capability ceiling). See doc 13.
- [../jj-skill/SKILL.md](../jj-skill/SKILL.md) — **full superset** (Layers A+B+C);
  the original, for **Codex / unknown model**.
- [../jj-skill/SKILL-opus.md](../jj-skill/SKILL-opus.md) — Layer A only (Opus is 85%
  clean; advanced traps).
- [../jj-skill/SKILL-sonnet.md](../jj-skill/SKILL-sonnet.md) — Layers A+B (adds
  renamed-command basics: `log -r 'all()'`, `bookmark` not `branch`, `file show`).
- [../jj-skill/SKILL-haiku.md](../jj-skill/SKILL-haiku.md) — Layers A+B+C (full
  git→jj table; Haiku is 37% clean and defaults to git command names).
- [../jj-skill/ALWAYS-ON-CORE.md](../jj-skill/ALWAYS-ON-CORE.md) — ~12-line
  AGENTS.md core. [../jj-skill/JUSTIFICATION-LEDGER.md](../jj-skill/JUSTIFICATION-LEDGER.md)
  — case for every line + exclusions.
- See [12-cross-model.md](12-cross-model.md) for the ablation matrix.

## Method

- Treat all Claude jj memory as suspect; verify against `jj help` / `jj help -k`
  / the binary's hints (which are excellent and version-accurate).
- Document deltas (where Claude was wrong/stale), not a from-scratch jj tutorial.

## Worklist (next)

- [ ] Git remotes: `jj git remote add` / `fetch` / `push`, bookmark tracking,
      push blocked for empty identity.
- [ ] Conflicts: first-class conflicts + `jj resolve`.
- [ ] Revsets/filesets in practice.
- [ ] op-targeting for `jj undo` / `jj op restore`.
- [ ] colocated vs non-colocated comparison.
- [ ] Mine changelog 0.37→0.42 (post-cutoff) + 0.28→0.37 for breaking changes.
- [ ] Draft AGENTS.md/CLAUDE.md guidance, then a skill.
