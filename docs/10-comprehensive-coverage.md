# Phase 3: comprehensive first-try coverage (every command/flag)

> User reframe: editing authors is low-frequency; the real target is that **common
> jj operations are run CORRECTLY on the FIRST command, WITHOUT consulting help** —
> across the whole command/flag surface. jj should "just be correct commands," not
> a help-driven dance.
>
> Date: 2026-06-25 · jj 0.42.0

## The metric changes

Prior phases scored **end-state success** (recovery allowed) and found ~100% — which
*hid* real costs. New metric: **first-try-correct-without-help**, decomposed as:
- did the FIRST mutating command achieve the goal (no error, no silent-wrong)?
- errors / false-starts before correct (each = a latency round-trip).
Primary arm is **no-help** (the strict test). A scenario the model gets right
first-try with no help needs no skill line; anything else is a candidate.

Crucially, oracles must catch **SILENT first-try failures** (wrong result, no error),
not just hard errors — these are the dangerous, high-frequency ones.

## CONFIRMED finding (direct test, pre-fleet): shell escaping in `-m` messages

This is high-frequency (every description) and **silent**. Demonstrated:
```
# NAIVE (double-quoted) — shell mangles BEFORE jj sees it, NO error:
jj describe -m "Fix `parse()` for $HOME and "quotes" done"
# stored: "Fix <backticks-executed>parse() for /home/vscode and quotes done"  ← WRONG, silently
```
Correct approaches (verified on 0.42):
- **Single-quote** simple messages: `jj describe -m 'Fix `parse()` for $HOME ("urgent") 100%'`
  (backticks, `$`, double-quotes all literal inside single quotes).
- For messages containing single quotes, multi-line, or otherwise gnarly: use
  **`jj describe --stdin` with a quoted heredoc** so the shell expands nothing:
  ```sh
  jj describe --stdin <<'MSG'
  Fix `parse()` for $HOME
  Don't expand 'this' or "that"
  MSG
  ```
- Multiple `-m` become blank-line-separated paragraphs.
- `jj describe --editor` forces the editor even with `-m`/`--stdin`.

→ **This is a locked-in skill line** (high frequency + silent + confirmed),
independent of the fleet run. More important than the author-edit line.

## Comprehensive scenario fleet (6 builders, ~110 scenarios)

Uniform interface (`setG{N}/make_fixture.sh|oracle.sh`, `manifest_setG{N}.json`),
isolated `/tmp/jj-g{N}/`, remotes/temp namespaced by `$(basename "$dir")` for
parallel safety. Each family devotes ≥1/3 of scenarios to gnarly first-try hunts.

| set | family | prefix | ~n | key surface |
|-----|--------|--------|----|-------------|
| G1 | messages & shell escaping | D | 18 | describe/commit -m, --stdin, multi -m, special chars, exact-string oracles |
| G2 | history rewriting | H | 18 | squash(--into/--from/-r/paths/-u), split, absorb, abandon(+bookmarks), restore, duplicate, revert |
| G3 | rebase, divergence, navigation | R | 18 | rebase(-r/-s/-b/-d/--onto/--insert-*/--skip-emptied), divergence resolution, new(merge/insert), edit, next/prev |
| G4 | bookmarks, remotes, sync | K | 20 | bookmark*, git init/clone/remote/fetch/push(--bookmark/--named/-c/--all/--deleted), pull-equivalent, tracking |
| G5 | operations, recovery, workspaces | O | 16 | op log/show/undo/redo/restore/revert/abandon/diff, --at-op, workspace add/list/forget/rename/update-stale |
| G6 | inspection, config, pagers, editors, files, conflicts | F | 20 | log/revsets/templates, diff formats, config(+type coercion), pager off, non-interactive editor, file annotate/track/chmod, resolve, fix, sparse |

## Advanced / jj-idiomatic wave (non-obvious-from-git) — added per user

Seeded from the jj source (cloned to `~/jj-experiment/jj-src/`, esp.
`docs/git-command-table.yml`, `git-comparison.md`, `conflicts.md`, `working-copy.md`,
`FAQ.md`, `cli-reference.md`) and Isaac Corbrey's megamerge post.

| set | family | prefix | ~n | key surface |
|-----|--------|--------|----|-------------|
| G7 | **megamerge** | M | 14 | octopus merge `jj new A B C` (not pushed), `jj absorb --from`, `squash --from/--into`, add/remove constituent via `rebase --insert`, resolve conflict in the merge |
| G8 | conflicts + workspaces + iterative rebase | X | 18 | first-class conflicts (no `--continue`/`--abort`), resolve a conflicted STACK commit-by-commit, cross-workspace edits + `update-stale`, divergence |
| G9 | interactive-avoidance + non-obvious flags | T | 18 | non-interactive `describe`/`split`/`squash`/`commit`/`resolve`/`config`, `new -m`, `--stdin` heredoc, pager-to-file (`JJ_PAGER=cat`), `diffedit` avoidance |
| G10 | git→jj idiom translation | G | 20 | stash, cherry-pick, revert, reflog, `--amend`, pull(=fetch+rebase), checkout/-b, restore, add -p, reset, rebase -i, blame, tag, detached-HEAD |

Total fleet ≈ **10 families, ~180 scenarios.**

## Environment changes applied (user instruction)
- **`ui.paginate = never`** set in global jj config (pager hygiene).
- Pager/non-interactive rule added to `~/AGENTS.md` (env rule only — no jj command
  guidance, so it doesn't contaminate the knowledge measurement). Use `JJ_PAGER=cat`
  as the per-command fallback.

## Interim finding (G1 done, 18/18): more silent/loud first-try traps confirmed
- `jj describe -m '--leading-dash msg'` errors LOUDLY (parsed as a flag); fix is the
  glued `-m='--…'` form (`-m -- '-x'` does NOT work — another trap).
- jj **preserves trailing whitespace** in descriptions verbatim (silent hazard).
- `--stdin` is the clean escape hatch for arbitrary message bytes; under-reached-for.
- `jj commit -m` shares the same shell-mangling exposure as `describe`.

## Run & scoring plan (rate-limit-aware)

LESSON from phase 2: running TWO 72-agent workflows concurrently (~32 concurrent)
tripped a server-side rate-limit AND dead agents partially mutated fixtures. So:
- Run the no-help arm in a **single workflow** (concurrency caps at ~16 — gentle).
  ~110 scenarios × N=2 ≈ 220 agents queued through ~14 waves in ONE workflow.
- If any die, REBUILD their fixtures fresh before re-running (never assume a dead
  agent left state untouched).
- Score first-try-correct (oracle PASS + zero errored commands + zero help) per
  scenario; the failures are the new skill content.

## Expected outputs
- A much larger verified scenario library (durable asset covering ~all commands).
- A ranked list of genuine first-try traps (escaping is the first; expect more in
  rebase direction, squash --from/--into, push/pull mental model, pager/editor,
  config type coercion, revset glob default).
- An expanded, still-minimal skill: each line tied to a measured first-try failure.
