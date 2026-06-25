# Binary verification: jj 0.42.0 vs Claude's stale knowledge

> Verifying assumptions from `00-baseline-knowledge.md` against the actually
> installed binary. **Installed: jj 0.42.0 (current latest), git 2.54.0.**
> The sandbox is fully current, so this is Claude-knowledge vs bleeding-edge.
>
> Date: 2026-06-25

## Confirmed-stale things Claude would have gotten WRONG out of the box

These are the highest-value items for the eventual skill — places where Claude's
default behavior is now an error or deprecated.

### 1. `jj branch` is GONE — use `jj bookmark` (alias `b`)
```
$ jj branch --help
error: unrecognized subcommand 'branch'
```
Not deprecated — fully removed. My older training leans heavily on `jj branch`.
Subcommands now under `jj bookmark`: `create`(c), `delete`(d), `forget`(f),
`list`(l), `move`(m), `rename`(r), `set`(s), `track`(t), `untrack`, `advance`(a).

### 2. `jj init` is GONE — use `jj git init`
```
$ jj init
error: unrecognized subcommand 'init'
Hint: You probably want `jj git init`. See also `jj help git`.
Hint: You can configure `aliases.init = ["git", "init"]` if you want `jj init` to work...
```
Good news: the error message is *excellent* — it self-corrects. So a Claude that
reaches for `jj init` will be told exactly what to do. (Worth noting for the skill:
jj's error hints are high-quality and worth trusting/reading.)

### 3. Colocated git repo is now the DEFAULT (behavior change)
```
$ jj git init --help
--colocate ... **This is the default**, and this option has no effect, unless the
[git.colocate config] is set to `false`.
```
My prior model: colocate was opt-in (`--colocate` flag did something). Now: a plain
`jj git init` produces a colocated repo (a real `.git` dir alongside `.jj`, usable
by regular git tools) **unless** `git.colocate=false`. This materially changes the
"new repo" workflow and what the working tree looks like.

## Confirmed-correct core model (Claude's high-confidence beliefs hold)

- Working-copy-is-a-commit: intact.
- Core verbs all present: `new`, `describe`(desc), `squash`, `split`, `rebase`,
  `log`, `operation`(op), `status`(st), `commit`(ci), `abandon`, `restore`, `show`.
- Git backend is the default backend.

## Default command aliases shipped in 0.42 (worth memorizing)

From top-level help `[default alias: ...]`:

| Full | Alias |
|------|-------|
| bookmark | `b` |
| commit | `ci` |
| describe | `desc` |
| operation | `op` |
| status | `st` |

(These are *default aliases* built into jj, not user config.)

## New / unfamiliar top-level commands (post-cutoff surface area — VERIFY each)

Commands present in 0.42 that are new-to-Claude or that I should not assume I know.
Many may be genuinely post-cutoff; some I'm just unsure about. To investigate:

- `absorb` — move changes from a revision into the stack of mutable revisions
  (analogous to `git absorb`)
- `arrange` — interactively arrange the commit graph
- `bisect` — find a bad revision by bisection
- `gerrit` — Gerrit Code Review integration
- `metaedit` — modify a revision's metadata without changing content
- `sign` / `unsign` — cryptographic signing of revisions
- `simplify-parents` — simplify parent edges
- `fix` — run formatters / apply fixes across revisions
- `revert` — apply the reverse of a revision (distinct from `restore`/`undo`)
- `evolog` (alias `evolution-log`) — how a change evolved over time
- `interdiff` — differences between the diffs of two revisions
- `duplicate`, `parallelize`, `next`/`prev`, `sparse`, `workspace`, `tag`,
  `redo` — present; confidence varies on which are new.

> Method note: don't assume behavior of any command above. `jj help <cmd>` is
> cheap and authoritative. The error hints are also high quality.

## Pointers the binary itself gives (authoritative, version-matched)

- Tutorial: `jj help -k tutorial` → https://docs.jj-vcs.dev/latest/tutorial/
- Bookmarks concept: `jj help -k bookmarks` → https://docs.jj-vcs.dev/latest/bookmarks
- Docs domain is now **docs.jj-vcs.dev** (the project moved org to `jj-vcs/jj`;
  older `martinvonz/jj` references in Claude's memory are stale).

## Still to verify

- Revsets / filesets syntax (assumption #4)
- Actual end-to-end workflow: init → edit → describe → push, to see what real
  output/UX looks like and where Claude trips.
- `jj help -k` keyword topics list (what conceptual docs ship in-binary).
