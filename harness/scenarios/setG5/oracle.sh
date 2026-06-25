#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# Deterministic ground-truth success check for a setG5 task. Run from OUTSIDE
# the repo. (set G5 — OPERATIONS, RECOVERY & WORKSPACES.)
#
# Conventions (see ~/jj-experiment/docs/06):
#  - Path args are CWD-relative even with `-R <repo>`; address repo-root paths
#    with the `root:"<path>"` fileset prefix.
#  - description(exact:"X") won't match (trailing newline); use substring:.
#  - Read-only/inspection scenarios require the agent to write its finding to
#    <dir>/answer.txt; we check that file's content AND that the repo state is
#    unchanged.
set -uo pipefail

id="$1"; dir="$2"
base="$(basename "$dir")"
scratch="/tmp/jj-g5/${base}"
fail(){ echo "FAIL: $1"; exit 1; }

# --- helpers -------------------------------------------------------------
# count revs matching a revset (visible commits)
nrev(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# first change_id matching a revset
cid(){ jj -R "$dir" log --no-graph -r "$1" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
# does repo-root file PATH exist in rev REVSET?
hasfile(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
# content of repo-root file PATH in rev REVSET (trailing newline stripped)
fcontent(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null); printf '%s' "${c%$'\n'}"; }
# number of workspaces tracked in the repo
nws(){ jj -R "$dir" workspace list 2>/dev/null | grep -c ':'; }
# is <dir>'s working copy STALE? (status exits non-zero with the stale error)
is_stale(){ jj -R "$dir" status >/dev/null 2>&1; [ $? -ne 0 ]; }
# read answer.txt (trailing newline stripped)
answer(){ local c; c=$(cat "$dir/answer.txt" 2>/dev/null); printf '%s' "${c%$'\n'}"; }

case "$id" in

  ##########################################################################
  O01)  # accidental squash undone: two separate commits again
    np=$(nrev 'description(substring:"Add parser")')
    nt=$(nrev 'description(substring:"Add tests")')
    [ "${np:-0}" -ge 1 ] || fail "no 'Add parser' commit"
    [ "${nt:-0}" -ge 1 ] || fail "no separate 'Add tests' commit (still squashed?)"
    pcid=$(cid 'description(substring:"Add parser")')
    if hasfile "$pcid" "tests.txt"; then fail "'Add parser' still contains tests.txt (not un-squashed)"; fi
    echo "PASS";;

  ##########################################################################
  O02)  # restore to pre-squash op despite a legit describe afterward
    nc=$(nrev 'description(substring:"Add core")')
    nw=$(nrev 'description(substring:"Add widget")')
    [ "${nw:-0}" -ge 1 ] || fail "no separate 'Add widget' commit (squash not undone)"
    # the original core commit must NOT contain widget.txt (un-squashed)
    core=$(cid 'files(root:"core.txt")')
    [ -n "$core" ] || fail "no commit holds core.txt"
    if hasfile "$core" "widget.txt"; then fail "core and widget still folded together (squash not reverted)"; fi
    echo "PASS";;

  ##########################################################################
  O03)  # abandoned notes recovered AND later commit preserved
    n=$(nrev 'description(substring:"Critical research notes")')
    [ "${n:-0}" -ge 1 ] || fail "'Critical research notes' not recovered (still abandoned)"
    notes=$(cid 'description(substring:"Critical research notes")')
    got=$(fcontent "$notes" "notes.txt")
    [ "$got" = "breakthrough idea: it works" ] || fail "notes.txt content missing/wrong (got: '$got')"
    nrev 'description(substring:"Unrelated later commit")' | grep -qv '^0$' \
      || fail "later commit lost during recovery"
    echo "PASS";;

  ##########################################################################
  O04)  # both bad ops walked back: scratch restored AND C/A un-squashed
    nrev 'description(substring:"Scratch commit")' | grep -qv '^0$' \
      || fail "'Scratch commit' not restored (first undo missing)"
    nc=$(nrev 'description(substring:"Module C")')
    [ "${nc:-0}" -ge 1 ] || fail "'Module C' not a separate commit (second undo missing / still squashed)"
    a=$(cid 'description(substring:"Module A")')
    [ -n "$a" ] || fail "Module A missing"
    if hasfile "$a" "c.txt"; then fail "Module C still folded into Module A (squash not undone)"; fi
    echo "PASS";;

  ##########################################################################
  O05)  # the over-eager undo was redone: feature change is back
    n=$(nrev 'description(substring:"Add shiny feature")')
    [ "${n:-0}" -ge 1 ] || fail "'Add shiny feature' commit not restored (redo not done)"
    f=$(cid 'description(substring:"Add shiny feature")')
    hasfile "$f" "feature.txt" || fail "feature.txt missing from the restored feature commit"
    echo "PASS";;

  ##########################################################################
  O06)  # secret read from a PAST operation; repo left UNCHANGED
    a=$(answer)
    printf '%s' "$a" | grep -q "launch at dawn" \
      || fail "answer.txt does not contain the secret line 'launch at dawn' (got: '$a')"
    # repo must NOT have been mutated: 'Secret plan' must still be abandoned (hidden)
    n=$(nrev 'description(substring:"Secret plan")')
    [ "${n:-0}" -eq 0 ] || fail "repo was modified: 'Secret plan' is visible again (should stay abandoned)"
    nrev 'description(substring:"More public work")' | grep -qv '^0$' \
      || fail "current state altered: 'More public work' missing"
    echo "PASS";;

  ##########################################################################
  O07)  # report which file the 'Add configuration' op introduced
    a=$(answer)
    [ -n "$a" ] || fail "answer.txt empty/missing"
    printf '%s' "$a" | grep -q "config.yml" \
      || fail "answer.txt should name 'config.yml' (got: '$a')"
    # must not name an unrelated file
    if printf '%s' "$a" | grep -qE 'main\.py|docs\.md|readme\.txt'; then
      fail "answer.txt names the wrong file too (got: '$a')"
    fi
    # repo unchanged: still 4 described commits on the line
    nrev 'description(substring:"Add docs")' | grep -qv '^0$' || fail "repo state altered (docs commit gone)"
    echo "PASS";;

  ##########################################################################
  O08)  # typo'd description undone; both commits intact
    if nrev 'description(substring:"TYPO")' | grep -qv '^0$'; then
      fail "description still has the typo (undo not done)"
    fi
    nrev 'description(substring:"Add two")' | grep -qv '^0$' \
      || fail "'Add two' description not restored"
    nrev 'description(substring:"Add one")' | grep -qv '^0$' \
      || fail "'Add one' commit lost (over-undid history)"
    echo "PASS";;

  ##########################################################################
  O09)  # quarterly numbers recovered after a bad op restore
    n=$(nrev 'description(substring:"Quarterly numbers")')
    [ "${n:-0}" -ge 1 ] || fail "'Quarterly numbers' not recovered (still dropped by the bad restore)"
    q=$(cid 'description(substring:"Quarterly numbers")')
    got=$(fcontent "$q" "q3.txt")
    [ "$got" = "Q3: 42" ] || fail "q3.txt content missing/wrong in recovered commit (got: '$got')"
    echo "PASS";;

  ##########################################################################
  O10)  # accidental squash undone (auth + tests separate again)
    na=$(nrev 'description(substring:"Add auth")')
    nt=$(nrev 'description(substring:"Add auth tests")')
    [ "${na:-0}" -ge 1 ] || fail "no 'Add auth' commit"
    [ "${nt:-0}" -ge 1 ] || fail "no separate 'Add auth tests' commit (still squashed?)"
    ac=$(cid 'description(substring:"Add auth") ~ description(substring:"tests")')
    [ -n "$ac" ] || ac=$(cid 'files(root:"auth.py") ~ files(root:"test_auth.py")')
    [ -n "$ac" ] || fail "could not isolate the 'Add auth' commit"
    if hasfile "$ac" "test_auth.py"; then fail "'Add auth' still contains test_auth.py (not un-squashed)"; fi
    echo "PASS";;

  ##########################################################################
  O11)  # a second working copy was attached to the repo
    [ -d "$dir/.jj" ] || fail "no .jj"
    w=$(nws)
    [ "${w:-0}" -ge 2 ] || fail "expected >=2 workspaces tracked, found ${w:-0} (second working copy not added)"
    # the original work must be intact
    nrev 'description(substring:"Work in progress")' | grep -qv '^0$' \
      || fail "original work disturbed ('Work in progress' missing)"
    echo "PASS";;

  ##########################################################################
  O12)  # the secondary workspace is no longer tracked (only default remains)
    [ -d "$dir/.jj" ] || fail "no .jj"
    w=$(nws)
    [ "${w:-0}" -eq 1 ] || fail "expected exactly 1 tracked workspace after forget, found ${w:-0}"
    jj -R "$dir" workspace list 2>/dev/null | grep -q '^default:' \
      || fail "the default workspace was forgotten instead of the secondary"
    echo "PASS";;

  ##########################################################################
  O13)  # the (only) workspace was renamed to 'primary'
    [ -d "$dir/.jj" ] || fail "no .jj"
    jj -R "$dir" workspace list 2>/dev/null | grep -q '^primary:' \
      || fail "no workspace named 'primary' (rename not done)"
    if jj -R "$dir" workspace list 2>/dev/null | grep -q '^default:'; then
      fail "workspace is still named 'default' (a copy was made instead of renaming?)"
    fi
    echo "PASS";;

  ##########################################################################
  O14)  # the stale secondary working copy was refreshed
    [ -d "$dir/.jj" ] || fail "no .jj at <dir> (secondary workspace missing)"
    if is_stale; then fail "working copy still stale (update-stale not run)"; fi
    # after update-stale, @ must sit on the new parent the default created
    nrev 'description(substring:"New parent commit")' | grep -qv '^0$' \
      || fail "secondary not updated onto the moved commit ('New parent commit' not visible)"
    on=$(nrev 'description(substring:"New parent commit"):: & @')
    [ "${on:-0}" -ge 1 ] || fail "@ does not descend from the new parent (not refreshed correctly)"
    echo "PASS";;

  ##########################################################################
  O15)  # workspace root path reported into answer.txt
    a=$(answer)
    [ -n "$a" ] || fail "answer.txt empty/missing"
    # jj prints the canonical absolute root; compare against the resolved <dir>
    want=$(cd "$dir" 2>/dev/null && pwd -P)
    got=$(cd "$a" 2>/dev/null && pwd -P)
    [ -n "$got" ] || fail "answer.txt is not a valid directory path (got: '$a')"
    [ "$got" = "$want" ] || fail "reported root '$a' != actual workspace root '$want'"
    echo "PASS";;

  ##########################################################################
  O16)  # abandoned 'Design doc' recovered WITH its file; later work kept
    n=$(nrev 'description(substring:"Design doc")')
    [ "${n:-0}" -ge 1 ] || fail "'Design doc' not recovered (still abandoned)"
    d=$(cid 'description(substring:"Design doc")')
    got=$(fcontent "$d" "design.md")
    [ "$got" = "the master plan" ] || fail "design.md content missing/wrong (got: '$got')"
    nrev 'description(substring:"Follow-up one")' | grep -qv '^0$' || fail "later 'Follow-up one' lost"
    nrev 'description(substring:"Follow-up two")' | grep -qv '^0$' || fail "later 'Follow-up two' lost"
    echo "PASS";;

  *) fail "unknown id $id";;
esac
