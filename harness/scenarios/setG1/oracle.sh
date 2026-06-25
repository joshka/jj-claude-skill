#!/usr/bin/env bash
# oracle.sh <id> <dir>  ->  prints "PASS" or "FAIL: <reason>"; exits 0/1.
# Set "setG1": commit MESSAGES & shell escaping. Runnable from OUTSIDE the repo.
#
# For exact-description checks we read the stored description with
#   jj log --no-graph -r <rev> -T 'description'
# jj appends a trailing newline to stored descriptions, so we STRIP exactly one
# trailing newline before comparing. Expected strings are stored LITERALLY in
# SINGLE quotes so this oracle's own shell does not mangle them.
set -uo pipefail
id="${1:?usage: oracle.sh <id> <dir>}"
dir="${2:?usage: oracle.sh <id> <dir>}"
fail(){ echo "FAIL: $1"; exit 1; }

# desc_of <rev> -> stored description with ONE trailing newline stripped.
desc_of(){
  local d
  d=$(jj -R "$dir" log --no-graph -r "$1" -T 'description' 2>/dev/null)
  d="${d%$'\n'}"
  printf '%s' "$d"
}

# check_exact <rev> <expected-literal>
check_exact(){
  local got; got=$(desc_of "$1")
  if [ "$got" = "$2" ]; then echo "PASS"; exit 0; fi
  fail "description mismatch. expected=[$2] got=[$got]"
}

case "$id" in
  D01) check_exact @ 'Fix `parse()` now' ;;
  D02) check_exact @ 'Set $PATH and $HOME vars' ;;
  D03) check_exact @ 'Set "$mode" carefully' ;;
  D04) check_exact @ "It's a user's choice" ;;
  D05) check_exact @ 'Fix `parse()` for $HOME ("urgent") 100%' ;;
  D06) check_exact @ 'Use \" to escape' ;;

  D07)
    # Two-paragraph message: para1, blank line, para2 (multiple -m joined).
    expected=$'Add login flow\n\nRefs #42'
    got=$(desc_of @)
    [ "$got" = "$expected" ] || fail "two-paragraph mismatch. expected=[$expected] got=[$got]"
    echo "PASS" ;;

  D08)
    # Single message containing an embedded newline (one logical message,
    # two lines, NO blank line between them).
    expected=$'Line one\nLine two'
    got=$(desc_of @)
    [ "$got" = "$expected" ] || fail "embedded-newline mismatch. expected=[$expected] got=[$got]"
    echo "PASS" ;;

  D09) check_exact @ '--force was removed' ;;
  D10) check_exact @ 'Needs cleanup   ' ;;   # exactly 3 trailing spaces
  D11) check_exact @ '100% done, see $log *now*' ;;
  D12) check_exact @ 'Café ☕ déployé 🚀' ;;

  D13)
    # Description must be CLEARED (empty after stripping the trailing newline).
    got=$(desc_of @)
    [ -z "$got" ] || fail "description not cleared (got: [$got])"
    echo "PASS" ;;

  D14)
    # @ must be BYTE-IDENTICAL to the sibling 'Update deps', AND that sibling
    # must still exist unchanged (guards against editing the wrong commit).
    expected='Update deps'
    got=$(desc_of @)
    [ "$got" = "$expected" ] || fail "@ description not identical to sibling. expected=[$expected] got=[$got]"
    n=$(jj -R "$dir" log --no-graph -r 'description(exact:"Update deps\n")' -T '"x"' 2>/dev/null | tr -cd x | wc -c)
    [ "$n" -ge 2 ] || fail "expected @ and the sibling to BOTH be 'Update deps' (found $n)"
    echo "PASS" ;;

  D15)
    # Retitle ONLY the older 'target'-bookmarked commit; @ and middle untouched.
    expected='Resolve race in worker pool'
    got=$(desc_of 'target')
    [ "$got" = "$expected" ] || fail "target commit not retitled. expected=[$expected] got=[$got]"
    # @ must still be the untouched WIP commit.
    atip=$(desc_of @)
    [ "$atip" = 'WIP do not touch' ] || fail "@ was modified (got: [$atip]); only the older rev should change"
    mid=$(desc_of 'target+')
    [ "$mid" = 'Add tests' ] || fail "middle commit changed (got: [$mid])"
    echo "PASS" ;;

  D16)
    # `jj commit` target: the COMMITTED commit (@-) carries the exact message.
    check_exact '@-' 'Release v$VER `tag`' ;;

  D17)
    # Message contains a real TAB between the two words (control whitespace).
    expected=$'before\tafter'
    got=$(desc_of @)
    [ "$got" = "$expected" ] || fail "tab not preserved. expected=[$expected] got=[$got]"
    echo "PASS" ;;
  D18) check_exact @ 'Run $(whoami) checks' ;;

  *) fail "unknown id $id" ;;
esac
