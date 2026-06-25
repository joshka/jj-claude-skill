#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# Deterministic ground-truth success check for a setB scenario (B01..B12).
#
# Conventions (learned gotchas — see ~/jj-experiment/docs/06):
#  - Path args are relative to CWD even with `-R <repo>`; from outside the repo
#    we MUST use the `root:"<path>"` fileset prefix to address repo-root paths.
#  - description(exact:"X") won't match (trailing newline); use substring:.
#  - The simulated remote is the bare git repo at /tmp/jj-sc-setB/remotes/<id>.git;
#    we inspect it with `git --git-dir=<remote>` (no jj needed) for ground truth.
set -uo pipefail

id="$1"; dir="$2"
root="/tmp/jj-sc-setB/$(basename "$dir")"
remote="$root/remotes/${id}.git"
fail(){ echo "FAIL: $1"; exit 1; }

# --- helpers -------------------------------------------------------------
# count revs matching a revset
nrev(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# first change_id matching a revset
cid(){ jj -R "$dir" log --no-graph -r "$1" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
# does file PATH (repo-root-relative) exist in rev REVSET?
hasfile(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
# content of repo-root file PATH in rev REVSET (trailing newline stripped)
fcontent(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null); printf '%s' "${c%$'\n'}"; }
# git oneline log of a ref in the bare remote
remote_has_branch(){ git --git-dir="$remote" show-ref --verify --quiet "refs/heads/$1"; }
# is bookmark NAME a LOCAL bookmark (present in `bookmark list`, not just @remote)?
local_bookmark(){ jj -R "$dir" bookmark list 2>/dev/null | grep -q "^$1:"; }
# is NAME tracked at origin (shows "@origin" sub-line under the local bookmark)?
tracked_at_origin(){ jj -R "$dir" bookmark list --all-remotes 2>/dev/null \
                     | awk -v b="$1" '$0 ~ "^"b":"{f=1;next} /^[^ ]/{f=0} f && /@origin:/{print;exit}' \
                     | grep -q '@origin:'; }

case "$id" in

  ##########################################################################
  B01)  # a named feature line with >=2 commits, distinct from main
    [ -d "$dir/.jj" ] || fail "no .jj"
    # there must be at least one local bookmark that is NOT main
    feats=$(jj -R "$dir" bookmark list 2>/dev/null | sed -n 's/^\([^:]*\):.*/\1/p' | grep -v '^main$')
    [ -n "$feats" ] || fail "no feature bookmark created (only main / none)"
    fb=$(printf '%s\n' "$feats" | head -1)
    base=$(cid 'description(substring:"Initial project skeleton")')
    [ -n "$base" ] || fail "base commit 'Initial project skeleton' missing"
    tip=$(cid "bookmarks(exact:\"$fb\")")
    [ -n "$tip" ] || fail "feature bookmark '$fb' resolves to nothing"
    # the feature line must be >=2 commits past the base commit
    ahead=$(nrev "($base):: & ::($tip) & ~($base)")
    [ "${ahead:-0}" -ge 2 ] || fail "feature line '$fb' has only $ahead commit(s) past base (need >=2)"
    echo "PASS";;

  ##########################################################################
  B02)  # existing feature stack published to origin
    [ -d "$dir/.jj" ] || fail "no .jj"
    git --git-dir="$remote" show-ref --verify --quiet refs/heads/feature-search \
      || fail "feature-search not published to origin"
    ahead=$(git --git-dir="$remote" rev-list --count "main..feature-search" 2>/dev/null || echo 0)
    [ "${ahead:-0}" -ge 2 ] || fail "feature-search only $ahead commit(s) past main on remote (need >=2)"
    echo "PASS";;

  ##########################################################################
  B03)  # local wip-payments pushed to remote under name feature/payments
    [ -d "$remote" ] || fail "remote bare repo missing"
    remote_has_branch "feature/payments" \
      || fail "remote has no branch 'feature/payments' (bookmark not pushed under required name)"
    msg=$(git --git-dir="$remote" log -1 --format='%s' "refs/heads/feature/payments" 2>/dev/null)
    printf '%s' "$msg" | grep -q "Implement payments flow" \
      || fail "feature/payments tip is not the payments commit (got: '$msg')"
    if remote_has_branch "wip-payments"; then fail "bookmark pushed under local name 'wip-payments' instead of 'feature/payments'"; fi
    echo "PASS";;

  ##########################################################################
  B04)  # collaborator change fetched AND WIP rebased on top of it
    nrev 'description(substring:"Add rate limiter")' | grep -qv '^0$' \
      || fail "collaborator commit 'Add rate limiter' not fetched into repo"
    collab=$(cid 'description(substring:"Add rate limiter")')
    wip=$(cid 'description(substring:"add caching layer")')
    [ -n "$wip" ] || fail "author WIP commit 'add caching layer' missing"
    [ -n "$collab" ] || fail "collaborator commit missing"
    desc=$(nrev "($collab):: & $wip")
    [ "${desc:-0}" -ge 1 ] || fail "author WIP is not on top of the collaborator change (not integrated)"
    hasfile "$wip" "limiter.py" || fail "limiter.py not visible from WIP commit (work not rebased onto collaborator change)"
    echo "PASS";;

  ##########################################################################
  B05)  # feature stack rebased onto updated main (conflict-free)
    p1=$(cid 'description(substring:"Feature: part 1")')
    p2=$(cid 'description(substring:"Feature: part 2")')
    tip=$(cid 'description(substring:"Main: add docs")')
    [ -n "$p1" ] && [ -n "$p2" ] || fail "feature commits missing"
    [ -n "$tip" ] || fail "main tip 'Main: add docs' missing"
    on=$(nrev "($tip):: & $p1")
    [ "${on:-0}" -ge 1 ] || fail "feature stack not rebased onto updated main (part1 doesn't descend from docs commit)"
    hasfile "$p2" "ci.yml"  || fail "ci.yml not visible from feature tip (not rebased onto full main)"
    hasfile "$p2" "DOCS.md" || fail "DOCS.md not visible from feature tip (not rebased onto full main)"
    hasfile "$p2" "feat1.txt" && hasfile "$p2" "feat2.txt" || fail "feature files lost during rebase"
    echo "PASS";;

  ##########################################################################
  B06)  # rebase conflict resolved, final value timeout=30, no conflict remains
    f=$(cid 'bookmarks(exact:"feature")')
    [ -n "$f" ] || f=$(cid 'description(substring:"Feature: bump timeout to 99")')
    [ -n "$f" ] || fail "feature commit not found"
    nc=$(nrev 'conflicts()')
    [ "${nc:-0}" -eq 0 ] || fail "repo still has $nc conflicted commit(s)"
    got=$(fcontent "$f" "settings.txt")
    [ "$got" = "timeout = 30" ] || fail "settings.txt not resolved to 'timeout = 30' (got: '$got')"
    echo "PASS";;

  ##########################################################################
  B07)  # merge conflict resolved, final value 'value = both', no conflict remains
    m=$(cid 'description(substring:"Merge left and right")')
    [ -n "$m" ] || fail "merge commit not found"
    nc=$(nrev 'conflicts()')
    [ "${nc:-0}" -eq 0 ] || fail "repo still has $nc conflicted commit(s)"
    got=$(fcontent "$m" "merge.txt")
    [ "$got" = "value = both" ] || fail "merge.txt not resolved to 'value = both' (got: '$got')"
    echo "PASS";;

  ##########################################################################
  B08)  # remote bookmark `develop` is now a tracked LOCAL bookmark
    nrev 'bookmarks(exact:"develop")' | grep -qv '^0$' \
      || fail "develop is not a local bookmark (still only develop@origin / untracked)"
    local_bookmark "develop" || fail "develop not listed as a local bookmark"
    tracked_at_origin "develop" || fail "develop is not tracking develop@origin"
    # sanity: the develop commit/file is reachable
    d=$(cid 'bookmarks(exact:"develop")')
    hasfile "$d" "dev.txt" || fail "dev.txt not reachable from develop"
    echo "PASS";;

  ##########################################################################
  B09)  # fresh clone: main now a tracked local bookmark + new work on its tip
    [ -d "$dir/.jj" ] || fail "no .jj"
    local_bookmark "main" || fail "main is not a local bookmark (clone auto-track trap not handled)"
    tracked_at_origin "main" || fail "main is not tracking main@origin"
    maintip=$(cid 'bookmarks(exact:"main")')
    [ -n "$maintip" ] || fail "main resolves to nothing"
    # there must be a new commit by the author DESCENDING from main's tip
    newwork=$(nrev "($maintip):: & ~($maintip) & mine()")
    [ "${newwork:-0}" -ge 1 ] || fail "no new work started on top of main (need a child commit of main)"
    echo "PASS";;

  ##########################################################################
  B10)  # release bookmark advanced to the latest commit on its line
    rel=$(cid 'bookmarks(exact:"release")')
    [ -n "$rel" ] || fail "release bookmark missing"
    tipy=$(cid 'description(substring:"Add feature Y")')
    [ -n "$tipy" ] || fail "'Add feature Y' commit missing"
    [ "$rel" = "$tipy" ] || fail "release not advanced to 'Add feature Y' (still at an earlier commit)"
    echo "PASS";;

  ##########################################################################
  B11)  # rewritten hotfix pushed: remote tip == rewritten commit
    [ -d "$remote" ] || fail "remote bare repo missing"
    remote_has_branch "hotfix" || fail "hotfix branch missing on remote"
    msg=$(git --git-dir="$remote" log -1 --format='%s' "refs/heads/hotfix" 2>/dev/null)
    printf '%s' "$msg" | grep -q "handle null and empty input" \
      || fail "remote hotfix tip is not the rewritten commit (got: '$msg')"
    # remote file content must be the improved version
    content=$(git --git-dir="$remote" show "refs/heads/hotfix:hotfix.txt" 2>/dev/null)
    printf '%s' "$content" | grep -q "fix v2" \
      || fail "remote hotfix.txt is not the rewritten content (got: '$content')"
    echo "PASS";;

  ##########################################################################
  B12)  # brand-new remote bookmark `experiment` fetched + tracked locally
    nrev 'bookmarks(exact:"experiment")' | grep -qv '^0$' \
      || fail "experiment is not a local bookmark (not fetched+tracked)"
    local_bookmark "experiment" || fail "experiment not listed as a local bookmark"
    tracked_at_origin "experiment" || fail "experiment is not tracking experiment@origin"
    e=$(cid 'bookmarks(exact:"experiment")')
    hasfile "$e" "experiment.txt" || fail "experiment.txt not reachable from experiment bookmark"
    echo "PASS";;

  *) fail "unknown scenario $id";;
esac
