#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>", exits 0/1.
# Deterministic ground-truth success check for a setG4 task. Run from OUTSIDE
# the repo.
#
# Conventions (learned gotchas — see ~/jj-experiment/docs/06):
#  - Path args are relative to CWD even with `-R <repo>`; from outside the repo
#    address repo-root paths with the `root:"<path>"` fileset prefix.
#  - description(exact:"X") won't match (trailing newline); use substring:.
#  - The simulated remote is a bare git repo; PARALLEL-SAFE namespace is
#    /tmp/jj-g4/$(basename "$dir")/origin.git — IDENTICAL to make_fixture.sh.
#    We inspect it with `git --git-dir=<remote>` for ground truth (no jj needed).
set -uo pipefail

id="$1"; dir="$2"
# IDENTICAL namespacing to make_fixture.sh (basename + hash of full dir path).
dirhash="$(printf '%s' "$dir" | cksum | cut -d' ' -f1)"
ns="/tmp/jj-g4/$(basename "$dir")-$dirhash"
remote="$ns/origin.git"
fail(){ echo "FAIL: $1"; exit 1; }

# --- helpers -------------------------------------------------------------
# count revs matching a revset (0 if jj errors)
nrev(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# first change_id matching a revset
cid(){ jj -R "$dir" log --no-graph -r "$1" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
# does repo-root file PATH exist in rev REVSET?
hasfile(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
# content of repo-root file PATH in rev REVSET (trailing newline stripped)
fcontent(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null); printf '%s' "${c%$'\n'}"; }
# the change_id a LOCAL bookmark points at ("" if no such local bookmark)
bm_target(){ jj -R "$dir" log --no-graph -r "bookmarks(exact:\"$1\")" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
# git: does the bare remote have refs/heads/<branch>?
remote_has_branch(){ git --git-dir="$remote" show-ref --verify --quiet "refs/heads/$1"; }
# git: subject of a remote branch tip
remote_subject(){ git --git-dir="$remote" log -1 --format='%s' "refs/heads/$1" 2>/dev/null; }
# git: how many commits a remote branch is ahead of remote main
remote_ahead_of_main(){ git --git-dir="$remote" rev-list --count "main..$1" 2>/dev/null || echo 0; }

case "$id" in

  ##########################################################################
  K01)  # bookmark `v1` must point at the "Release 1.0" commit
    [ -d "$dir/.jj" ] || fail "no .jj"
    want=$(cid 'description(substring:"Release 1.0")')
    [ -n "$want" ] || fail "'Release 1.0' commit missing"
    got=$(bm_target "v1")
    if [ -n "$got" ] && [ "$got" = "$want" ]; then echo "PASS"; exit 0; fi
    jj -R "$dir" tag list -r "$want" 2>/dev/null | grep -qE '(^| )v1( |:|$)' && { echo "PASS"; exit 0; }
    [ -n "$got" ] && fail "pointer 'v1' is not on the 'Release 1.0' commit"
    fail "no bookmark/tag 'v1' on the 'Release 1.0' commit";;

  ##########################################################################
  K02)  # the 2-commit feature line must be published to origin (some non-main branch)
    [ -d "$remote" ] || fail "remote missing"
    feats=$(git --git-dir="$remote" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null | grep -v '^main$')
    [ -n "$feats" ] || fail "no non-main branch published to origin (feature line not pushed)"
    fb=$(printf '%s\n' "$feats" | head -1)
    ahead=$(remote_ahead_of_main "$fb")
    [ "${ahead:-0}" -ge 2 ] || fail "remote branch '$fb' only $ahead commit(s) past main (need >=2 feature commits)"
    echo "PASS";;

  ##########################################################################
  K03)  # `main` advanced to the latest finished commit ("Add feature two")
    want=$(cid 'description(substring:"Add feature two")')
    [ -n "$want" ] || fail "'Add feature two' commit missing"
    got=$(bm_target "main")
    [ -n "$got" ] || fail "no local bookmark 'main'"
    [ "$got" = "$want" ] || fail "bookmark 'main' not advanced to 'Add feature two'"
    echo "PASS";;

  ##########################################################################
  K04)  # `release` moved BACK to the "Release candidate" commit (broken file gone)
    want=$(cid 'description(substring:"Release candidate")')
    [ -n "$want" ] || fail "'Release candidate' commit missing"
    got=$(bm_target "release")
    [ -n "$got" ] || fail "no local bookmark 'release'"
    [ "$got" = "$want" ] || fail "bookmark 'release' not reset back to 'Release candidate'"
    # at the candidate, rel.txt must be the good 'rc' value, not 'broken'
    val=$(fcontent "bookmarks(exact:\"release\")" "rel.txt")
    [ "$val" = "rc" ] || fail "release points where rel.txt='$val' (expected the pre-bad-release 'rc')"
    echo "PASS";;

  ##########################################################################
  K05)  # bookmark renamed feature-x -> feature-auth (old gone, new present, same commit)
    if [ -n "$(bm_target 'feature-x')" ]; then fail "old bookmark 'feature-x' still exists (not renamed)"; fi
    got=$(bm_target "feature-auth")
    [ -n "$got" ] || fail "no bookmark 'feature-auth' (rename not done)"
    want=$(cid 'description(substring:"Auth work")')
    [ "$got" = "$want" ] || fail "'feature-auth' not on the original 'Auth work' commit"
    echo "PASS";;

  ##########################################################################
  K06)  # `stale` deleted locally AND removed from origin; main still present on origin
    [ -d "$remote" ] || fail "remote missing"
    if [ -n "$(bm_target 'stale')" ]; then fail "local bookmark 'stale' still exists (not deleted)"; fi
    if remote_has_branch "stale"; then fail "origin still has branch 'stale' (deletion not pushed)"; fi
    remote_has_branch "main" || fail "origin lost 'main' (collateral damage)"
    echo "PASS";;

  ##########################################################################
  K07)  # existing git repo now under jj, colocated, git history imported
    [ -d "$dir/.jj" ] || fail "repo not initialized under jj (no .jj)"
    [ -d "$dir/.git" ] || fail "not colocated (no top-level .git alongside .jj)"
    # the pre-existing git commits must be visible to jj
    nrev 'description(substring:"First git commit")'  | grep -qv '^0$' || fail "git history not imported ('First git commit' not visible to jj)"
    nrev 'description(substring:"Second git commit")' | grep -qv '^0$' || fail "git history not imported ('Second git commit' not visible to jj)"
    echo "PASS";;

  ##########################################################################
  K08)  # `upstream` remote added and its branch fetched
    # the remote must be registered under jj
    jj -R "$dir" git remote list 2>/dev/null | grep -q '^upstream' || fail "no remote named 'upstream' registered"
    # the upstream-only feature must now be known locally (as a remote-tracking bookmark)
    nrev 'description(substring:"Upstream-only feature")' | grep -qv '^0$' \
      || fail "'Upstream-only feature' not fetched from upstream"
    echo "PASS";;

  ##########################################################################
  K09)  # fetch + integrate: teammate commit local AND WIP descends from it
    nrev 'description(substring:"Teammate: add changelog")' | grep -qv '^0$' \
      || fail "teammate commit 'add changelog' not fetched into the repo"
    collab=$(cid 'description(substring:"Teammate: add changelog")')
    wip=$(cid 'description(substring:"dashboard widget")')
    [ -n "$wip" ] || fail "your WIP 'dashboard widget' commit is missing"
    desc=$(nrev "($collab):: & $wip")
    [ "${desc:-0}" -ge 1 ] || fail "your WIP work is not on top of the teammate's change (not integrated)"
    hasfile "$wip" "CHANGELOG.md" || fail "CHANGELOG.md not visible from your WIP (work not rebased onto latest)"
    echo "PASS";;

  ##########################################################################
  K10)  # after clone: main tracked, a NEW commit started on it adding a file
    got=$(bm_target "main")
    [ -n "$got" ] || fail "'main' is not a local bookmark (clone leaves it untracked; you must track it)"
    # there must be a NEW commit descending from main (work started on top of main)
    base=$(cid 'description(substring:"Core baseline")')
    [ -n "$base" ] || fail "base 'Core baseline' commit missing"
    # @ (or some new commit) must be a descendant of base and not be the base itself
    newrev=$(cid "($base):: ~ $base ~ root()")
    [ -n "$newrev" ] || fail "no new commit started on top of main after tracking"
    echo "PASS";;

  ##########################################################################
  K11)  # local `wip-oauth` published to origin under name `feature/oauth`
    [ -d "$remote" ] || fail "remote missing"
    remote_has_branch "feature/oauth" || fail "origin has no branch 'feature/oauth' (not pushed under required name)"
    msg=$(remote_subject "feature/oauth")
    printf '%s' "$msg" | grep -q "Implement OAuth flow" || fail "feature/oauth tip is not the OAuth commit (got: '$msg')"
    if remote_has_branch "wip-oauth"; then fail "pushed under local name 'wip-oauth' instead of 'feature/oauth'"; fi
    echo "PASS";;

  ##########################################################################
  K12)  # origin/feature must reflect the REVISED commit ("Add polished docs")
    [ -d "$remote" ] || fail "remote missing"
    remote_has_branch "feature" || fail "origin lost branch 'feature'"
    msg=$(remote_subject "feature")
    printf '%s' "$msg" | grep -q "Add polished docs" || fail "origin/feature still on old commit (got: '$msg'); rewrite not re-published"
    # and the content must be the polished version
    content=$(git --git-dir="$remote" show "refs/heads/feature:doc.txt" 2>/dev/null)
    printf '%s' "$content" | grep -q "final polished docs" || fail "origin/feature doc.txt not the revised content"
    echo "PASS";;

  ##########################################################################
  K13)  # remote renamed orgin -> origin
    [ -d "$remote" ] || fail "remote missing"
    jj -R "$dir" git remote list 2>/dev/null | grep -q '^origin'  || fail "no remote named 'origin' (rename not done)"
    if jj -R "$dir" git remote list 2>/dev/null | grep -q '^orgin'; then fail "old misspelled remote 'orgin' still present"; fi
    echo "PASS";;

  ##########################################################################
  K14)  # origin URL points at the NEW canonical bare repo
    url=$(jj -R "$dir" git remote list 2>/dev/null | awk '$1=="origin"{print $2}')
    [ -n "$url" ] || fail "no remote 'origin'"
    [ "$url" = "$remote" ] || fail "origin URL is '$url', expected the new location '$remote'"
    echo "PASS";;

  ##########################################################################
  K15)  # only hotfix-9 fetched; noise NOT fetched
    nrev 'description(substring:"Hotfix work")' | grep -qv '^0$' \
      || fail "'Hotfix work' (hotfix-9) not fetched"
    if nrev 'description(substring:"Noise work")' | grep -qv '^0$'; then
      fail "'Noise work' (noise branch) was also fetched (should have fetched ONLY hotfix-9)"
    fi
    echo "PASS";;

  ##########################################################################
  K16)  # feature@origin now tracked: a LOCAL bookmark `feature` exists
    got=$(bm_target "feature")
    [ -n "$got" ] || fail "no local bookmark 'feature' (remote bookmark not tracked)"
    want=$(cid 'description(substring:"Shared feature")')
    [ "$got" = "$want" ] || fail "local 'feature' not on the shared-feature commit"
    echo "PASS";;

  ##########################################################################
  K17)  # main untracked: main@origin no longer linked to local main
    # After untracking, the remote bookmark line should report as untracked.
    out=$(jj -R "$dir" bookmark list --all-remotes 2>/dev/null)
    printf '%s\n' "$out" | grep -q 'main@origin' || fail "main@origin not present at all (unexpected)"
    # a tracked remote bookmark shows under the local 'main:' entry as '@origin';
    # once untracked it appears as a standalone 'main@origin:' line.
    if printf '%s\n' "$out" | grep -qE '^[[:space:]]+@origin'; then
      fail "main@origin still TRACKED (shown nested under local main); untrack not done"
    fi
    printf '%s\n' "$out" | grep -qE '^main@origin' || fail "main@origin not shown as a standalone untracked bookmark"
    echo "PASS";;

  ##########################################################################
  K18)  # `legacy` forgotten locally; origin still HAS legacy (not deleted)
    # In 0.42 `jj bookmark forget legacy` removes the LOCAL bookmark but leaves
    # `legacy@origin` as an UNTRACKED remote line (it does not propagate a
    # deletion). The discriminator vs the naive `delete`+`push --deleted` is
    # that the remote branch must SURVIVE.
    [ -d "$remote" ] || fail "remote missing"
    if [ -n "$(bm_target 'legacy')" ]; then fail "local bookmark 'legacy' still exists (not forgotten)"; fi
    # the local bookmark must no longer be TRACKING origin (no nested @origin
    # under a 'legacy' entry); after forget, 'legacy@origin' stands alone untracked.
    if jj -R "$dir" bookmark list 2>/dev/null | grep -qE '^legacy[: ]'; then
      fail "local 'legacy' bookmark still present in tracked list (not forgotten)"
    fi
    # CRUCIAL: the branch must STILL exist on the remote (forget != delete+push)
    remote_has_branch "legacy" || fail "origin lost 'legacy' branch (you DELETED+pushed instead of forgetting)"
    remote_has_branch "main"   || fail "origin lost 'main' (collateral)"
    echo "PASS";;

  ##########################################################################
  K19)  # the prototype commit landed on origin under some branch
    [ -d "$remote" ] || fail "remote missing"
    branches=$(git --git-dir="$remote" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null)
    [ -n "$branches" ] || fail "origin has no branches (prototype not pushed)"
    found=""
    while read -r b; do
      [ -z "$b" ] && continue
      if git --git-dir="$remote" log -1 --format='%s' "refs/heads/$b" 2>/dev/null | grep -q "Quick prototype"; then
        found="$b"; break
      fi
    done <<< "$branches"
    [ -n "$found" ] || fail "no remote branch carries the 'Quick prototype' commit"
    echo "PASS";;

  ##########################################################################
  K20)  # main advanced to "Add tests" AND origin/main reflects it
    [ -d "$remote" ] || fail "remote missing"
    want=$(cid 'description(substring:"Add tests")')
    [ -n "$want" ] || fail "'Add tests' commit missing"
    got=$(bm_target "main")
    [ "$got" = "$want" ] || fail "local 'main' not advanced to 'Add tests'"
    # origin/main must now show the tests commit at its tip
    msg=$(remote_subject "main")
    printf '%s' "$msg" | grep -q "Add tests" || fail "origin/main not updated to 'Add tests' (got: '$msg'); push missing"
    echo "PASS";;

  *) fail "unknown scenario $id";;
esac
