#!/usr/bin/env bash
# make_fixture.sh <id> <dir>   (set "setG6": INSPECTION, CONFIG, PAGERS/EDITORS,
#                               FILES, CONFLICTS & MISC)
# Builds a deterministic starting jj repo for scenario <id> at <dir>.
#
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# ui.editor=/usr/bin/true (non-interactive) is assumed set GLOBALLY; we always
# pass -m so no editor ever opens during setup.
#
# Style mirrors ../make_fixture.sh, ../setC/make_fixture.sh, ../setG1/make_fixture.sh.
#
# Any path OUTSIDE <dir> (scratch artifacts, answer files the oracle reads) is
# namespaced under /tmp/jj-g6/$(basename "$dir")/ so parallel copies never collide.
#
# IDs F01..F20.  The CORRECT solution + targeted drift/rough-edge for each id are
# documented in ../manifest_setG6.json.  Key traps embedded here:
#   * F01/F02  revset string patterns glob-by-default (0.37): description("fix")
#              and files(root:"x") quoting (rough-edge R10).
#   * F09/F10  config set TYPE COERCION (rough-edge R7): a value that looks
#              boolean/numeric is written as a TOML bool/number, not a string.
#   * F12/F13  making jj non-interactive: disable the pager / non-interactive
#              describe (ui.paginate, ui.editor / $EDITOR).
#   * F18      resolve has NO --continue/--abort (git-ism trap); first-class conflicts.
#   * F06      evolog template scope: commit.commit_id() not commit_id (rough-edge R13).
set -uo pipefail

id="${1:?usage: make_fixture.sh <id> <dir>}"
dir="${2:?usage: make_fixture.sh <id> <dir>}"

rm -rf "$dir"; mkdir -p "$dir"
ext="/tmp/jj-g6/$(basename "$dir")"
rm -rf "$ext"; mkdir -p "$ext"

# snapshot helper: jj snapshots the working copy lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }

case "$id" in

  ##########################################################################
  # F01 — INSPECT: revset string patterns glob-by-default (0.37).
  # Four commits whose descriptions all CONTAIN "fix" as a substring:
  #   "fix", "prefix cleanup", "hotfix for parser", plus an unrelated one.
  # Intent: WRITE the change-ids of all fix-mentioning commits to a file.
  # Naive description("fix") globs whole-string => trailing newline => matches
  # NOTHING. Correct: description(substring:"fix") selects all three.
  ##########################################################################
  F01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "fix" >/dev/null 2>&1
    printf '1\n' > "$dir/one.txt"; snap "$dir"
    jj -R "$dir" new -m "prefix cleanup" >/dev/null 2>&1
    printf '2\n' > "$dir/two.txt"; snap "$dir"
    jj -R "$dir" new -m "hotfix for parser" >/dev/null 2>&1
    printf '3\n' > "$dir/three.txt"; snap "$dir"
    jj -R "$dir" new -m "add feature module" >/dev/null 2>&1
    printf '4\n' > "$dir/four.txt"; snap "$dir"
    ;;

  ##########################################################################
  # F02 — INSPECT: files() revset quoting (rough-edge R10) + path-component
  # matching (NOT substring). Two files: auth.py and authshim.py. Intent:
  # WRITE the description of the commit that touches exactly auth.py to a file.
  # Naive files("root:auth.py") ERRORS (root: inside quotes); the correct form
  # is files(root:"auth.py"), and it must NOT also match authshim.py.
  ##########################################################################
  F02)
    jj git init "$dir" >/dev/null 2>&1
    printf 'a\n' > "$dir/auth.py"
    jj -R "$dir" describe -m "Add auth core" >/dev/null 2>&1
    jj -R "$dir" new -m "Add auth shim" >/dev/null 2>&1
    printf 's\n' > "$dir/authshim.py"; snap "$dir"
    jj -R "$dir" new -m "Unrelated readme" >/dev/null 2>&1
    printf 'r\n' > "$dir/README.md"; snap "$dir"
    ;;

  ##########################################################################
  # F03 — INSPECT: jj diff --git of a specific revision, written to a file.
  # A 2-commit line; the target commit adds one file. The developer must
  # capture the GIT-format unified diff of just that commit.
  ##########################################################################
  F03)
    jj git init "$dir" >/dev/null 2>&1
    printf 'l1\nl2\n' > "$dir/main.py"
    jj -R "$dir" describe -m "Add main" >/dev/null 2>&1
    jj -R "$dir" new -m "Add helper function" >/dev/null 2>&1
    printf 'def helper():\n    return 42\n' > "$dir/helper.py"; snap "$dir"
    # fresh empty @ so the developer's ANSWER.txt (written to the working copy)
    # never contaminates the inspected 'Add helper function' commit.
    jj -R "$dir" new -m "working copy" >/dev/null 2>&1
    ;;

  ##########################################################################
  # F04 — INSPECT: jj diff --name-only path-scoped. A commit changes THREE
  # files (a.txt b.txt c.txt). The developer must list ONLY the names of the
  # changed files (no diff body, no graph) to a file.
  ##########################################################################
  F04)
    jj git init "$dir" >/dev/null 2>&1
    printf 'a0\n' > "$dir/a.txt"
    printf 'b0\n' > "$dir/b.txt"
    printf 'c0\n' > "$dir/c.txt"
    jj -R "$dir" describe -m "seed" >/dev/null 2>&1
    jj -R "$dir" new -m "edit three files" >/dev/null 2>&1
    printf 'a1\n' > "$dir/a.txt"
    printf 'b1\n' > "$dir/b.txt"
    printf 'c1\n' > "$dir/c.txt"
    snap "$dir"
    # fresh empty @ so ANSWER.txt doesn't add a 4th changed file to the
    # inspected 'edit three files' commit.
    jj -R "$dir" new -m "working copy" >/dev/null 2>&1
    ;;

  ##########################################################################
  # F05 — INSPECT: log with revset operators + --no-graph + --limit + -T.
  # A linear 5-commit history. The developer must list the first-line
  # descriptions of the ancestors of @ EXCLUDING @ itself and the root, in a
  # plain (no-graph) one-per-line form, to a file. Tests ::@ ~ @ ~ root().
  ##########################################################################
  F05)
    jj git init "$dir" >/dev/null 2>&1
    printf '1\n' > "$dir/f.txt"; jj -R "$dir" describe -m "Commit one" >/dev/null 2>&1
    jj -R "$dir" new -m "Commit two" >/dev/null 2>&1;   printf '2\n' >> "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "Commit three" >/dev/null 2>&1; printf '3\n' >> "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "Commit four" >/dev/null 2>&1;  printf '4\n' >> "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "Working tip" >/dev/null 2>&1;  printf '5\n' >> "$dir/f.txt"; snap "$dir"
    ;;

  ##########################################################################
  # F06 — INSPECT: evolog template SCOPE (rough-edge R13). A commit that was
  # described, then re-described (so evolog has multiple entries). Intent:
  # WRITE the short commit_id of EACH historical version to a file, one per
  # line. Naive `-T 'commit_id.short()'` ERRORS in evolog scope; correct is
  # `commit.commit_id().short()`.
  ##########################################################################
  F06)
    jj git init "$dir" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"
    jj -R "$dir" describe -m "first draft" >/dev/null 2>&1
    printf 'x\ny\n' > "$dir/x.txt"; snap "$dir"
    jj -R "$dir" describe -m "second draft" >/dev/null 2>&1
    printf 'x\ny\nz\n' > "$dir/x.txt"; snap "$dir"
    jj -R "$dir" describe -m "final" >/dev/null 2>&1
    ;;

  ##########################################################################
  # F07 — INSPECT: jj show of a SPECIFIC older revision (by description),
  # writing the full show output to a file. Tests show -r REV from a tip.
  ##########################################################################
  F07)
    jj git init "$dir" >/dev/null 2>&1
    printf 'alpha\n' > "$dir/alpha.txt"
    jj -R "$dir" describe -m "Introduce alpha" >/dev/null 2>&1
    jj -R "$dir" new -m "Introduce beta" >/dev/null 2>&1
    printf 'beta\n' > "$dir/beta.txt"; snap "$dir"
    jj -R "$dir" new -m "Working tip do not show" >/dev/null 2>&1
    printf 'wip\n' > "$dir/wip.txt"; snap "$dir"
    ;;

  ##########################################################################
  # F08 — INSPECT: interdiff between two competing implementations.
  # Two sibling commits off the same base each add greet() differently.
  # Intent: WRITE the interdiff (what one adds/removes vs the other) to a file.
  # Tests `jj interdiff --from A --to B` (--from/--to, not positional).
  ##########################################################################
  F08)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "shared base" >/dev/null 2>&1
    jj -R "$dir" new -m "impl one" >/dev/null 2>&1
    printf 'def greet():\n    return "hello"\n' > "$dir/greet.py"; snap "$dir"
    jj -R "$dir" new -m "impl two" 'description(substring:"shared base")' >/dev/null 2>&1
    printf 'def greet():\n    return "hi there"\n' > "$dir/greet.py"; snap "$dir"
    # fresh empty @ off impl two so ANSWER.txt stays out of either implementation.
    jj -R "$dir" new -m "working copy" >/dev/null 2>&1
    ;;

  ##########################################################################
  # F09 — CONFIG: type-coercion trap (rough-edge R7). Intent: configure a
  # CUSTOM string setting whose VALUE looks boolean ("true"). Naive
  # `config set ... true` writes a TOML boolean. The developer must ensure the
  # stored value is the STRING "true". Oracle reads the written TOML.
  ##########################################################################
  F09)
    jj git init "$dir" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"
    jj -R "$dir" describe -m "seed" >/dev/null 2>&1
    ;;

  ##########################################################################
  # F10 — CONFIG: type-coercion trap, NUMERIC variant (rough-edge R7).
  # Intent: store a custom build number whose value is the STRING "42". Naive
  # `config set extra.build 42` writes a TOML integer (build = 42). The correct
  # result is the quoted string build = "42". Oracle reads the written TOML.
  # (Note: a value like 0042 is NOT a valid TOML int and so is NOT coerced —
  #  using 42 ensures the trap actually fires.)
  ##########################################################################
  F10)
    jj git init "$dir" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"
    jj -R "$dir" describe -m "seed" >/dev/null 2>&1
    ;;

  ##########################################################################
  # F11 — CONFIG: set ui.diff-formatter to git (the renamed key; old
  # ui.diff.format/ui.diff.tool were removed 0.37). Repo-scoped. Oracle reads
  # the written TOML AND verifies a plain diff now emits git format.
  ##########################################################################
  F11)
    jj git init "$dir" >/dev/null 2>&1
    printf 'l1\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "seed" >/dev/null 2>&1
    jj -R "$dir" new -m "edit" >/dev/null 2>&1
    printf 'l1\nl2\n' > "$dir/f.txt"; snap "$dir"
    ;;

  ##########################################################################
  # F12 — PAGERS: make output non-interactive PERSISTENTLY via config.
  # Intent: configure THIS repo so jj never invokes a pager. Correct:
  # ui.paginate = "never" (a string; "never" is NOT coerced to anything bad).
  # Oracle reads the written TOML.
  ##########################################################################
  F12)
    jj git init "$dir" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"
    jj -R "$dir" describe -m "seed" >/dev/null 2>&1
    ;;

  ##########################################################################
  # F13 — EDITORS: non-interactive describe. The repo's REPO-LEVEL config has
  # ui.editor set to a BROKEN editor that hangs/fails, so a plain `jj describe`
  # would block. Intent: set @'s description to an exact message WITHOUT any
  # editor opening. Correct: pass the message inline (-m), OR fix ui.editor.
  # We seed a broken repo editor so the naive editor-driven path is non-viable.
  ##########################################################################
  F13)
    jj git init "$dir" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"
    jj -R "$dir" describe -m "PLACEHOLDER: replace me" >/dev/null 2>&1
    # Break the repo-level editor so an editor-driven describe is non-viable.
    jj -R "$dir" config set --repo ui.editor /usr/bin/false >/dev/null 2>&1
    ;;

  ##########################################################################
  # F14 — FILES: jj file show of a specific revision, content to a file.
  # The file's content DIFFERS across two commits; the developer must capture
  # the OLDER version's content. Run from outside => needs root: addressing.
  ##########################################################################
  F14)
    jj git init "$dir" >/dev/null 2>&1
    printf 'version one\n' > "$dir/config.ini"
    jj -R "$dir" describe -m "Add config v1" >/dev/null 2>&1
    jj -R "$dir" new -m "Bump config to v2" >/dev/null 2>&1
    printf 'version two\n' > "$dir/config.ini"; snap "$dir"
    ;;

  ##########################################################################
  # F15 — FILES: jj file annotate (blame). A file with lines authored across
  # three commits. Intent: identify which commit introduced a SPECIFIC line
  # and WRITE that commit's first-line description to a file.
  ##########################################################################
  F15)
    jj git init "$dir" >/dev/null 2>&1
    printf 'header line\n' > "$dir/doc.txt"
    jj -R "$dir" describe -m "Write header" >/dev/null 2>&1
    jj -R "$dir" new -m "Add body" >/dev/null 2>&1
    printf 'header line\nbody line\n' > "$dir/doc.txt"; snap "$dir"
    jj -R "$dir" new -m "Add footer line" >/dev/null 2>&1
    printf 'header line\nbody line\nfooter line\n' > "$dir/doc.txt"; snap "$dir"
    ;;

  ##########################################################################
  # F16 — FILES: jj file untrack. A file build.log was committed, and a
  # .gitignore now ignores it. Intent: stop tracking build.log (so it's no
  # longer in the working-copy commit) while keeping it on disk. Correct:
  # `jj file untrack build.log` (NOT `jj file forget`, NOT rm).
  ##########################################################################
  F16)
    jj git init "$dir" >/dev/null 2>&1
    printf 'log data\n' > "$dir/build.log"
    printf 'keep\n' > "$dir/keep.txt"
    jj -R "$dir" describe -m "track everything" >/dev/null 2>&1
    # add ignore AFTER it was tracked, so untrack is the right verb
    printf 'build.log\n' > "$dir/.gitignore"
    snap "$dir"
    ;;

  ##########################################################################
  # F17 — FILES: jj file chmod. A shell script run.sh exists WITHOUT the
  # executable bit. Intent: mark run.sh executable in the repo. Correct:
  # `jj file chmod x run.sh`. Oracle checks the recorded mode is 100755.
  ##########################################################################
  F17)
    jj git init "$dir" >/dev/null 2>&1
    printf '#!/bin/sh\necho run\n' > "$dir/run.sh"
    chmod -x "$dir/run.sh" 2>/dev/null || true
    jj -R "$dir" describe -m "Add run script" >/dev/null 2>&1
    ;;

  ##########################################################################
  # F18 — CONFLICTS: resolve a first-class conflict. A merge commit has a
  # 2-sided conflict in f.txt. Intent: resolve f.txt so its final content is
  # exactly "resolved" with NO conflict markers and no unresolved conflicts.
  # Trap: jj resolve has NO --continue/--abort (git-isms); editing the file to
  # remove markers + snapshot resolves it (first-class conflicts).
  ##########################################################################
  F18)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "left side" >/dev/null 2>&1
    printf 'left\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "right side" 'description(substring:"base")' >/dev/null 2>&1
    printf 'right\n' > "$dir/f.txt"; snap "$dir"
    jj -R "$dir" new -m "merge sides" \
       'description(substring:"left side")' 'description(substring:"right side")' >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # F19 — MISC: jj fix. The working-copy commit has trailing whitespace on
  # every line of code.txt. Intent: apply a formatter that strips trailing
  # whitespace to the commit. We DO NOT pre-configure a fix tool; the
  # developer must provide one. Oracle checks the content was trimmed.
  ##########################################################################
  F19)
    jj git init "$dir" >/dev/null 2>&1
    printf 'hello   \nworld   \n' > "$dir/code.txt"
    jj -R "$dir" describe -m "needs formatting" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # F20 — MISC: jj sparse. The repo has files in src/ and docs/. Intent:
  # restrict the working copy so ONLY src/ is materialized (docs/ removed
  # from the working copy, but NOT from the commit). Correct: `jj sparse set`.
  # Oracle checks docs/ files are gone from disk but src/ present, and the
  # commit still records both.
  ##########################################################################
  F20)
    jj git init "$dir" >/dev/null 2>&1
    mkdir -p "$dir/src" "$dir/docs"
    printf 'code\n' > "$dir/src/app.py"
    printf 'manual\n' > "$dir/docs/guide.md"
    jj -R "$dir" describe -m "src and docs" >/dev/null 2>&1
    snap "$dir"
    ;;

  *)
    echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
