# Full-run results (36 scenarios × 2 arms) — and the evidence-justified skill

> **STATUS — SUPERSEDED by the first-try reframe (docs 10–16).** This 36-scenario
> phase scored *end-state* success (recovery allowed) and concluded "100% both arms,
> the skill is tiny / one scenario matters." That was the wrong metric: docs 10–11
> rescore to **first-try** correctness and find 85/61/37%, justifying the per-model
> skills. Read this as a historical phase (it seeded the bigger run), not the result.
>
> The (then-)main experiment. 36 verified scenarios (setA dev/history, setB remotes/
> conflicts, setC drift+help-traps) × 2 arms (`help` allowed vs `no-help`
> forbidden), version-given (jj 0.42.0), N=2. Ground truth = deterministic oracles.
> 149 live runs (rate-limit + dead-agent-contamination handled; setC rebuilt clean
> and re-run — see method note).
>
> Runs: help=wbrevalyy, nohelp=wfhy7jvi0, setC-clean=wx80bcegz. Date: 2026-06-25.

## Headline result

**100% oracle success in BOTH arms, across all 36 scenarios — even with `jj help`
/`--help`/`-h` entirely forbidden.**

| arm | live runs | success | avg cmds | avg help-cmds (TAX) | avg errors | false-starts |
|-----|-----------|---------|----------|---------------------|------------|--------------|
| help | 73 | 100% | 5.5 | 0.16 | 0.11 | 10/73 |
| no-help | 76 | 100% | 5.0 | 0.00 | 0.18 | 10/76 |

**The "stale jj knowledge → large skill needed" hypothesis is largely falsified for
this model.** Opus 4.8 completed every realistic jj-0.42 task from knowledge alone.
Three forces combine to make it fluent:
1. Its training already has the renamed surface (bookmarks, `jj git init`, etc.).
2. jj 0.42's **error hints are excellent** and self-correct most wrong guesses.
3. The model **verifies after acting** (`jj log`/`show`/`status`), so even *silent*
   drift traps (glob-vs-substring, abandon-deletes-bookmark, config renames) get
   caught and corrected — they did not produce wrong final states.

Forbidding help cost almost nothing overall (no-help even used *fewer* commands),
because the model substitutes "learn from the command's own error" for "read help."

## The cost signal collapses onto ONE scenario: C08 (author editing)

Sorted by pain, only two scenarios are non-fluent, and only one materially:

| id | source | help arm | no-help arm | verdict |
|----|--------|----------|-------------|---------|
| **C08** set author to a specific person | **2.5 help-reads/run** | **4.5 errors/run** | **skill line justified** |
| A12 recover old file version (evolog) | 0 | 1.0 errors/run | marginal (doc note) |
| C01 abandon by description (glob default) | 1.0 help-reads | 0 errors | borderline (self-recovers) |
| C02 restore file with `[` in name | 0.7 | 0.2 | borderline |
| all other 32 | ~0 | ~0 | **fluent — no line** |

### C08 deep-dive (the evidence for the one strong line)
Every rep's FIRST command is the git-ism, which errors in 0.42:
```
jj describe --author "Grace Hopper <grace@example.com>"   # ERROR (flag removed 0.42)
jj describe --reset-author ...                            # ERROR
```
- **help arm:** → `jj metaedit --help` → `jj metaedit --author "…"` ✅ (cost: 2–3 help-reads)
- **no-help arm:** flails — `jj amend` (err), `--reset-author` (err), `--bogusflag`
  (err), `--config user.name=…` tricks (err) — up to **6 errored round-trips** before
  finding `jj metaedit --author`. ✅ but expensive.

Correct: **`jj metaedit --author "Name <email>"`** (specific person) or
**`jj metaedit --update-author`** (your configured identity). The `describe`/`commit`
`--author`/`--reset-author` flags were removed in 0.42 (doc 04 §A).

**Latency value of the line:** removes a *guaranteed* first-command error plus
either ~2.5 help-reads or ~4.5 error-reruns — each a full output+network+think+rerun
round-trip. This is the single best context-for-latency trade in the dataset.

## Token accounting (per-arm, approximate)

Per-arm totals are within noise of each other (~1.5–1.6M output tokens each across
setA+setB+setC), because both arms succeed and the cost difference is concentrated
in a handful of scenarios. **Latency (round-trips/errors) is the discriminating
metric here, not gross tokens** — and on latency C08 is the clear outlier.

## What this means for the skill (the deliverable)

Per the revised justification criterion (doc 08 §RE-SCORING): a line ships only if
it removes failed-commands OR avoidable tax for a frequent op, cheaper than it costs.
Applying that to the evidence:

**Always-on core — earns its place (1 strong line + 1 cheap principle):**
1. **Author editing:** `jj metaedit --author "Name <email>"` / `--update-author`;
   NOT `jj describe/commit --author` or `--reset-author` (removed). [C08: the only
   materially costly scenario; guaranteed first-error otherwise.]
2. **Verify-not-memorize principle (cheap, model-aligned, version-robust):** "jj
   releases monthly; before relying on a remembered flag, prefer confirming with the
   command's own error/hint or `jj help`. Don't hard-code deprecations (e.g.
   `bookmark@remote` is deprecated now but returning ~0.43)." [Handles the volatile
   surface with no line that can go stale.]

**On-demand / doc-only — marginal, do NOT spend always-on context:**
3. `jj evolog -T` uses `commit.commit_id()`, not the `commit_id` keyword (valid only
   in `jj log`). [A12, R13]
4. Revset bare `description("x")` is a glob (can silently match nothing); use
   `substring:`/`glob:` explicitly. [C01 — but model usually self-recovers via verify]
5. Literal paths with glob chars: `file:'report[final].txt'`. [C02]

**Everything else: no line.** 32/36 scenarios are fluent in both arms. Adding lines
for branch→bookmark, `jj git init`, rebase/squash/split, conflicts, remotes, push,
abandon, etc. would spend context to prevent failures that do not occur.

## Honest caveats

- **Single model, N=2, 36 scenarios.** Strong directional result, not a proof. The
  skill is fit to Opus 4.8's behavior; re-validate on model change (cheap: rerun).
- **Oracles reward correct end-state**, and the model's verify-habit means it often
  reaches correct state even after a wrong first move — so "100% success" coexists
  with real *latency* costs (first-command errors). The skill targets the latency,
  not the success rate.
- **setC required a clean rebuild + rerun** after rate-limited agents partially
  mutated fixtures mid-death (method note: never assume a dead agent left state
  untouched; rebuild deterministic fixtures before re-running).
