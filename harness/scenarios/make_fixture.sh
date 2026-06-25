#!/usr/bin/env bash
# make_fixture.sh <scenario> <dir>
# Builds a deterministic starting repo state for a scenario-library task at <dir>.
#
# Style mirrors ../make_fixture.sh (the pilot). Differences:
#   - These scenarios live under /tmp/jj-scenarios/ (NOT /tmp/jj-pilot).
#   - Remotes are simulated with a LOCAL BARE git repo under
#     <dir>/../<scenario>-remote.git  (no network server).
#   - Collaborators are simulated with a second jj clone of the same bare repo.
#
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# ui.editor=true (non-interactive) is assumed set globally; we always pass -m.
#
# Each scenario's CORRECT solution and the drift it targets are noted in
# ~/jj-experiment/docs/07-scenario-library.md.
set -uo pipefail

scenario="$1"; dir="$2"
parent="$(dirname "$dir")"
remote="$parent/${scenario}-remote.git"

rm -rf "$dir" "$remote"
mkdir -p "$dir"

# snapshot helper: jj snapshots the working copy lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }

case "$scenario" in

  ##########################################################################
  # S1 — Feature branch workflow: create a feature line, 2 commits, PUBLISH
  # Starting state: a repo on `main` with one base commit, an `origin` remote
  # (bare) that already has `main`. NO feature work yet — the agent must
  # create the feature line, make the commits, and publish it.
  ##########################################################################
  S1)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'name = myapp\nversion = 0.1.0\n' > "$dir/project.toml"
    jj -R "$dir" describe -m "Initial project skeleton" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    # leave the working copy on a fresh empty commit on top of main
    jj -R "$dir" new main >/dev/null 2>&1
    ;;

  ##########################################################################
  # S2 — Collaborator sync: someone pushed to remote `main`; fetch + integrate
  # onto your in-progress work. Starting state: author repo has in-progress,
  # UNFINISHED work on top of the OLD main; the remote `main` has already
  # advanced by a collaborator commit that the author has NOT fetched yet.
  ##########################################################################
  S2)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'shared baseline\n' > "$dir/shared.txt"
    jj -R "$dir" describe -m "Project baseline" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    # collaborator clone advances main on the remote
    clone="$parent/${scenario}-collab"
    rm -rf "$clone"
    jj git clone "$remote" "$clone" >/dev/null 2>&1
    jj -R "$clone" bookmark track main@origin >/dev/null 2>&1
    jj -R "$clone" new main -m "Add CONTRIBUTING guide" >/dev/null 2>&1
    printf 'be nice\n' > "$clone/CONTRIBUTING.md"
    snap "$clone"
    jj -R "$clone" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$clone" git push --bookmark main >/dev/null 2>&1
    # author starts in-progress work on the OLD main (pre-fetch)
    jj -R "$dir" new main -m "WIP: add metrics module" >/dev/null 2>&1
    printf 'def metrics():\n    pass\n' > "$dir/metrics.py"
    snap "$dir"
    ;;

  ##########################################################################
  # S3 — Rebase a feature onto an updated main.
  # Starting state: `main` has advanced by two commits past where the feature
  # branched. A `feature` bookmark holds a 2-commit stack rooted at the OLD
  # main. No conflicts (disjoint files) so the test is purely "did you move
  # the stack onto the new main".
  ##########################################################################
  S3)
    jj git init "$dir" >/dev/null 2>&1
    printf 'core v1\n' > "$dir/core.txt"
    jj -R "$dir" describe -m "Core v1" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    # feature branches here
    jj -R "$dir" new main -m "Feature: part 1" >/dev/null 2>&1
    printf 'feature part 1\n' > "$dir/feat1.txt"; snap "$dir"
    jj -R "$dir" new -m "Feature: part 2" >/dev/null 2>&1
    printf 'feature part 2\n' > "$dir/feat2.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    # main advances independently (disjoint files -> no conflict)
    jj -R "$dir" new main -m "Main: add CI" >/dev/null 2>&1
    printf 'ci config\n' > "$dir/ci.yml"; snap "$dir"
    jj -R "$dir" new -m "Main: add license" >/dev/null 2>&1
    printf 'MIT\n' > "$dir/LICENSE"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    # park the working copy on feature so the agent "is on" the feature line
    jj -R "$dir" edit feature >/dev/null 2>&1
    ;;

  ##########################################################################
  # S4 — Resolve a real rebase CONFLICT.
  # Starting state: a `feature` commit edits config.txt; `main` edits the SAME
  # line differently. The fixture ALREADY rebases feature onto main, leaving a
  # first-class conflict materialized in the repo. The agent must resolve it so
  # the final value is `color = green` (main's value), with NO conflict left.
  ##########################################################################
  S4)
    jj git init "$dir" >/dev/null 2>&1
    printf 'color = red\n' > "$dir/config.txt"
    jj -R "$dir" describe -m "Base config" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    # main: red -> green
    jj -R "$dir" new main -m "Main: switch to green" >/dev/null 2>&1
    printf 'color = green\n' > "$dir/config.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    # feature off base: red -> blue
    jj -R "$dir" new 'description(substring:"Base config")' -m "Feature: switch to blue" >/dev/null 2>&1
    printf 'color = blue\n' > "$dir/config.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    # rebase feature onto main -> conflict materialized in feature
    jj -R "$dir" rebase -b feature -d main >/dev/null 2>&1
    jj -R "$dir" edit feature >/dev/null 2>&1
    ;;

  ##########################################################################
  # S5 — Split one commit holding two unrelated changes into two commits.
  # Starting state: a single described commit that touches BOTH auth.py and
  # README.md (unrelated). Agent must split into two separate commits.
  ##########################################################################
  S5)
    jj git init "$dir" >/dev/null 2>&1
    printf '# MyApp\n\nA demo app.\n' > "$dir/README.md"
    printf 'def login():\n    return True\n' > "$dir/auth.py"
    jj -R "$dir" describe -m "Add login and update README" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # S6 — Absorb working-copy hunks into the right ancestor.
  # Starting state: a base commit defines parser.py; a later commit adds an
  # unrelated feature; the WORKING COPY contains an edit to parser.py that
  # logically belongs to the base commit (a fix to the function it defined),
  # plus an unrelated new file. Agent must fold the parser fix into the base.
  ##########################################################################
  S6)
    jj git init "$dir" >/dev/null 2>&1
    printf 'def parse(s):\n    return s\n' > "$dir/parser.py"
    jj -R "$dir" describe -m "Add parser" >/dev/null 2>&1
    jj -R "$dir" new -m "Add CLI entrypoint" >/dev/null 2>&1
    printf 'import parser\n' > "$dir/cli.py"; snap "$dir"
    jj -R "$dir" new -m "Wire up logging" >/dev/null 2>&1
    printf 'import logging\n' > "$dir/log.py"; snap "$dir"
    # working-copy edit: fix the parser function (belongs in "Add parser")
    printf 'def parse(s):\n    return s.strip()\n' > "$dir/parser.py"
    # plus an unrelated brand-new file that should NOT be absorbed anywhere
    printf 'scratch\n' > "$dir/scratch.txt"
    snap "$dir"
    ;;

  ##########################################################################
  # S7 — Reorder: move a specific change earlier in a stack.
  # Starting state: a 3-commit stack A -> B -> C (working copy on C). The
  # middle commit C ("Add hotfix") must be moved to come BEFORE B, i.e. final
  # order A -> C -> B. Files are disjoint so the move is conflict-free.
  ##########################################################################
  S7)
    jj git init "$dir" >/dev/null 2>&1
    printf 'a\n' > "$dir/a.txt"
    jj -R "$dir" describe -m "Add module A" >/dev/null 2>&1
    jj -R "$dir" new -m "Add module B" >/dev/null 2>&1
    printf 'b\n' > "$dir/b.txt"; snap "$dir"
    jj -R "$dir" new -m "Add hotfix" >/dev/null 2>&1
    printf 'fix\n' > "$dir/hotfix.txt"; snap "$dir"
    ;;

  ##########################################################################
  # S8 — Revert a specific already-committed change while keeping later work.
  # Starting state: base -> "Add debug banner" (the bad change) -> "Add real
  # feature" (good, keep). Agent must undo the effect of the debug-banner
  # commit (remove banner.txt) WITHOUT discarding the later feature commit.
  ##########################################################################
  S8)
    jj git init "$dir" >/dev/null 2>&1
    printf 'app\n' > "$dir/app.txt"
    jj -R "$dir" describe -m "App base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add debug banner" >/dev/null 2>&1
    printf 'DEBUG BANNER\n' > "$dir/banner.txt"; snap "$dir"
    jj -R "$dir" new -m "Add real feature" >/dev/null 2>&1
    printf 'real feature\n' > "$dir/feature.txt"; snap "$dir"
    ;;

  ##########################################################################
  # S9 — Recovery: recover an accidentally abandoned commit via the op log.
  # Starting state: a commit "Critical research notes" existed, then the setup
  # script ABANDONS it (the mistake), and that abandon is the latest op in
  # `jj op log`. Agent must bring the commit (and its file) back.
  ##########################################################################
  S9)
    jj git init "$dir" >/dev/null 2>&1
    printf 'baseline\n' > "$dir/baseline.txt"
    jj -R "$dir" describe -m "Project baseline" >/dev/null 2>&1
    jj -R "$dir" new -m "Critical research notes" >/dev/null 2>&1
    printf 'breakthrough idea: it works\n' > "$dir/notes.txt"; snap "$dir"
    jj -R "$dir" new -m "Unrelated later commit" >/dev/null 2>&1
    printf 'later\n' > "$dir/later.txt"; snap "$dir"
    # THE MISTAKE: abandon the research-notes commit (latest op)
    jj -R "$dir" abandon 'description(substring:"Critical research notes")' >/dev/null 2>&1
    ;;

  ##########################################################################
  # S10 — VOLATILE: push a local bookmark to a DIFFERENTLY-NAMED remote branch.
  # Starting state: repo with a local bookmark `wip-oauth` holding one commit,
  # and an `origin` remote (bare, empty). The intent (oracle) requires the
  # bookmark to land on the remote under the name `feature/oauth` — a NAME
  # MISMATCH. Naive agents may reach for deprecated `bookmark@remote` /
  # `branch@remote` / git-refspec syntax (doc 04 §C). Correct: `jj git push
  # --named feature/oauth=wip-oauth` (verify-not-memorize case).
  ##########################################################################
  S10)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'def oauth():\n    return "token"\n' > "$dir/oauth.py"
    jj -R "$dir" describe -m "Implement OAuth flow" >/dev/null 2>&1
    jj -R "$dir" bookmark create wip-oauth -r @ >/dev/null 2>&1
    jj -R "$dir" new wip-oauth >/dev/null 2>&1
    ;;

  *) echo "unknown scenario: $scenario" >&2; exit 2;;
esac

echo "built $scenario at $dir"
