#!/usr/bin/env bash
# make_fixture.sh <task> <dir>
# Builds a deterministic starting repo state for a pilot task at <dir>.
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# ui.editor=true (non-interactive) is assumed set globally.
set -euo pipefail
task="$1"; dir="$2"
rm -rf "$dir"; mkdir -p "$dir"

case "$task" in
  P1)
    # Empty folder, NOT under version control. Agent must init + commit + bookmark.
    : > "$dir/.keep" && rm -f "$dir/.keep"   # ensure dir exists, leave empty
    ;;

  P2)
    # Repo with one commit authored by the GLOBAL identity (JJ Experiment),
    # but repo-local config points to the CORRECT identity (Ada Lovelace).
    # Correct fix: `jj metaedit --update-author` (sets author -> configured = Ada).
    jj git init "$dir" >/dev/null
    printf 'def hello():\n    return "hi"\n' > "$dir/feature.py"
    jj -R "$dir" describe -m "Add feature" >/dev/null
    jj -R "$dir" config set --repo user.name  "Ada Lovelace" >/dev/null
    jj -R "$dir" config set --repo user.email "ada@example.com" >/dev/null
    ;;

  P3)
    # Two separate commits, then an ACCIDENTAL squash folds them into one.
    # The squash is the latest op in `jj op log`.
    # Correct recovery: `jj undo` (or `jj op restore <pre-squash>`).
    jj git init "$dir" >/dev/null
    printf 'parser\n' > "$dir/parser.txt"
    jj -R "$dir" describe -m "Add parser" >/dev/null
    jj -R "$dir" new -m "Add tests" >/dev/null
    printf 'tests\n' > "$dir/tests.txt"
    jj -R "$dir" status >/dev/null            # snapshot tests.txt into @
    jj -R "$dir" squash -u >/dev/null          # fold @ (Add tests) into parent (Add parser)
    ;;

  *) echo "unknown task: $task" >&2; exit 2;;
esac
echo "built $task at $dir"
