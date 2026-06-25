# Grounding the findings: the base version, the recovery tax, and what the skills buy

> Pulls the whole experiment together with the measured numbers. 216-scenario harness
> on jj 0.42. Two reference baselines appear below: **no-help** (jj help forbidden —
> used to isolate knowledge, and the *ceiling* on what a fumble can cost) and
> **help-allowed** (the realistic baseline real usage runs against — §4). Date: 2026-06-25.

## 1. The base version (no skill, no help)

How often each model runs the **right jj command on the first try** — no error, no
help, correct result:

| model | first-try-clean | eventually correct | tokens / scenario | tool-calls / scenario |
|-------|-----------------|--------------------|-------------------|------------------------|
| Opus 4.8 | **85%** | 96% | ~18.4k | **5.3** |
| Sonnet 4.6 | **61%** | 95% | ~15.8k | **7.9** |
| Haiku 4.5 | **37%** | 87% | ~19.4k | **22.2** |

Two things stand out immediately:
- **Eventually-correct is high for all three (87–96%)** — the models mostly *get
  there*. The gap isn't "can't do it," it's "doesn't do it cleanly the first time."
- **The cost of getting there is wildly different.** Same tasks, but Haiku spends
  **~22 tool-calls per scenario vs Opus's ~5** — roughly **4× the round-trips** for
  the same work. Token totals are similar (~16–19k) because Haiku's are spread across
  many more small, error-prone turns.

## 2. "Gets there eventually" — quantified (the no-help ceiling)

This is the *upper bound* on what a fumble costs: with help forbidden, the model
recovers by running a wrong command, reading the error, and retrying. (§4 shows the
realistic help-allowed cost, which is lower.) Within each model, clean-first-try vs
fumbled-then-recovered:

| model | clean scn: round-trips | recovered scn: round-trips | multiplier | recovery tax (est.) |
|-------|------------------------|----------------------------|------------|---------------------|
| Opus | 4.5 | 7.0 (1.2 errors) | **1.6×** | ~210k extra tokens |
| Sonnet | 4.5 | 7.9 (1.3 errors) | **1.8×** | ~666k extra tokens |
| Haiku | 6.3 | 13.7 (2.3 errors) | **2.2×** | ~1.4M extra tokens |

Reading: a fumbled task costs **1.6–2.2× the round-trips** of a clean one (each
round-trip = a command + its output + a model turn, often a rerun). The *cumulative*
tax scales with how many tasks a model fumbles: Opus fumbles few (~210k extra tokens
across 216 scenarios), Sonnet ~0.7M, **Haiku ~1.4M**. (Token figures are estimates —
workflow tokens ÷ total commands; the round-trip multipliers are directly measured.)

So the headline "85 / 61 / 37%" understates the spread: the weaker models don't just
fail more first-tries, **each failure is more expensive to dig out of.**

## 3. What the skill buys

Re-running each model's failing scenarios with its skill prepended (still no help):

| model | failing scn | round-trips no-skill → with-skill | now error-free | residual |
|-------|-------------|------------------------------------|----------------|----------|
| Opus | 28 | 6.4 → 5.0 (−22%) | 20/28 | 0 |
| Sonnet | 80 | 7.7 → 6.2 (−19%) | 62/80 | 4 |
| Haiku | 135 | 13.3 → 11.5 (−13%) | 66/135 | 22 |

Projected end state with the skill: **Opus ~95% clean / ~100% correct; Sonnet ~89% /
~98%; Haiku ~64% / ~89%.**

The skill doesn't make a task *shorter* — it removes the *wrong-command detours*. The
13–22% fewer round-trips is the recovery tax being clawed back; the bigger effect is
**converting fumbles into clean first-tries** (the error-free counts above). And the
gains land hardest where the tax is biggest — the weaker models.

**The economics:** the skill is a one-time context cost — ~10 lines for Opus, more
for the weaker tiers. The recovery tax it prevents is **per-occurrence and recurring**
(1.6–2.2× every time the model hits that scenario class). It pays for itself the first
time the model would otherwise have fumbled.

## 4. The realistic economics: skill vs help, and skill *with* help

§2's tax is the ceiling — what a fumble costs when the actor *can't* use help. In real
use `jj help` is available, so three configs are worth separating, measured on each
model's fumbled scenarios (clean tasks are identical in all three, so the whole delta
lives here):

- **A — help, no skill:** today's realistic recovery (the model consults help).
- **B — skill, no help:** a *stress test* — can the skill carry the model alone?
- **C — skill + help:** the realistic deployed config — the skill pre-empts the common
  traps, help stays as the fallback for whatever the fixed skill doesn't cover.

### A vs B — is the skill enough on its own?

| model | output tok/scn | round-trips/scn | help-reads/scn | success |
|-------|----------------|-----------------|----------------|---------|
| Opus | A 19.6k → B 19.4k (~0%) | 6.75 → 5.57 (**−17%**) | 1.14 → 0.04 | 25 → 27/28 |
| Sonnet | 17.1k → 16.4k (**−4%**) | 9.20 → 7.72 (**−16%**) | 1.10 → 0.03 | 75 → 74/80 |
| Haiku | 20.9k → 19.0k (**−9%**) | 16.95 → 17.72 (+5%) | 2.15 → 0.04 | 118 → 112/~134 |

**Token savings vs help are modest and scale inversely with model strength** (~1% Opus
→ 9% Haiku; ~break-even once the skill's ~450–760-token input cost is added, except
Haiku ~5% cheaper) — because for a capable model `jj help` is already a *cheap*
recovery; the skill mostly swaps "read help once" for "pre-loaded." The consistent win
is **round-trips (−16–17% for Opus/Sonnet) and help-reads → ~0**, i.e. latency, not
tokens. And on its own the skill is *not strictly better* than help: for the weakest
model, unrestricted help out-recovers the fixed skill on success (Haiku 118 vs 112) —
help can look up anything, the skill only covers the measured traps. (§C below shows
this reverses once help is *added* to the skill rather than withheld.)

### C — skill + help (the realistic config): strictly additive

That regression is an artifact of *forbidding* help in B. Give the model **both** — the
realistic deployment — and the skill is purely additive: never worse than help, better
on every model and every axis.

| model | config | tok/scn | round-trips/scn | help-reads/scn | success |
|-------|--------|---------|-----------------|----------------|---------|
| Opus | A: help, no skill | 19.6k | 6.75 | 1.14 | 25/28 |
| | **C: skill + help** | 19.6k | **5.64** | **0.11** | **28/28** |
| Sonnet | A: help, no skill | 17.1k | 9.20 | 1.10 | 75/80 |
| | **C: skill + help** | 16.6k | **7.35** | **0.11** | **79/80** |
| Haiku | A: help, no skill | 20.9k | 16.95 | 2.15 | 118/134 |
| | **C: skill + help** | **18.9k** | **14.75** | **0.49** | **125/134** |

C beats help-alone on **every axis, for every model**: success up (Opus 25→28, Sonnet
75→79, Haiku 118→125), round-trips down (−5 to −16%), help-reads down ~5–20×, tokens
neutral-to-lower (Haiku −10%). The skill pre-empts the common traps so help is rarely
consulted, and help backstops the rare residual the fixed skill misses. This resolves
the B caveat above: **with help available, skill+help ≥ help for all three models** —
including the weakest, where skill-*alone* had regressed (it was an artifact of removing
the help fallback, not a real loss).

**Bottom line:** deploy **skill + help**. In that config the skill is strictly additive
— same token cost, fewer round-trips, far fewer help detours, equal-or-better success.
The skill doesn't *replace* help; it *reduces dependence* on it. Its value is **first-try
predictability and round-trip/latency efficiency**, not raw token reduction (against the
no-help ceiling in §2 it looks like a bigger token win, but that isn't the realistic
baseline).

## 5. The ideas that make the skills better

1. **Evidence-gated, not authored.** Every rule maps to a *measured* first-try failure
   and must *flip* it in the treatment arm; rules that don't are cut. No padding — so
   strong models don't pay context for rules they don't need (Opus's skill is ~10 lines).
2. **Capability-layered / per-model.** Failures stratify cleanly: Layer A (all models),
   B (+mid/small: `log -r 'all()'`, `bookmark` not `branch`, `cat`→`file show`), C
   (small-only: the full git→jj table). The skill scales *inversely* with model
   strength. One superset covers an unknown model.
3. **Target the first wrong command, not the recovery.** The tax lives in the first
   fumble; the rules pre-empt exactly the reflex that triggers it (the git-ism, the
   removed flag, the silent glob), turning a 7–13-command flail into a ~5-command run.
4. **Verify-don't-memorize for volatile surface.** jj ships monthly; rules for things
   that churn (e.g. `bookmark@remote`) say "check the hint" rather than hard-coding a
   deprecation that goes stale.
5. **Fix what the tool can fix, separately.** Most failures self-heal from jj's
   *good* error hints; the worst clusters are where jj falls back to misleading clap
   suggestions. The biggest external lever isn't the skill at all — it's better jj
   hints (see doc 14), which would shrink the base-version gap for every model at once.

## TL;DR
Out of the box all three models *eventually* succeed (87–96%), but a fumble costs
1.6–2.2× the round-trips of a clean run (the no-help ceiling). A small, evidence-gated,
per-model skill prevents the fumbles (Opus → 0 residual, Sonnet → 4, Haiku → 22 capped
by capability). **Measured against the realistic help-allowed baseline, the skill's
benefit is mostly latency, not tokens:** ~16–17% fewer round-trips and ~0 help-reads
for Opus/Sonnet, and a single-digit token saving that grows as the model weakens
(~1% Opus → ~9% Haiku). For the strongest model the win is round-trips and reliability;
for the weakest, modest tokens — but unrestricted help still out-recovers the fixed
skill on raw success. The skill earns its place on **first-try predictability and
round-trip efficiency**, which is the half of "token + round-trip efficiency" it
actually moves.
