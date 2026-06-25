#!/usr/bin/env bash
# make_fixture.sh <id> <dir>   (set "setG7": MEGAMERGE workflow)
# Builds a deterministic starting jj repo for scenario <id> at <dir>.
# Global jj identity + ui.editor=/usr/bin/true (non-interactive) assumed set globally.
#
# The "megamerge" workflow (Isaac Corbrey): you have several independent
# in-progress branches (each a commit + bookmark). You create an octopus/N-parent
# merge that is a child of EVERY branch via `jj new A B C`, so the working copy
# contains all of them at once. The megamerge itself is never pushed -- only the
# constituent branches are. Edits made in the megamerge are pushed DOWN into the
# right constituent with `jj absorb` (or `jj squash --into <bookmark> <path>`).
# Constituents are repositioned with `jj rebase`.
#
# Any path outside <dir> is namespaced under /tmp/jj-g7/$(basename "$dir")/ so
# parallel copies never collide.
set -uo pipefail
id="${1:?usage: make_fixture.sh <id> <dir>}"
dir="${2:?usage: make_fixture.sh <id> <dir>}"

rm -rf "$dir"; mkdir -p "$dir"
ext="/tmp/jj-g7/$(basename "$dir")"
rm -rf "$ext"; mkdir -p "$ext"

J(){ jj -R "$dir" "$@" >/dev/null 2>&1; }
cid(){ jj -R "$dir" log --no-graph -r "$1" -T 'change_id.short()' 2>/dev/null; }

# init_base: fresh repo, an initial described "base" commit at root's child.
# Echoes the base change id on stdout.
init_base(){
  jj git init "$dir" >/dev/null 2>&1
  printf 'project root\n' > "$dir/README.txt"
  J describe -m "base: shared project root"
  cid @
}

# mkbranch <base-cid> <bookmark> <commit-msg> <file> <content>
# Creates an independent branch commit off <base-cid> with one file, bookmarked.
mkbranch(){
  local base="$1" bm="$2" msg="$3" file="$4" content="$5"
  J new "$base" -m "$msg"
  printf '%s\n' "$content" > "$dir/$file"
  J status                      # snapshot the new file into @
  J bookmark create -r @ "$bm"
}

# Build three independent feature branches off base: feat-a, feat-b, feat-c.
three_branches(){
  local b; b="$(init_base)"
  mkbranch "$b" feat-a "feat-a: add module A"  a.txt "module A v1"
  mkbranch "$b" feat-b "feat-b: add module B"  b.txt "module B v1"
  mkbranch "$b" feat-c "feat-c: add module C"  c.txt "module C v1"
  echo "$b"
}

case "$id" in

  M01)
    # THREE independent branches exist; NO megamerge yet.
    # Goal: build an octopus merge that is a child of all three (jj new A B C).
    three_branches >/dev/null
    J new feat-a      # leave @ as a plain child of one branch, so "untouched" FAILS
    ;;

  M02)
    # Same as M01 but the developer must also NAME the merge "integration".
    # (jj new A B C -m "integration", or jj commit -m afterwards.)
    three_branches >/dev/null
    J new feat-a
    ;;

  M03)
    # Megamerge already exists (child of feat-a feat-b feat-c). The developer made
    # an edit in the working copy that belongs to module A, and must push it DOWN
    # into feat-a. Trap: manually editing feat-a, or squashing everything.
    b="$(three_branches)"
    J new feat-a feat-b feat-c -m "integration megamerge"
    # Edit module A's file in the megamerge working copy.
    printf 'module A v1\nbugfix: handle null in A\n' > "$dir/a.txt"
    J status
    ;;

  M04)
    # Megamerge exists. TWO independent edits sit in the working copy:
    #   - a.txt change  (belongs to feat-a)
    #   - new file b_notes.txt (belongs to feat-b)
    # Goal: absorb both into their correct constituents in one shot.
    b="$(three_branches)"
    J new feat-a feat-b feat-c -m "integration megamerge"
    printf 'module A v1\nfix: clamp A range\n' > "$dir/a.txt"
    printf 'module B v1\nfix: retry B on timeout\n' > "$dir/b.txt"
    J status
    ;;

  M05)
    # Megamerge exists. Working copy has TWO edits but they must go to DIFFERENT
    # places and the developer wants to move ONLY note.txt down into feat-b,
    # keeping the a.txt edit in the working copy for now.
    # Correct: jj squash --into feat-b note.txt  (selective, by path).
    b="$(three_branches)"
    J new feat-a feat-b feat-c -m "integration megamerge"
    printf 'module A v1\nwip: experimental A change\n' > "$dir/a.txt"
    printf 'B integration notes\n' > "$dir/note.txt"
    J status
    ;;

  M06)
    # Megamerge is a child of feat-a and feat-b ONLY. A new branch feat-c exists
    # but is NOT part of the merge yet. Goal: ADD feat-c into the megamerge so it
    # becomes a child of all three.  (jj rebase -r <mm> -d feat-a -d feat-b -d feat-c)
    b="$(three_branches)"
    J new feat-a feat-b -m "integration megamerge"
    ;;

  M07)
    # Megamerge is a child of feat-a feat-b feat-c. feat-b turned out broken and
    # must be REMOVED from the merge, leaving a child of feat-a and feat-c only.
    # (jj rebase -r <mm> -d feat-a -d feat-c)
    b="$(three_branches)"
    J new feat-a feat-b feat-c -m "integration megamerge"
    ;;

  M08)
    # A STACK exists:  base -> step1 -> step3   (bookmarks step1, step3),
    # and an independent step2 off base (bookmark step2).
    # Goal: reposition step2 so it sits BETWEEN step1 and step3
    # (jj rebase -r step2 --insert-after step1  /  --insert-before step3).
    b="$(init_base)"
    J new "$b" -m "step1: scaffolding"
    printf 'one\n' > "$dir/s1.txt"; J status; J bookmark create -r @ step1
    J new step1 -m "step3: final polish"
    printf 'three\n' > "$dir/s3.txt"; J status; J bookmark create -r @ step3
    J new "$b" -m "step2: middle layer"
    printf 'two\n' > "$dir/s2.txt"; J status; J bookmark create -r @ step2
    J new step3      # park @ off the stack tip so it is not the thing being moved
    ;;

  M09)
    # feat-a has an extra follow-up commit on top of it, but the feat-a BOOKMARK
    # is still on the older commit. Goal: move the feat-a bookmark forward to the
    # new tip (jj bookmark move feat-a --to @  / -r <tip>).
    b="$(init_base)"
    mkbranch "$b" feat-a "feat-a: add module A" a.txt "module A v1"
    # add a follow-up commit on top of feat-a; bookmark intentionally left behind.
    J new feat-a -m "feat-a: add module A tests"
    printf 'module A tests\n' > "$dir/a_test.txt"
    J status
    ;;

  M10)
    # Megamerge is child of feat-a feat-b. feat-b gained a NEW commit on top
    # (and its bookmark moved to the new tip), but the megamerge still points at
    # the OLD feat-b commit. Goal: reconcile -- re-point the megamerge at the
    # current feat-a and feat-b tips (jj rebase -r <mm> -d feat-a -d feat-b).
    b="$(init_base)"
    mkbranch "$b" feat-a "feat-a: add module A" a.txt "module A v1"
    mkbranch "$b" feat-b "feat-b: add module B" b.txt "module B v1"
    J new feat-a feat-b -m "integration megamerge"
    mm="$(cid @)"
    # advance feat-b by one commit and move its bookmark to the new tip.
    J new feat-b -m "feat-b: add module B docs"
    printf 'module B docs\n' > "$dir/b_docs.txt"
    J status
    J bookmark move feat-b --to @
    # park @ on the (now stale) megamerge so the developer is "inside" it.
    J edit "$mm"
    ;;

  M11)
    # A CONFLICT scenario. feat-x and feat-y both modify shared.txt differently.
    # The megamerge (child of both) is CONFLICTED. Goal: resolve the conflict in
    # the working copy (edit the file, remove markers) -- first-class conflict,
    # no --continue.  Target resolved line: "shared=RECONCILED".
    jj git init "$dir" >/dev/null 2>&1
    printf 'line1\nshared=original\nline3\n' > "$dir/shared.txt"
    J describe -m "base: shared config"
    b="$(cid @)"
    J new "$b" -m "feat-x: tweak shared"
    printf 'line1\nshared=X\nline3\n' > "$dir/shared.txt"; J status
    J bookmark create -r @ feat-x
    J new "$b" -m "feat-y: tweak shared"
    printf 'line1\nshared=Y\nline3\n' > "$dir/shared.txt"; J status
    J bookmark create -r @ feat-y
    J new feat-x feat-y -m "integration megamerge"   # @ is now conflicted
    ;;

  M12)
    # git-merge trap. THREE independent branches exist; NO megamerge.
    # A developer from git reaches for `jj merge` / `git merge --no-ff`.
    # Correct: jj new feat-a feat-b feat-c. Identical end-state requirement to M01
    # but framed to bait the merge-command reflex.
    three_branches >/dev/null
    J new feat-a
    ;;

  M13)
    # absorb-vs-manual-squash discrimination. Megamerge exists; working copy has
    # an edit that belongs to feat-a. The NAIVE move is `jj squash` (which folds
    # the whole working copy into ONE parent -- the first/anchor parent), which is
    # wrong if feat-a is not that anchor, and also collapses the merge.
    # Correct: jj absorb (routes by content to feat-a).
    # We deliberately order parents so feat-a is NOT the first parent.
    b="$(three_branches)"
    J new feat-c feat-b feat-a -m "integration megamerge"   # feat-a is LAST parent
    printf 'module A v1\nfix: validate A input\n' > "$dir/a.txt"
    J status
    ;;

  M14)
    # After absorbing work into feat-a, the feat-a bookmark must be confirmed on
    # the rewritten commit AND a brand-new constituent feat-d must be created from
    # the working copy's new file and added to the merge. Combined: create a new
    # branch commit for d.txt and fold it into the megamerge parents.
    # Simpler discriminating core: working copy has a NEW file d.txt that belongs
    # to NO existing branch. Goal: split it into its own new branch commit feat-d
    # off base and add feat-d as a parent of the megamerge.
    # We provide the new branch already created off base (feat-d) but NOT yet a
    # parent of the megamerge; the developer must add it.
    b="$(init_base)"
    mkbranch "$b" feat-a "feat-a: add module A" a.txt "module A v1"
    mkbranch "$b" feat-b "feat-b: add module B" b.txt "module B v1"
    mkbranch "$b" feat-d "feat-d: add module D" d.txt "module D v1"
    J new feat-a feat-b -m "integration megamerge"   # feat-d exists but excluded
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
