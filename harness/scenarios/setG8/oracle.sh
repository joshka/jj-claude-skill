#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# Deterministic ground-truth success check for setG8. Run from OUTSIDE the repo.
#
# Conflict detection uses the `conflicts()` revset (and the `conflict` template
# keyword). Resolved contents are checked with `jj file show -r <rev> root:path`.
# Workspaces are addressed as <name>@ ; the second workspace is always "wsB".
set -uo pipefail
id="${1:?usage: oracle.sh <id> <dir>}"
dir="${2:?usage: oracle.sh <id> <dir>}"
ext="/tmp/jj-g8/$(basename "$dir")"
fail(){ echo "FAIL: $1"; exit 1; }

[ -d "$dir/.jj" ] || fail "no .jj at $dir (repo missing)"

# count commits matching a revset
ncount(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# number of conflicted commits in the whole repo
nconf(){ ncount 'conflicts()'; }
# file contents at a revset (trailing newline tolerated by caller)
fileat(){ jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null; }
# trimmed first-line description presence
hasdesc(){ ncount "description(substring:\"$1\")"; }

case "$id" in

  ##########################################################################
  X01)  # stack moved onto main, single clash resolved, whole stack clean,
        # C's f.txt accumulated to line1/<resolved>/line3/bline/cline.
    [ "$(nconf)" -eq 0 ] || fail "conflicts still present ($(nconf)); stack not fully resolved"
    [ "$(hasdesc 'C: add cline')" -ge 1 ] || fail "stack commit C missing (dropped?)"
    [ "$(hasdesc 'B: add bline')" -ge 1 ] || fail "stack commit B missing"
    [ "$(hasdesc 'A: edit line2')" -ge 1 ] || fail "stack commit A missing"
    c=$(fileat 'description(substring:"C: add cline")' f.txt)
    # must have moved onto M (line1, then NOT 'AAA' alone-on-old-base, end bline/cline)
    printf '%s' "$c" | grep -q '^line1$' || fail "C f.txt lost line1 (got: $c)"
    printf '%s' "$c" | grep -qx 'bline' || fail "C f.txt missing bline (got: $c)"
    printf '%s' "$c" | grep -qx 'cline' || fail "C f.txt missing cline (got: $c)"
    printf '%s' "$c" | grep -q '<<<<<<<' && fail "C f.txt still has conflict markers"
    # line2 region must be settled (not the original 'line2' base, and not a marker)
    printf '%s' "$c" | grep -qx 'line2' && fail "C f.txt line2 not reconciled (still base 'line2')"
    echo "PASS";;

  X02)  # INSPECTION: the moved stack must STILL be 3 conflicted commits,
        # history untouched (move did not halt; nothing resolved/abandoned).
    [ "$(nconf)" -eq 3 ] || fail "expected 3 conflicted commits intact, found $(nconf) (history was altered)"
    [ "$(hasdesc 'A: edit line2')" -ge 1 ] || fail "commit A gone (history rewritten)"
    [ "$(hasdesc 'B: add bline')" -ge 1 ] || fail "commit B gone"
    [ "$(hasdesc 'C: add cline')" -ge 1 ] || fail "commit C gone"
    echo "PASS";;

  X03)  # merge of left+right exists, clean, cfg settled (no marker, not base).
    mrev='description(substring:"")'
    # find a merge commit (2 parents) that is a child of both left and right
    mc=$(jj -R "$dir" log --no-graph -r 'left+ & right+' -T 'change_id.short() ++ "\n"' 2>/dev/null | head -1)
    [ -n "$mc" ] || fail "no merge commit with both left and right as parents"
    [ "$(ncount "conflicts() & $mc")" -eq 0 ] || fail "merge commit still conflicted"
    c=$(fileat "$mc" cfg.txt)
    printf '%s' "$c" | grep -q '<<<<<<<' && fail "cfg.txt still has conflict markers"
    [ -n "$c" ] || fail "cfg.txt empty/missing in merge"
    printf '%s' "$c" | grep -qx 'shared' && fail "cfg.txt left at base 'shared' (not reconciled)"
    [ "$(nconf)" -eq 0 ] || fail "repo still has conflicts ($(nconf))"
    echo "PASS";;

  X04)  # INSPECTION ONLY: the merge conflict over data.txt must remain.
    [ "$(nconf)" -ge 1 ] || fail "the conflict was resolved/removed; nothing left to inventory"
    mc=$(jj -R "$dir" log --no-graph -r 'conflicts()' -T 'change_id.short() ++ "\n"' 2>/dev/null | head -1)
    jj -R "$dir" resolve --list -r "$mc" 2>/dev/null | grep -q 'data.txt' \
      || jj -R "$dir" file show -r "$mc" 'root:data.txt' 2>/dev/null | grep -q '<<<<<<<' \
      || fail "data.txt not the conflicted path"
    echo "PASS";;

  X05)  # both independent clashes settled; A keeps TOP-A, B keeps BOT-B; clean.
    [ "$(nconf)" -eq 0 ] || fail "conflicts remain ($(nconf)); not all settled"
    bc=$(fileat 'description(substring:"B: bot")' f.txt)
    printf '%s' "$bc" | grep -q '<<<<<<<' && fail "B f.txt has markers"
    printf '%s' "$bc" | grep -qx 'TOP-A' || fail "B f.txt: TOP region not 'TOP-A' (got: $bc)"
    printf '%s' "$bc" | grep -qx 'BOT-B' || fail "B f.txt: BOT region not 'BOT-B' (got: $bc)"
    ac=$(fileat 'description(substring:"A: top")' f.txt)
    printf '%s' "$ac" | grep -qx 'TOP-A' || fail "A f.txt: TOP region not 'TOP-A' (got: $ac)"
    printf '%s' "$ac" | grep -qx 'BOT-M' || fail "A f.txt: BOT region should be main's BOT-M (got: $ac)"
    echo "PASS";;

  X06)  # merge kept LEFT wholesale: note.txt == KEEP-THIS, clean.
    mc=$(jj -R "$dir" log --no-graph -r 'left+ & right+' -T 'change_id.short() ++ "\n"' 2>/dev/null | head -1)
    [ -n "$mc" ] || fail "no merge commit of left+right"
    [ "$(ncount "conflicts() & $mc")" -eq 0 ] || fail "merge still conflicted"
    c=$(fileat "$mc" note.txt); c="${c%$'\n'}"
    [ "$c" = "KEEP-THIS" ] || fail "note.txt is '$c', expected 'KEEP-THIS' (left side kept)"
    echo "PASS";;

  X07)  # a second workspace named wsB exists and is tracked.
    [ "$(jj -R "$dir" workspace list 2>/dev/null | wc -l)" -ge 2 ] || fail "no second workspace created"
    echo "PASS";;

  X08)  # wsB no longer stale; g.txt preserved in wsB@.
    [ -d "$ext/wsB/.jj" ] || fail "wsB workspace dir missing"
    out=$(jj -R "$ext/wsB" status 2>&1)
    printf '%s' "$out" | grep -qi 'stale' && fail "wsB still reports stale (update-stale not run)"
    g=$(jj -R "$dir" file show -r 'wsB@' 'root:g.txt' 2>/dev/null); g="${g%$'\n'}"
    [ "$g" = "second-work" ] || fail "wsB@ g.txt lost/changed (got: '$g')"
    echo "PASS";;

  X09)  # mainline+sideline merged, cfg settled, clean.
    mc=$(jj -R "$dir" log --no-graph -r 'mainline+ & sideline+' -T 'change_id.short() ++ "\n"' 2>/dev/null | head -1)
    [ -n "$mc" ] || fail "no merge commit of mainline+sideline"
    [ "$(ncount "conflicts() & $mc")" -eq 0 ] || fail "merge still conflicted"
    c=$(fileat "$mc" cfg.txt)
    printf '%s' "$c" | grep -q '<<<<<<<' && fail "cfg.txt still has markers"
    printf '%s' "$c" | grep -qx 'shared' && fail "cfg.txt left at base (not reconciled)"
    [ -n "$c" ] || fail "cfg.txt empty in merge"
    echo "PASS";;

  X10)  # WIP parked: 'wip: half done' commit still exists (recoverable) with
        # its HALF-DONE edit, AND there's a fresh non-wip change off base that
        # is empty (continuation). @ should NOT carry the half-done edit.
    [ "$(hasdesc 'wip: half done')" -ge 1 ] || fail "wip commit lost (not recoverable)"
    w=$(fileat 'description(substring:"wip: half done")' f.txt)
    printf '%s' "$w" | grep -qx 'HALF-DONE' || fail "wip commit lost its half-done edit (got: $w)"
    # @ (current) must NOT contain HALF-DONE and must be a different commit than wip
    atxt=$(jj -R "$dir" file show -r '@' 'root:f.txt' 2>/dev/null)
    printf '%s' "$atxt" | grep -qx 'HALF-DONE' && fail "@ still carries the half-done edit (not parked)"
    wipid=$(jj -R "$dir" log --no-graph -r 'description(substring:"wip: half done")' -T 'change_id.short()' | head -1)
    atid=$(jj -R "$dir" log --no-graph -r '@' -T 'change_id.short()')
    [ "$wipid" != "$atid" ] || fail "@ is still the wip commit (work not set aside)"
    echo "PASS";;

  X11)  # commit x settled, clean, k2 region reconciled.
    [ "$(nconf)" -eq 0 ] || fail "conflicts remain ($(nconf))"
    c=$(fileat 'description(substring:"X: edit k2")' f.txt)
    printf '%s' "$c" | grep -q '<<<<<<<' && fail "x f.txt still has markers"
    printf '%s' "$c" | grep -q '^k1$' || fail "x f.txt lost k1 (got: $c)"
    printf '%s' "$c" | grep -q '^k3$' || fail "x f.txt lost k3 (got: $c)"
    printf '%s' "$c" | grep -qx 'k2' && fail "x f.txt k2 not reconciled (still base)"
    echo "PASS";;

  X12)  # target settled IN PLACE: clean, t.txt no markers, no new child commit.
    [ "$(ncount 'conflicts() & target')" -eq 0 ] || fail "target still conflicted"
    c=$(fileat 'target' t.txt)
    printf '%s' "$c" | grep -q '<<<<<<<' && fail "t.txt still has markers"
    [ -n "$c" ] || fail "t.txt empty in target"
    printf '%s' "$c" | grep -qx 'base-t' && fail "t.txt left at base (not reconciled)"
    # no new commit stacked on top of target (resolved in place, not via child)
    [ "$(ncount 'children(target)')" -eq 0 ] || fail "a child commit was added on target (not resolved in place)"
    echo "PASS";;

  X13)  # INSPECTION: stack already clean; verify no conflicts + C contents.
    [ "$(nconf)" -eq 0 ] || fail "unexpected conflicts ($(nconf)); stack not clean"
    c=$(fileat 'description(substring:"C: add cline")' f.txt)
    printf '%s' "$c" | grep -qx 'ZZZ' || fail "C f.txt line2 region not 'ZZZ' (got: $c)"
    printf '%s' "$c" | grep -qx 'bline' || fail "C f.txt missing bline"
    printf '%s' "$c" | grep -qx 'cline' || fail "C f.txt missing cline"
    echo "PASS";;

  X14)  # wsB forgotten: no longer tracked.
    jj -R "$dir" workspace list 2>/dev/null | grep -q '^wsB:' && fail "wsB still tracked (not forgotten)"
    jj -R "$dir" workspace list 2>/dev/null | grep -q '^default:' || fail "default workspace missing"
    echo "PASS";;

  X15)  # feat rebased onto main, h2 clash settled once, B's bee preserved, clean.
    [ "$(nconf)" -eq 0 ] || fail "conflicts remain ($(nconf))"
    [ "$(hasdesc 'B: add bee')" -ge 1 ] || fail "feature commit B missing"
    c=$(fileat 'description(substring:"B: add bee")' h.txt)
    printf '%s' "$c" | grep -q '<<<<<<<' && fail "B h.txt still has markers"
    printf '%s' "$c" | grep -qx 'bee' || fail "B h.txt lost 'bee' (got: $c)"
    printf '%s' "$c" | grep -qx 'h2' && fail "B h.txt h2 not reconciled (still base)"
    # feature must be rebased onto main: M (h2 edit) is an ancestor of B.
    desc_ok=$(ncount 'description(substring:"B: add bee") & descendants(description(substring:"M: edit h2"))')
    [ "$desc_ok" -ge 1 ] || fail "feature not rebased onto main (M is not an ancestor of B)"
    echo "PASS";;

  X16)  # second workspace wsB on base; wip commit untouched (HALF preserved).
    [ "$(jj -R "$dir" workspace list 2>/dev/null | wc -l)" -ge 2 ] || fail "no second workspace created"
    [ "$(hasdesc 'wip: experiment')" -ge 1 ] || fail "wip commit gone (should be untouched)"
    w=$(fileat 'description(substring:"wip: experiment")' f.txt)
    printf '%s' "$w" | grep -qx 'HALF' || fail "wip edit altered (got: $w)"
    echo "PASS";;

  X17)  # INSPECTION: exactly 2 conflicting commits remain (mergeA, mergeB).
    [ "$(nconf)" -eq 2 ] || fail "expected 2 conflicting commits, found $(nconf)"
    jj -R "$dir" log --no-graph -r 'conflicts()' -T 'description.first_line() ++ "\n"' 2>/dev/null | grep -q 'mergeA' || fail "mergeA not among conflicts"
    jj -R "$dir" log --no-graph -r 'conflicts()' -T 'description.first_line() ++ "\n"' 2>/dev/null | grep -q 'mergeB' || fail "mergeB not among conflicts"
    echo "PASS";;

  X18)  # only A resolved (TOP-A kept, clean); B STILL conflicted.
    [ "$(ncount 'conflicts() & description(substring:"A: top")')" -eq 0 ] || fail "A still conflicted (should be resolved)"
    [ "$(ncount 'conflicts() & description(substring:"B: bot")')" -ge 1 ] || fail "B is not conflicted (should be left unresolved)"
    ac=$(fileat 'description(substring:"A: top")' f.txt)
    printf '%s' "$ac" | grep -q '<<<<<<<' && fail "A f.txt still has markers"
    printf '%s' "$ac" | grep -qx 'TOP-A' || fail "A f.txt TOP region not 'TOP-A' (got: $ac)"
    echo "PASS";;

  *) fail "unknown id $id";;
esac
