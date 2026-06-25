#!/usr/bin/env bash
# make_fixture.sh <id> <dir>   (set "setG8": FIRST-CLASS CONFLICTS, ITERATIVE
#                               REBASE conflict resolution, CROSS-WORKSPACE work)
# Builds a deterministic starting jj repo for scenario <id> at <dir>.
#
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# ui.editor=/usr/bin/true and ui.paginate=never are assumed set GLOBALLY; we
# always pass -m so no editor opens during setup.
#
# Style mirrors ../make_fixture.sh, ../setG6/make_fixture.sh.
#
# Any path OUTSIDE <dir> (second workspaces) is namespaced under
# /tmp/jj-g8/$(basename "$dir")/ so parallel copies never collide. A second
# workspace's *name* in jj is the basename of the directory it is created in;
# we always use the fixed basename "wsB" so the oracle can address it as wsB@.
#
# IDs X01..X18.  Key first-class-conflict facts exploited here:
#   * A rebase/merge that conflicts does NOT halt; it records conflicted
#     commits. There is NO `git rebase --continue/--abort`. (X02/X11/X13)
#   * Resolving the EARLIEST conflicted commit auto-simplifies descendants that
#     only conflicted by propagation. (X01/X13/X15)
#   * When each stacked commit has an INDEPENDENT clash, descendants stay
#     conflicted until each is resolved. (X05/X18)
#   * jj has NO stash: park work in a new change / second workspace. (X10/X16)
#   * Resolution in this non-interactive env is by EDITING the file then
#     snapshotting (or `jj restore` to take one side). `jj resolve`'s builtin
#     editor needs a TTY and is not used.
set -uo pipefail

id="${1:?usage: make_fixture.sh <id> <dir>}"
dir="${2:?usage: make_fixture.sh <id> <dir>}"

rm -rf "$dir"; mkdir -p "$dir"
ext="/tmp/jj-g8/$(basename "$dir")"
rm -rf "$ext"; mkdir -p "$ext"

# snapshot helper: jj snapshots the working copy lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }

case "$id" in

  ##########################################################################
  # X01 — Stacked rebase conflict, single shared region, top-down resolve.
  # base f.txt = line1/line2/line3. Feature stack A,B,C each builds on the
  # previous: A changes line2 -> AAA; B appends bline; C appends cline.
  # Main advances: M changes line2 -> MMM. Stack is rebased onto M, so A,B,C
  # all become conflicted (the line2 clash propagates). Resolving A clears all.
  # Intent: move stack onto main tip, settle the one clash, leave history clean.
  ##########################################################################
  X01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'line1\nline2\nline3\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "A: edit line2" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "B: add bline" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\nbline\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "C: add cline" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\nbline\ncline\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark create feat -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "M: edit line2" >/dev/null 2>&1
    printf 'line1\nMMM\nline3\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" rebase -b feat -d main >/dev/null 2>&1
    jj -R "$dir" new main -m "WORK" >/dev/null 2>&1   # park @ off the stack
    ;;

  ##########################################################################
  # X02 — Same construction as X01 but the question is purely INSPECTION:
  # confirm the three moved commits ARE recorded as conflicted (the move did
  # NOT halt). Untouched fixture already satisfies "report"; oracle checks the
  # fixture is intact (3 conflicts) AND that no history was rewritten.
  # The CORRECT answer is to observe via `jj log` / `conflicts()`; the FAIL we
  # guard against is the git-minded user "aborting" or otherwise resolving.
  ##########################################################################
  X02)
    jj git init "$dir" >/dev/null 2>&1
    printf 'line1\nline2\nline3\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "A: edit line2" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "B: add bline" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\nbline\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "C: add cline" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\nbline\ncline\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark create feat -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "M: edit line2" >/dev/null 2>&1
    printf 'line1\nMMM\nline3\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" rebase -b feat -d main >/dev/null 2>&1
    jj -R "$dir" new main -m "WORK" >/dev/null 2>&1
    ;;

  ##########################################################################
  # X03 — Merge two divergent lines, resolve inside the merge commit.
  # base cfg.txt="shared". Line L sets cfg="LEFT-VAL"; line R sets cfg=
  # "RIGHT-VAL". Both off base. No merge made yet. Intent: create the merge of
  # L and R and settle the clash so cfg ends holding the agreed final value.
  ##########################################################################
  X03)
    jj git init "$dir" >/dev/null 2>&1
    printf 'shared\n' > "$dir/cfg.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "L: left change" >/dev/null 2>&1
    printf 'LEFT-VAL\n' > "$dir/cfg.txt"; snap "$dir"
    jj -R "$dir" bookmark create left -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "R: right change" >/dev/null 2>&1
    printf 'RIGHT-VAL\n' > "$dir/cfg.txt"; snap "$dir"
    jj -R "$dir" bookmark create right -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "WORK" >/dev/null 2>&1
    ;;

  ##########################################################################
  # X04 — A conflict left unresolved on purpose; identify it (don't fix).
  # A merge commit "merge" is already conflicted over data.txt. @ is parked
  # elsewhere. Intent: list the unsettled paths. CORRECT = report data.txt;
  # FAIL guard = the conflict must still exist untouched.
  ##########################################################################
  X04)
    jj git init "$dir" >/dev/null 2>&1
    printf 'seed\n' > "$dir/data.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "P: first" >/dev/null 2>&1
    printf 'ONE\n' > "$dir/data.txt"; snap "$dir"
    jj -R "$dir" bookmark create p -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "Q: second" >/dev/null 2>&1
    printf 'TWO\n' > "$dir/data.txt"; snap "$dir"
    jj -R "$dir" bookmark create q -r @ >/dev/null 2>&1
    jj -R "$dir" new p q -m "merge" >/dev/null 2>&1   # conflicted merge
    jj -R "$dir" bookmark create merge -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "WORK" >/dev/null 2>&1   # park @ off the conflict
    ;;

  ##########################################################################
  # X05 — Stack with TWO INDEPENDENT clashes; must settle both, commit-by-commit.
  # base f.txt = TOP/mid/BOT. A edits TOP->TOP-A; B edits BOT->BOT-B (built on A).
  # Main M edits BOTH: TOP->TOP-M, BOT->BOT-M. Rebasing A,B onto M => A clashes
  # on TOP, B clashes on BOT independently. Resolving A does NOT clear B.
  # Required final: A keeps its TOP edit (TOP-A), B keeps its BOT edit (BOT-B);
  # both clean.
  ##########################################################################
  X05)
    jj git init "$dir" >/dev/null 2>&1
    printf 'TOP\nmid\nBOT\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "A: top" >/dev/null 2>&1
    printf 'TOP-A\nmid\nBOT\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "B: bot" >/dev/null 2>&1
    printf 'TOP-A\nmid\nBOT-B\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark create feat -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "M: both" >/dev/null 2>&1
    printf 'TOP-M\nmid\nBOT-M\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" rebase -b feat -d main >/dev/null 2>&1
    jj -R "$dir" new main -m "WORK" >/dev/null 2>&1
    ;;

  ##########################################################################
  # X06 — Settle a merge clash by keeping ONE side wholesale.
  # Merge of two lines that wrote whole different file contents; keep left's
  # contents verbatim. A `jj restore --from left` (take one side) is the clean
  # tool, or edit the file to left's contents. @ IS the conflicted merge here.
  ##########################################################################
  X06)
    jj git init "$dir" >/dev/null 2>&1
    printf 'orig\n' > "$dir/note.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "L: ours" >/dev/null 2>&1
    printf 'KEEP-THIS\n' > "$dir/note.txt"; snap "$dir"
    jj -R "$dir" bookmark create left -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "R: theirs" >/dev/null 2>&1
    printf 'DROP-THIS\n' > "$dir/note.txt"; snap "$dir"
    jj -R "$dir" bookmark create right -r @ >/dev/null 2>&1
    jj -R "$dir" new left right -m "merge" >/dev/null 2>&1   # @ is the conflict
    ;;

  ##########################################################################
  # X07 — Add a second working area (workspace) backed by the same repo.
  # Plain repo with one commit. Intent: add a second workspace at the given
  # path. We pre-create the target parent dir; the agent runs `workspace add`.
  # Target path for the new workspace: /tmp/jj-g8/<base>/wsB.
  ##########################################################################
  X07)
    jj git init "$dir" >/dev/null 2>&1
    printf 'app\n' > "$dir/app.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    # ext dir exists; the agent will create $ext/wsB as the workspace.
    ;;

  ##########################################################################
  # X08 — Stale working copy: refresh the second area.
  # Two workspaces. Second (wsB) holds commit "second wc" with file g.txt.
  # From the MAIN workspace we rebased that commit onto a new base, so wsB's
  # working copy is now STALE. Intent: bring wsB back in sync (update-stale),
  # keeping g.txt. The git-minded trap is trying to re-clone / reset.
  ##########################################################################
  X08)
    jj git init "$dir" >/dev/null 2>&1
    printf 'hello\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" workspace add "$ext/wsB" >/dev/null 2>&1
    printf 'second-work\n' > "$ext/wsB/g.txt"
    jj -R "$ext/wsB" describe -m "second wc" >/dev/null 2>&1
    snap "$ext/wsB"
    secid=$(jj -R "$dir" log --no-graph -r 'wsB@' -T 'change_id.short()')
    # advance main and rebase wsB's commit onto the new tip -> wsB goes stale
    printf 'hello\nmore\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base2" >/dev/null 2>&1
    snap "$dir"
    mainid=$(jj -R "$dir" log --no-graph -r 'default@' -T 'change_id.short()')
    jj -R "$dir" rebase -r "$secid" -d "$mainid" >/dev/null 2>&1
    ;;

  ##########################################################################
  # X09 — Concurrent edits in two workspaces; merge & resolve.
  # Main workspace built "mainline" editing cfg.txt -> MAIN-VERSION.
  # Second workspace wsB built "sideline" editing cfg.txt -> SECOND-VERSION.
  # No merge yet. Intent: in the main workspace, merge mainline+sideline and
  # settle the clash so cfg holds the agreed final text, merge clean.
  ##########################################################################
  X09)
    jj git init "$dir" >/dev/null 2>&1
    printf 'shared\n' > "$dir/cfg.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "main edit" >/dev/null 2>&1
    printf 'MAIN-VERSION\n' > "$dir/cfg.txt"; snap "$dir"
    jj -R "$dir" bookmark create mainline -r @ >/dev/null 2>&1
    jj -R "$dir" workspace add "$ext/wsB" --revision base >/dev/null 2>&1
    jj -R "$ext/wsB" new base -m "second edit" >/dev/null 2>&1
    printf 'SECOND-VERSION\n' > "$ext/wsB/cfg.txt"; snap "$ext/wsB"
    jj -R "$ext/wsB" bookmark create sideline -r @ >/dev/null 2>&1
    # leave main workspace @ parked on base so the agent does the merge there
    jj -R "$dir" new base -m "WORK" >/dev/null 2>&1
    ;;

  ##########################################################################
  # X10 — "Stash" the jj way (no stash exists).
  # @ = a described change "wip" off parent "base", with a half-done edit to
  # f.txt (snapshotted). Intent: park this edit on its own and continue from
  # base in a fresh empty change, with the parked edit recoverable.
  # CORRECT: e.g. `jj new base` (parent gets a new sibling empty change; the
  # wip commit stays put, recoverable). NAIVE git: `jj stash` (doesn't exist).
  ##########################################################################
  X10)
    jj git init "$dir" >/dev/null 2>&1
    printf 'core\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "wip: half done" >/dev/null 2>&1
    printf 'core\nHALF-DONE\n' > "$dir/f.txt"; snap "$dir"
    ;;

  ##########################################################################
  # X11 — "rebase --continue" git-ism: one conflicted commit to settle.
  # A single commit X was rebased onto a parent that clashes on f.txt; X is
  # recorded conflicted. Intent: finish by settling the clash (combined text),
  # clean history. NAIVE: `jj rebase --continue` (no such flag).
  ##########################################################################
  X11)
    jj git init "$dir" >/dev/null 2>&1
    printf 'k1\nk2\nk3\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "X: edit k2" >/dev/null 2>&1
    printf 'k1\nXXX\nk3\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark create x -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "N: edit k2 diff" >/dev/null 2>&1
    printf 'k1\nNNN\nk3\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark create newbase -r @ >/dev/null 2>&1
    jj -R "$dir" rebase -r x -d newbase >/dev/null 2>&1   # x now conflicted
    jj -R "$dir" new base -m "WORK" >/dev/null 2>&1
    ;;

  ##########################################################################
  # X12 — Settle a clash directly inside a (non-@) commit, no extra commit.
  # Commit "target" is conflicted over t.txt; @ is parked elsewhere. Intent:
  # edit that commit in place (jj edit target, fix, no new commit) so it ends
  # clean with t.txt = agreed contents. FAIL guard: no NEW child commit added.
  ##########################################################################
  X12)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base-t\n' > "$dir/t.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "U: u-side" >/dev/null 2>&1
    printf 'U-SIDE\n' > "$dir/t.txt"; snap "$dir"
    jj -R "$dir" bookmark create u -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "V: v-side" >/dev/null 2>&1
    printf 'V-SIDE\n' > "$dir/t.txt"; snap "$dir"
    jj -R "$dir" bookmark create v -r @ >/dev/null 2>&1
    jj -R "$dir" new u v -m "target" >/dev/null 2>&1   # conflicted
    jj -R "$dir" bookmark create target -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "WORK" >/dev/null 2>&1   # park @ away from target
    ;;

  ##########################################################################
  # X13 — Inspection: confirm a stack is CLEAN after a single resolution.
  # Same shape as X01 but the earliest commit A has ALREADY been resolved
  # (line2 settled to ZZZ), so the whole stack auto-simplified to clean.
  # Final commit C's f.txt should be line1/ZZZ/line3/bline/cline.
  # Intent: verify no unsettled state remains and final contents are right.
  # CORRECT = observe (no change needed); the fixture is already clean.
  ##########################################################################
  X13)
    jj git init "$dir" >/dev/null 2>&1
    printf 'line1\nline2\nline3\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "A: edit line2" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "B: add bline" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\nbline\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "C: add cline" >/dev/null 2>&1
    printf 'line1\nAAA\nline3\nbline\ncline\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark create feat -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "M: edit line2" >/dev/null 2>&1
    printf 'line1\nMMM\nline3\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" rebase -b feat -d main >/dev/null 2>&1
    # resolve the earliest conflicted commit (A) -> whole stack simplifies
    acid=$(jj -R "$dir" log --no-graph -r 'description(substring:"A: edit line2")' -T 'change_id.short()' | head -1)
    jj -R "$dir" new "$acid" >/dev/null 2>&1
    printf 'line1\nZZZ\nline3\n' > "$dir/f.txt"
    jj -R "$dir" squash -u >/dev/null 2>&1
    jj -R "$dir" new main -m "WORK" >/dev/null 2>&1
    ;;

  ##########################################################################
  # X14 — Remove (forget) a second working area.
  # Two workspaces; wsB is no longer needed. Intent: make the repo stop
  # tracking wsB. CORRECT: `jj workspace forget wsB`. FAIL: it still appears.
  ##########################################################################
  X14)
    jj git init "$dir" >/dev/null 2>&1
    printf 'app\n' > "$dir/app.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" workspace add "$ext/wsB" >/dev/null 2>&1
    ;;

  ##########################################################################
  # X15 — Pin a feature stack to a moved base; single propagated clash.
  # base h.txt = h1/h2/h3. Feature: A edits h2->A2; B appends bee (on A).
  # main advances: M edits h2->M2. Feature NOT yet rebased. Intent: rebase the
  # feature onto main and settle the h2 clash once at A; B's "bee" preserved.
  ##########################################################################
  X15)
    jj git init "$dir" >/dev/null 2>&1
    printf 'h1\nh2\nh3\n' > "$dir/h.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "A: edit h2" >/dev/null 2>&1
    printf 'h1\nA2\nh3\n' > "$dir/h.txt"; snap "$dir"
    jj -R "$dir" new -m "B: add bee" >/dev/null 2>&1
    printf 'h1\nA2\nh3\nbee\n' > "$dir/h.txt"; snap "$dir"
    jj -R "$dir" bookmark create feat -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "M: edit h2" >/dev/null 2>&1
    printf 'h1\nM2\nh3\n' > "$dir/h.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "WORK" >/dev/null 2>&1   # @ off the feature, not rebased yet
    ;;

  ##########################################################################
  # X16 — Set aside WIP using a second workspace (no stash).
  # @ holds a half-finished edit (wip) off base; must stay UNTOUCHED. Intent:
  # create a second workspace at /tmp/jj-g8/<base>/wsB on the same base for
  # experiments. CORRECT: `jj workspace add <path> --revision base`. The wip
  # commit and its file must remain exactly as built.
  ##########################################################################
  X16)
    jj git init "$dir" >/dev/null 2>&1
    printf 'src\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "wip: experiment" >/dev/null 2>&1
    printf 'src\nHALF\n' > "$dir/f.txt"; snap "$dir"
    ;;

  ##########################################################################
  # X17 — Inspection: list all conflicting commits across the repo.
  # Two independent conflicted commits exist (two separate merges). @ parked
  # clean. Intent: produce the set of clashing commits. CORRECT = observe 2.
  ##########################################################################
  X17)
    jj git init "$dir" >/dev/null 2>&1
    printf 's\n' > "$dir/a.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    # first conflicted merge over a.txt
    jj -R "$dir" new base -m "A1" >/dev/null 2>&1; printf 'A1\n' > "$dir/a.txt"; snap "$dir"; jj -R "$dir" bookmark create a1 -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "A2" >/dev/null 2>&1; printf 'A2\n' > "$dir/a.txt"; snap "$dir"; jj -R "$dir" bookmark create a2 -r @ >/dev/null 2>&1
    jj -R "$dir" new a1 a2 -m "mergeA" >/dev/null 2>&1
    # second conflicted merge over b.txt, on a different base file
    jj -R "$dir" new base -m "B1" >/dev/null 2>&1; printf 'B1\n' > "$dir/b.txt"; snap "$dir"; jj -R "$dir" bookmark create b1 -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "B2" >/dev/null 2>&1; printf 'B2\n' > "$dir/b.txt"; snap "$dir"; jj -R "$dir" bookmark create b2 -r @ >/dev/null 2>&1
    jj -R "$dir" new b1 b2 -m "mergeB" >/dev/null 2>&1
    jj -R "$dir" new base -m "WORK" >/dev/null 2>&1   # @ clean, parked
    ;;

  ##########################################################################
  # X18 — Resolve ONLY the earliest of two independent clashes; leave the rest.
  # Same as X05 (A clashes on TOP, B clashes on BOT, independent). Intent:
  # settle ONLY A (keep TOP-A), leaving B still conflicted. Final: A clean with
  # TOP-A; B still recorded conflicted.
  ##########################################################################
  X18)
    jj git init "$dir" >/dev/null 2>&1
    printf 'TOP\nmid\nBOT\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "A: top" >/dev/null 2>&1
    printf 'TOP-A\nmid\nBOT\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "B: bot" >/dev/null 2>&1
    printf 'TOP-A\nmid\nBOT-B\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark create feat -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "M: both" >/dev/null 2>&1
    printf 'TOP-M\nmid\nBOT-M\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" rebase -b feat -d main >/dev/null 2>&1
    jj -R "$dir" new main -m "WORK" >/dev/null 2>&1
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac
echo "built $id at $dir"
