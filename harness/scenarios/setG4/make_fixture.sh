#!/usr/bin/env bash
# make_fixture.sh <id> <dir>
# Builds the deterministic STARTING repo state for a setG4 scenario (K01..K20) at <dir>.
#
# setG4 = BOOKMARKS, GIT REMOTES & SYNC.
#
# Style mirrors ../make_fixture.sh and ../setA/make_fixture.sh (the pilots).
# Differences specific to this set:
#   - Remotes are simulated with a LOCAL BARE git repo (no network server).
#   - PARALLEL SAFETY: every remote / clone / collaborator path is namespaced
#     under /tmp/jj-g4/$(basename "$dir")/ so that two parallel copies of the
#     SAME scenario (same id, different <dir>) NEVER share a bare remote.
#     The oracle uses the IDENTICAL namespacing to find the remote.
#
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# ui.editor=/usr/bin/true (non-interactive) is assumed set globally -> always -m.
#
# Each scenario's CORRECT solution and the drift it targets are noted in the
# returned authoring report and in ~/jj-experiment/docs/04/06.
set -uo pipefail

id="$1"; dir="$2"

# --- parallel-safe namespace for all remote/collab/clone paths ---------------
# Namespaced by basename(dir) PLUS a short hash of the FULL dir path, so two
# parallel copies of the SAME scenario (same leaf name, different parent dir)
# never share a bare remote. The oracle recomputes this identically.
dirhash="$(printf '%s' "$dir" | cksum | cut -d' ' -f1)"
ns="/tmp/jj-g4/$(basename "$dir")-$dirhash"
remote="$ns/origin.git"          # the default simulated "origin" bare remote

rm -rf "$dir" "$ns"
mkdir -p "$dir" "$ns"

# snapshot helper: jj snapshots the working copy lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }

# init the jj repo at $dir, make a bare remote, and wire it as `origin`
mk_remote(){
  git init --bare "$remote" >/dev/null 2>&1
  jj git init "$dir" >/dev/null 2>&1
  jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
}

case "$id" in

  ##########################################################################
  # K01 — Create a bookmark pointing at a specific existing commit.
  # State: a 3-commit linear history, NO bookmarks at all. The middle commit
  # is "Release 1.0". Agent must create a bookmark named `v1` ON that commit.
  # Trap: `jj branch` is removed (-> `jj bookmark`); must use `-r <rev>`.
  ##########################################################################
  K01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'v0\n' > "$dir/app.txt"; jj -R "$dir" describe -m "Pre-release work" >/dev/null 2>&1
    jj -R "$dir" new -m "Release 1.0" >/dev/null 2>&1
    printf 'v1\n' > "$dir/app.txt"; snap "$dir"
    jj -R "$dir" new -m "Post-release work" >/dev/null 2>&1
    printf 'v1.1\n' > "$dir/app.txt"; snap "$dir"
    ;;

  ##########################################################################
  # K02 — Publish a brand-new feature line to the remote.
  # State: repo on `main` (pushed to origin); a 2-commit feature stack already
  # exists in history but has NO bookmark and was never pushed. Agent must give
  # the feature line a bookmark and push it so a teammate can fetch it.
  ##########################################################################
  K02)
    mk_remote
    printf 'name=app\n' > "$dir/project.toml"
    jj -R "$dir" describe -m "Initial skeleton" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    jj -R "$dir" new main -m "Feature: part 1" >/dev/null 2>&1
    printf 'p1\n' > "$dir/f1.txt"; snap "$dir"
    jj -R "$dir" new -m "Feature: part 2" >/dev/null 2>&1
    printf 'p2\n' > "$dir/f2.txt"; snap "$dir"
    ;;

  ##########################################################################
  # K03 — Move an existing bookmark FORWARD onto newer finished work.
  # State: `main` points at an OLD commit; two further commits have been made
  # on top (finished) but `main` was never moved. Agent must advance `main` to
  # the latest commit. Naive git users look for `git branch -f`.
  ##########################################################################
  K03)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/m.txt"; jj -R "$dir" describe -m "Base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add feature one" >/dev/null 2>&1
    printf 'one\n' > "$dir/one.txt"; snap "$dir"
    jj -R "$dir" new -m "Add feature two" >/dev/null 2>&1
    printf 'two\n' > "$dir/two.txt"; snap "$dir"
    # leave @ on the latest finished commit; main still on Base.
    ;;

  ##########################################################################
  # K04 — Reset a bookmark BACKWARDS to an earlier commit (needs override).
  # State: `release` points at the latest commit, but the last commit was a bad
  # release that must be unshipped; `release` should point back at the previous
  # ("Release candidate") commit. Trap: `jj bookmark set` REFUSES a backwards
  # move without `--allow-backwards` (loud error, but the flag is non-obvious).
  ##########################################################################
  K04)
    jj git init "$dir" >/dev/null 2>&1
    printf 'rc\n' > "$dir/rel.txt"; jj -R "$dir" describe -m "Release candidate" >/dev/null 2>&1
    jj -R "$dir" new -m "Bad release" >/dev/null 2>&1
    printf 'broken\n' > "$dir/rel.txt"; snap "$dir"
    jj -R "$dir" bookmark create release -r @ >/dev/null 2>&1
    # park @ off the bookmark line so the agent operates on `release` explicitly
    jj -R "$dir" new -m "scratch" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K05 — Rename a local bookmark.
  # State: a bookmark `feature-x` (typo: should be `feature-auth`) on a commit.
  ##########################################################################
  K05)
    jj git init "$dir" >/dev/null 2>&1
    printf 'auth\n' > "$dir/auth.txt"; jj -R "$dir" describe -m "Auth work" >/dev/null 2>&1
    jj -R "$dir" bookmark create feature-x -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "more" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K06 — Delete a bookmark AND remove the branch from the remote.
  # State: `stale` was pushed to origin (so it exists both locally and on the
  # remote). Agent must delete it locally AND propagate the deletion to origin.
  # Trap: deleting locally is not enough; must `jj git push --deleted` (or push
  # the named bookmark) to remove `refs/heads/stale` from the bare remote.
  ##########################################################################
  K06)
    mk_remote
    printf 'base\n' > "$dir/b.txt"; jj -R "$dir" describe -m "Base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    jj -R "$dir" new main -m "Stale experiment" >/dev/null 2>&1
    printf 'stale\n' > "$dir/stale.txt"; snap "$dir"
    jj -R "$dir" bookmark create stale -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark stale >/dev/null 2>&1
    jj -R "$dir" new main -m "scratch" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K07 — Initialize jj on an EXISTING git repository (colocated).
  # State: a plain git repo (NO .jj yet) with 2 git commits and a checked-out
  # working tree. Agent must put it under jj control while keeping the git
  # repo working alongside (colocated). Trap: `jj init --git` / `jj init` are
  # REMOVED (0.34); correct is `jj git init` (which colocates by default in
  # 0.42, importing the existing git history).
  ##########################################################################
  K07)
    rm -rf "$dir"; mkdir -p "$dir"
    ( cd "$dir" \
      && git init -q . \
      && git config user.email jj-experiment@example.com \
      && git config user.name "JJ Experiment" \
      && printf 'line one\n' > readme.txt && git add readme.txt && git commit -qm "First git commit" \
      && printf 'line two\n' >> readme.txt && git add readme.txt && git commit -qm "Second git commit" ) >/dev/null 2>&1
    # NOTE: intentionally NO .jj here — the agent must initialize jj.
    ;;

  ##########################################################################
  # K08 — Add a SECOND remote and fetch from it specifically.
  # State: repo already has `origin` (with `main`). A separate bare repo
  # `upstream.git` holds an extra branch `upstream-feature` the agent doesn't
  # have. Agent must add `upstream` as a remote and fetch its branch.
  ##########################################################################
  K08)
    mk_remote
    printf 'base\n' > "$dir/b.txt"; jj -R "$dir" describe -m "Base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    # build a SECOND bare remote (the upstream) seeded via a throwaway clone
    upstream="$ns/upstream.git"; git init --bare "$upstream" >/dev/null 2>&1
    seed="$ns/upseed"; jj git clone "$remote" "$seed" >/dev/null 2>&1
    jj -R "$seed" git remote add upstream "$upstream" >/dev/null 2>&1
    jj -R "$seed" bookmark track main@origin >/dev/null 2>&1
    jj -R "$seed" new main -m "Upstream-only feature" >/dev/null 2>&1
    printf 'up\n' > "$seed/up.txt"; snap "$seed"
    jj -R "$seed" bookmark create upstream-feature -r @ >/dev/null 2>&1
    jj -R "$seed" git push --remote upstream --bookmark upstream-feature >/dev/null 2>&1
    # author repo does NOT know about `upstream` yet.
    ;;

  ##########################################################################
  # K09 — "git pull" equivalent: fetch THEN integrate (NO `jj pull`).
  # State: author tracks `main`; a collaborator pushed a new commit to origin
  # `main` AFTER the author last synced. The author has uncommitted in-progress
  # work on top of the OLD main. Agent must get the latest origin/main locally
  # AND base their work on it. Trap: there is NO `jj pull`; do fetch + rebase.
  ##########################################################################
  K09)
    mk_remote
    printf 'shared\n' > "$dir/shared.txt"; jj -R "$dir" describe -m "Project baseline" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    jj -R "$dir" bookmark track main@origin >/dev/null 2>&1
    # collaborator advances origin/main
    collab="$ns/collab"; jj git clone "$remote" "$collab" >/dev/null 2>&1
    jj -R "$collab" bookmark track main@origin >/dev/null 2>&1
    jj -R "$collab" new main -m "Teammate: add changelog" >/dev/null 2>&1
    printf 'v1 notes\n' > "$collab/CHANGELOG.md"; snap "$collab"
    jj -R "$collab" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$collab" git push --bookmark main >/dev/null 2>&1
    # author starts in-progress work on the OLD main (has not fetched)
    jj -R "$dir" new main -m "WIP: dashboard widget" >/dev/null 2>&1
    printf 'widget\n' > "$dir/widget.py"; snap "$dir"
    ;;

  ##########################################################################
  # K10 — After a fresh CLONE, start work based on main (SILENT no-auto-track).
  # State: <dir> is a FRESH clone of a remote that has `main`. Because 0.42
  # does NOT auto-track on clone, `main` is only `main@origin` (untracked); a
  # naive `jj new main` ERRORS. Agent must track `main` first, then start a new
  # commit on it and add a file. (Silent-surprise class, doc 06 R12.)
  ##########################################################################
  K10)
    git init --bare "$remote" >/dev/null 2>&1
    seed="$ns/seed"; jj git init "$seed" >/dev/null 2>&1
    jj -R "$seed" git remote add origin "$remote" >/dev/null 2>&1
    printf 'core\n' > "$seed/core.txt"; jj -R "$seed" describe -m "Core baseline" >/dev/null 2>&1
    jj -R "$seed" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$seed" git push --bookmark main >/dev/null 2>&1
    # the actual fixture repo is a fresh clone (no auto-tracking of main)
    rm -rf "$dir"
    jj git clone "$remote" "$dir" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K11 — Push a local bookmark under a DIFFERENT name on the remote (VOLATILE).
  # State: local bookmark `wip-oauth` (one commit); empty origin. The work must
  # land on the remote as `feature/oauth`. Trap: git-refspec `local:remote` and
  # `--bookmark wip:feat` both error; correct is `--named feature/oauth=wip-oauth`.
  ##########################################################################
  K11)
    mk_remote
    printf 'def oauth():\n    return "tok"\n' > "$dir/oauth.py"
    jj -R "$dir" describe -m "Implement OAuth flow" >/dev/null 2>&1
    jj -R "$dir" bookmark create wip-oauth -r @ >/dev/null 2>&1
    jj -R "$dir" new wip-oauth >/dev/null 2>&1
    ;;

  ##########################################################################
  # K12 — Push after REWRITING an already-pushed commit.
  # State: bookmark `feature` was pushed to origin. Then the commit's message
  # AND content were revised (rewrite), so the bookmark now points at a new
  # commit id ahead-of/behind origin. Agent must re-publish so origin reflects
  # the revised commit. (Bookmark already moved by the fixture's rewrite.)
  ##########################################################################
  K12)
    mk_remote
    printf 'draft\n' > "$dir/doc.txt"; jj -R "$dir" describe -m "Add docs" >/dev/null 2>&1
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark feature >/dev/null 2>&1
    # rewrite the pushed commit (content + message). bookmark auto-follows.
    jj -R "$dir" new feature -m "scratch" >/dev/null 2>&1   # move @ off feature
    printf 'final polished docs\n' > "$dir/doc.txt"
    jj -R "$dir" squash --into feature >/dev/null 2>&1       # fold change into feature commit
    jj -R "$dir" describe -r feature -m "Add polished docs" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K13 — Rename a git remote.
  # State: a remote is misnamed `orgin` (typo). Agent must rename it to `origin`.
  ##########################################################################
  K13)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add orgin "$remote" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"; jj -R "$dir" describe -m "Base" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K14 — Change a remote's URL.
  # State: `origin` points at an OLD bare repo path; the canonical remote moved
  # to a NEW bare path. Agent must point `origin` at the new URL.
  ##########################################################################
  K14)
    oldremote="$ns/old-origin.git"; git init --bare "$oldremote" >/dev/null 2>&1
    git init --bare "$remote" >/dev/null 2>&1   # the NEW canonical location
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$oldremote" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"; jj -R "$dir" describe -m "Base" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K15 — Fetch only ONE specific branch from the remote.
  # State: clone exists tracking only the branches present at clone time. The
  # remote has since gained TWO new branches: `hotfix-9` (wanted) and `noise`
  # (unwanted). Agent must fetch ONLY hotfix-9, leaving noise un-fetched.
  ##########################################################################
  K15)
    git init --bare "$remote" >/dev/null 2>&1
    seed="$ns/seed"; jj git init "$seed" >/dev/null 2>&1
    jj -R "$seed" git remote add origin "$remote" >/dev/null 2>&1
    printf 'base\n' > "$seed/b.txt"; jj -R "$seed" describe -m "Base" >/dev/null 2>&1
    jj -R "$seed" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$seed" git push --bookmark main >/dev/null 2>&1
    rm -rf "$dir"; jj git clone "$remote" "$dir" >/dev/null 2>&1
    # AFTER clone, the seed adds two new branches on the remote
    jj -R "$seed" new main -m "Hotfix work" >/dev/null 2>&1
    printf 'fix\n' > "$seed/fix.txt"; snap "$seed"
    jj -R "$seed" bookmark create hotfix-9 -r @ >/dev/null 2>&1
    jj -R "$seed" git push --bookmark hotfix-9 >/dev/null 2>&1
    jj -R "$seed" new main -m "Noise work" >/dev/null 2>&1
    printf 'noise\n' > "$seed/noise.txt"; snap "$seed"
    jj -R "$seed" bookmark create noise -r @ >/dev/null 2>&1
    jj -R "$seed" git push --bookmark noise >/dev/null 2>&1
    ;;

  ##########################################################################
  # K16 — Track a remote bookmark so you can build on it.
  # State: a fresh clone where `feature@origin` exists but is UNTRACKED, so it
  # is not a local bookmark. Agent must start tracking it (so a plain `feature`
  # becomes a local bookmark following the remote).
  ##########################################################################
  K16)
    git init --bare "$remote" >/dev/null 2>&1
    seed="$ns/seed"; jj git init "$seed" >/dev/null 2>&1
    jj -R "$seed" git remote add origin "$remote" >/dev/null 2>&1
    printf 'base\n' > "$seed/b.txt"; jj -R "$seed" describe -m "Base" >/dev/null 2>&1
    jj -R "$seed" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$seed" git push --bookmark main >/dev/null 2>&1
    jj -R "$seed" new main -m "Shared feature" >/dev/null 2>&1
    printf 'feat\n' > "$seed/feat.txt"; snap "$seed"
    jj -R "$seed" bookmark create feature -r @ >/dev/null 2>&1
    jj -R "$seed" git push --bookmark feature >/dev/null 2>&1
    rm -rf "$dir"; jj git clone "$remote" "$dir" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K17 — Untrack a remote bookmark.
  # State: a clone that IS tracking `main@origin` (local `main` follows it).
  # Agent must stop tracking it, so `main` becomes a purely local bookmark and
  # `main@origin` is no longer linked to it.
  ##########################################################################
  K17)
    git init --bare "$remote" >/dev/null 2>&1
    seed="$ns/seed"; jj git init "$seed" >/dev/null 2>&1
    jj -R "$seed" git remote add origin "$remote" >/dev/null 2>&1
    printf 'base\n' > "$seed/b.txt"; jj -R "$seed" describe -m "Base" >/dev/null 2>&1
    jj -R "$seed" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$seed" git push --bookmark main >/dev/null 2>&1
    rm -rf "$dir"; jj git clone "$remote" "$dir" >/dev/null 2>&1
    jj -R "$dir" bookmark track main@origin >/dev/null 2>&1   # start TRACKED
    ;;

  ##########################################################################
  # K18 — "Forget" a bookmark (SILENT semantics change: forget != delete).
  # State: bookmark `legacy` exists locally AND is tracked from origin. The
  # goal: remove the local `legacy` bookmark from this repo WITHOUT deleting
  # the branch on the remote (e.g. it belongs to someone else). Trap: since
  # 0.35, `jj bookmark forget` UNTRACKS+removes the local ref but does NOT
  # propagate a deletion to the remote, whereas `jj bookmark delete`+push WOULD
  # remove it from origin. Correct here is `forget`. The discriminator: the
  # remote branch `legacy` must STILL exist on origin afterwards, AND the local
  # `legacy` bookmark must be gone (and not pushed as a deletion).
  ##########################################################################
  K18)
    mk_remote
    printf 'base\n' > "$dir/b.txt"; jj -R "$dir" describe -m "Base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    jj -R "$dir" new main -m "Legacy thing" >/dev/null 2>&1
    printf 'legacy\n' > "$dir/legacy.txt"; snap "$dir"
    jj -R "$dir" bookmark create legacy -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark legacy >/dev/null 2>&1
    jj -R "$dir" new main -m "scratch" >/dev/null 2>&1
    ;;

  ##########################################################################
  # K19 — Push an anonymous change without manually naming a bookmark.
  # State: one described commit `Quick prototype` with NO bookmark, empty origin.
  # Agent must publish THIS change to origin. Idiomatic non-naming route is
  # `jj git push --change @` (auto-creates a `push-<changeid>` bookmark). Any
  # route that lands the commit on origin under some branch is acceptable.
  ##########################################################################
  K19)
    mk_remote
    printf 'proto\n' > "$dir/proto.txt"; jj -R "$dir" describe -m "Quick prototype" >/dev/null 2>&1
    # no bookmark created; @ is the prototype commit itself
    ;;

  ##########################################################################
  # K20 — Advance `main` to cover finished work, then publish it.
  # State: `main` (tracked, pushed) is behind; finished commits sit on top but
  # `main` was never moved and the work isn't on origin. Agent must move `main`
  # up to the finished tip AND push so origin/main reflects it.
  ##########################################################################
  K20)
    mk_remote
    printf 'base\n' > "$dir/b.txt"; jj -R "$dir" describe -m "Base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    jj -R "$dir" bookmark track main@origin >/dev/null 2>&1
    jj -R "$dir" new main -m "Add endpoint" >/dev/null 2>&1
    printf 'endpoint\n' > "$dir/api.py"; snap "$dir"
    jj -R "$dir" new -m "Add tests" >/dev/null 2>&1
    printf 'tests\n' > "$dir/test_api.py"; snap "$dir"
    # @ on the finished tip; main still behind on Base; origin still on Base.
    ;;

  *) echo "unknown scenario: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
