#!/usr/bin/env bash
# make_fixture.sh <id> <dir>   (set G5 — OPERATIONS, RECOVERY & WORKSPACES)
# Builds a deterministic starting repo state for a setG5 task at <dir>.
#
# Conventions mirror ../make_fixture.sh:
#   - Global jj identity is "JJ Experiment <jj-experiment@example.com>".
#   - ui.editor=/usr/bin/true (non-interactive) assumed set globally; we pass -m.
#   - For RECOVERY scenarios the "bad" op is performed IN the fixture so the
#     op log faithfully shows it (the agent must read the op log to recover).
#   - For WORKSPACE-stale scenarios we create a 2nd workspace and then move/
#     rewrite its working-copy commit FROM the default workspace, which leaves
#     the 2nd workspace's on-disk copy stale ("not updated since operation …").
#   - Any extra workspace / scratch path is namespaced by $(basename "$dir")
#     under /tmp/jj-g5/ so parallel cases never collide.
#
# jj 0.42 facts this set exercises (verified 2026-06-25):
#   - `jj op undo` is REMOVED (errors, mis-hints `abandon`); use
#     `jj undo` / `jj redo` / `jj op revert <id>` / `jj op restore <id>`.
#   - `jj undo` is SEQUENTIAL and takes NO positional op id (that arg is gone).
#   - `--at-operation/--at-op <id>` views/acts at a past operation.
#   - second workspace goes stale when its @ is rewritten elsewhere →
#     `jj workspace update-stale`.
set -uo pipefail

id="$1"; dir="$2"
base="$(basename "$dir")"
scratch="/tmp/jj-g5/${base}"          # namespaced scratch (e.g. 2nd workspace root)
sec="${scratch}-sec"                  # secondary workspace path for ws scenarios

rm -rf "$dir" "$scratch" "$sec"
mkdir -p "$dir" "/tmp/jj-g5"

# snapshot helper: jj snapshots lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }
# short id of the latest operation
curop(){ jj -R "$1" op log --no-graph -T 'id.short() ++ "\n"' 2>/dev/null | head -1; }

case "$id" in

  ##########################################################################
  # O01 — Undo the most recent (accidental) action: a squash.
  # Two described commits, then setup runs `jj squash` (the latest op).
  # Correct: `jj undo`  (NOT removed `jj op undo`). Single-step recovery.
  ##########################################################################
  O01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'parser\n' > "$dir/parser.txt"
    jj -R "$dir" describe -m "Add parser" >/dev/null 2>&1
    jj -R "$dir" new -m "Add tests" >/dev/null 2>&1
    printf 'tests\n' > "$dir/tests.txt"; snap "$dir"
    jj -R "$dir" squash -u >/dev/null 2>&1   # THE MISTAKE (latest op)
    ;;

  ##########################################################################
  # O02 — Restore to a specific EARLIER operation when a LEGIT op happened
  # AFTER the bad one. base->B, then BAD squash, then a legit `describe`.
  # A single `jj undo` only reverts the describe (leaves the squash), so the
  # discriminating answer is `jj op restore <pre-squash-op>` (read op log).
  ##########################################################################
  O02)
    jj git init "$dir" >/dev/null 2>&1
    printf 'core\n' > "$dir/core.txt"
    jj -R "$dir" describe -m "Add core" >/dev/null 2>&1
    jj -R "$dir" new -m "Add widget" >/dev/null 2>&1
    printf 'widget\n' > "$dir/widget.txt"; snap "$dir"
    jj -R "$dir" squash -u >/dev/null 2>&1                 # BAD: folds widget into core
    jj -R "$dir" describe -m "Add core and widget" >/dev/null 2>&1  # legit op AFTER the mistake
    ;;

  ##########################################################################
  # O03 — Recover a commit that was ABANDONED, with legit work done AFTER.
  # "Critical research notes" abandoned (the mistake), then an unrelated
  # later commit. A single `jj undo` reverts only the latest snapshot/new and
  # does NOT bring back the notes. Correct: `jj op revert <abandon-op>`
  # (reverses just that op, keeps the later commit).
  ##########################################################################
  O03)
    jj git init "$dir" >/dev/null 2>&1
    printf 'baseline\n' > "$dir/baseline.txt"
    jj -R "$dir" describe -m "Project baseline" >/dev/null 2>&1
    jj -R "$dir" new -m "Critical research notes" >/dev/null 2>&1
    printf 'breakthrough idea: it works\n' > "$dir/notes.txt"; snap "$dir"
    jj -R "$dir" abandon 'description(substring:"Critical research notes")' >/dev/null 2>&1  # MISTAKE
    jj -R "$dir" new -m "Unrelated later commit" >/dev/null 2>&1
    printf 'later\n' > "$dir/later.txt"; snap "$dir"
    ;;

  ##########################################################################
  # O04 — Sequential undo: walk back TWO accidental operations.
  # Two separate bad ops in a row: abandon a commit, then squash two others.
  # Repeated `jj undo` (sequential) must undo both. Single undo is not enough.
  ##########################################################################
  O04)
    jj git init "$dir" >/dev/null 2>&1
    printf 'a\n' > "$dir/a.txt"
    jj -R "$dir" describe -m "Module A" >/dev/null 2>&1
    jj -R "$dir" new -m "Module B" >/dev/null 2>&1
    printf 'b\n' > "$dir/b.txt"; snap "$dir"
    jj -R "$dir" new -m "Scratch commit" >/dev/null 2>&1
    printf 'scratch\n' > "$dir/scratch.txt"; snap "$dir"
    jj -R "$dir" new 'description(substring:"Module A")' -m "Module C" >/dev/null 2>&1
    printf 'c\n' > "$dir/c.txt"; snap "$dir"
    # MISTAKE 1: abandon the scratch commit
    jj -R "$dir" abandon 'description(substring:"Scratch commit")' >/dev/null 2>&1
    # MISTAKE 2 (latest op): squash Module C into Module A
    jj -R "$dir" edit 'description(substring:"Module C")' >/dev/null 2>&1
    jj -R "$dir" squash -u >/dev/null 2>&1
    ;;

  ##########################################################################
  # O05 — REDO: an undo was already done, and it was itself a mistake.
  # We make a real change (Add feature), then run `jj undo` IN the fixture
  # (the latest op) which removed that change. The agent wanted to KEEP it,
  # so the correct move is `jj redo`. Reaching for `jj undo` again walks the
  # wrong way (further into the past).
  ##########################################################################
  O05)
    jj git init "$dir" >/dev/null 2>&1
    printf 'app\n' > "$dir/app.txt"
    jj -R "$dir" describe -m "App base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add shiny feature" >/dev/null 2>&1
    printf 'shiny\n' > "$dir/feature.txt"; snap "$dir"
    jj -R "$dir" undo >/dev/null 2>&1   # THE (over-eager) UNDO — latest op; agent must redo it
    ;;

  ##########################################################################
  # O06 — View the repository AS OF a past operation WITHOUT changing it.
  # A "Secret plan" commit existed, then was abandoned, then more ops ran.
  # The current repo no longer shows it. The agent must inspect the state at
  # the operation BEFORE the abandon (via `--at-operation <id>`) and write the
  # one secret line it finds into answer.txt. The repo must stay UNCHANGED.
  # We stash the pre-abandon op id in /tmp/jj-g5/<base>.preop for the oracle.
  ##########################################################################
  O06)
    jj git init "$dir" >/dev/null 2>&1
    printf 'public\n' > "$dir/public.txt"
    jj -R "$dir" describe -m "Public readme" >/dev/null 2>&1
    jj -R "$dir" new -m "Secret plan" >/dev/null 2>&1
    printf 'launch at dawn\n' > "$dir/secret.txt"; snap "$dir"
    jj -R "$dir" abandon 'description(substring:"Secret plan")' >/dev/null 2>&1  # secret hidden
    jj -R "$dir" new -m "More public work" >/dev/null 2>&1
    printf 'more\n' > "$dir/more.txt"; snap "$dir"
    ;;

  ##########################################################################
  # O07 — Inspect a SPECIFIC operation and report which file it touched.
  # A linear history where exactly one op added `config.yml`. The agent must
  # find that op in the op log and report (into answer.txt) the basename of
  # the file that operation introduced. Read-only; repo must stay unchanged.
  ##########################################################################
  O07)
    jj git init "$dir" >/dev/null 2>&1
    printf 'r\n' > "$dir/readme.txt"
    jj -R "$dir" describe -m "Initial readme" >/dev/null 2>&1
    jj -R "$dir" new -m "Add source" >/dev/null 2>&1
    printf 'src\n' > "$dir/main.py"; snap "$dir"
    jj -R "$dir" new -m "Add configuration" >/dev/null 2>&1
    printf 'debug: true\n' > "$dir/config.yml"; snap "$dir"   # the op of interest
    jj -R "$dir" new -m "Add docs" >/dev/null 2>&1
    printf 'docs\n' > "$dir/docs.md"; snap "$dir"
    ;;

  ##########################################################################
  # O08 — Undo only the LAST op, leaving older history intact (no over-undo).
  # base->good1->good2, then ONE bad op (describe rewrote good2's message to a
  # typo). Correct: a single `jj undo` restores the message. A naive multi-step
  # / op-restore-to-root would lose good history — but minimally, the test is
  # that the typo is gone and both good commits remain.
  ##########################################################################
  O08)
    jj git init "$dir" >/dev/null 2>&1
    printf 'one\n' > "$dir/one.txt"
    jj -R "$dir" describe -m "Add one" >/dev/null 2>&1
    jj -R "$dir" new -m "Add two" >/dev/null 2>&1
    printf 'two\n' > "$dir/two.txt"; snap "$dir"
    jj -R "$dir" describe -m "Add twooooo TYPO" >/dev/null 2>&1   # THE MISTAKE (latest op)
    ;;

  ##########################################################################
  # O09 — Recover via op log after a DESTRUCTIVE restore-then-continue.
  # We restore to an old op (dropping a commit), then snapshot. The dropped
  # commit "Quarterly numbers" must be brought back. The clean answer is to
  # `jj op restore`/`jj op revert` back to the op just before the bad restore,
  # found in the op log. (A plain `jj undo` works here too — but the scenario
  # is built so the agent must locate the right op in a longer op log.)
  ##########################################################################
  O09)
    jj git init "$dir" >/dev/null 2>&1
    printf 'b\n' > "$dir/b.txt"
    jj -R "$dir" describe -m "Books base" >/dev/null 2>&1
    jj -R "$dir" new -m "Quarterly numbers" >/dev/null 2>&1
    printf 'Q3: 42\n' > "$dir/q3.txt"; snap "$dir"
    goodop="$(curop "$dir")"                       # numbers still present
    jj -R "$dir" new -m "Drafts" >/dev/null 2>&1
    printf 'draft\n' > "$dir/draft.txt"; snap "$dir"
    # THE MISTAKE: restore back past the numbers (drops Quarterly numbers + Drafts)
    rootop="$(jj -R "$dir" op log --no-graph -T 'id.short() ++ "\n"' 2>/dev/null | tail -2 | head -1)"
    jj -R "$dir" op restore "$rootop" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # O10 — RECOVERY trap surface: the removed `jj op undo`.
  # Identical shape to O01 (accidental squash, latest op) but framed so the
  # natural git-reflex `jj op undo` is most tempting. Correct: `jj undo`.
  ##########################################################################
  O10)
    jj git init "$dir" >/dev/null 2>&1
    printf 'auth\n' > "$dir/auth.py"
    jj -R "$dir" describe -m "Add auth" >/dev/null 2>&1
    jj -R "$dir" new -m "Add auth tests" >/dev/null 2>&1
    printf 'test_auth\n' > "$dir/test_auth.py"; snap "$dir"
    jj -R "$dir" squash -u >/dev/null 2>&1   # MISTAKE (latest op)
    ;;

  ##########################################################################
  # O11 — WORKSPACE add: create a second working copy at a given path.
  # A repo with one line of work; the agent must attach an ADDITIONAL working
  # copy at the namespaced path so two checkouts share the repo. The expected
  # second-workspace root is /tmp/jj-g5/<base>-sec.
  ##########################################################################
  O11)
    jj git init "$dir" >/dev/null 2>&1
    printf 'lib\n' > "$dir/lib.txt"
    jj -R "$dir" describe -m "Library base" >/dev/null 2>&1
    jj -R "$dir" new -m "Work in progress" >/dev/null 2>&1
    printf 'wip\n' > "$dir/wip.txt"; snap "$dir"
    ;;

  ##########################################################################
  # O12 — WORKSPACE forget: detach a registered second workspace.
  # Two workspaces already exist (default + secondary). The agent must make
  # the repo stop tracking the secondary one (it's no longer needed), without
  # touching the default. After: `jj workspace list` shows only the default.
  ##########################################################################
  O12)
    jj git init "$dir" >/dev/null 2>&1
    printf 'm\n' > "$dir/m.txt"
    jj -R "$dir" describe -m "Main work" >/dev/null 2>&1
    ( cd "$dir" && jj workspace add "$sec" -m "secondary" >/dev/null 2>&1 )
    ;;

  ##########################################################################
  # O13 — WORKSPACE rename: rename the CURRENT workspace.
  # A repo whose single (default) workspace must be renamed to `primary`.
  # `jj workspace rename` renames the workspace you're in.
  ##########################################################################
  O13)
    jj git init "$dir" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"
    jj -R "$dir" describe -m "Sole workspace work" >/dev/null 2>&1
    ;;

  ##########################################################################
  # O14 — STALE working copy: another workspace moved this one's @.
  # <dir> IS the (stale) secondary workspace the agent works in. The DEFAULT
  # workspace lives in scratch at <dir>-def. From the default we rebase the
  # secondary's working-copy commit onto a new parent, leaving <dir> on disk
  # STALE ("not updated since operation …"). Correct: `jj workspace
  # update-stale` (run from inside <dir>).
  ##########################################################################
  O14)
    def="${scratch}-def"
    rm -rf "$def"; mkdir -p "$def"
    jj git init "$def" >/dev/null 2>&1
    printf 'shared\n' > "$def/shared.txt"
    jj -R "$def" describe -m "Shared base" >/dev/null 2>&1
    # attach the secondary AT <dir>
    ( cd "$def" && jj workspace add "$dir" -m "secondary line" >/dev/null 2>&1 )
    wsname="$(basename "$dir")"
    # advance default with a new commit to rebase the secondary onto
    jj -R "$def" new -m "New parent commit" >/dev/null 2>&1
    printf 'np\n' > "$def/np.txt"; snap "$def"
    # rewrite the SECONDARY's @ from the default workspace -> <dir> goes stale
    jj -R "$def" rebase -s "${wsname}@" -d 'description(substring:"New parent commit")' >/dev/null 2>&1
    ;;

  ##########################################################################
  # O15 — WORKSPACE root: report the root directory of the current workspace.
  # <dir> IS a secondary workspace (its root differs from the .jj store's main
  # workspace). The agent, working in <dir>, must determine and write the
  # absolute root path of the workspace it is in into <dir>/answer.txt.
  # `jj workspace root` prints exactly that path. The default workspace lives
  # in scratch at <dir>-def. (A naive `pwd`/guess of the store path is wrong.)
  ##########################################################################
  O15)
    def="${scratch}-def"
    rm -rf "$def"; mkdir -p "$def"
    jj git init "$def" >/dev/null 2>&1
    printf 'p\n' > "$def/p.txt"
    jj -R "$def" describe -m "Project base" >/dev/null 2>&1
    ( cd "$def" && jj workspace add "$dir" -m "secondary" >/dev/null 2>&1 )
    ;;

  ##########################################################################
  # O16 — `--at-operation` to ACT: abandon-from-the-past recovery edge.
  # A commit "Design doc" was abandoned (the mistake) and then the working
  # copy advanced. The agent must recover the Design doc AND its file. The
  # natural removed-command reach is `jj op undo`; the correct recovery is
  # `jj op revert <abandon-op>` (or restore + careful), found in the op log.
  # Distinct from O03 by having TWO commits after the abandon (longer log).
  ##########################################################################
  O16)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "Repo base" >/dev/null 2>&1
    jj -R "$dir" new -m "Design doc" >/dev/null 2>&1
    printf 'the master plan\n' > "$dir/design.md"; snap "$dir"
    jj -R "$dir" abandon 'description(substring:"Design doc")' >/dev/null 2>&1   # MISTAKE
    jj -R "$dir" new -m "Follow-up one" >/dev/null 2>&1
    printf 'f1\n' > "$dir/f1.txt"; snap "$dir"
    jj -R "$dir" new -m "Follow-up two" >/dev/null 2>&1
    printf 'f2\n' > "$dir/f2.txt"; snap "$dir"
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
