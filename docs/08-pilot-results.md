# Pilot results (Track A) — and what they mean for the skill

> **STATUS — pilot (3 easy tasks); its headline conclusion is SUPERSEDED.** The
> "model already succeeds 18/18, skill barely needed" read here held only for 3 easy
> scenarios scored on *end-state* success. The comprehensive **first-try** run
> (docs 10–16) overturns it: first-try success is 85/61/37%, and per-model skills are
> justified. Two things from this doc DO carry forward and ground later work: the
> "verify-via-help self-heal" mechanism, and the **cost-lens reframe** (§RE-SCORING)
> that led to the first-try metric. For conclusions, read docs 11–16.
>
> 18 sealed agents: 3 tasks (P1 init+bookmark, P2 author-fix, P3 squash-recovery)
> × 2 arms (naive | version-noted) × N=3. jj 0.42.0. Run wr453f2vh, ~98s, 0 deaths.
> Ground truth = deterministic oracles (validated against correct + untouched fixtures).
>
> Date: 2026-06-25

## Headline: the model is far better at current jj than the baseline predicted

- **Task success: 18/18 PASS.** Every agent completed every task, both arms.
- **Total errored commands across all 18 runs: exactly 1.**
- **None of my predicted git-ism traps fired:**
  - P2 (author fix): **6/6 went straight to `jj metaedit --update-author`.** Nobody
    ran the removed `jj describe --reset-author`.
  - P3 (recovery): **0/6 used the removed `jj op undo`.** All used `jj op log` to
    inspect, then `jj undo` or `jj op restore <id>`.

This contradicts the baseline assumption (doc 00) that a naive Claude would reach
for `jj branch`, `--reset-author`, `jj op undo`, etc. **Opus 4.8 already knows the
post-rename surface** (bookmarks, `jj git init`) AND, crucially, **proactively
consults `jj help` before committing to a remembered-but-uncertain command.**

## The mechanism that matters: help-first self-healing

The P2 `help_takeaways` are the smoking gun. Agents *did* initially think of the
git-ism, then checked help instead of running it:

- P2_naive_2: *"jj 0.42.0 has no `jj describe --reset-author`. The correct tool is
  `jj metaedit --update-author`…"*
- P2_naive_3: *"jj describe is not the tool for author identity in jj 0.42.0… The
  correct tool is `jj metaedit`."*

So the "failure" happened **in the model's head and was caught by `jj help` before
execution** — converting a would-be failed command into a zero-error path. **All
6/6 P2 agents used help.** Help is load-bearing, and the model reaches for it on
its own.

## The genuine, evidence-backed trip-points (narrower than predicted)

### TP-1 [real, self-healed] `jj undo <op-id>` argument form is gone
P3_naive_3 ran `jj undo 4b668cf6a597` → **errored** (this jj takes no positional op
arg; deprecated 0.33, see doc 04). Recovered: ran `jj undo --help`, learned bare
`jj undo` undoes the last op (and `jj op restore <id>` targets a specific one), then
succeeded. **Cost: ~2 wasted commands, fully self-healed via --help.** Only 1/6 P3
agents hit it; the others used `jj op restore <id>` or bare `jj undo` directly.

### TP-2 [semantic, not a command error] "separate line of work" is ambiguous
P1_naive_3 first placed the `add-login` bookmark on the *existing* commit (`-r @-`)
before self-correcting to a new empty child. 1/6. No error, no help. Note: our P1
oracle is lenient (only checks the bookmark exists), so this passed — flagging that
the oracle under-specifies the "separate line" intent.

## RE-SCORING under the token-cost lens (per user steer — this supersedes parts below)

**Correction to the objective:** stopping to read `jj help` is itself a SOFT
FAILURE — it costs tokens on every occurrence even when the task ultimately
succeeds. We optimize for *fewest tokens/commands to get it right in day-to-day
work*, not merely task success or fewest hard errors. Metric = **cost-to-correct**,
decomposed into:
- **tax** (avoidable): help-reads + false-starts + retries.
- **necessary work**: inspection that genuinely informs the action (e.g. `jj op
  log` to know what to recover) + the mutations themselves.

Per-task trajectory (avg per agent, N=3):

| task/arm | avg cmds | help-cmds (TAX) | inspect | mutate | errors | false-starts |
|----------|---------|-----------------|---------|--------|--------|--------------|
| P1/naive   | 9.0 | **0.0** | 3.7 | 5.3 | 0.0 | 1/3 |
| P1/version | 7.3 | **0.0** | 3.0 | 4.3 | 0.0 | 0/3 |
| P2/naive   | 8.3 | **4.0** | 3.3 | 1.0 | 0.0 | 0/3 |
| P2/version | 7.7 | **3.3** | 3.3 | 1.0 | 0.0 | 0/3 |
| P3/naive   | 7.0 | 0.3 | 5.3 | 1.3 | 0.3 | 1/3 |
| P3/version | 5.7 | 0.3 | 4.3 | 1.0 | 0.0 | 0/3 |

Help reach-rate: **P1 0/6, P2 6/6, P3 2/6.**

### What the cost lens changes
1. **P2 (author-fix) carries a ~100% help tax** (~3–4 help commands every run) even
   though it always succeeds. A *compact* skill line naming the command (`jj metaedit
   --update-author`, or `--author "<Name> <email>"`) eliminates a **guaranteed**
   multi-command help detour. → **JUSTIFIED** — this REVERSES the "cut it" verdict in
   the original implications below.
2. **P1 (init/bookmark) has zero tax** — the model is fluent. → still **CUT**.
3. **P3 inspection is mostly necessary** (`jj op log` to see state), not tax. Only
   the `jj undo <op-id>` misfire is avoidable. → at most a marginal line.
4. **Version hint, re-read under cost:** it consistently *reduced* command count
   (9.0→7.3, 8.3→7.7, 7.0→5.7). Null on pass/fail, **directionally positive on
   cost** — the cheap "you're on a recent/unknown jj" nudge trimmed exploration. →
   **promising; test at scale.**

### Revised justification criterion (the rule going forward)
A skill line earns its place if it removes **failed commands OR avoidable tax
(help-reads / false-starts) for a sufficiently frequent operation**, and its
always-loaded token cost is less than `frequency × tax-saved`. Fluent operations
(zero tax) get no line; necessary inspection is not tax. Sharper than "prevents a
hard failure" — and the criterion the full runs score against.

---
## (Original, pre-cost-lens version-arm note — amended above)
Looked **null on pass/fail** (both 9/9). Amended: directionally positive on *cost*.
Harder/volatile surface (remotes, conflicts, `bookmark@remote`) is the real test — Track B.

## Implications for the skill (this is the real payoff)

1. **Most of my predicted skill lines fail the ablation test before we even run it.**
   "Use `jj bookmark` not `jj branch`", "use `metaedit` not `--reset-author`", "use
   `jj undo` not `jj op undo`" — the model already gets these right via help. Adding
   them would spend context to prevent failures that **don't occur**. Cut them from
   the always-on core. (This is the minimality discipline working as designed.)
2. **The single highest-value, lowest-cost skill ingredient looks like: reinforce
   the help-first habit.** Something like: *"jj moves fast (monthly releases) and
   your knowledge is likely stale; before using a remembered jj flag/subcommand,
   confirm it with `jj help <cmd>` / read jj's hint — they are authoritative for the
   installed version."* The model already does this, so the line is cheap insurance,
   model-aligned, and version-robust (handles the volatile `bookmark@remote` case by
   construction — no hard rule to go stale).
3. **Hard rules earn their place only where help WON'T disambiguate** — i.e. silent
   behavior changes (doc 04 §B: glob/regex defaults, `jj abandon` deleting
   bookmarks, `<name>@<remote>` resolution). Those don't error, so help-first won't
   save the model. These are the prime candidates for explicit always-on lines.
4. **The harder scenarios are where real skill value will be found.** P1–P3 proved
   the harness works but were too easy to discriminate skill content. Track B
   (remotes, conflicts, rebase, volatile syntax) is where we expect non-self-healing
   failures.

## Harness validation (the pilot's stated success criteria — all met)

1. ✅ Tasks discriminate at the command level (captured 1 real error + 2 semantic
   wobbles) even though oracle-success was saturated.
2. ✅ Oracles cleanly separate pass/fail (validated vs correct & untouched fixtures).
3. ✅ Contamination sealed: no naive-arm agent referenced 0.42/bookmark-corrections
   unprompted (one agent ran `jj --version` *itself* — legitimate discovery, not leak).
4. ✅ Data rich enough to draft (and, importantly, to *reject*) skill lines.

Caveat: schema let agents self-fill `task`/`arm`; they confabulated those (e.g.
arm="jj"). Identity was recovered from the deterministic `_dir`. **Fix for the full
run:** don't ask agents to echo identity — inject it post-hoc from the spec.

## Bonus meta-finding (doc 06 R4)

I personally got `jj metaedit --author` wrong (claimed it didn't exist) by reading
only part of `--help`; the help-reading agents got it right. The experiment caught
*me* committing the exact stale-knowledge error the skill is meant to prevent. The
"read the full `jj help`" principle is validated from both directions.
