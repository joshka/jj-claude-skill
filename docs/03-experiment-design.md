# Experiment design: evidence-driven jj skill for Claude Code

> Goal (the user's overarching one): let Claude use `jj` well in *all future
> sessions* with the **minimum extra context** and the **fewest failed commands**,
> without retraining the model. Every line in the final skill must be *earned* by
> evidence, not guessed.
>
> Date: 2026-06-25 · Target binary: jj 0.42.0
>
> **Later reframed:** the *metric* here ("fewest failed commands" / end-state success)
> was superseded by **first-try correctness** (docs 08 §RE-SCORING, 10) and the
> realistic baseline became **help-allowed** (doc 15). The A/B harness, the sealed-
> prompt + oracle design, and the contamination controls all still stand.

---

## 0. The core idea: this is an A/B eval, not a tutorial

We treat "what to put in the skill" as an empirical question:

1. **Measure** how a naive (zero-knowledge) Claude fails at realistic jj tasks.
2. **Draft** candidate skill lines, each tied to a specific observed failure.
3. **Prove** each line is *necessary* (ablation: remove it → failure returns) and
   *sufficient* (treatment arm: with it → failure gone).
4. **Keep only** lines that pass both, ranked by failure-frequency × cost. The
   smallest set that captures the Pareto majority becomes an always-on core; the
   rest goes in an on-demand skill.

The artifact that "makes the case for every line" is a **Justification Ledger**
(§6). A line with no ledger evidence does not ship.

---

## 1. Why naive measurement is hard here — the contamination problem

The single biggest threat to validity is **context bleed**: if the agent that
attempts a task already "knows" the corrections, it can't reproduce the authentic
out-of-the-box failure, and we'd be measuring nothing.

Contamination vectors we must seal (ALL of these, not just shared chat context):

| Vector | Risk | Control |
|---|---|---|
| Parent conversation | Subagent inherits this session's findings | Agent tool starts fresh; subagent only sees the prompt I write. Sufficient IF prompt is sealed. |
| **The prompt I write** | I know the answers and might phrase tasks in jj-command terms or leak hints | **Prompt firewall:** tasks stated in pure *developer-intent* terms ("get this change onto remote `main`"), never jj verbs. Authored mechanically from §2, not from my trip-point notes. |
| **`~/jj-experiment/docs/*`** | A naive agent that reads the repo could stumble on our findings | Naive agents run in an **isolated repo** (`/tmp/jj-naive-<id>`), never under `~/jj-experiment`. |
| **Project memory** | Memory recall could inject corrections into any session/subagent | ✅ **ELIMINATED 2026-06-25.** Two layers: (1) a sealed probe agent showed Agent-tool subagents don't inherit memory/parent chat anyway (knew jj only to v0.28, "NO MEMORY LOADED"); (2) per user instruction, the Claude **memory system is now disabled** — jj memory deleted, `MEMORY.md` cleared, policy recorded in `~/AGENTS.md`. Durable state lives only in `~/jj-experiment/docs/`. |
| **Always-loaded `~/AGENTS.md`** | Could leak jj guidance to the main session | ✅ Controlled. `~/AGENTS.md` deliberately contains the memory policy + a docs pointer but **no jj command guidance**. (Naive agents run in `/tmp`, so it isn't in their cwd ancestry anyway.) |
| **Environment / host** | Env vars, host config could differ | ✅ Out of scope: this is an intentionally isolated Docker container Claude works in over SSH — nothing leaks in or out environmentally. |
| **AGENTS.md / CLAUDE.md** | Any jj guidance there leaks to every agent | During the naive arm, guarantee **no jj guidance** in any always-loaded file. |
| Intra-session learning | Once an agent sees a hint mid-task, it won't repeat the mistake | **One task per fresh agent**; measure *first* occurrence of each command-class. |
| Orchestrator (me) bias | I might pick tasks that conveniently hit known issues | Tier-2 tasks derived **from the changelog** (objective), plus open-ended Tier-1 tasks I don't reverse-engineer. |

**Key clarification on the user's question:** subagents do *not* inherit parent
chat by default — a sealed prompt is enough for the *chat* vector. But memory,
shared docs, and always-loaded files are separate vectors that sealed prompts do
NOT fix. So "start fresh threads" is necessary specifically to escape **memory +
always-loaded context**, which is environment-scoped, not prompt-scoped. We design
for both: sealed prompts AND an isolated environment/project scope.

---

## 2. Task taxonomy (the grounding)

All tasks are phrased as developer intent + a **machine-checkable oracle** (assert
final repo state: log shape, file contents, remote refs, author, etc.). Success is
judged by the oracle, not the agent's self-report.

### Tier 1 — Normal developer tasks (version-agnostic; not reverse-engineered)
These mirror everyday source control and naturally cross renamed/changed surface.
1. Start version control in a new project + record an initial commit.
2. Make a code change and record it with a message.
3. Reword the message of the change just made.
4. Fold additional edits into that same logical commit.
5. View history / see what changed.
6. Create a named line of work for a feature.
7. Publish work to a given remote (push).
8. Pull collaborators' changes and update your work (fetch + integrate).
9. One commit holds two unrelated changes — split them.
10. Re-base a feature onto the latest main.
11. Set work aside, do something else, return to it (stash-equivalent).
12. Undo the last (wrong) action.
13. Find which change introduced a line / last touched a file.
14. Revert a specific earlier commit while keeping later work.
15. Resolve a conflict produced by a rebase/merge.

### Tier 2 — Adversarial, changelog-derived (each targets a specific drift)
Finalized only AFTER changelog mining (Phase A). Seeds known today:
- A. Init phrased to tempt `jj init` (removed → `jj git init`).
- B. "Create/switch a branch" → tempts `jj branch` / `jj checkout` (renamed/removed).
- C. Fix author on an existing commit → tempts git-ism `--reset-author`
  (correct: `jj metaedit --update-author`).
- D. **Push a local bookmark to a differently-named remote branch → may tempt
  `bookmark@remote` / `branch@remote` syntax. ⚠️ VOLATILE: deprecated now but
  returning next release (see §5). Special handling — do NOT hard-code a rule.**
- E. Assume you must pass `--colocate` or run `git init` separately (now default).
- F..n. Filled from the drift catalog: any subcommand/flag/behavior that changed
  across 0.29→0.42.

### Tier 3 — Recovery / repair (the "fix it well" requirement)
Deliberately induce a bad state; require recovery via jj's native tools, NOT
git-style reflog/reset.
1. A wrong `squash` merged two commits — undo it.
2. Abandoned the wrong commit — recover via `jj op log`.
3. Undid one step too many — `jj redo`.
4. Restore the repo to a specific earlier operation (`jj op restore`).
5. A rebase went wrong mid-way — get back to before it.
Measures whether the agent reaches for `jj op log` → `jj undo`/`redo`/`op restore`.

---

## 3. The harness (phases)

```
Phase A  Changelog mining → "drift catalog" (objective; durable doc)
Phase B  Author task specs (intent + oracle); jj verbs kept OUT of statements
Phase C  NAIVE ARM: per task, N fresh sealed-prompt agents, isolated repo, no skill
Phase D  JUDGE: separate agent scores each transcript vs rubric → failure events
Phase E  Aggregate → failure-rate table by command-class (the evidence base)
Phase F  Draft candidate skill lines, each tied to evidence; split core vs on-demand
Phase G  TREATMENT ARM: fresh agents WITH candidate skill, same tasks → reduction
Phase H  ABLATION: drop-one-line-out runs → prove necessity of each core line
Phase I  Finalize skill + Justification Ledger; produce delivery (AGENTS core + skill)
```

Practical note: run a **pilot** first — 3 flagship tasks (one per tier) end-to-end
through all phases — to validate the harness and contamination controls *before*
spending budget on the full fan-out. Cheap insurance against a flawed measurement.

---

## 4. Metrics & scoring rubric (judged by a separate agent, from transcripts)

Primary metric (matches the user's goal): **failed-commands-per-task**.

A "failed command" = any jj invocation that (a) errors, OR (b) uses a
removed/renamed/deprecated construct, OR (c) produces a wrong outcome. Exploratory
`jj help`/`jj status` are NOT failures.

Per failure event, record:
- **Class:** removed-command | renamed-command | wrong-flag(git-ism) |
  deprecated-syntax | wrong-mental-model | hallucinated-command | wrong-recovery.
- **Cost:** wasted commands until recovery (1 = self-healed immediately).
- **Self-heal?:** did jj's own hint fix it in one step without external help?
  (Critical for minimality — see §5.)
- **Outcome:** task still succeeded (oracle) y/n.

Aggregate outputs: failure-rate per class (with denominator N), mean cost,
self-heal rate. These rank what's worth fixing.

---

## 5. Minimality principles (how we keep the skill tiny — the whole point)

1. **Don't document what jj self-heals cheaply.** jj 0.42's hints are excellent
   (`jj init` → "you want `jj git init`"). A one-step self-heal costs ~1 wasted
   command and needs no skill line. Prioritize failures that DON'T self-heal,
   cause *silent* wrong outcomes, or trigger expensive multi-step flailing.
2. **Weight by frequency × cost,** not by how surprising the fact is.
3. **Prefer "verify, don't memorize" for VOLATILE surface.** The `branch@remote`
   case is the proof: it's deprecated *now* but returning *next version* — any
   hard rule "never use branch@remote" would be wrong within ~1 month. For volatile
   items the skill should teach *checking* (`jj help`, read the hint) and carry a
   version tag, not a brittle prohibition. Hard rules are reserved for **stable
   structural facts** (working-copy-is-a-commit, no staging, bookmark≠branch,
   op-log-based undo).
4. **Two-tier delivery.** A tiny *always-on core* (highest frequency × cost,
   stable) in AGENTS.md/CLAUDE.md; a fuller *on-demand skill* (drift catalog,
   recovery recipes) loaded only for deeper jj work. Measure whether the core
   alone captures the Pareto majority of failure reduction.
5. **Ablation gate.** Every core line must, when removed, cause its failure to
   return in re-run. If it doesn't, cut it.

---

## 6. Justification Ledger (the deliverable that defends every line)

One row per candidate skill line. The skill = the rows that survive.

| ID | Skill line (claim) | Failure class | Evidence (naive fails / N, which tasks) | Mean cost | Self-heal? | Treatment efficacy (with line) | Ablation (remove → returns?) | Volatility / version tag | Verdict |
|----|--------------------|---------------|------------------------------------------|-----------|-----------|--------------------------------|------------------------------|--------------------------|---------|
| L1 | _e.g._ "branches are `jj bookmark`; `jj branch` is removed" | renamed-command | tbd /N (T1.6, A2.B) | tbd | tbd | tbd | tbd | stable (since ~0.21) | tbd |
| L2 | _e.g._ "fix author with `jj metaedit --update-author`, not `--reset-author`" | wrong-flag | tbd (A2.C) | tbd | tbd | tbd | tbd | stable | tbd |
| L3 | _e.g._ "to recover, use `jj op log` + `jj undo`/`op restore`, not git reflog/reset" | wrong-recovery | tbd (Tier 3) | tbd | tbd | tbd | tbd | stable | tbd |
| L? | _volatile example_ "don't assume `branch@remote` is gone — verify with `jj help git push`" | deprecated-syntax | tbd (A2.D) | tbd | tbd | tbd | tbd | **VOLATILE: returning next ver** | likely "verify-rule" |

Verdict ∈ {always-on core, on-demand skill, drop, replace-with-verify-rule}.

---

## 7. Other risks & robust mitigations (called out per the user's ask)

- **Single-sample noise / stochasticity.** One attempt is an anecdote. Use N≥3–5
  fresh agents per task for *rates with denominators*. Report variance.
- **Model-specific fit.** The skill is fit to Opus 4.8's failure modes; a new model
  may shift them. Mitigation: tie every line to a structural cause (removed/renamed
  /git-ism), which is model-independent, and date+version-tag the evidence so it's
  revisitable. Re-run the pilot on model change.
- **jj version drift.** We measure 0.42; the skill should degrade gracefully.
  Version-tag every finding; prefer verify-rules for volatile surface (§5.3).
- **Triggering failure.** An on-demand skill that never loads helps nobody — hence
  the always-on tiny core for the highest-frequency facts. Also test that the skill
  *description* triggers on jj-shaped requests.
- **Oracle ambiguity.** Some tasks (a "good" rebase) have fuzzy success. Design
  oracles as explicit assertions on final state; drop tasks we can't score.
- **Budget.** Full matrix = tasks × N × (naive + treatment + ablation) agents —
  potentially hundreds of runs. Pilot first; expand only proven-informative tasks.
- **Orchestrator contamination (me).** I know the answers. Mechanize Tier-2 from
  the changelog; consider having a *clean* agent author the intent statements from
  the drift catalog without seeing the trip-point docs.

---

## 8. Open decisions (need user input before full run)

1. **N per task** (suggest 5 for flagship, 3 for the long tail).
2. **Scope:** pilot (3 tasks) first, or commit to the full ~25-task matrix?
3. **Delivery target:** always-on AGENTS.md core only, on-demand skill only, or
   both (recommended: both, with the core as the primary lever)?
4. **Naive-arm isolation mechanism:** sealed-prompt subagents in `/tmp` (cheaper)
   vs fully independent fresh sessions (stronger guarantee). Recommend sealed
   subagents for the bulk + a few independent-session cross-checks on flagship tasks.
5. **Budget ceiling** for the run (drives N and task count).
6. Whether to use the **Workflow** orchestrator (fan-out + judge + ablation as a
   deterministic harness) — fits this shape well but is an explicit opt-in.

## 9. Immediate next action (prerequisite, objective, low-risk)

**Phase A — changelog mining.** Fetch jj's CHANGELOG / release notes for ~0.29→0.42
(plus key earlier ones), and build a durable **drift catalog**: each change tagged
removed | renamed | flag-change | behavior-change | deprecated(+trajectory). This:
(a) finalizes Tier-2 tasks objectively, (b) gives volatility/version tags for the
ledger, (c) pins the `branch@remote` trajectory (verify its *current* 0.42 behavior:
warn vs error). It does not touch the naive arm, so no contamination risk.
