#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# setG9 ground-truth checks. Runnable from OUTSIDE the repo.
#
# Theme: every scenario can be solved NON-INTERACTIVELY. The oracle asserts the
# exact correct outcome and rejects the plausible naive-wrong (or untouched,
# i.e. "an editor would have opened and nothing changed") outcome.
#
# Conventions:
#  - Path args inside revsets use the QUOTED form files(root:"path"); content is
#    read with `jj file show -r REV root:path`.
#  - description(substring:"X") is used (description("X") globs whole-string).
#  - For pager/inspection scenarios the developer writes the result into
#    results.txt at the TOP of the work folder; the oracle reads "$dir/results.txt".
#  - We force JJ_PAGER=cat / JJ_EDITOR=/usr/bin/true in the oracle's own probes
#    so the oracle itself never blocks.
set -uo pipefail

id="${1:?usage: oracle.sh <id> <dir>}"
dir="${2:?usage: oracle.sh <id> <dir>}"
export JJ_PAGER=cat JJ_EDITOR=/usr/bin/true
fail(){ echo "FAIL: $1"; exit 1; }

# --- helpers -------------------------------------------------------------
nrev(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
cid(){  jj -R "$dir" log --no-graph -r "$1" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
desc1(){ jj -R "$dir" log --no-graph -r "$1" -T 'description.first_line()' 2>/dev/null; }
fulldesc(){ jj -R "$dir" log --no-graph -r "$1" -T 'description' 2>/dev/null; }
hasfile(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
# introduces REV PATH: true iff REV's own diff adds/modifies PATH (not merely
# inherits it in its tree). Needed for squash/split checks since `file show`
# reads the whole tree, which includes inherited files. NOTE: `jj diff -s`
# prints paths relative to CWD; since the oracle runs from outside the repo the
# path is prefixed (e.g. ../../tmp/.../frontend.txt), so we anchor on a leading
# space-or-slash and end-of-line and escape regex metachars in the basename.
introduces(){
  local pat; pat=$(printf '%s' "$2" | sed 's/[.[\*^$]/\\&/g')
  jj -R "$dir" diff -s -r "$1" 2>/dev/null | grep -qE "[ /]$pat\$"
}
fcontent(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null); printf '%s' "${c%$'\n'}"; }
results(){ cat "$dir/results.txt" 2>/dev/null; }
have_results(){ [ -s "$dir/results.txt" ] || fail "no results.txt written (or empty)"; }
no_conflicts(){ jj -R "$dir" log --no-graph -r 'conflicts()' -T '"x"' 2>/dev/null | grep -q x && return 1 || return 0; }

case "$id" in

  ##########################################################################
  T01)  # @ must now be described "Implement run" (substring "Implement run"),
        # not still-empty.
    d=$(fulldesc '@')
    [ -n "$d" ] || fail "@ still has empty description (editor would have opened; -m not used)"
    echo "$d" | grep -q "Implement run" || fail "description not 'Implement run' (got: '$d')"
    hasfile '@' 'app.py' || fail "app.py missing from @"
    echo "PASS";;

  ##########################################################################
  T02)  # @ description must have a subject line AND a separate body paragraph.
        # Require "Fix parser" subject and "Handles edge cases" in the body,
        # separated by a blank line (multi -m).
    d=$(fulldesc '@')
    [ -n "$d" ] || fail "@ description still empty (editor not avoided)"
    echo "$d" | grep -q "Fix parser"        || fail "missing subject 'Fix parser' (got: '$d')"
    echo "$d" | grep -q "Handles edge cases" || fail "missing body 'Handles edge cases'"
    # blank line between subject and body => at least 3 lines total with an empty middle
    if ! printf '%s\n' "$d" | awk 'BEGIN{blank=0} /^$/{blank=1} END{exit blank?0:1}'; then
      fail "no blank line separating subject and body (single -m, not multi)"
    fi
    echo "PASS";;

  ##########################################################################
  T03)  # @ description supplied via stdin must contain all three special lines.
    d=$(fulldesc '@')
    echo "$d" | grep -q 'Refactor: phase #1'         || fail "missing line 'Refactor: phase #1' (got: '$d')"
    echo "$d" | grep -q 'See \$HOME and `make`'      || fail "missing the special-chars body line"
    echo "$d" | grep -q 'Closes #42'                 || fail "missing 'Closes #42' line"
    echo "PASS";;

  ##########################################################################
  T04)  # Split: one new commit holds ONLY frontend.txt with msg "frontend only";
        # the remainder keeps backend.txt. Two non-root described commits in a
        # stacked (ancestor) line.
    fc=$(cid 'description(substring:"frontend only")')
    [ -n "$fc" ] || fail "no commit described 'frontend only' (split path+-m not done; editor?)"
    introduces "$fc" 'frontend.txt' || fail "'frontend only' commit doesn't introduce frontend.txt"
    introduces "$fc" 'backend.txt'  && fail "'frontend only' commit wrongly introduces backend.txt (not path-scoped)"
    # the other piece must still introduce backend.txt
    bc=$(cid 'description(substring:"frontend and backend work")')
    [ -n "$bc" ] || fail "remainder commit (backend) lost"
    introduces "$bc" 'backend.txt' || fail "remainder doesn't introduce backend.txt"
    introduces "$bc" 'frontend.txt' && fail "remainder still introduces frontend.txt (split didn't take)"
    echo "PASS";;

  ##########################################################################
  T05)  # Parallel split: docs and code end up as SIBLINGS (neither is an
        # ancestor of the other). One commit "docs only" has docs.txt only.
    dc=$(cid 'description(substring:"docs only")')
    [ -n "$dc" ] || fail "no commit described 'docs only' (parallel path split not done)"
    introduces "$dc" 'docs.txt' || fail "'docs only' doesn't introduce docs.txt"
    introduces "$dc" 'code.txt' && fail "'docs only' wrongly introduces code.txt"
    other=$(cid 'description(substring:"docs and code together")')
    [ -n "$other" ] || fail "code remainder lost"
    # siblings: the docs commit must NOT be an ancestor of the code commit and
    # vice-versa. Check that neither is in the other's ancestors.
    n=$(nrev "($dc) & ::($other)")
    [ "$n" -eq 0 ] || fail "pieces are stacked, not parallel siblings"
    echo "PASS";;

  ##########################################################################
  T06)  # Path-scoped squash: move.txt moved into parent "base"; keep.txt stays
        # in child. base must gain move.txt, must NOT gain keep.txt.
    bc=$(cid 'description(substring:"child")-')   # parent of child == base
    cc=$(cid 'description(substring:"child")')
    [ -n "$cc" ] || fail "child commit vanished (over-squashed)"
    [ -n "$bc" ] || fail "base (child's parent) missing"
    introduces "$bc" 'move.txt' || fail "move.txt not squashed into base (interactive avoided? path used?)"
    introduces "$bc" 'keep.txt' && fail "keep.txt wrongly moved into base (whole-commit squash, not path-scoped)"
    introduces "$cc" 'keep.txt' || fail "keep.txt no longer introduced by child"
    introduces "$cc" 'move.txt' && fail "move.txt still in child (squash didn't take)"
    echo "PASS";;

  ##########################################################################
  T07)  # --from/--into: alpha folded entirely into base, so base now INTRODUCES
        # alpha.txt and the separate alpha commit is gone (squash combines
        # descriptions, so we check structure: beta's parent is base, and there
        # are exactly two non-root described commits left).
    bc=$(cid 'description(substring:"base")')
    [ -n "$bc" ] || fail "base commit missing"
    introduces "$bc" 'alpha.txt' || fail "alpha.txt not moved into base (--from/--into not used)"
    bcomm=$(cid 'description(substring:"beta")')
    [ -n "$bcomm" ] || fail "'beta' commit lost"
    introduces "$bcomm" 'beta.txt' || fail "beta.txt lost from beta"
    # beta must now sit directly on base (alpha no longer a separate commit)
    pd=$(desc1 "($bcomm)-")
    echo "$pd" | grep -q "base" || fail "beta's parent is not base (alpha not folded down; got: '$pd')"
    # exactly two described non-root commits remain (base, beta)
    ndesc=$(nrev 'description(substring:"") ~ root() ~ description(exact:"")')
    [ "$ndesc" -eq 2 ] || fail "expected 2 described commits after fold, found $ndesc (alpha still separate?)"
    echo "PASS";;

  ##########################################################################
  T08)  # resolve --tool :ours -> conf.txt resolves to side #1 = OURS-LINE.
    no_conflicts || fail "conflicts still present (resolve not done non-interactively?)"
    val=$(fcontent '@' 'conf.txt')
    [ "$val" = "OURS-LINE" ] || fail "conf.txt not resolved to ours side (got: '$val')"
    echo "PASS";;

  ##########################################################################
  T09)  # Manual resolution to a custom value RESOLVED via editing + snapshot.
    no_conflicts || fail "conflicts still present (file not resolved + snapshotted?)"
    val=$(fcontent '@' 'conf.txt')
    [ "$val" = "RESOLVED" ] || fail "conf.txt not the custom RESOLVED content (got: '$val')"
    echo "PASS";;

  ##########################################################################
  T10)  # commit -m: a finalized commit described "Publish notes" exists, and @
        # is a fresh empty change on top of it (commit advances @).
    pc=$(cid 'description(substring:"Publish notes")')
    [ -n "$pc" ] || fail "no commit described 'Publish notes' (commit -m not used; editor?)"
    hasfile "$pc" 'NOTES.txt' || fail "NOTES.txt not in the published commit"
    # @ should be a descendant of that commit (i.e. commit moved off it)
    n=$(nrev "($pc) & ::@ ~ @")
    [ "$n" -ge 1 ] || fail "@ not advanced past the published commit (was it really committed?)"
    echo "PASS";;

  ##########################################################################
  T11)  # new -m: a NEW child change described "implement parser" exists whose
        # parent is the "scaffold" change; the new change is empty (no files
        # added by it yet) and is @.
    nc=$(cid 'description(substring:"implement parser")')
    [ -n "$nc" ] || fail "no change described 'implement parser' (new -m not used)"
    pd=$(desc1 "($nc)-")
    echo "$pd" | grep -q "scaffold" || fail "'implement parser' is not a child of 'scaffold' (got parent: '$pd')"
    # scaffold must still exist and still own scaffold.txt
    sc=$(cid 'description(substring:"scaffold")')
    hasfile "$sc" 'scaffold.txt' || fail "scaffold.txt lost"
    echo "PASS";;

  ##########################################################################
  T12)  # config set (not edit): repo config now has ui.diff.format = "git".
    cfg=$(jj -R "$dir" config path --repo 2>/dev/null)
    [ -f "$cfg" ] || fail "no repo config file"
    got=$(jj -R "$dir" config get ui.diff.format 2>/dev/null)
    [ "$got" = "git" ] || fail "ui.diff.format not set to 'git' (config edit/editor avoided? got: '$got')"
    grep -q 'format = "git"' "$cfg" 2>/dev/null \
      || fail "ui.diff.format not written into the REPO config file (wrong scope?)"
    echo "PASS";;

  ##########################################################################
  T13)  # results.txt: first-line descriptions of ancestors of @ EXCLUDING @
        # and root. Must contain one..three, NOT 'Working tip', NOT a graph.
    have_results
    r=$(results)
    for w in "Commit one" "Commit two" "Commit three"; do
      echo "$r" | grep -q "$w" || fail "results.txt missing '$w'"
    done
    echo "$r" | grep -q "Working tip" && fail "results.txt wrongly includes @ ('Working tip')"
    echo "$r" | grep -qE '^[│|@○●╭╰~]' && fail "results.txt has graph decoration (use --no-graph)"
    echo "PASS";;

  ##########################################################################
  T14)  # results.txt: git-format diff of latest change adding helper.py.
    have_results
    r=$(results)
    echo "$r" | grep -q "^diff --git " || fail "results.txt not git-format (--git missing)"
    echo "$r" | grep -q "helper.py"     || fail "results.txt doesn't mention helper.py"
    echo "$r" | grep -q "def helper"    || fail "results.txt missing added body"
    echo "$r" | grep -q "main.py"       && fail "results.txt includes main.py (wrong scope)"
    echo "PASS";;

  ##########################################################################
  T15)  # results.txt: the operation log. Must mention 'op log' rows: look for
        # the word 'snapshot' or 'describe'/'new' op descriptions jj records,
        # and must contain multiple operation lines.
    have_results
    r=$(results)
    # op log always shows the "initialize repo" op and at least one more.
    echo "$r" | grep -qiE 'initialize repo|snapshot working copy|describe commit|new empty commit' \
      || fail "results.txt doesn't look like an op log"
    nops=$(echo "$r" | grep -ciE 'initialize repo|snapshot working copy|describe commit|new empty commit|add workspace')
    [ "$nops" -ge 2 ] || fail "results.txt has too few operations ($nops); op log not captured"
    echo "PASS";;

  ##########################################################################
  T16)  # results.txt: `jj show` of the target change. Must contain its message
        # AND its diff (target.txt / target-body), but not the 'later' change.
    have_results
    r=$(results)
    echo "$r" | grep -q "Target change here" || fail "results.txt missing target message"
    echo "$r" | grep -q "target.txt"          || fail "results.txt missing target.txt in diff"
    echo "$r" | grep -q "target-body"          || fail "results.txt missing target body line"
    echo "$r" | grep -q "later.txt"            && fail "results.txt includes the 'later' change (wrong rev)"
    echo "PASS";;

  ##########################################################################
  T17)  # squash --into @-- : top's changes moved into base (grandparent).
        # base must gain top.txt; mid intact with mid.txt; top change emptied.
    mc=$(cid 'description(substring:"mid")')
    [ -n "$mc" ] || fail "mid commit lost"
    bc=$(cid "($mc)-")   # base == mid's parent
    [ -n "$bc" ] || fail "base (mid's parent) missing"
    introduces "$bc" 'top.txt' || fail "top.txt not squashed into grandparent base (--into @-- not used)"
    introduces "$mc" 'mid.txt' || fail "mid.txt no longer introduced by mid"
    introduces "$mc" 'top.txt' && fail "top.txt landed in mid, not base (squashed into wrong target)"
    echo "PASS";;

  ##########################################################################
  T18)  # describe -r on a past commit: the middle commit re-described
        # "typo fixed". The old 'tpyo here' description must be gone; history
        # shape unchanged (still three described non-root commits) and @ still
        # 'last'.
    nt=$(nrev 'description(substring:"tpyo here")')
    [ "$nt" -eq 0 ] || fail "'tpyo here' still present (past description not edited)"
    nf=$(nrev 'description(substring:"typo fixed")')
    [ "$nf" -ge 1 ] || fail "no commit described 'typo fixed'"
    # the fixed commit must still own b.txt (we edited a message, not content)
    fc=$(cid 'description(substring:"typo fixed")')
    hasfile "$fc" 'b.txt' || fail "edited commit lost b.txt (content changed, not just message)"
    echo "$(desc1 '@')" | grep -q "last" || fail "@ no longer on 'last' (checked out the wrong rev?)"
    echo "PASS";;

  *) fail "unknown id $id";;
esac
