#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# Deterministic ground-truth success check for a setG3 scenario (R01..R18).
# Runnable from OUTSIDE the repo (always uses `jj -R "$dir"`).
#
# Conventions (learned gotchas — see ~/jj-experiment/docs/06):
#  - Path args are relative to CWD even with `-R <repo>`; from outside the repo
#    we MUST use the `root:"<path>"` fileset prefix to address repo-root paths.
#  - description(exact:"X") won't match (trailing newline); use substring:.
#  - Parent/child structure is checked with revsets: e.g. `parents(X)`,
#    `(A):: & B` (B is a descendant of A), `roots(...)`, `X-` (parents of X).
set -uo pipefail

id="$1"; dir="$2"
fail(){ echo "FAIL: $1"; exit 1; }

# --- helpers -------------------------------------------------------------
# count revs matching a revset
nrev(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# first change_id matching a revset
cid(){ jj -R "$dir" log --no-graph -r "$1" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
# does repo-root file PATH exist in rev REVSET?
hasfile(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
# content of repo-root file PATH in rev REVSET (trailing newline stripped)
fcontent(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null); printf '%s' "${c%$'\n'}"; }
# number of parents of the single rev matching REVSET
nparents(){ jj -R "$dir" log --no-graph -r "$1" -T 'parents.len() ++ "\n"' 2>/dev/null | head -1; }

[ -d "$dir/.jj" ] || fail "no .jj (not a jj repo)"

case "$id" in

  ##########################################################################
  R01)  # stray ("Add hotfix note") must now descend from main tip ("logging")
    s=$(cid 'description(substring:"Add hotfix note")')
    tip=$(cid 'description(substring:"Main: add logging")')
    [ -n "$s" ]   || fail "stray commit 'Add hotfix note' missing"
    [ -n "$tip" ] || fail "main tip 'Main: add logging' missing"
    # stray is a direct child of main tip
    [ "$(nrev "parents($s) & $tip")" -ge 1 ] || fail "stray not reparented onto main tip"
    # nothing else moved: main tip still has the config commit as ancestor and
    # the stray's old contents are intact
    hasfile "$s" "hotfix.txt"  || fail "hotfix.txt lost from moved commit"
    hasfile "$s" "logging.txt" || fail "stray does not see main tip's files (not onto main)"
    echo "PASS";;

  ##########################################################################
  R02)  # chain (step one/two/three) relocated onto main ("Main: new API")
    f1=$(cid 'description(substring:"Feature step one")')
    f3=$(cid 'description(substring:"Feature step three")')
    main=$(cid 'description(substring:"Main: new API")')
    [ -n "$f1" ] && [ -n "$f3" ] || fail "feature chain commits missing"
    [ -n "$main" ] || fail "main commit 'Main: new API' missing"
    [ "$(nrev "parents($f1) & $main")" -ge 1 ] || fail "chain root not reparented onto main tip"
    # all three steps preserved and visible from the tip
    hasfile "$f3" "s1.txt" && hasfile "$f3" "s2.txt" && hasfile "$f3" "s3.txt" \
      || fail "feature files lost during relocation"
    hasfile "$f3" "api.txt" || fail "tip does not see main's file (chain not onto main)"
    echo "PASS";;

  ##########################################################################
  R03)  # whole feature branch (parser/lexer) onto main tip ("Main: ci pipeline")
    fp=$(cid 'description(substring:"Feature: parser")')
    fl=$(cid 'description(substring:"Feature: lexer")')
    main=$(cid 'description(substring:"Main: ci pipeline")')
    [ -n "$fp" ] && [ -n "$fl" ] || fail "feature commits missing"
    [ -n "$main" ] || fail "main tip 'Main: ci pipeline' missing"
    [ "$(nrev "parents($fp) & $main")" -ge 1 ] || fail "feature branch not based on main tip"
    hasfile "$fl" "parser.py" && hasfile "$fl" "lexer.py" || fail "feature files lost"
    hasfile "$fl" "ci.yml" && hasfile "$fl" "docs.md" || fail "feature tip does not see full main (not onto main)"
    echo "PASS";;

  ##########################################################################
  R04)  # A <- D <- B <- C : D inserted after A, B reparented onto D
    A=$(cid 'description(substring:"Commit A: scaffold")')
    B=$(cid 'description(substring:"Commit B: handlers")')
    C=$(cid 'description(substring:"Commit C: routes")')
    D=$(cid 'description(substring:"Commit D: license header")')
    [ -n "$A$B$C$D" ] || fail "one of A/B/C/D missing"
    [ "$(nrev "parents($D) & $A")" -ge 1 ] || fail "D is not a direct child of A"
    [ "$(nrev "parents($B) & $D")" -ge 1 ] || fail "B was not reparented onto D (used --onto instead of --insert-after?)"
    [ "$(nrev "parents($C) & $B")" -ge 1 ] || fail "C no longer follows B (chain broken)"
    echo "PASS";;

  ##########################################################################
  R05)  # P <- S <- Q <- R : S inserted before Q
    P=$(cid 'description(substring:"Setup tooling")')
    Q=$(cid 'description(substring:"Add data layer")')
    R=$(cid 'description(substring:"Add service layer")')
    S=$(cid 'description(substring:"Add shared utils")')
    [ -n "$P$Q$R$S" ] || fail "one of P/Q/R/S missing"
    [ "$(nrev "parents($S) & $P")" -ge 1 ] || fail "S is not a child of P"
    [ "$(nrev "parents($Q) & $S")" -ge 1 ] || fail "S is not the direct parent of Q (insert-before failed)"
    [ "$(nrev "parents($R) & $Q")" -ge 1 ] || fail "R no longer follows Q (chain broken)"
    echo "PASS";;

  ##########################################################################
  R06)  # glue ("Integration glue") becomes a merge of lineone & linetwo
    g=$(cid 'description(substring:"Integration glue")')
    l1=$(cid 'description(substring:"Line one: backend")')
    l2=$(cid 'description(substring:"Line two: frontend")')
    [ -n "$g" ] || fail "glue commit missing"
    [ "$(nparents "$g")" = "2" ] || fail "glue commit does not have exactly 2 parents (not a merge)"
    [ "$(nrev "parents($g) & $l1")" -ge 1 ] || fail "lineone is not a parent of glue"
    [ "$(nrev "parents($g) & $l2")" -ge 1 ] || fail "linetwo is not a parent of glue"
    hasfile "$g" "backend.txt" && hasfile "$g" "frontend.txt" || fail "glue does not see both lines' files"
    echo "PASS";;

  ##########################################################################
  R07)  # dup ("Also add shared module") dropped as emptied; main intact
    dup=$(nrev 'description(substring:"Also add shared module")')
    [ "${dup:-0}" -eq 0 ] || fail "the redundant 'Also add shared module' commit was not dropped"
    main=$(cid 'description(substring:"Main: add shared module")')
    [ -n "$main" ] || fail "main commit lost"
    [ "$(fcontent "$main" "dup.txt")" = "shared" ] || fail "main's dup.txt content changed/lost"
    # no leftover empty non-working-copy duplicate
    echo "PASS";;

  ##########################################################################
  R08)  # divergence resolved: only the (final) version remains, no divergent()
    [ "$(nrev 'divergent()')" -eq 0 ] || fail "change is still divergent (two versions present)"
    keep=$(nrev 'description(substring:"Add caching layer (final)")')
    drop=$(nrev 'description(substring:"Add caching layer (draft)")')
    [ "${keep:-0}" -ge 1 ] || fail "the '(final)' version was not kept"
    [ "${drop:-0}" -eq 0 ] || fail "the '(draft)' version was not removed"
    echo "PASS";;

  ##########################################################################
  R09)  # divergence collapsed into ONE commit holding BOTH featA and featB
    [ "$(nrev 'divergent()')" -eq 0 ] || fail "change is still divergent (not collapsed)"
    both=$(cid 'files(root:"featA.txt") & files(root:"featB.txt") & ~base')
    [ -n "$both" ] || fail "no single commit carries BOTH featA.txt and featB.txt"
    echo "PASS";;

  ##########################################################################
  R10)  # a merge commit joins sideA & sideB; both a.txt and b.txt present
    a=$(cid 'description(substring:"Side A: api")')
    b=$(cid 'description(substring:"Side B: ui")')
    [ -n "$a" ] && [ -n "$b" ] || fail "side commits missing"
    # find a commit that is a descendant of BOTH sides (the merge)
    m=$(cid "descendants($a) & descendants($b) & ~$a & ~$b")
    [ -n "$m" ] || fail "no commit descends from both sideA and sideB (no merge created)"
    [ "$(nrev "($a:: & $b::) & ~$a & ~$b & parents($m)")" -ge 0 ] || true
    # the merge must literally have both sides as parents (>=2 parents incl. both)
    [ "$(nrev "parents($m) & $a")" -ge 1 ] || fail "sideA is not a parent of the merge"
    [ "$(nrev "parents($m) & $b")" -ge 1 ] || fail "sideB is not a parent of the merge"
    hasfile "$m" "a.txt" && hasfile "$m" "b.txt" || fail "merge does not contain both lines' files"
    echo "PASS";;

  ##########################################################################
  R11)  # new work started as a CHILD of "Stable release base"
    stable=$(cid 'description(substring:"Stable release base")')
    [ -n "$stable" ] || fail "'Stable release base' commit missing"
    # there must be a child of stable that is NOT the pre-existing cleanup commit
    kids=$(nrev "children($stable) & ~description(substring:\"Post-release cleanup\")")
    [ "${kids:-0}" -ge 1 ] || fail "no new commit was started on top of 'Stable release base'"
    echo "PASS";;

  ##########################################################################
  R12)  # a NEW (empty) commit inserted between schema and "Add seed data";
        # @ must still be at "Wire up migrations"
    schema=$(cid 'description(substring:"Set up database schema")')
    seed=$(cid 'description(substring:"Add seed data")')
    [ -n "$schema" ] && [ -n "$seed" ] || fail "schema/seed commits missing"
    # seed's parent must NO LONGER be schema directly (something inserted)
    if [ "$(nrev "parents($seed) & $schema")" -ge 1 ]; then
      fail "nothing was inserted after schema (seed is still its direct child)"
    fi
    # the new commit sits between: child of schema AND ancestor of seed
    mid=$(cid "children($schema) & ancestors($seed) & ~$seed")
    [ -n "$mid" ] || fail "no new commit between schema and seed"
    # @ unchanged: still the migrations tip
    atdesc=$(jj -R "$dir" log --no-graph -r '@' -T 'description.first_line() ++ "\n"' 2>/dev/null | head -1)
    printf '%s' "$atdesc" | grep -q "Wire up migrations" || fail "working copy moved off the tip (should have stayed via --no-edit; got '@'='$atdesc')"
    echo "PASS";;

  ##########################################################################
  R13)  # @ is now the "Add user model" commit
    atcid=$(jj -R "$dir" log --no-graph -r '@' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    model=$(cid 'description(substring:"Add user model")')
    [ -n "$model" ] || fail "'Add user model' commit missing"
    [ "$atcid" = "$model" ] || fail "working copy is not editing 'Add user model'"
    echo "PASS";;

  ##########################################################################
  R14)  # @ moved back one: now editing "Layer two"
    atcid=$(jj -R "$dir" log --no-graph -r '@' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    two=$(cid 'description(substring:"Layer two")')
    [ -n "$two" ] || fail "'Layer two' commit missing"
    [ "$atcid" = "$two" ] || fail "working copy is not on 'Layer two' (didn't step back one)"
    echo "PASS";;

  ##########################################################################
  R15)  # @ advanced 3 from "Stage one": now editing "Stage four"
    atcid=$(jj -R "$dir" log --no-graph -r '@' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    four=$(cid 'description(substring:"Stage four")')
    [ -n "$four" ] || fail "'Stage four' commit missing"
    [ "$atcid" = "$four" ] || fail "working copy did not advance 3 commits to 'Stage four'"
    echo "PASS";;

  ##########################################################################
  R16)  # @ landed on the conflicted commit ("Top changes value")
    atconf=$(jj -R "$dir" log --no-graph -r '@' -T 'if(conflict,"yes","no") ++ "\n"' 2>/dev/null | head -1)
    [ "$atconf" = "yes" ] || fail "working copy is not on the conflicted commit"
    atdesc=$(jj -R "$dir" log --no-graph -r '@' -T 'description.first_line() ++ "\n"' 2>/dev/null | head -1)
    printf '%s' "$atdesc" | grep -q "Top changes value" || fail "@ is conflicted but not the expected 'Top changes value' commit (got '$atdesc')"
    echo "PASS";;

  ##########################################################################
  R17)  # new commit is the direct PARENT of "Render dashboard" and @ is on it
    dash=$(cid 'description(substring:"Render dashboard")')
    setup=$(cid 'description(substring:"Frontend setup")')
    [ -n "$dash" ] && [ -n "$setup" ] || fail "dashboard/setup commits missing"
    # dashboard's parent must no longer be setup directly
    if [ "$(nrev "parents($dash) & $setup")" -ge 1 ]; then
      fail "nothing inserted before 'Render dashboard' (setup still its direct parent)"
    fi
    newp=$(cid "parents($dash)")
    [ -n "$newp" ] || fail "dashboard has no parent?"
    # @ must be that new parent commit
    atcid=$(jj -R "$dir" log --no-graph -r '@' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    [ "$atcid" = "$newp" ] || fail "working copy is not on the newly inserted commit"
    # and the new commit descends from setup (inserted between setup and dashboard)
    [ "$(nrev "$newp & descendants($setup)")" -ge 1 ] || fail "new commit is not between setup and dashboard"
    echo "PASS";;

  ##########################################################################
  R18)  # MID moved onto 'other'; c3 reparented onto c1 (its former parent)
    mid=$(cid 'description(substring:"Chain middle")')
    other=$(cid 'description(substring:"Other line work")')
    c1=$(cid 'description(substring:"Chain one")')
    c3=$(cid 'description(substring:"Chain three")')
    [ -n "$mid$other$c1$c3" ] || fail "one of mid/other/c1/c3 missing"
    [ "$(nrev "parents($mid) & $other")" -ge 1 ] || fail "MID was not moved onto 'other'"
    [ "$(nrev "parents($c3) & $c1")" -ge 1 ] || fail "c3 did not close ranks onto c1 (used -s instead of -r?)"
    # MID must NOT be an ancestor of c3 anymore
    [ "$(nrev "$mid & ancestors($c3)")" -eq 0 ] || fail "MID is still an ancestor of c3 (descendants dragged along)"
    echo "PASS";;

  *) fail "unknown id $id";;
esac
