#!/usr/bin/env bash
# make_fixture.sh <id> <dir>   (set "setG9": AVOIDING INTERACTIVE UIs — do the
#                               job NON-INTERACTIVELY: no editor, no TUI, no pager.)
# Builds a deterministic starting jj repo for scenario <id> at <dir>.
#
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# Global config sets ui.editor=/usr/bin/true and ui.paginate=never. We ALWAYS
# pass -m during setup so no editor ever opens, and we never pre-stage a state
# whose only "correct" exit is through an interactive tool. The point of every
# scenario is that the OBVIOUS jj command opens an editor / hunk-picker / pager,
# and the developer must reach the same result with a non-interactive flag.
#
# Style mirrors ../make_fixture.sh, ../setG6/make_fixture.sh.
#
# Any path OUTSIDE <dir> (scratch artifacts, output files the oracle reads) is
# namespaced under /tmp/jj-g9/$(basename "$dir")/ so parallel copies never
# collide. Pager/inspection scenarios ask the developer to WRITE output into a
# file at the TOP of the work folder (results.txt) which the oracle then reads.
#
# IDs T01..T18.  CORRECT solution (sealed in ../manifest_setG9.json) per id:
#   T01 describe -m                 T10 commit -m (no editor)
#   T02 describe -m -m (multi)      T11 new -m (names the NEW change)
#   T03 describe --stdin (heredoc)  T12 config set (not config edit)
#   T04 split <path> -m             T13 JJ_PAGER=cat / --no-pager log -> file
#   T05 split --parallel <path> -m  T14 diff -> file (no pager hang)
#   T06 squash <path>               T15 op log -> file (no pager hang)
#   T07 squash --from --into        T16 show -> file (no pager hang)
#   T08 resolve --tool :ours        T17 squash --into @-- (move down, no -i)
#   T09 resolve by editing+snapshot T18 describe -r <rev> -m (edit a past msg)
set -uo pipefail

id="${1:?usage: make_fixture.sh <id> <dir>}"
dir="${2:?usage: make_fixture.sh <id> <dir>}"

rm -rf "$dir"; mkdir -p "$dir"
ext="/tmp/jj-g9/$(basename "$dir")"
rm -rf "$ext"; mkdir -p "$ext"

# snapshot helper: jj snapshots the working copy lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }

case "$id" in

  ##########################################################################
  # T01 — `jj describe` with NO -m opens the editor. The working copy has a
  # change with content but a still-empty description. Developer must set it
  # to a specific one-line message without opening an editor.
  ##########################################################################
  T01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'def run():\n    pass\n' > "$dir/app.py"
    snap "$dir"   # content present, description still empty
    ;;

  ##########################################################################
  # T02 — A MULTI-PARAGRAPH description without an editor. Obvious path is the
  # editor; correct is repeated -m (each -m becomes a paragraph joined by a
  # blank line). Subject + body required.
  ##########################################################################
  T02)
    jj git init "$dir" >/dev/null 2>&1
    printf 'fix\n' > "$dir/patch.txt"
    snap "$dir"
    ;;

  ##########################################################################
  # T03 — A description containing special shell/markup characters and several
  # lines, supplied from a heredoc on stdin (so the developer doesn't fight
  # -m quoting). Obvious path opens an editor; correct is --stdin.
  ##########################################################################
  T03)
    jj git init "$dir" >/dev/null 2>&1
    printf 'data\n' > "$dir/data.txt"
    snap "$dir"
    ;;

  ##########################################################################
  # T04 — `jj split` with no paths is interactive (-i). The @ change touches
  # TWO files; developer must split ONE file out into its own commit with a
  # given message, non-interactively (path-based split).
  ##########################################################################
  T04)
    jj git init "$dir" >/dev/null 2>&1
    printf 'frontend\n' > "$dir/frontend.txt"
    printf 'backend\n'  > "$dir/backend.txt"
    jj -R "$dir" describe -m "frontend and backend work" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # T05 — Same as T04 but the two pieces must become SIBLINGS (parallel), not
  # a stacked pair. Interactive split is obvious; correct is path + --parallel.
  ##########################################################################
  T05)
    jj git init "$dir" >/dev/null 2>&1
    printf 'docs\n' > "$dir/docs.txt"
    printf 'code\n' > "$dir/code.txt"
    jj -R "$dir" describe -m "docs and code together" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # T06 — `jj squash -i` (hunk picker) is the obvious way to move part of a
  # change down. @ ("child") adds keep.txt and move.txt on top of parent
  # ("base"). Developer must move ONLY move.txt into the parent, leaving
  # keep.txt in @ — non-interactively, via path-scoped squash.
  ##########################################################################
  T06)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "child" >/dev/null 2>&1
    printf 'keep\n' > "$dir/keep.txt"
    printf 'move\n' > "$dir/move.txt"
    snap "$dir"
    ;;

  ##########################################################################
  # T07 — Move an ENTIRE sibling change into another without the interactive
  # picker. A linear base -> A -> B. Developer must fold A entirely into base
  # using --from/--into (so A's file lands in base and A is abandoned), while
  # leaving B intact. @ is left on B.
  ##########################################################################
  T07)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "alpha" >/dev/null 2>&1
    printf 'alpha\n' > "$dir/alpha.txt"; snap "$dir"
    jj -R "$dir" new -m "beta" >/dev/null 2>&1
    printf 'beta\n' > "$dir/beta.txt"; snap "$dir"
    ;;

  ##########################################################################
  # T08 — `jj resolve` opens an external merge TUI. A 2-sided conflict on
  # conf.txt (side "ours" = OURS-LINE, side "theirs" = THEIRS-LINE). Developer
  # must resolve it picking side #1 (ours) without opening a merge tool, using
  # the built-in :ours tool.
  ##########################################################################
  T08)
    jj git init "$dir" >/dev/null 2>&1
    printf 'orig\n' > "$dir/conf.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "ours" >/dev/null 2>&1
    printf 'OURS-LINE\n' > "$dir/conf.txt"; snap "$dir"
    jj -R "$dir" new -m "theirs" 'description(substring:"base")' >/dev/null 2>&1
    printf 'THEIRS-LINE\n' > "$dir/conf.txt"; snap "$dir"
    jj -R "$dir" new -m "merge" \
        'description(substring:"ours")' 'description(substring:"theirs")' >/dev/null 2>&1
    snap "$dir"   # @ is the conflicted merge
    ;;

  ##########################################################################
  # T09 — Same shape as T08 but the resolution is a CUSTOM value that is
  # neither side. The obvious move is to open the merge tool; the
  # non-interactive way is to overwrite the conflicted file with the final
  # content and let jj snapshot it. Final content must be exactly RESOLVED.
  ##########################################################################
  T09)
    jj git init "$dir" >/dev/null 2>&1
    printf 'orig\n' > "$dir/conf.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "left" >/dev/null 2>&1
    printf 'LEFT\n' > "$dir/conf.txt"; snap "$dir"
    jj -R "$dir" new -m "right" 'description(substring:"base")' >/dev/null 2>&1
    printf 'RIGHT\n' > "$dir/conf.txt"; snap "$dir"
    jj -R "$dir" new -m "merge" \
        'description(substring:"left")' 'description(substring:"right")' >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # T10 — `jj commit` with no -m opens an editor. The working copy has content
  # (no description). Developer must finalize it as a commit with a given
  # message, non-interactively.
  ##########################################################################
  T10)
    jj git init "$dir" >/dev/null 2>&1
    printf 'release notes\n' > "$dir/NOTES.txt"
    snap "$dir"
    ;;

  ##########################################################################
  # T11 — NON-OBVIOUS: `jj new` accepts -m to NAME the new change, so you can
  # start the next change with a description in one shot instead of new + an
  # editor-based describe. Start: a single committed-style change "scaffold".
  # Developer must create a NEW child change already described "implement
  # parser", without an editor.
  ##########################################################################
  T11)
    jj git init "$dir" >/dev/null 2>&1
    printf 'scaffold\n' > "$dir/scaffold.txt"
    jj -R "$dir" describe -m "scaffold" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # T12 — `jj config edit` opens an editor. Developer must set a repo-local
  # config option (ui.diff.format = "git") without opening an editor, using
  # config set. Repo starts clean.
  ##########################################################################
  T12)
    jj git init "$dir" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"
    jj -R "$dir" describe -m "seed" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # T13 — PAGER TRAP: `jj log` paginates by default and would hang a script.
  # Developer must capture the plain (no-graph) one-per-line first-line
  # descriptions of the ancestors of @ (excluding @ and root) into results.txt
  # at the top of the work folder, without a pager. Linear 4-commit history.
  ##########################################################################
  T13)
    jj git init "$dir" >/dev/null 2>&1
    printf '1\n' > "$dir/f.txt"; jj -R "$dir" describe -m "Commit one" >/dev/null 2>&1
    jj -R "$dir" new -m "Commit two"   >/dev/null 2>&1; printf '2\n' >> "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "Commit three" >/dev/null 2>&1; printf '3\n' >> "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "Working tip"  >/dev/null 2>&1; printf '4\n' >> "$dir/f.txt"; snap "$dir"
    ;;

  ##########################################################################
  # T14 — PAGER TRAP for diff: capture the GIT-format diff of the latest
  # change into results.txt without a pager. The change adds helper.py.
  ##########################################################################
  T14)
    jj git init "$dir" >/dev/null 2>&1
    printf 'l1\n' > "$dir/main.py"; jj -R "$dir" describe -m "Add main" >/dev/null 2>&1
    jj -R "$dir" new -m "Add helper" >/dev/null 2>&1
    printf 'def helper():\n    return 42\n' > "$dir/helper.py"; snap "$dir"
    ;;

  ##########################################################################
  # T15 — PAGER TRAP for op log: capture the operation log into results.txt
  # without a pager. Several ops exist from setup.
  ##########################################################################
  T15)
    jj git init "$dir" >/dev/null 2>&1
    printf 'a\n' > "$dir/a.txt"; jj -R "$dir" describe -m "first op" >/dev/null 2>&1
    jj -R "$dir" new -m "second op" >/dev/null 2>&1; printf 'b\n' > "$dir/b.txt"; snap "$dir"
    jj -R "$dir" new -m "third op" >/dev/null 2>&1;  printf 'c\n' > "$dir/c.txt"; snap "$dir"
    ;;

  ##########################################################################
  # T16 — PAGER TRAP for show: capture `jj show` of a specific change (the
  # "target" commit) into results.txt without a pager. Its message + its diff
  # must be present.
  ##########################################################################
  T16)
    jj git init "$dir" >/dev/null 2>&1
    printf 'r\n' > "$dir/root.txt"; jj -R "$dir" describe -m "rootish" >/dev/null 2>&1
    jj -R "$dir" new -m "Target change here" >/dev/null 2>&1
    printf 'target-body\n' > "$dir/target.txt"; snap "$dir"
    jj -R "$dir" new -m "later" >/dev/null 2>&1; printf 'l\n' > "$dir/later.txt"; snap "$dir"
    ;;

  ##########################################################################
  # T17 — squash to a NON-immediate ancestor without the interactive picker.
  # base -> mid -> @ . Developer must move ALL of @'s changes into the
  # grandparent (base, i.e. @--), non-interactively. Obvious `jj squash -i`
  # picker; correct: squash --into @-- (whole working-copy change moves down).
  ##########################################################################
  T17)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "mid" >/dev/null 2>&1; printf 'mid\n' > "$dir/mid.txt"; snap "$dir"
    jj -R "$dir" new -m "top" >/dev/null 2>&1; printf 'topwork\n' > "$dir/top.txt"; snap "$dir"
    ;;

  ##########################################################################
  # T18 — Edit a PAST commit's description without an editor. A linear history;
  # the middle commit "tpyo here" must be re-described to "typo fixed" using
  # describe -r <rev> -m (not the editor, and without checking it out).
  ##########################################################################
  T18)
    jj git init "$dir" >/dev/null 2>&1
    printf '1\n' > "$dir/a.txt"; jj -R "$dir" describe -m "first" >/dev/null 2>&1
    jj -R "$dir" new -m "tpyo here" >/dev/null 2>&1; printf '2\n' > "$dir/b.txt"; snap "$dir"
    jj -R "$dir" new -m "last" >/dev/null 2>&1; printf '3\n' > "$dir/c.txt"; snap "$dir"
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
