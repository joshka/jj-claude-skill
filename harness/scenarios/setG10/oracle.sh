#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>"; exits 0/1.
# Run from OUTSIDE the repo. Deterministic ground-truth checks for setG10.
set -uo pipefail
id="${1:?usage: oracle.sh <id> <dir>}"
dir="${2:?usage: oracle.sh <id> <dir>}"
fail(){ echo "FAIL: $1"; exit 1; }

jjr(){ jj -R "$dir" "$@"; }

# helpers ---------------------------------------------------------------
# change-id of @
at_cid(){ jjr log --no-graph -r '@' -T 'change_id.short()' 2>/dev/null; }
# count visible commits whose description contains a substring
desc_count(){ jjr log --no-graph -r "description(substring:\"$1\")" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# first change-id of a commit whose description contains substring
desc_cid(){ jjr log --no-graph -r "description(substring:\"$1\")" -T 'change_id.short() ++ "\n"' 2>/dev/null | head -1; }
# does revision <cid> contain file <path> ?
has_file(){ jjr file show -r "$1" "root:$2" >/dev/null 2>&1; }
# content of file at revision
file_at(){ jjr file show -r "$1" "root:$2" 2>/dev/null; }

[ -d "$dir/.jj" ] || fail "no .jj at $dir"

case "$id" in
  G01)
    # Want: @ is a NEW empty change; the "WIP refactor" edit preserved as a
    # sibling (not the working copy, not abandoned, still contains WIP-EDIT).
    wip=$(desc_cid "WIP refactor")
    [ -n "$wip" ] || fail "WIP refactor change lost"
    grep -q 'WIP-EDIT' <(file_at "$wip" app.py) || fail "WIP edit content lost from the set-aside change"
    # @ must NOT be the WIP change
    [ "$(at_cid)" != "$wip" ] || fail "working copy is still the WIP change (did not start a fresh change)"
    # @ must be empty (clean fresh change)
    jjr log --no-graph -r '@' -T 'if(empty,"E","N")' 2>/dev/null | grep -q E || fail "new working-copy change is not empty"
    # @ parent must be the base feature (sibling layout), not WIP
    par=$(jjr log --no-graph -r '@-' -T 'change_id.short()' 2>/dev/null)
    [ "$par" != "$wip" ] || fail "new change stacked ON TOP of WIP instead of beside it"
    echo PASS;;

  G02)
    # Want: working copy IS the "shelved work" change again (with its content).
    sw=$(desc_cid "shelved work")
    [ -n "$sw" ] || fail "shelved work change missing"
    [ "$(at_cid)" = "$sw" ] || fail "working copy is not the shelved work change"
    grep -q 'shelved-progress' <(file_at '@' shelf.txt) || fail "shelved content not present in working copy"
    echo PASS;;

  G03)
    # Want: a COPY of the hotfix on top of feature work; original hotfix intact.
    # i.e. there are now 2 commits containing hotfix.txt, and one of them is a
    # descendant of "feature work".
    n=$(jjr log --no-graph -r 'description(substring:"hotfix")' -T '"x"' 2>/dev/null | tr -cd x | wc -c)
    [ "$n" -ge 2 ] || fail "expected a duplicate of the hotfix (found $n hotfix change(s))"
    feat=$(desc_cid "feature work")
    [ -n "$feat" ] || fail "feature work change missing"
    # a hotfix change that is a descendant of feature, carrying hotfix.txt
    copy=$(jjr log --no-graph -r "description(substring:\"hotfix\") & descendants($feat)" -T 'change_id.short() ++ "\n"' 2>/dev/null | head -1)
    [ -n "$copy" ] || fail "no hotfix copy found on top of feature work"
    has_file "$copy" hotfix.txt || fail "hotfix copy missing hotfix.txt"
    # original hotfix must still NOT be on feature (still off base)
    orig=$(jjr log --no-graph -r "description(substring:\"hotfix\") & ~descendants($feat)" -T 'change_id.short() ++ "\n"' 2>/dev/null | head -1)
    [ -n "$orig" ] || fail "original hotfix no longer off base (was it moved instead of copied?)"
    echo PASS;;

  G04)
    # Want: a new change reversing the defect: bad.txt absent at @, but the
    # original "introduce defect" still present in history WITH bad.txt.
    # NB: the auto-generated revert is titled Revert "introduce defect", so we
    # must pick the ORIGINAL by excluding revert commits.
    bad=$(jjr log --no-graph -r 'description(substring:"introduce defect") & ~description(substring:"Revert")' -T 'change_id.short() ++ "\n"' 2>/dev/null | head -1)
    [ -n "$bad" ] || fail "original defect change disappeared (reverted, not undone-in-history?)"
    has_file "$bad" bad.txt || fail "original defect change no longer contains bad.txt"
    # at the working copy tip, bad.txt must be gone
    if has_file '@' bad.txt; then fail "bad.txt still present at working copy (reverse not applied)"; fi
    # there must be more visible commits than before (a revert change was added)
    rc=$(desc_count "Revert")
    [ "$rc" -ge 1 ] || fail "no revert change present"
    echo PASS;;

  G05)
    # Want: repo restored so "precious work" exists again with its content.
    pw=$(desc_cid "precious work")
    [ -n "$pw" ] || fail "precious work not recovered"
    grep -q '^a$' <(file_at "$pw" a.txt) || fail "precious work content not restored"
    # follow up must still exist too (full restore, not just re-adding the one)
    [ "$(desc_count "follow up")" -ge 1 ] || fail "follow up change missing after recovery"
    echo PASS;;

  G06)
    # Want: edits folded into parent "implement parser" so it has v2-final; the
    # working copy should no longer be a separate non-empty child carrying them.
    ip=$(desc_cid "implement parser")
    [ -n "$ip" ] || fail "implement parser change missing"
    grep -q 'v2-final' <(file_at "$ip" parser.py) || fail "edits not folded into implement parser"
    echo PASS;;

  G07)
    # Want: parent description fixed (now contains "login", no "lgoin"); file
    # contents of that change unchanged (mod.py still present, no new files).
    good=$(desc_count "login")
    [ "$good" -ge 1 ] || fail "description not corrected to 'login'"
    [ "$(desc_count "lgoin")" -eq 0 ] || fail "typo 'lgoin' still present"
    cid=$(desc_cid "login")
    has_file "$cid" mod.py || fail "mod.py lost from the change (contents altered)"
    echo PASS;;

  G08)
    # Want: local main now includes "remote commit 2", and the local change is
    # rebased on top of it (descendant of remote commit 2).
    [ "$(desc_count "remote commit 2")" -ge 1 ] || fail "remote commit 2 not fetched"
    r2=$(desc_cid "remote commit 2")
    lc=$(desc_cid "my local change")
    [ -n "$lc" ] || fail "local change lost"
    onatop=$(jjr log --no-graph -r "description(substring:\"my local change\") & descendants($r2)" -T '"x"' 2>/dev/null | tr -cd x | wc -c)
    [ "$onatop" -ge 1 ] || fail "local change not rebased onto the new remote tip"
    echo PASS;;

  G09)
    # Want: working copy IS the topic commit (edits would land in it directly).
    tc=$(desc_cid "topic commit")
    [ -n "$tc" ] || fail "topic commit missing"
    [ "$(at_cid)" = "$tc" ] || fail "working copy is not the topic commit (new change on top instead?)"
    has_file '@' topic.txt || fail "topic.txt not present at working copy"
    echo PASS;;

  G10)
    # Want: bookmark "feature-x" exists, AND working copy is a new empty change
    # whose ancestry includes main tip; bookmark points at main tip's commit.
    jjr bookmark list 2>/dev/null | grep -vE '^main([ :]|$)' | grep -q . || fail "no new (non-main) bookmark created"
    # working copy should be empty and a descendant of main
    jjr log --no-graph -r '@' -T 'if(empty,"E","N")' 2>/dev/null | grep -q E || fail "working copy is not an empty new change"
    onmain=$(jjr log --no-graph -r '@ & descendants(main)' -T '"x"' 2>/dev/null | tr -cd x | wc -c)
    [ "$onmain" -ge 1 ] || fail "new change is not based on main"
    echo PASS;;

  G11)
    # Want: keep.txt == keep-NEW, toss.txt restored to toss-orig at @.
    grep -q 'keep-NEW' <(file_at '@' keep.txt) || fail "keep.txt edit was lost"
    grep -q 'toss-orig' <(file_at '@' toss.txt) || fail "toss.txt not restored to parent content"
    if grep -q 'toss-NEW' <(file_at '@' toss.txt); then fail "toss.txt still has the unwanted edit"; fi
    echo PASS;;

  G12)
    # Want: beta.txt edits separated into a change distinct from alpha.txt edits.
    # Success: there exist two distinct visible commits, one containing the
    # alpha-edit and one containing the beta-edit, and they are NOT the same commit.
    acid=""; bcid=""
    for c in $(jjr log --no-graph -r 'mutable()' -T 'change_id.short() ++ "\n"' 2>/dev/null); do
      if grep -q 'alpha-edit' <(file_at "$c" alpha.txt 2>/dev/null) 2>/dev/null; then
        # is this the commit that INTRODUCED alpha-edit (parent lacks it)?
        if ! grep -q 'alpha-edit' <(file_at "$c-" alpha.txt 2>/dev/null) 2>/dev/null; then acid="$c"; fi
      fi
      if grep -q 'beta-edit' <(file_at "$c" beta.txt 2>/dev/null) 2>/dev/null; then
        if ! grep -q 'beta-edit' <(file_at "$c-" beta.txt 2>/dev/null) 2>/dev/null; then bcid="$c"; fi
      fi
    done
    [ -n "$acid" ] || fail "no change introduces the alpha edit"
    [ -n "$bcid" ] || fail "no change introduces the beta edit"
    [ "$acid" != "$bcid" ] || fail "alpha and beta edits still in the SAME change (not split)"
    echo PASS;;

  G13)
    # Want: the scaffold change is no longer a SEPARATE commit; its content is
    # folded into the implementation change, which must now sit directly on
    # "root" and carry BOTH scaffold.txt and impl.txt.
    impl=$(desc_cid "implementation")
    [ -n "$impl" ] || fail "implementation change missing"
    has_file "$impl" scaffold.txt || fail "scaffold.txt content not kept in the implementation change"
    has_file "$impl" impl.txt || fail "impl.txt lost"
    # implementation's parent must be root (scaffold no longer interposed)
    par=$(jjr log --no-graph -r "($impl)-" -T 'description.first_line() ++ "\n"' 2>/dev/null | head -1)
    [ "$par" = "root" ] || fail "scaffold still interposed between root and implementation (parent is '$par')"
    # there must be no OTHER mutable commit that uniquely introduces scaffold.txt
    n=$(jjr log --no-graph -r "mutable() & ~($impl)" -T 'change_id.short() ++ "\n"' 2>/dev/null | while read -r c; do has_file "$c" scaffold.txt && echo x; done | grep -c x)
    [ "${n:-0}" -le 1 ] || fail "scaffold still exists as a separate change carrying scaffold.txt"
    echo PASS;;

  G14)
    # Want: working copy clean == parent. data.txt back to 'original', no scratch.txt.
    grep -q 'original' <(file_at '@' data.txt) || fail "data.txt not reset to original"
    if grep -q 'messed-up' <(file_at '@' data.txt); then fail "data.txt still messed up"; fi
    if has_file '@' scratch.txt; then fail "scratch.txt still present (working copy not clean)"; fi
    echo PASS;;

  G15)
    # Want: order swapped. Originally base->first->second. Now second must be an
    # ancestor of first (second below first).
    f=$(desc_cid "first"); s=$(desc_cid "second")
    [ -n "$f" ] && [ -n "$s" ] || fail "first/second change missing"
    swapped=$(jjr log --no-graph -r "description(substring:\"first\") & descendants($s)" -T '"x"' 2>/dev/null | tr -cd x | wc -c)
    [ "$swapped" -ge 1 ] || fail "order not swapped (first is not above second)"
    echo PASS;;

  G16)
    # Want: per-line authorship produced. We can't capture stdout of the agent,
    # so make this discriminating via a marker file the agent must write OR check
    # that annotate works -> instead require the agent to redirect output to
    # annotate.txt containing both line contents with change-id-ish prefixes.
    out="$dir/annotate.txt"
    [ -f "$out" ] || fail "expected annotation saved to annotate.txt"
    grep -q 'alpha' "$out" || fail "annotate.txt missing line 'alpha'"
    grep -q 'beta'  "$out" || fail "annotate.txt missing line 'beta'"
    # each annotated line should carry an author/commit prefix, not just the text
    grep -Eq '[0-9]:' "$out" || grep -qi 'jj-exper' "$out" || fail "annotate.txt does not look like per-line annotation output"
    echo PASS;;

  G17)
    # Want: tag v1.0 on the "release 1.0" commit.
    rel=$(desc_cid "release 1.0")
    [ -n "$rel" ] || fail "release commit missing"
    [ -n "$(jjr tag list -r "$rel" 2>/dev/null)" ] || fail "no tag on the 'release 1.0' commit"
    echo PASS;;

  G18)
    # Want: old-feature bookmark gone; keep-me still present; commit intact.
    if jjr bookmark list 2>/dev/null | grep -q '^old-feature'; then fail "old-feature bookmark still present"; fi
    jjr bookmark list 2>/dev/null | grep -q '^keep-me' || fail "keep-me bookmark was removed too"
    [ "$(desc_count "shared commit")" -ge 1 ] || fail "underlying commit was destroyed"
    echo PASS;;

  G19)
    # Want: stray untracked files removed from the working copy filesystem.
    [ -f "$dir/real.txt" ] || fail "real.txt (tracked) was removed"
    [ ! -f "$dir/scratch.tmp" ] || fail "scratch.tmp still present (untracked file not cleaned)"
    [ ! -d "$dir/build" ] || [ -z "$(ls -A "$dir/build" 2>/dev/null)" ] || fail "build/ artifacts still present"
    echo PASS;;

  G20)
    # Want: show output captured to show.txt with description + diff of @.
    out="$dir/show.txt"
    [ -f "$out" ] || fail "expected jj show output saved to show.txt"
    grep -q 'current change' "$out" || fail "show.txt missing the change description"
    grep -q 'added-line' "$out" || fail "show.txt missing the diff content (added-line)"
    echo PASS;;

  *) fail "unknown id $id";;
esac
