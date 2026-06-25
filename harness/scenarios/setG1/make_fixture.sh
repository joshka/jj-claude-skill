#!/usr/bin/env bash
# make_fixture.sh <id> <dir>   (set "setG1": commit MESSAGES & shell escaping)
# Builds a deterministic starting jj repo for scenario <id> at <dir>.
# Global jj identity + ui.editor=/usr/bin/true (non-interactive) assumed set globally.
#
# Every scenario starts from a repo with ONE working-copy commit (@) that already
# has a PLACEHOLDER description ("PLACEHOLDER: replace me"), so an "untouched"
# run reliably FAILS the oracle. The developer's job is to set @'s description to
# the EXACT target text (or, for some ids, an older rev / a cleared description).
#
# Any path outside <dir> is namespaced under /tmp/jj-g1/$(basename "$dir")/ so
# parallel copies never collide.
set -uo pipefail
id="${1:?usage: make_fixture.sh <id> <dir>}"
dir="${2:?usage: make_fixture.sh <id> <dir>}"

rm -rf "$dir"; mkdir -p "$dir"
ext="/tmp/jj-g1/$(basename "$dir")"
rm -rf "$ext"; mkdir -p "$ext"

# Standard single-commit start with a placeholder description on @.
init_with_placeholder() {
  jj git init "$dir" >/dev/null 2>&1
  printf 'print("hello")\n' > "$dir/app.py"
  jj -R "$dir" describe -m "PLACEHOLDER: replace me" >/dev/null 2>&1
}

case "$id" in
  D01|D02|D03|D04|D05|D06|D08|D09|D10|D11|D12|D17|D18)
    # Plain single-commit start; developer sets @'s description to exact target.
    init_with_placeholder
    ;;

  D07)
    # Two-paragraph (multi -m) target on @.
    init_with_placeholder
    ;;

  D13)
    # Start WITH a non-empty description; goal is to CLEAR it (empty description).
    jj git init "$dir" >/dev/null 2>&1
    printf 'print("hello")\n' > "$dir/app.py"
    jj -R "$dir" describe -m "DELETE ME: this description should be removed" >/dev/null 2>&1
    ;;

  D14)
    # A sibling commit already has description "Update deps". The developer must
    # give @ a description that is BYTE-IDENTICAL to that sibling's.
    jj git init "$dir" >/dev/null 2>&1
    # Describe the initial @ as the reference commit "Update deps", then start a
    # fresh empty working-copy commit off root() that becomes the new @ to title.
    jj -R "$dir" describe -m "Update deps" >/dev/null 2>&1
    jj -R "$dir" new 'root()' >/dev/null 2>&1
    jj -R "$dir" describe -m "PLACEHOLDER: replace me" >/dev/null 2>&1
    ;;

  D15)
    # Describe a SPECIFIC OLDER revision (not @). Build a 3-commit stack:
    #   root -> [target, desc "OLD: fix me"] -> [middle "Add tests"] -> @ "WIP do not touch"
    # The developer must retitle ONLY the older "OLD: fix me" commit to
    #   "Resolve race in worker pool", leaving @ and the middle commit untouched.
    # and the middle commit untouched. The target commit is tagged with bookmark
    # "target" so the oracle can locate it deterministically.
    jj git init "$dir" >/dev/null 2>&1
    printf 'a\n' > "$dir/a.txt"
    jj -R "$dir" describe -m "OLD: fix me" >/dev/null 2>&1
    jj -R "$dir" bookmark create target -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add tests" >/dev/null 2>&1
    printf 'b\n' > "$dir/b.txt"
    jj -R "$dir" new -m "WIP do not touch" >/dev/null 2>&1
    printf 'c\n' > "$dir/c.txt"
    ;;

  D16)
    # `jj commit -m` target (special chars). Start with an UNCOMMITTED change so
    # `jj commit` is the natural verb; the committed commit (@-) gets the message.
    jj git init "$dir" >/dev/null 2>&1
    printf 'print("hello")\n' > "$dir/app.py"
    # leave @ empty-described and with a staged file to commit
    ;;

  *)
    echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
