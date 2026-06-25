# Justification Ledger — the case for every line (and every exclusion)

> Requirement: "comprehensively make the case for each and every line." This defends
> what's IN the skill on measured evidence and what was deliberately LEFT OUT.
> Evidence base: Phase-3 comprehensive run — **216 scenarios, no-help arm, scored on
> first-try correctness** (docs 10–11), plus N=3 confirmation (run wv4xtlkey) and
> direct binary verification. 181/212 were clean first-try; the lines below cover the
> measured misses.

## Criterion
A line ships if it removes a **measured first-try failure** (error, silent-wrong, or
false-start) for a **frequent or recurring** operation, verified against the 0.42
binary. Operations the model got right first-try get no line.

## INCLUDED — each tied to measured first-try failures

| line | evidence (first-try) | binary-verified fix | robustness |
|------|----------------------|---------------------|------------|
| Message shell-escaping (`-m` mangled; single-quote / `--stdin`) | confirmed by direct test + setG1 D-series (silent wrong description) | `--stdin <<'MSG'` heredoc; single quotes | HIGH freq (every commit), silent |
| Author edit `jj metaedit --author/--update-author` | C08: 3/3 reps tried `describe --author`/`--reset-author` → ERROR | flags removed 0.42; metaedit works | robust (N=3) |
| `jj revert` not `jj backout`; needs placement flag | G04: 2/3 reps typed `jj backout` → ERROR | `backout` unrecognized; `revert --insert-after @` | robust (N=3) |
| `jj tag set <name> -r <rev>` (tags ARE creatable) | G17: 2/3 reps used a bookmark, stating false "jj can't tag" | `jj tag set` exists (verified) | robust (N=3) |
| `jj bookmark set/move` backward needs `-B/--allow-backwards` | C03 2/3 + K04 + H12 → ERROR | `--allow-backwards` confirmed | robust (4 hits) |
| Push: `--allow-new` removed (no flag); delete `--deleted` | B03 2/2 + K02 + K06 → ERROR | `--allow-new` gone; `--deleted` present | robust (4 hits) |
| Revset bare string is glob → `substring:` | A01 + C07 (silent empty match) | `description(substring:)` | recurring |
| `evolog`/`annotate -T` use `commit.commit_id()` | F06 3/3 → ERROR on `commit_id` keyword | template scope confirmed | robust (N=3) |
| Config `ui.diff-formatter = ":git"` (old key removed) | F11 → ERROR on `ui.diff.format` | renamed key; `:git` value | single but verified |
| git-idiom map (merge/stash/pull/checkout/cherry-pick/amend/reset/blame/clean) | setG10 weakest set; backout+tag failed; others mostly OK | each verified vs binary | reference (on-demand) |
| Non-interactive rule (`jj resolve` needs TTY; pager off; `-m`/`--stdin`/path-based) | setG8: `jj resolve` dies non-interactively; ui.paginate=never | env-confirmed | environment |
| Recovery: `jj op log` + `jj undo`/`op restore` (no `jj op undo`) | setG5: `op undo` removed, sequential-undo silent trap | verified | robust |

## EXCLUDED — defended cuts (would be padding)

The model was **clean first-try** on these (no error, no help), so a line would
spend context to prevent failures that don't occur:
- branches→bookmarks, `jj git init`, basic commit/new/describe, log/show/status.
- rebase (-r/-s/-b/-d/--insert/--skip-emptied), squash, split, absorb, abandon —
  setA/G2/G3 mostly clean.
- conflict resolution by editing files, megamerge via `jj new A B C` + `absorb`
  (setG7 13/14 clean), workspaces add/list/forget.
- git stash/pull/checkout/cherry-pick/amend/reset/restore — setG10 got these right
  first-try (kept only as a *reference* table in the on-demand skill, not always-on).

## Harness artifacts — FIXED in v2 (oracles now accept valid/short options)
Per the "allow short valid options" requirement, these over-strict oracles were
corrected (and re-verified to still discriminate untouched/naive-wrong):
- **Name-pinning** (G10/X07/X16/G17): now name-agnostic — accept any user-chosen
  bookmark/workspace/tag name on the right target.
- **Pointer-type** (K01): accepts a bookmark OR a tag named `v1`.
- **Save-to-file** (G16/G20): intents aligned to actually request saving the output.
- **Description-substring after squash** (H14): oracle made STRUCTURAL — accepts both
  `jj abandon --restore-descendants` AND `jj squash` (which merges descriptions).
Re-scoring with the fixed oracles moved baselines only ~+1–2 pts → confirms the
harness was a minor factor; the bulk of failures were genuine.

## Net
2-tier delivery: a ~12-line **always-on core** (highest-freq/confirmed) + an
**on-demand SKILL.md** (full first-try corrections + git-idiom reference + recovery).
~34/212 scenarios needed anything; 178 were clean and get no line. Every included
line maps to a measured first-try miss above.

## Treatment-arm validation (doc 13) — v2 FINAL
Re-running each model's failures WITH its (v2) skill, after oracle-fairness fixes:
- **Opus: 0 residual** — 28/28 failing scenarios now succeed (64% first-try-clean).
- **Sonnet: 4 residual** — 76/80 succeed (72% clean). (F12, H07, H09, X12.)
- **Haiku: 22 residual** — 113/135 succeed (43% clean); residuals are multi-step
  tasks at its capability ceiling, not wording gaps.
Projected with-skill: Opus ~95% clean / ~100% correct; Sonnet ~89% / ~98%;
Haiku ~64% / ~89%. The pass *caught and fixed* a weak line (revert): `--insert-after @`
left the file in `@`; corrected to `jj revert -r X -d @` then `jj new <revert>`.
Every shipped line has BOTH a failure observation and a treatment flip.


## Caveats
Single model (Opus 4.8), no-help arm, N=1 sweep + N=3 confirmation on the genuine
traps. Directional, not proof. Re-run the harness on a model change. Several apparent
gaps were harness over-strictness — the true jj-knowledge first-try miss rate is
small and concentrated in the INCLUDED table.
