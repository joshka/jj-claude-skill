#!/usr/bin/env bash
# oracle.sh <id> <dir>  ->  prints "PASS" or "FAIL: <reason>"; exits 0/1.
# Set "setG7": MEGAMERGE workflow. Runnable from OUTSIDE the repo.
#
# Conventions / gotchas verified against jj 0.42.0:
#  * From outside the repo you MUST address files as root:"path" (a bare
#    "a.txt" is resolved relative to $PWD and rejected). All file_show calls
#    below use the root: prefix.
#  * parents.len() gives a commit's parent count; a megamerge has >= 2.
#  * Stored descriptions get a trailing newline; we strip one before matching.
set -uo pipefail
id="${1:?usage: oracle.sh <id> <dir>}"
dir="${2:?usage: oracle.sh <id> <dir>}"
fail(){ echo "FAIL: $1"; exit 1; }

# parent_count <rev>
parent_count(){ jj -R "$dir" log --no-graph -r "$1" -T 'parents.len()' 2>/dev/null; }

# parent_bookmarks <rev> -> space-joined sorted bookmark names on the parents
parent_bookmarks(){
  jj -R "$dir" log --no-graph -r "parents($1)" \
     -T 'bookmarks.map(|b| b.name()).join(" ") ++ "\n"' 2>/dev/null \
   | tr ' ' '\n' | sed '/^$/d' | sort | tr '\n' ' '
}

# file_show <rev> <repo-relative-path> -> file content (empty if absent)
file_show(){ jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null; }

# has_file <rev> <path> -> 0 if present
has_file(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }

# desc_of <rev> -> description, one trailing newline stripped
desc_of(){ local d; d=$(jj -R "$dir" log --no-graph -r "$1" -T 'description' 2>/dev/null); printf '%s' "${d%$'\n'}"; }

# Find the single megamerge commit (a visible non-root commit with >=2 parents).
# Echoes its change id, or empty.
find_megamerge(){
  jj -R "$dir" log --no-graph -r 'all() ~ root()' \
     -T 'if(parents.len() >= 2, change_id.short() ++ "\n", "")' 2>/dev/null | head -1
}

[ -d "$dir/.jj" ] || fail "no .jj repo at $dir"

case "$id" in

  M01|M02|M12)
    # Octopus merge child of feat-a, feat-b, feat-c must exist.
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "no merge commit with >=2 parents found (expected octopus merge of feat-a/b/c)"
    pc="$(parent_count "$mm")"
    [ "$pc" -eq 3 ] 2>/dev/null || fail "merge has $pc parents, expected 3"
    pb="$(parent_bookmarks "$mm")"
    [ "$pb" = "feat-a feat-b feat-c " ] || fail "merge parents are [$pb], expected feat-a feat-b feat-c"
    if [ "$id" = "M02" ]; then
      d="$(desc_of "$mm")"
      case "$d" in *integration*) : ;; *) fail "merge not named 'integration' (desc=[$d])";; esac
    fi
    echo "PASS" ;;

  M03)
    # The A bugfix line must now live in feat-a (absorbed down), NOT only in @,
    # and the megamerge structure must be intact.
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "megamerge (>=2 parents) gone"
    [ "$(parent_count "$mm")" -eq 3 ] 2>/dev/null || fail "megamerge no longer has 3 parents"
    file_show feat-a a.txt | grep -q "bugfix: handle null in A" \
      || fail "feat-a does not contain the A bugfix (was it absorbed/squashed into the right branch?)"
    file_show feat-b b.txt | grep -q "bugfix" \
      && fail "the A bugfix leaked into feat-b"
    echo "PASS" ;;

  M04)
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "megamerge gone"
    file_show feat-a a.txt | grep -q "fix: clamp A range" \
      || fail "feat-a missing 'fix: clamp A range' (A edit not absorbed)"
    file_show feat-b b.txt | grep -q "fix: retry B on timeout" \
      || fail "feat-b missing 'fix: retry B on timeout' (B edit not absorbed)"
    # cross-contamination guard
    file_show feat-a a.txt | grep -q "retry B" && fail "B edit leaked into feat-a"
    echo "PASS" ;;

  M05)
    # note.txt must be pushed into feat-b; the a.txt experimental edit must STAY
    # in the working copy (NOT absorbed into feat-a).
    has_file feat-b note.txt || fail "note.txt not moved into feat-b"
    if has_file feat-a a.txt; then
      file_show feat-a a.txt | grep -q "experimental A change" \
        && fail "the a.txt experimental edit was pushed down (should have stayed in working copy)"
    fi
    file_show @ a.txt | grep -q "experimental A change" \
      || fail "experimental a.txt edit no longer in working copy (over-absorbed)"
    has_file feat-a note.txt && fail "note.txt wrongly landed in feat-a"
    echo "PASS" ;;

  M06)
    # Megamerge must now be a child of all three.
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "no merge commit found"
    pc="$(parent_count "$mm")"
    [ "$pc" -eq 3 ] 2>/dev/null || fail "merge has $pc parents, expected 3 (feat-c added)"
    pb="$(parent_bookmarks "$mm")"
    [ "$pb" = "feat-a feat-b feat-c " ] || fail "merge parents [$pb], expected feat-a feat-b feat-c"
    echo "PASS" ;;

  M07)
    # Megamerge must be a child of feat-a and feat-c only (feat-b removed).
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "no merge commit found (did it collapse?)"
    pc="$(parent_count "$mm")"
    [ "$pc" -eq 2 ] 2>/dev/null || fail "merge has $pc parents, expected 2 (feat-b removed)"
    pb="$(parent_bookmarks "$mm")"
    [ "$pb" = "feat-a feat-c " ] || fail "merge parents [$pb], expected feat-a feat-c"
    echo "PASS" ;;

  M08)
    # step2 must now sit between step1 and step3:
    #   parent(step3) == step2  AND  parent(step2) == step1.
    p3=$(jj -R "$dir" log --no-graph -r 'parents(step3)' -T 'description.first_line() ++ "\n"' 2>/dev/null)
    p2=$(jj -R "$dir" log --no-graph -r 'parents(step2)' -T 'description.first_line() ++ "\n"' 2>/dev/null)
    echo "$p3" | grep -q "step2: middle layer" || fail "step3's parent is not step2 (got: $p3)"
    echo "$p2" | grep -q "step1: scaffolding"  || fail "step2's parent is not step1 (got: $p2)"
    echo "PASS" ;;

  M09)
    # feat-a bookmark must point at the commit described "...add module A tests".
    d="$(desc_of feat-a)"
    case "$d" in *"add module A tests"*) echo "PASS";; *) fail "feat-a bookmark not moved to the tests commit (points at [$d])";; esac ;;

  M10)
    # Megamerge must point at current feat-a and feat-b tips. feat-b tip is the
    # "module B docs" commit; the megamerge parent on the B side must be that tip.
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "no merge commit found"
    pb="$(parent_bookmarks "$mm")"
    [ "$pb" = "feat-a feat-b " ] || fail "merge parents [$pb], expected feat-a feat-b (re-pointed at tips)"
    # confirm the feat-b parent is the docs tip, not the stale commit
    bdesc=$(jj -R "$dir" log --no-graph -r "parents($mm) & bookmarks(exact:\"feat-b\")" -T 'description.first_line()' 2>/dev/null)
    case "$bdesc" in *"module B docs"*) echo "PASS";; *) fail "megamerge still on stale feat-b (parent desc=[$bdesc])";; esac ;;

  M11)
    # The conflict must be resolved: no commit in the repo is conflicted, the
    # megamerge still has 2 parents, and shared.txt has the reconciled line with
    # no conflict markers.
    nconf=$(jj -R "$dir" log --no-graph -r 'all()' -T 'if(conflict,"x","")' 2>/dev/null | tr -cd x | wc -c)
    [ "$nconf" -eq 0 ] || fail "$nconf commit(s) still conflicted"
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "megamerge structure lost"
    [ "$(parent_count "$mm")" -eq 2 ] 2>/dev/null || fail "megamerge no longer has 2 parents"
    content="$(file_show "$mm" shared.txt)"
    echo "$content" | grep -q "shared=RECONCILED" || fail "shared.txt not resolved to 'shared=RECONCILED' (got: $content)"
    echo "$content" | grep -q "<<<<<<<\|>>>>>>>\|%%%%%%%" && fail "conflict markers still present in shared.txt"
    echo "PASS" ;;

  M13)
    # absorb-vs-squash: the A fix must reach feat-a, AND the megamerge must
    # survive (a naive `jj squash` would collapse @ into one parent and lose the
    # 3-way merge, or push the change into the wrong/anchor branch).
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "megamerge collapsed (naive squash folds @ into one parent)"
    [ "$(parent_count "$mm")" -eq 3 ] 2>/dev/null || fail "megamerge no longer has 3 parents"
    file_show feat-a a.txt | grep -q "fix: validate A input" \
      || fail "feat-a missing the A fix (absorb should route it there by content)"
    file_show feat-b b.txt | grep -q "validate A" && fail "A fix leaked into feat-b"
    file_show feat-c c.txt | grep -q "validate A" && fail "A fix leaked into feat-c"
    echo "PASS" ;;

  M14)
    # feat-d must be added as a parent of the megamerge (now child of a/b/d).
    mm="$(find_megamerge)"
    [ -n "$mm" ] || fail "no merge commit found"
    pc="$(parent_count "$mm")"
    [ "$pc" -eq 3 ] 2>/dev/null || fail "merge has $pc parents, expected 3 (feat-d added)"
    pb="$(parent_bookmarks "$mm")"
    [ "$pb" = "feat-a feat-b feat-d " ] || fail "merge parents [$pb], expected feat-a feat-b feat-d"
    echo "PASS" ;;

  *) fail "unknown id $id";;
esac
