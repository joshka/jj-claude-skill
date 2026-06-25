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

> **Reading guide.** These are roughly chronological, and the experiment's conclusions
> *evolved* — so a few early docs are superseded. Each superseded doc carries a **STATUS**
> banner at its top pointing forward; you won't be left believing a corrected claim.
>
> - **Just the results →** [16 findings](16-findings.md), then [15 economics](15-grounded-writeup.md).
> - **The jj-side position →** [17 arguments](17-arguments-and-jj-asks.md), then [14 fixes](14-jj-improvements-prioritized.md).
> - **How it was built & validated →** 03 (design), 10–13 (comprehensive run + proof).
>
> Phase map: **00–02** foundation (stale-knowledge baseline, verified vs the binary) ·
> **03–07** design + scenario generation · **08–09** pilot / 36-scenario phase using an
> *end-state* metric — **conclusions SUPERSEDED** · **10–13** the comprehensive
> **first-try** run, per-model skills, and the v2 treatment proof (**the current
> results**) · **14–17** synthesis (jj fixes, economics, findings, position) · **06** is
> a living contributor-facing rough-edges list.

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
9. [08-pilot-results.md](08-pilot-results.md) — **(SUPERSEDED — pilot, 3 easy tasks)**
   found the model "already succeeds 18/18"; its conclusion is overturned by 10–16, but
   it seeded the cost-lens/first-try reframe.
10. [09-full-run-results.md](09-full-run-results.md) — **(SUPERSEDED — end-state metric)**
    36-scenario A/B claiming 100%/"skill is tiny"; the first-try rescore (11–16) replaces it.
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

## Status

The experiment is **complete**: 216 scenarios across 13 families × 3 models, per-model
skills (v2) validated by treatment + skill+help runs, plus jj-side suggestions and the
write-ups. Current results live in **16 (findings)** and **15 (economics)**; the position
in **17**. (This worklist was the early plan — all of it landed; kept only as the entry
point.)

Possible next steps (not done): re-run the harness on a non-Claude model (e.g. GPT-5.x)
or a new Claude release; treatment-test the always-on core in live sessions; land the
jj error-hint fixes (jj#9700 + the docs/14 list).
