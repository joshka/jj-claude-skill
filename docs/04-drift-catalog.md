# Drift catalog (jj 0.29 → 0.42) — changelog-derived

> Phase A deliverable. Objective record of what CHANGED, mined from jj's CHANGELOG.
> Source: https://raw.githubusercontent.com/jj-vcs/jj/main/CHANGELOG.md (fetched 2026-06-25).
> Purpose: (1) seed Tier-2 adversarial tasks objectively, (2) supply volatility/
> version tags for the Justification Ledger, (3) correct Claude's stale knowledge.
>
> **A few changelog-derived entries were later corrected by direct testing** — see
> doc 06 (e.g. `jj rebase -d` is hidden from `--help` but still works; the revset
> `name@remote` still resolves — only the track/untrack *arg* form was deprecated).
>
> **Big realization:** staleness isn't only *post*-cutoff. Several of these landed
> *before* the Jan 2026 cutoff (e.g. colocate-default in 0.34, Oct 2025) yet Claude
> still doesn't reliably know them. So "verify, don't recall" applies broadly.

## A. The git-ism / removed-command traps (highest skill value)

These are commands/flags a naive (git-shaped or pre-0.34) Claude is likely to reach
for that are now REMOVED or RENAMED. Each is a Tier-2 task seed and a candidate
skill line.

| Naive form (what stale Claude types) | Status in 0.42 | Correct form | Removed/changed in | Category |
|---|---|---|---|---|
| `jj init` / `jj init --git` | REMOVED | `jj git init` | 0.34.0 | removed |
| `jj branch ...` | REMOVED | `jj bookmark ...` | **0.36.0** (rename ~0.21, removal 0.36) | removed |
| `jj describe --reset-author` / `--author` | REMOVED | `jj metaedit --update-author` | deprecated 0.34, **removed 0.42** | removed |
| `jj commit --reset-author` / `--author` | REMOVED | `jj metaedit ...` | deprecated 0.34, **removed 0.42** | removed |
| `jj describe --no-edit` / `--edit` | REMOVED / renamed | `--editor` (for edit) | 0.36 (rename), 0.42 (removal) | removed/renamed |
| **`jj op undo`** | REMOVED ✅(confirmed in 0.42: `error: unrecognized subcommand 'undo'`) | `jj undo` / `jj redo` / `jj op revert` | deprecated 0.34, **removed 0.39.0** | removed |
| `jj backout` | REMOVED | `jj revert` | 0.35.0 | removed |
| `jj rebase --skip-empty` | REMOVED | `jj rebase --skip-emptied` | 0.36.0 | renamed |
| `jj rebase -d` / `--destination` | deprecated → removal planned | `jj rebase -o` / `--onto` | deprecated 0.36.0 | deprecated→renamed |
| `jj git push --allow-new` | REMOVED | (no longer needed / config) | 0.42.0 | removed |
| `--config-toml ...` | REMOVED | `--config NAME=VALUE` / `--config-file PATH` | 0.33.0 | removed |
| `jj metaedit --update-committer-timestamp` | REMOVED | `jj metaedit --force-rewrite` | renamed 0.35, removed 0.42 | renamed |
| `jj bisect run --command <cmd>` | deprecated | `jj bisect run -- <cmd>` | 0.35.0 | deprecated |

> NOTE the standout for the user's "fix it well" requirement: **`jj op undo` was
> REMOVED in 0.39.** A Claude doing recovery is very likely to type `jj op undo`
> (it's the natural git-reflog-ish guess). Correct recovery verbs in 0.42:
> `jj undo`, `jj redo`, `jj op revert`, `jj op restore`.

## B. Behavior/default changes (silent — won't error, may do the wrong thing)

These are the DANGEROUS class: no error, but different behavior than stale Claude
expects. Higher cost because they don't self-heal via a hint.

| Area | Change | Version | Why it bites |
|---|---|---|---|
| Colocate | Git repos **colocated by default** (`.git`+`.jj`); opt out with `git.colocate=false` | 0.34.0 | A Claude expecting non-colocated, or passing `--colocate` as if meaningful, has a wrong mental model of the tree. |
| `jj undo` | Now **sequential** — repeated undo walks back progressively | 0.34.0 | Affects recovery reasoning; not a single-shot toggle. |
| `jj abandon` | Now **deletes bookmarks** pointing at abandoned revs (`--retain-bookmarks` for old) | 0.34.0 | Silent bookmark loss. |
| `jj bookmark forget` | Now **untracks** remote bookmarks instead of forgetting | 0.35.0 | Different effect than the name implies. |
| Revset string patterns | Now parsed as **globs by default**; use `substring:` / `exact:` prefixes | 0.37.0 | `description("fix")` etc. match differently → wrong revsets selected silently. |
| Filesets/paths | **Glob matching on by default**; use `cwd:` for literal paths | 0.36.0 | Path args behave differently. |
| `file search --pattern` | Default changed **glob → regex** | 0.41.0 | Silent matching change. |
| `<name>@<remote>` | Now resolves to **remote tags too**, tags prioritized over bookmarks | 0.38.0 | Symbol resolution surprises. |
| `jj git fetch` | Only fetches configured refspec patterns when `--branch` omitted | 0.34.0 | Fewer refs fetched than expected. |
| Min git version | Now **2.41.0+** required | 0.38.0 | Environment precondition. |

## C. ⚠️ VOLATILE — the `bookmark@remote` / `branch@remote` case (handle specially)

The user flagged this explicitly and the changelog confirms the trajectory:

- **0.37.0:** `jj bookmark track`/`untrack` now **require `--remote`**; the
  `<bookmark>@<remote>` shorthand for these was **deprecated**.
- **0.38.0:** `<name>@<remote>` resolution changed (now includes remote tags).
- **User's intel:** the deprecation was considered a **mistake**, and the syntax is
  **slated to return in the next release (0.43, not yet out — latest is 0.42 from
  2026-06-04).**

**Implication:** as of 0.42 the `bookmark@remote` shorthand is in a *deprecated*
state, but a hard skill rule "never use `bookmark@remote`" would be **wrong within
~1 month**. This is the canonical proof that volatile surface needs a **verify-rule**
(check `jj help`, read the hint, version-tag) NOT a hard prohibition.

**Verified in 0.42 (2026-06-25) — and the scope is NARROWER than "all `@remote`":**
- The **revset** `name@remote` syntax is ALIVE: `jj log -r 'main@origin'` →
  `Error: Revision 'main@origin' doesn't exist. Hint: Did you mean 'main', 'main@git'?`
  i.e. it *parsed and tried to resolve* `main@origin`; failed only because no
  `origin` remote exists. Note `main@git` (git-tracking ref, colocated) resolves.
- The 0.37 deprecation was specifically the **`jj bookmark track/untrack
  <name>@<remote>` positional-argument** form (now wants `--remote`), NOT the
  revset symbol. So "branch@remote is deprecated" is **too broad** — another reason
  a blunt rule misleads. (Track/untrack arg form still needs verification with a
  real remote configured — deferred to the remote-workflow task.)

## D. Config-key churn (relevant if we touch config in tasks)

| Old key | New key | Version |
|---|---|---|
| `git.auto-local-branch` | `git.auto-local-bookmark` (then both removed 0.42 → `remotes.<name>.auto-track-bookmarks`) | 0.33 → 0.42 |
| `git.auto-local-bookmark`, `git.push-new-bookmarks` | `remotes.<name>.auto-track-bookmarks` | deprecated 0.36, removed 0.42 |
| `core.fsmonitor` | `fsmonitor.backend` | 0.32 (removed 0.39) |
| `core.watchman` | `fsmonitor.watchman` | 0.32 |
| `ui.diff.format` / `ui.diff.tool` | `ui.diff-formatter` | deprecated 0.30, removed 0.37 |
| `git.push-bookmark-prefix` | `templates.git_push_bookmark` | deprecated 0.31, removed 0.37 |
| `ui.default-description` | `template-aliases.default_commit_description` | deprecated 0.29, removed 0.35/0.37 |
| macOS `~/Library/Application Support/jj` | `$XDG_CONFIG_HOME/jj` | deprecated 0.29, removed 0.36 |

## E. New commands/features worth knowing (post-cutoff surface)

- `jj op revert` (replaces `jj op undo`), `jj util snapshot` (replaces `jj debug snapshot`, removal 0.45).
- `jj revert` (replaces `jj backout`).
- `jj metaedit --force-rewrite`, `--update-author`.
- `diff_lines()` revset (was `diff_contains()`), 0.31/0.38.
- Bookmark rename `--overwrite-existing` (0.39).

## How this feeds the experiment

- **Tier-2 adversarial tasks** come straight from §A (removed/renamed → tempt the
  old form) and §B (silent behavior changes → check the agent notices).
- **§C is the flagship volatility case** → forces the verify-rule design.
- **Volatility tags** for the Justification Ledger: §A = mostly stable (removed for
  good); §B = stable behavior; §C = VOLATILE; §D = config (lower frequency).
- **Recovery (Tier-3)** must check the agent avoids removed `jj op undo` and uses
  `jj undo`/`redo`/`op revert`/`op restore`.
