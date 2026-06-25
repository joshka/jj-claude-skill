# End-to-end workflow walkthrough (jj 0.42.0) + trip-points

> A real init→edit→describe→bookmark→stack→undo run in a scratch repo, recording
> where a Claude operating from stale/git-shaped defaults goes wrong, and what the
> binary's UX does about it. These are the concrete inputs for the skill.
>
> Date: 2026-06-25 · Repo: ~/jj-experiment/scratch

## The happy-path flow that works

```bash
jj git init                        # creates BOTH .jj/ and .git/ (colocate = default)
# ...edit files... (NO staging step — working copy auto-snapshots on every command)
jj describe -m "Add README"        # set description of the working-copy commit (@)
jj bookmark create main -r @       # bookmarks are NOT auto-created; make one explicitly
jj new -m "Second change"          # start a new change stacked on top of @
jj log                             # graph view
jj op log                          # operation log (the undo substrate)
jj undo                            # undo the last *operation*
```

## Mental-model facts confirmed by observation

- **No staging / no `git add`.** Editing a file and running *any* jj command
  snapshots it into `@` (the working-copy commit). `jj op log` literally shows
  `snapshot working copy` ops triggered by things like `jj status`.
- **`@` = working-copy commit; `@-` = its parent.** The root commit is the
  all-zeros `zzzzzzzz ... 00000000 root()`.
- **Change IDs vs commit IDs are distinct and both shown.** e.g. change
  `svwlxsxw` (stable across rewrites) vs commit hash `d560b44a` (changes when the
  commit is rewritten). jj prefers change IDs for addressing.
- **Bookmarks are not branches and are not auto-advanced/auto-created.** A fresh
  repo has *no* `main`. You create one with `jj bookmark create <name> -r @`.
  (This differs from git's always-on `main`/`HEAD`.)

## TRIP-POINTS (where Claude-on-git-habits fails) — skill-worthy

### T1. `--reset-author` does not exist → use `jj metaedit --update-author`
Setting `user.name`/`user.email` only affects **future** commits. The binary warns:
```
Warning: This setting will only impact future commits.
To change the working copy author, use "jj metaedit --update-author"
```
Claude reached for the git-ism `jj describe --reset-author` → `error: unexpected
argument '--reset-author'`. Correct: `jj metaedit --update-author`.

### T2. Identity must be set before pushing; empty identity is allowed locally
A fresh environment has no `user.name`/`user.email`. jj lets you commit anyway with
the "empty identity" but warns at `describe` time that such commits **can't be
pushed to remotes**, with copy-paste fix:
```
jj config set --user user.name "Some One"
jj config set --user user.email "someone@example.com"
```
`--user` writes to `~/.config/jj/config.toml`. (Contrast `--repo` for per-repo.)

### T3. `jj undo` undoes the last *operation*, which is often a working-copy snapshot
THE subtle one. Because every command auto-snapshots, the most recent operation in
`jj op log` is frequently `snapshot working copy`, not the structural command you
were thinking of. Observed: after `jj new` + a file append + `jj log`, running
`jj undo` undid the **snapshot** (reverting the file edit), NOT the `jj new`:
```
Undid operation: ... snapshot working copy
Restored to operation: ... new empty commit
```
Implication for Claude: don't assume `jj undo` reverses the last *verb you typed*.
Check `jj op log` first and, if needed, target a specific op:
`jj op restore <op-id>` / `jj undo <op-id>`. (op-targeting syntax: TO VERIFY.)

## UX qualities worth trusting (meta-lesson for the skill)

jj 0.42's **error messages and hints are exceptionally good and version-accurate**:
- Removed commands point to the replacement (`jj init` → hint `jj git init`).
- Wrong flags suggest the near-match.
- State-dependent advice appears exactly when relevant (identity-before-push).

**Skill guidance candidate:** when unsure, run the command and *read the hint*,
or `jj help <cmd>` / `jj help -k <topic>` — these are authoritative for the
installed version, unlike Claude's ~14-month-stale memory. In-binary topics:
`bookmarks, config, filesets, glossary, revsets, templates, tutorial`.

## Still to do

- Verify op-targeting syntax for `jj undo`/`jj op restore`.
- The git-remote half: `jj git remote add` / `jj git fetch` / `jj git push`,
  bookmark tracking, and how pushing an anonymous/empty-identity change is blocked.
- Conflicts: jj's first-class conflict markers and `jj resolve`.
- Revsets in practice (e.g. `jj log -r`).
- Compare colocated vs non-colocated (`git.colocate=false`) behavior.
