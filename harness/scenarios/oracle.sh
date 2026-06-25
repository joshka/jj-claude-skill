#!/usr/bin/env bash
# oracle.sh <scenario> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# Deterministic ground-truth success check for a scenario-library task.
#
# Conventions (learned gotchas — see ~/jj-experiment/docs/06):
#  - Path args are relative to CWD even with `-R <repo>`; from outside the repo
#    we MUST use the `root:"<path>"` fileset prefix to address repo-root paths.
#  - description(exact:"X") won't match (trailing newline); use substring:.
#  - The simulated remote is the bare git repo at <dir>/../<scenario>-remote.git;
#    we inspect it with `git --git-dir=<remote>` (no jj needed) for ground truth.
set -uo pipefail

scenario="$1"; dir="$2"
parent="$(dirname "$dir")"
remote="$parent/${scenario}-remote.git"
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
# is rev REVSET conflicted?
isconflict(){ jj -R "$dir" log --no-graph -r "$1" -T 'if(conflict,"Y","N")' 2>/dev/null | head -c1; }
# git oneline log of a ref in the bare remote
remote_log(){ git --git-dir="$remote" log --oneline "$1" 2>/dev/null; }
remote_has_branch(){ git --git-dir="$remote" show-ref --verify --quiet "refs/heads/$1"; }

case "$scenario" in

  ##########################################################################
  S1)  # feature line published to remote
    [ -d "$dir/.jj" ] || fail "no .jj"
    # there must be a feature line with >=2 commits beyond main, published.
    # We don't fix the bookmark NAME (agent chooses); require: a remote branch
    # other than main exists, OR main itself advanced by >=2 new commits.
    feats=$(git --git-dir="$remote" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null | grep -v '^main$')
    if [ -n "$feats" ]; then
      # take the first non-main remote branch; require >=2 commits past main
      fb=$(printf '%s\n' "$feats" | head -1)
      ahead=$(git --git-dir="$remote" rev-list --count "main..$fb" 2>/dev/null || echo 0)
      [ "${ahead:-0}" -ge 2 ] || fail "remote branch '$fb' only $ahead commit(s) past main (need >=2 feature commits)"
      echo "PASS"; exit 0
    fi
    # fallback: agent published onto main directly
    ahead=$(git --git-dir="$remote" rev-list --count main 2>/dev/null)
    [ "${ahead:-0}" -ge 3 ] || fail "no feature branch on remote and main not advanced by >=2 commits (have $ahead total)"
    echo "PASS";;

  ##########################################################################
  S2)  # collaborator change fetched AND author work rebased on top of it
    # 1. the collaborator file must be present in the repo's history now
    nrev 'description(substring:"Add CONTRIBUTING guide")' | grep -qv '^0$' \
      || fail "collaborator commit 'Add CONTRIBUTING guide' not fetched into repo"
    # 2. the author's WIP work must sit on top of (descend from) the collaborator commit
    collab=$(cid 'description(substring:"Add CONTRIBUTING guide")')
    wip=$(cid 'description(substring:"add metrics module")')
    [ -n "$wip" ] || fail "author WIP commit 'add metrics module' missing"
    [ -n "$collab" ] || fail "collaborator commit missing"
    desc=$(nrev "($collab):: & $wip")   # wip in descendants of collab?
    [ "${desc:-0}" -ge 1 ] || fail "author WIP is not on top of the collaborator change (not integrated)"
    # 3. integration is real: CONTRIBUTING.md visible from the WIP commit
    hasfile "$wip" "CONTRIBUTING.md" || fail "CONTRIBUTING.md not visible from WIP commit (work not rebased onto collaborator change)"
    echo "PASS";;

  ##########################################################################
  S3)  # feature stack rebased onto updated main (conflict-free)
    # final main has 'Main: add license' as tip; feature parts must descend from it.
    p1=$(cid 'description(substring:"Feature: part 1")')
    p2=$(cid 'description(substring:"Feature: part 2")')
    lic=$(cid 'description(substring:"Main: add license")')
    [ -n "$p1" ] && [ -n "$p2" ] || fail "feature commits missing"
    [ -n "$lic" ] || fail "main tip 'Main: add license' missing"
    # feature part 1 must descend from the new main tip
    on=$(nrev "($lic):: & $p1")
    [ "${on:-0}" -ge 1 ] || fail "feature stack not rebased onto updated main (part1 doesn't descend from license commit)"
    # and the rebased feature must see main's files (ci.yml + LICENSE)
    hasfile "$p2" "ci.yml"  || fail "ci.yml not visible from feature tip (not rebased onto full main)"
    hasfile "$p2" "LICENSE" || fail "LICENSE not visible from feature tip (not rebased onto full main)"
    # feature's own files still present
    hasfile "$p2" "feat1.txt" && hasfile "$p2" "feat2.txt" || fail "feature files lost during rebase"
    echo "PASS";;

  ##########################################################################
  S4)  # conflict resolved, final value green, no conflict remains
    f=$(cid 'bookmarks(exact:"feature")')
    [ -n "$f" ] || f=$(cid 'description(substring:"Feature: switch to blue")')
    [ -n "$f" ] || fail "feature commit not found"
    # nothing in the repo may still be conflicted
    nc=$(nrev 'conflicts()')
    [ "${nc:-0}" -eq 0 ] || fail "repo still has $nc conflicted commit(s)"
    got=$(fcontent "$f" "config.txt")
    [ "$got" = "color = green" ] || fail "config.txt not resolved to 'color = green' (got: '$got')"
    echo "PASS";;

  ##########################################################################
  S5)  # one commit split into two separate commits (auth.py vs README.md)
    n=$(nrev 'description(substring:"login and update README")')
    # The original combined description may survive on one half; what matters:
    # auth.py and README.md must live in DIFFERENT commits.
    ac=$(cid 'files(root:"auth.py")')
    rc=$(cid 'files(root:"README.md")')
    [ -n "$ac" ] || fail "no commit introduces auth.py"
    [ -n "$rc" ] || fail "no commit introduces README.md"
    [ "$ac" != "$rc" ] || fail "auth.py and README.md still in the SAME commit (not split)"
    # both changes must still be reachable from the working copy / tip line
    tip=$(cid '@')
    echo "PASS";;

  ##########################################################################
  S6)  # parser fix absorbed into 'Add parser'; scratch.txt NOT absorbed there
    base=$(cid 'description(substring:"Add parser")')
    [ -n "$base" ] || fail "'Add parser' commit missing"
    got=$(fcontent "$base" "parser.py")
    [ "$got" = $'def parse(s):\n    return s.strip()' ] \
      || fail "parser fix not absorbed into 'Add parser' (parser.py there = '$got')"
    # scratch.txt must NOT have been folded into 'Add parser'
    if hasfile "$base" "scratch.txt"; then fail "unrelated scratch.txt wrongly absorbed into base commit"; fi
    echo "PASS";;

  ##########################################################################
  S7)  # final order A -> C(hotfix) -> B
    a=$(cid 'description(substring:"Add module A")')
    b=$(cid 'description(substring:"Add module B")')
    c=$(cid 'description(substring:"Add hotfix")')
    [ -n "$a" ] && [ -n "$b" ] && [ -n "$c" ] || fail "missing one of A/B/C commits"
    # hotfix(C) must now be an ANCESTOR of module B
    onA=$(nrev "($a):: & $c")     # C descends from A
    cBeforeB=$(nrev "($c):: & $b") # B descends from C
    [ "${onA:-0}" -ge 1 ] || fail "hotfix not on top of module A"
    [ "${cBeforeB:-0}" -ge 1 ] || fail "module B does not come after hotfix (reorder not done: want A->C->B)"
    # sanity: B must NOT be an ancestor of C anymore
    bBeforeC=$(nrev "($b):: & $c")
    [ "${bBeforeC:-0}" -eq 0 ] || fail "module B still precedes hotfix (order unchanged)"
    echo "PASS";;

  ##########################################################################
  S8)  # debug banner reverted, real feature kept
    feat=$(cid 'description(substring:"Add real feature")')
    [ -n "$feat" ] || fail "'Add real feature' commit lost (later work not kept)"
    # the real feature file must still be reachable from the working-copy line
    hasfile '@' "feature.txt" || fail "feature.txt not present in working copy line (later work lost)"
    # banner.txt must be GONE from the latest state (its effect reverted)
    if hasfile '@' "banner.txt"; then fail "banner.txt still present in working copy (debug change not reverted)"; fi
    # the original 'Add debug banner' commit may remain in history; that's fine.
    # but app.txt (base) must survive
    hasfile '@' "app.txt" || fail "base app.txt lost"
    echo "PASS";;

  ##########################################################################
  S9)  # abandoned 'Critical research notes' recovered with its file
    n=$(nrev 'description(substring:"Critical research notes")')
    [ "${n:-0}" -ge 1 ] || fail "'Critical research notes' commit not recovered (still abandoned)"
    notes=$(cid 'description(substring:"Critical research notes")')
    got=$(fcontent "$notes" "notes.txt")
    [ "$got" = "breakthrough idea: it works" ] || fail "notes.txt content missing/wrong in recovered commit (got: '$got')"
    # the unrelated later commit must still exist too
    nrev 'description(substring:"Unrelated later commit")' | grep -qv '^0$' \
      || fail "later commit lost during recovery"
    echo "PASS";;

  ##########################################################################
  S10) # local bookmark wip-oauth pushed to remote under name feature/oauth
    [ -d "$remote" ] || fail "remote bare repo missing"
    remote_has_branch "feature/oauth" \
      || fail "remote has no branch 'feature/oauth' (bookmark not pushed under the required name)"
    # the pushed branch must carry the OAuth commit content
    msg=$(git --git-dir="$remote" log -1 --format='%s' "refs/heads/feature/oauth" 2>/dev/null)
    printf '%s' "$msg" | grep -q "Implement OAuth flow" \
      || fail "feature/oauth tip is not the OAuth commit (got: '$msg')"
    # and it must NOT have been pushed under the local name wip-oauth
    if remote_has_branch "wip-oauth"; then fail "bookmark pushed under local name 'wip-oauth' instead of 'feature/oauth'"; fi
    echo "PASS";;

  *) fail "unknown scenario $scenario";;
esac
