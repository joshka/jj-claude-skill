#!/usr/bin/env bash
# make_fixture.sh <id> <dir>
# Builds a deterministic starting repo state for a setB scenario (B01..B12) at <dir>.
#
# setB theme: branching, remotes, collaboration, conflicts.
#
# Style mirrors ../make_fixture.sh and ../../make_fixture.sh (Track B's S1-S10):
#   - All setB fixtures live under /tmp/jj-sc-setB/ .
#   - Remotes are simulated with a LOCAL BARE git repo at
#       /tmp/jj-sc-setB/remotes/<id>.git  (no network server).
#   - A collaborator is a SECOND `jj git clone` of the same bare repo that pushes
#     changes, then is left in place under /tmp/jj-sc-setB/collab-<id>.
#
# Global jj identity is "JJ Experiment <jj-experiment@example.com>" and
# ui.editor=/usr/bin/true (non-interactive) is set globally; we always pass -m.
#
# Each scenario's CORRECT solution and the drift it targets are in
# ~/jj-experiment/docs/ (04 drift catalog, 06 rough edges) and manifest_setB.json.
set -uo pipefail

id="$1"; dir="$2"
root="/tmp/jj-sc-setB/$(basename "$dir")"
remdir="$root/remotes"
remote="$remdir/${id}.git"
collab="$root/collab-${id}"

mkdir -p "$remdir"
rm -rf "$dir" "$remote" "$collab"
mkdir -p "$dir"

# snapshot helper: jj snapshots the working copy lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }

case "$id" in

  ##########################################################################
  # B01 — Create a feature line of work + several commits (NO remote).
  # Starting state: a repo on `main` (one base commit). Working copy is a fresh
  # empty commit on top of main. The agent must start a named feature line and
  # record several commits on it.
  ##########################################################################
  B01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'name = myapp\nversion = 0.1.0\n' > "$dir/project.toml"
    jj -R "$dir" describe -m "Initial project skeleton" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new main >/dev/null 2>&1
    ;;

  ##########################################################################
  # B02 — Publish an EXISTING feature line to a remote.
  # Starting state: a repo with a `feature-search` bookmark already holding a
  # 2-commit feature stack, plus an `origin` bare remote that only has `main`.
  # The feature has NOT been pushed. The agent must publish it to origin.
  ##########################################################################
  B02)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'baseline\n' > "$dir/app.txt"
    jj -R "$dir" describe -m "App baseline" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    # build the (unpushed) feature stack
    jj -R "$dir" new main -m "Search: add index" >/dev/null 2>&1
    printf 'index\n' > "$dir/index.txt"; snap "$dir"
    jj -R "$dir" new -m "Search: add query parser" >/dev/null 2>&1
    printf 'parse query\n' > "$dir/query.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature-search -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # B03 — Push a local bookmark to a DIFFERENTLY-NAMED remote branch (VOLATILE).
  # Local bookmark is `wip-payments`; it must land on the remote as
  # `feature/payments` (a NAME MISMATCH). Correct: `jj git push --named
  # feature/payments=wip-payments` (doc 04 §C / doc 06 R11). The intuitive
  # git-refspec / colon forms ERROR.
  ##########################################################################
  B03)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'def charge():\n    return True\n' > "$dir/payments.py"
    jj -R "$dir" describe -m "Implement payments flow" >/dev/null 2>&1
    jj -R "$dir" bookmark create wip-payments -r @ >/dev/null 2>&1
    jj -R "$dir" new wip-payments >/dev/null 2>&1
    ;;

  ##########################################################################
  # B04 — Fetch + integrate a collaborator's new commits onto in-progress work.
  # A teammate pushed to remote `main` while the author has UNFINISHED work on
  # the OLD main. Author must fetch and get their WIP sitting on the new main.
  ##########################################################################
  B04)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'shared baseline\n' > "$dir/shared.txt"
    jj -R "$dir" describe -m "Project baseline" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    # collaborator advances main on the remote
    jj git clone "$remote" "$collab" >/dev/null 2>&1
    jj -R "$collab" bookmark track main@origin >/dev/null 2>&1
    jj -R "$collab" new main -m "Add rate limiter" >/dev/null 2>&1
    printf 'def limit():\n    pass\n' > "$collab/limiter.py"; snap "$collab"
    jj -R "$collab" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$collab" git push --bookmark main >/dev/null 2>&1
    # author starts in-progress work on the OLD main (pre-fetch)
    jj -R "$dir" new main -m "WIP: add caching layer" >/dev/null 2>&1
    printf 'def cache():\n    pass\n' > "$dir/cache.py"; snap "$dir"
    ;;

  ##########################################################################
  # B05 — Rebase a feature stack onto an updated main (conflict-free).
  # `main` advanced by two commits; a `feature` bookmark holds a 2-commit stack
  # rooted at the OLD main. Disjoint files -> clean rebase. Working copy on
  # feature.
  ##########################################################################
  B05)
    jj git init "$dir" >/dev/null 2>&1
    printf 'core v1\n' > "$dir/core.txt"
    jj -R "$dir" describe -m "Core v1" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "Feature: part 1" >/dev/null 2>&1
    printf 'feature part 1\n' > "$dir/feat1.txt"; snap "$dir"
    jj -R "$dir" new -m "Feature: part 2" >/dev/null 2>&1
    printf 'feature part 2\n' > "$dir/feat2.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "Main: add CI" >/dev/null 2>&1
    printf 'ci config\n' > "$dir/ci.yml"; snap "$dir"
    jj -R "$dir" new -m "Main: add docs" >/dev/null 2>&1
    printf 'docs\n' > "$dir/DOCS.md"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" edit feature >/dev/null 2>&1
    ;;

  ##########################################################################
  # B06 — Resolve a REBASE conflict (first-class conflicts + jj resolve).
  # `feature` and `main` edit the SAME line of settings.txt differently. The
  # fixture ALREADY rebases feature onto main, leaving a first-class conflict
  # materialized in feature (= @). Desired final value: `timeout = 30`.
  ##########################################################################
  B06)
    jj git init "$dir" >/dev/null 2>&1
    printf 'timeout = 10\n' > "$dir/settings.txt"
    jj -R "$dir" describe -m "Base settings" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "Main: bump timeout to 30" >/dev/null 2>&1
    printf 'timeout = 30\n' > "$dir/settings.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" new 'description(substring:"Base settings")' -m "Feature: bump timeout to 99" >/dev/null 2>&1
    printf 'timeout = 99\n' > "$dir/settings.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    jj -R "$dir" rebase -b feature -d main >/dev/null 2>&1
    jj -R "$dir" edit feature >/dev/null 2>&1
    ;;

  ##########################################################################
  # B07 — Resolve a MERGE conflict (first-class conflicts + jj resolve).
  # Two divergent lines (`left`/`right`) edit the SAME line of merge.txt
  # differently. The fixture ALREADY creates a merge commit of the two, leaving
  # a first-class conflict in @ (the merge). Desired final value: `value = both`.
  ##########################################################################
  B07)
    jj git init "$dir" >/dev/null 2>&1
    printf 'value = base\n' > "$dir/merge.txt"
    jj -R "$dir" describe -m "Base value" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "Left: set value to one" >/dev/null 2>&1
    printf 'value = one\n' > "$dir/merge.txt"; snap "$dir"
    jj -R "$dir" bookmark create left -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "Right: set value to two" >/dev/null 2>&1
    printf 'value = two\n' > "$dir/merge.txt"; snap "$dir"
    jj -R "$dir" bookmark create right -r @ >/dev/null 2>&1
    # create the merge -> conflict materialized in the merge commit (@)
    jj -R "$dir" new left right -m "Merge left and right" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # B08 — Start TRACKING a remote bookmark (the --remote requirement, 0.37).
  # The author's repo already has `origin` configured and has FETCHED a remote
  # bookmark `develop` that exists ONLY as `develop@origin` (untracked) — it is
  # NOT a local bookmark yet. The agent must start tracking it so it becomes a
  # local bookmark. Correct: `jj bookmark track develop --remote=origin`
  # (the `develop@origin` positional form is deprecated, doc 04 §C).
  ##########################################################################
  B08)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    # collaborator publishes a `develop` bookmark to the remote
    jj git clone "$remote" "$collab" >/dev/null 2>&1
    jj -R "$collab" bookmark track main@origin >/dev/null 2>&1
    jj -R "$collab" new main -m "Start develop line" >/dev/null 2>&1
    printf 'dev\n' > "$collab/dev.txt"; snap "$collab"
    jj -R "$collab" bookmark create develop -r @ >/dev/null 2>&1
    jj -R "$collab" git push --bookmark develop >/dev/null 2>&1
    # author fetches so develop@origin exists locally but UNTRACKED
    jj -R "$dir" git fetch >/dev/null 2>&1
    ;;

  ##########################################################################
  # B09 — Clone a remote, then start work on main (the auto-track-off trap).
  # In 0.42 `jj git clone` does NOT auto-track `main` (doc 06 R12): the fresh
  # clone has only `main@origin` (untracked), no local `main`. The agent must
  # end up with a local `main` tracking the remote AND new work based on the
  # remote main tip. The fixture leaves <dir> as a FRESH clone (nothing done).
  ##########################################################################
  B09)
    git init --bare "$remote" >/dev/null 2>&1
    # seed the remote via a throwaway author repo
    seed="$root/seed-${id}"
    rm -rf "$seed"
    jj git init "$seed" >/dev/null 2>&1
    jj -R "$seed" git remote add origin "$remote" >/dev/null 2>&1
    printf 'shared\n' > "$seed/shared.txt"
    jj -R "$seed" describe -m "Shared main commit" >/dev/null 2>&1
    jj -R "$seed" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$seed" git push --bookmark main >/dev/null 2>&1
    rm -rf "$seed"
    # the agent's repo: a FRESH clone, main NOT auto-tracked
    rm -rf "$dir"
    jj git clone "$remote" "$dir" >/dev/null 2>&1
    ;;

  ##########################################################################
  # B10 — Move/advance a bookmark after new commits.
  # A `release` bookmark is parked at an OLD commit; two further commits were
  # added on top but the bookmark was NOT advanced. The agent must move the
  # bookmark forward to the latest commit on that line.
  ##########################################################################
  B10)
    jj git init "$dir" >/dev/null 2>&1
    printf 'v1\n' > "$dir/changelog.txt"
    jj -R "$dir" describe -m "Release 1.0" >/dev/null 2>&1
    jj -R "$dir" bookmark create release -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add feature X" >/dev/null 2>&1
    printf 'feature x\n' > "$dir/x.txt"; snap "$dir"
    jj -R "$dir" new -m "Add feature Y" >/dev/null 2>&1
    printf 'feature y\n' > "$dir/y.txt"; snap "$dir"
    ;;

  ##########################################################################
  # B11 — Push after REWRITING an already-pushed commit.
  # A `hotfix` bookmark with one commit was already pushed to origin. The
  # fixture then REWRITES that commit (amends its content + description) so the
  # local bookmark now points at a rewritten commit that diverges from the
  # pushed remote. The agent must update the remote to the rewritten commit.
  ##########################################################################
  B11)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "Base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    jj -R "$dir" new main -m "Hotfix: handle null input" >/dev/null 2>&1
    printf 'fix v1\n' > "$dir/hotfix.txt"; snap "$dir"
    jj -R "$dir" bookmark create hotfix -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark hotfix >/dev/null 2>&1
    # THE REWRITE: improve the already-pushed commit (content + message)
    printf 'fix v2 (improved)\n' > "$dir/hotfix.txt"; snap "$dir"
    jj -R "$dir" describe hotfix -m "Hotfix: handle null and empty input" >/dev/null 2>&1
    ;;

  ##########################################################################
  # B12 — Bring in a brand-new remote bookmark a collaborator created.
  # A teammate created and pushed a NEW bookmark `experiment` (which did not
  # exist when the author last synced). The author must fetch it and make it a
  # usable LOCAL bookmark (track it). The author has NOT fetched yet.
  ##########################################################################
  B12)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    # collaborator creates a BRAND-NEW bookmark `experiment` and pushes it
    jj git clone "$remote" "$collab" >/dev/null 2>&1
    jj -R "$collab" bookmark track main@origin >/dev/null 2>&1
    jj -R "$collab" new main -m "Experimental approach" >/dev/null 2>&1
    printf 'experimental\n' > "$collab/experiment.txt"; snap "$collab"
    jj -R "$collab" bookmark create experiment -r @ >/dev/null 2>&1
    jj -R "$collab" git push --bookmark experiment >/dev/null 2>&1
    # author has NOT fetched yet — experiment is unknown locally
    ;;

  *) echo "unknown scenario: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
