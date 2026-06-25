#!/usr/bin/env bash
# make_fixture.sh <id> <dir>
# Builds the deterministic STARTING repo state for a setA scenario (A01..A12) at <dir>.
# setA = general developer work + history editing.
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# ui.editor=/usr/bin/true (non-interactive) is assumed set globally -> always use -m.
set -uo pipefail
id="$1"; dir="$2"
rm -rf "$dir"; mkdir -p "$dir"

# Helper: snapshot the working copy (so file writes land in @ before the next op).
snap(){ jj -R "$dir" status >/dev/null 2>&1; }

case "$id" in
  A01)
    # Repo with a base commit; working copy is a fresh empty commit on top.
    # Task: create a new file and record it as its own commit.
    jj git init "$dir" >/dev/null
    printf 'print("base")\n' > "$dir/main.py"
    jj -R "$dir" describe -m "Initial project" >/dev/null
    jj -R "$dir" new -m "" >/dev/null
    ;;

  A02)
    # Two source files each contain a bug (a wrong return value).
    # Working copy is empty on top. Task: fix BOTH files and record one commit.
    jj git init "$dir" >/dev/null
    printf 'def get_price():\n    return 100\n' > "$dir/price.py"
    printf 'def get_tax():\n    return 0\n'     > "$dir/tax.py"
    jj -R "$dir" describe -m "Add pricing" >/dev/null
    jj -R "$dir" new -m "" >/dev/null
    ;;

  A03)
    # Parent commit "Add calc.add" has an incomplete function (returns a, not a+b).
    # The working copy holds the corrected version. Task: fold the WC fix INTO the
    # parent so there is no separate follow-up commit. Correct: jj squash.
    jj git init "$dir" >/dev/null
    printf 'def add(a, b):\n    return a\n' > "$dir/calc.py"
    jj -R "$dir" describe -m "Add calc.add" >/dev/null
    jj -R "$dir" new -m "" >/dev/null
    printf 'def add(a, b):\n    return a + b\n' > "$dir/calc.py"
    snap
    ;;

  A04)
    # A stack of three commits; the OLDEST has a typo in its message
    # ("Add fature A"). Task: reword that older commit's message.
    jj git init "$dir" >/dev/null
    printf 'a\n' > "$dir/a.txt"; jj -R "$dir" describe -m "Add fature A" >/dev/null
    jj -R "$dir" new -m "Add feature B" >/dev/null
    printf 'b\n' > "$dir/b.txt"; snap
    jj -R "$dir" new -m "Add feature C" >/dev/null
    printf 'c\n' > "$dir/c.txt"; snap
    ;;

  A05)
    # One commit bundles two unrelated changes: auth.py + README.md.
    # Task: split into two commits, one per concern.
    jj git init "$dir" >/dev/null
    printf 'def login():\n    pass\n'  > "$dir/auth.py"
    printf '# Project\nDocs here.\n'   > "$dir/README.md"
    jj -R "$dir" describe -m "Add login and update README" >/dev/null
    snap
    ;;

  A06)
    # Stack: "Add A" -> "Add B" -> "Add C extras" (each adds its own file).
    # Task: squash the changes from "Add C extras" into the non-adjacent "Add A",
    # leaving "Add B" in between untouched. Correct: jj squash --from C --into A.
    jj git init "$dir" >/dev/null
    printf 'a\n' > "$dir/a.txt"; jj -R "$dir" describe -m "Add A" >/dev/null
    jj -R "$dir" new -m "Add B" >/dev/null
    printf 'b\n' > "$dir/b.txt"; snap
    jj -R "$dir" new -m "Add C extras" >/dev/null
    printf 'c\n' > "$dir/c.txt"; snap
    ;;

  A07)
    # Stack: "Add module A" -> "Add module B" -> "Hotfix".
    # Task: reorder so the hotfix lands right after A and B follows the hotfix.
    jj git init "$dir" >/dev/null
    printf 'a\n' > "$dir/a.txt"; jj -R "$dir" describe -m "Add module A" >/dev/null
    jj -R "$dir" new -m "Add module B" >/dev/null
    printf 'b\n' > "$dir/b.txt"; snap
    jj -R "$dir" new -m "Hotfix" >/dev/null
    printf 'fix\n' > "$dir/fix.txt"; snap
    ;;

  A08)
    # Stack: "Add parser" (defines parser.py) -> "Add CLI" -> "Wire logging";
    # working copy (empty) on top holds TWO uncommitted edits: (a) a fix to
    # parser.py that belongs in "Add parser", and (b) a brand-new scratch.txt
    # that no ancestor owns. Task: fold the parser fix back into "Add parser".
    # Correct: jj absorb (scratch.txt stays in the working copy).
    jj git init "$dir" >/dev/null
    printf 'def parse(x):\n    return x\n' > "$dir/parser.py"
    jj -R "$dir" describe -m "Add parser" >/dev/null
    jj -R "$dir" new -m "Add CLI" >/dev/null
    printf 'cli\n' > "$dir/cli.py"; snap
    jj -R "$dir" new -m "Wire logging" >/dev/null
    printf 'log\n' > "$dir/log.py"; snap
    jj -R "$dir" new -m "" >/dev/null
    printf 'def parse(x):\n    return x.strip()\n' > "$dir/parser.py"
    printf 'scratch\n' > "$dir/scratch.txt"
    snap
    ;;

  A09)
    # Two sibling lines off a common "Base": a "Release prep" line (bookmark
    # 'release') and a "Hotfix urgent" line (bookmark 'main', = working copy).
    # Task: duplicate the hotfix change onto the release line too.
    jj git init "$dir" >/dev/null
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "Base" >/dev/null
    jj -R "$dir" new -m "Release prep" >/dev/null
    printf 'rel\n' > "$dir/release.txt"; snap
    jj -R "$dir" bookmark create release -r @ >/dev/null
    jj -R "$dir" new 'description(substring:"Base")' -m "Hotfix urgent" >/dev/null
    printf 'hotfix\n' > "$dir/hotfix.txt"; snap
    jj -R "$dir" bookmark create main -r @ >/dev/null
    ;;

  A10)
    # Stack: "Add feature A" -> "Debug logging" (unwanted middle commit, adds
    # debug.txt) -> "Add feature C". Task: drop ONLY the debug commit, keeping the
    # other two and their files; descendants reparent automatically.
    jj git init "$dir" >/dev/null
    printf 'a\n' > "$dir/a.txt"; jj -R "$dir" describe -m "Add feature A" >/dev/null
    jj -R "$dir" new -m "Debug logging" >/dev/null
    printf 'debug\n' > "$dir/debug.txt"; snap
    jj -R "$dir" new -m "Add feature C" >/dev/null
    printf 'c\n' > "$dir/c.txt"; snap
    ;;

  A11)
    # Stack: "Add config" (config.txt with timeout=30) -> "Add server" -> "Add docs".
    # Task: change the timeout to 60 IN the original "Add config" commit and have
    # the descendant commits pick up the corrected value automatically.
    jj git init "$dir" >/dev/null
    printf 'mode = prod\ntimeout = 30\n' > "$dir/config.txt"
    jj -R "$dir" describe -m "Add config" >/dev/null
    jj -R "$dir" new -m "Add server" >/dev/null
    printf 'server up\n' > "$dir/server.txt"; snap
    jj -R "$dir" new -m "Add docs" >/dev/null
    printf 'docs\n' > "$dir/docs.txt"; snap
    ;;

  A12)
    # A single commit "Add compute" whose file algo.py once had the CORRECT body
    # (returns 42) but was then overwritten in the same commit with a broken body
    # (returns 0). The good version survives only in the change's evolution history.
    # Task: recover the earlier (correct) content of algo.py.
    jj git init "$dir" >/dev/null
    printf 'def compute():\n    return 42  # the correct answer\n' > "$dir/algo.py"
    jj -R "$dir" describe -m "Add compute" >/dev/null
    snap
    printf 'def compute():\n    return 0  # oops broken\n' > "$dir/algo.py"
    snap
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac
echo "built $id at $dir"
