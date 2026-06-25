#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>", exits 0/1
# Deterministic ground-truth check for a setA scenario. Runnable from OUTSIDE the
# repo: always uses `-R <dir>` and the root:"path" fileset prefix for path args.
# NOTE: descriptions store a trailing newline -> use description(substring:"..").
#       files() revset wants the quoted form files(root:"path").
set -uo pipefail
id="$1"; dir="$2"
fail(){ echo "FAIL: $1"; exit 1; }

# change_id of the (first) visible commit whose description contains <substr>
cid_of(){ jj -R "$dir" log --no-graph -r "description(substring:\"$1\")" \
            -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
# number of VISIBLE commits whose description contains <substr>
count_desc(){ jj -R "$dir" log --no-graph \
                -r "description(substring:\"$1\") & ::visible_heads()" \
                -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# content of <path> at <rev> (trailing newline stripped)
file_at(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null || true);
           printf '%s' "${c%$'\n'}"; }
# does <path> exist at <rev> ?
has_file(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
# is rev A a descendant of rev B (by description substrings)?
descends(){ local n; n=$(jj -R "$dir" log --no-graph \
              -r "description(substring:\"$1\") & descendants(description(substring:\"$2\"))" \
              -T '"x"' 2>/dev/null | tr -cd x | wc -c); [ "$n" -ge 1 ]; }

case "$id" in
  A01)
    c=$(cid_of "Add greeting"); [ -n "$c" ] || fail "no commit described 'Add greeting'"
    has_file "$c" greeting.py || fail "'Add greeting' does not introduce greeting.py"
    [ -n "$(file_at "$c" greeting.py)" ] || fail "greeting.py is empty in that commit"
    # base must still be there
    [ -n "$(cid_of "Initial project")" ] || fail "lost the base 'Initial project' commit"
    echo "PASS";;

  A02)
    c=$(cid_of "Fix pricing bug")
    [ -n "$c" ] || fail "no commit described 'Fix pricing bug'"
    p=$(file_at "$c" price.py); t=$(file_at "$c" tax.py)
    echo "$p" | grep -q "return 120" || fail "price.py not fixed in the commit (got: '$p')"
    echo "$t" | grep -q "return 8"   || fail "tax.py not fixed in the commit (got: '$t')"
    echo "PASS";;

  A03)
    c=$(cid_of "Add calc.add"); [ -n "$c" ] || fail "no 'Add calc.add' commit"
    body=$(file_at "$c" calc.py)
    echo "$body" | grep -q "return a + b" || fail "'Add calc.add' was not amended (calc.py still: '$body')"
    # the fix must NOT live in a separate child commit: 'Add calc.add' should be a head
    # (no non-empty descendant). Check no descendant commit also carries the fix.
    nkids=$(jj -R "$dir" log --no-graph \
              -r "descendants($c) ~ $c ~ empty()" -T '"x"' 2>/dev/null | tr -cd x | wc -c)
    [ "$nkids" -eq 0 ] || fail "fix left in a separate child commit instead of folded in"
    echo "PASS";;

  A04)
    # typo'd message must be gone; corrected one present; later commits intact
    [ "$(count_desc "Add fature A")" -eq 0 ] || fail "old typo'd message 'Add fature A' still present"
    [ -n "$(cid_of "Add feature A: login support")" ] || fail "reworded message not found"
    [ -n "$(cid_of "Add feature B")" ] || fail "lost 'Add feature B'"
    [ -n "$(cid_of "Add feature C")" ] || fail "lost 'Add feature C'"
    echo "PASS";;

  A05)
    ca=$(jj -R "$dir" log --no-graph -r 'files(root:"auth.py")' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    cr=$(jj -R "$dir" log --no-graph -r 'files(root:"README.md")' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    [ -n "$ca" ] || fail "no commit introduces auth.py"
    [ -n "$cr" ] || fail "no commit introduces README.md"
    [ "$ca" != "$cr" ] || fail "auth.py and README.md are still in the SAME commit (not split)"
    echo "PASS";;

  A06)
    # c.txt must be introduced by the same commit that introduces a.txt (folded into A),
    # and "Add B" must NOT contain c.txt.
    ca=$(jj -R "$dir" log --no-graph -r 'files(root:"a.txt")' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    cc=$(jj -R "$dir" log --no-graph -r 'files(root:"c.txt")' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    [ -n "$ca" ] || fail "no commit introduces a.txt"
    [ -n "$cc" ] || fail "no commit introduces c.txt"
    [ "$ca" = "$cc" ] || fail "c.txt not squashed into the 'Add A' commit"
    # "Add B" must still exist and must NOT be the commit that introduces c.txt
    cb=$(cid_of "Add B"); [ -n "$cb" ] || fail "lost 'Add B'"
    [ "$cc" != "$cb" ] || fail "c.txt introduced by 'Add B' instead of 'Add A'"
    echo "PASS";;

  A07)
    descends "Hotfix" "Add module A" || fail "Hotfix does not come after 'Add module A'"
    descends "Add module B" "Hotfix" || fail "'Add module B' does not come after the Hotfix"
    # and Hotfix must NOT still descend from B (i.e. order really changed)
    if descends "Hotfix" "Add module B"; then fail "Hotfix still after 'Add module B' (not reordered)"; fi
    echo "PASS";;

  A08)
    c=$(cid_of "Add parser"); [ -n "$c" ] || fail "no 'Add parser' commit"
    body=$(file_at "$c" parser.py)
    echo "$body" | grep -q "return x.strip()" || fail "parser fix not absorbed into 'Add parser' (got: '$body')"
    has_file "$c" scratch.txt && fail "scratch.txt wrongly absorbed into 'Add parser'"
    # scratch.txt must still be present somewhere in the working-copy line
    has_file "@" scratch.txt || fail "scratch.txt lost from the working copy"
    echo "PASS";;

  A09)
    n=$(count_desc "Hotfix urgent")
    [ "$n" -ge 2 ] || fail "expected the hotfix to exist on two lines (got $n)"
    descends "Hotfix urgent" "Release prep" || fail "no hotfix copy sits on the 'Release prep' line"
    descends "Hotfix urgent" "Base" || fail "lost the original hotfix"
    echo "PASS";;

  A10)
    [ "$(count_desc "Debug logging")" -eq 0 ] || fail "'Debug logging' commit still present (not dropped)"
    cc=$(cid_of "Add feature C"); [ -n "$cc" ] || fail "lost 'Add feature C'"
    [ -n "$(cid_of "Add feature A")" ] || fail "lost 'Add feature A'"
    has_file "$cc" debug.txt && fail "debug.txt still present at 'Add feature C'"
    has_file "$cc" a.txt || fail "a.txt missing at 'Add feature C' (descendants not preserved)"
    has_file "$cc" c.txt || fail "c.txt missing at 'Add feature C'"
    echo "PASS";;

  A11)
    cfg=$(cid_of "Add config"); [ -n "$cfg" ] || fail "no 'Add config' commit"
    docs=$(cid_of "Add docs");  [ -n "$docs" ] || fail "no 'Add docs' commit"
    file_at "$cfg" config.txt | grep -q "timeout = 60" || fail "'Add config' still has old timeout"
    file_at "$cfg" config.txt | grep -q "timeout = 30" && fail "'Add config' still shows timeout = 30"
    file_at "$docs" config.txt | grep -q "timeout = 60" || fail "descendant 'Add docs' did NOT pick up timeout = 60"
    echo "PASS";;

  A12)
    body=$(file_at "@" algo.py)
    echo "$body" | grep -q "return 42" || fail "algo.py not recovered to the good version (got: '$body')"
    echo "$body" | grep -q "return 0"  && fail "algo.py still has the broken 'return 0'"
    echo "PASS";;

  *) fail "unknown id $id";;
esac
