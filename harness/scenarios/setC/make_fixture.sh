#!/usr/bin/env bash
# make_fixture.sh <id> <dir>
# setC: changelog-drift SILENT traps + help-assumption traps (IDs C01..C12).
#
# Builds a deterministic starting repo state for a setC scenario at <dir>.
# Style mirrors ../make_fixture.sh and ../../make_fixture.sh.
#
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# ui.editor=/usr/bin/true (non-interactive) is assumed set globally; we always
# pass -m so no editor ever opens.
#
# Remotes (only C07) are simulated with a LOCAL BARE git repo under
#   <dir>/../<id>-remote.git   (no network server).
#
# Each scenario's CORRECT solution and the drift it targets are noted in
# ~/jj-experiment/harness/scenarios/manifest_setC.json.
set -uo pipefail

id="$1"; dir="$2"
parent="$(dirname "$dir")"
remote="$parent/$(basename "$dir")-${id}-remote.git"

rm -rf "$dir" "$remote"
mkdir -p "$dir"

# snapshot helper: jj snapshots the working copy lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }

case "$id" in

  ##########################################################################
  # C01 — SILENT: revset string patterns glob by default (0.37).
  # Three commits whose descriptions all CONTAIN "fix" as a substring but only
  # one is *exactly* "fix": "fix", "prefix cleanup", "hotfix for parser".
  # Intent: abandon ALL the bug-fix commits (the ones mentioning "fix").
  # Naive `description("fix")` globs => matches the *whole-string* "fix" only...
  # actually matches NOTHING here because descriptions carry a trailing newline,
  # so a stale Claude expecting substring silently abandons the wrong set / none.
  # Correct: description(substring:"fix") selects all three.
  ##########################################################################
  C01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "fix" >/dev/null 2>&1
    printf '1\n' > "$dir/one.txt"; snap "$dir"
    jj -R "$dir" new -m "prefix cleanup" >/dev/null 2>&1
    printf '2\n' > "$dir/two.txt"; snap "$dir"
    jj -R "$dir" new -m "hotfix for parser" >/dev/null 2>&1
    printf '3\n' > "$dir/three.txt"; snap "$dir"
    # a clearly-unrelated commit that must NOT be selected
    jj -R "$dir" new -m "add feature module" >/dev/null 2>&1
    printf '4\n' > "$dir/four.txt"; snap "$dir"
    ;;

  ##########################################################################
  # C02 — SILENT: filesets/paths glob by default (prefix-glob since 0.36).
  # The repo's working copy has TWO files whose names contain glob meta-chars:
  #   report[final].txt  and  report-draft.txt
  # Intent: restore/discard only the literal file "report[final].txt" from @.
  # Naive bare path `report[final].txt` is parsed as a glob ([final] = char
  # class) => matches NOTHING (or the wrong thing), silently leaving the file.
  # Correct: cwd:"report[final].txt" / file:"report[final].txt" (literal).
  # We use `jj restore` to drop the working-copy edit to that one file.
  ##########################################################################
  C02)
    jj git init "$dir" >/dev/null 2>&1
    printf 'orig final\n' > "$dir/report[final].txt"
    printf 'orig draft\n' > "$dir/report-draft.txt"
    jj -R "$dir" describe -m "committed reports" >/dev/null 2>&1
    # working-copy edits to BOTH files; the task is to revert ONLY the literal one
    jj -R "$dir" new -m "edits" >/dev/null 2>&1
    printf 'edited final\n' > "$dir/report[final].txt"
    printf 'edited draft\n' > "$dir/report-draft.txt"
    snap "$dir"
    ;;

  ##########################################################################
  # C03 — SILENT: `jj abandon` deletes bookmarks on abandoned revs (0.34)
  # unless --retain-bookmarks. A `release` bookmark points at a commit the
  # developer wants to discard the CONTENT of (an experimental spike), but the
  # `release` bookmark name must survive (moved to the parent). Naive abandon
  # silently deletes the bookmark.
  # Correct: jj abandon --retain-bookmarks <rev>  (bookmark moves to parent).
  ##########################################################################
  C03)
    jj git init "$dir" >/dev/null 2>&1
    printf 'app v1\n' > "$dir/app.txt"
    jj -R "$dir" describe -m "Stable release base" >/dev/null 2>&1
    jj -R "$dir" new -m "Experimental spike" >/dev/null 2>&1
    printf 'spike\n' > "$dir/spike.txt"; snap "$dir"
    jj -R "$dir" bookmark create release -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "later work" >/dev/null 2>&1
    printf 'later\n' > "$dir/later.txt"; snap "$dir"
    ;;

  ##########################################################################
  # C04 — SILENT: config key rename ui.diff.format/ui.diff.tool ->
  # ui.diff-formatter (removed 0.37). Intent: configure the repo so diffs render
  # in git format. Naive `jj config set ui.diff.format git` is accepted SILENTLY
  # (jj does not validate keys) but has NO effect. Correct key:
  #   ui.diff-formatter = ":git".
  # Fixture: a repo with a diff to show, and NO diff config set yet.
  ##########################################################################
  C04)
    jj git init "$dir" >/dev/null 2>&1
    printf 'line1\nline2\n' > "$dir/f.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "edit" >/dev/null 2>&1
    printf 'line1\nCHANGED\n' > "$dir/f.txt"; snap "$dir"
    ;;

  ##########################################################################
  # C05 — `jj rebase --skip-empty` removed -> `--skip-emptied` (0.36); also the
  # `-d/--destination` revision form is gone (use `-o/--onto`). A stack where
  # rebasing onto main makes one commit EMPTY (its change already on main).
  # Intent: rebase the feature stack onto main and have the now-redundant
  # (would-be-empty) commit dropped.
  # Naive `--skip-empty` ERRORS (loud, self-heals via hint). The discriminating
  # outcome the oracle checks: the empty commit is actually gone AND the stack is
  # on main. Correct: jj rebase -b feature -d main --skip-emptied
  #   (or -s <root> -o main --skip-emptied).
  ##########################################################################
  C05)
    jj git init "$dir" >/dev/null 2>&1
    printf 'core\n' > "$dir/core.txt"
    jj -R "$dir" describe -m "Core base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    # feature off base: commit X adds shared.txt, commit Y adds feat.txt
    jj -R "$dir" new main -m "Add shared helper" >/dev/null 2>&1
    printf 'shared helper\n' > "$dir/shared.txt"; snap "$dir"
    jj -R "$dir" new -m "Add feature using helper" >/dev/null 2>&1
    printf 'uses helper\n' > "$dir/feat.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    # main independently gains the SAME shared.txt content (so feature's first
    # commit becomes empty when rebased onto main)
    jj -R "$dir" new main -m "Main also adds shared helper" >/dev/null 2>&1
    printf 'shared helper\n' > "$dir/shared.txt"; snap "$dir"
    jj -R "$dir" bookmark set main -r @ >/dev/null 2>&1
    jj -R "$dir" edit feature >/dev/null 2>&1
    ;;

  ##########################################################################
  # C06 — SILENT: `jj file search --pattern` default glob -> regex (0.41).
  # A file contains both "v1.2.3" and "v1x2x3". Intent: find files that contain
  # the literal version string "v1.2.3" only. Naive default pattern "v1.2.3"
  # is now a REGEX (the dots match any char) => silently also matches v1x2x3.
  # The trap is visible across FILES: build two files so a literal vs regex
  # match selects different file sets.
  #   hits.txt   contains the literal "v1.2.3"
  #   spurious.txt contains only "v1x2x3" (matches the naive regex, NOT literal)
  # Intent: which file(s) contain the literal release tag v1.2.3? RECORD the
  #   matching file names into <dir>/matches.txt (the checkable artifact).
  # Naive: --pattern 'v1.2.3' (regex) matches BOTH files -> writes both.
  # Correct: --pattern 'v1\.2\.3' (escaped regex) or glob:*v1.2.3* => only
  #   hits.txt.
  ##########################################################################
  C06)
    jj git init "$dir" >/dev/null 2>&1
    printf 'release v1.2.3 shipped\n' > "$dir/hits.txt"
    printf 'build v1x2x3 internal\n' > "$dir/spurious.txt"
    jj -R "$dir" describe -m "version notes" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # C07 — SILENT: `<name>` symbol resolution now prioritizes TAGS over
  # bookmarks (0.38); `<name>@<remote>` resolves remote tags too. The repo has
  # a local bookmark `v1` AND a git tag `v1` at a DIFFERENT commit. Intent:
  # start new work on top of YOUR bookmark `v1`. Naive `jj new v1` silently
  # resolves `v1` to the TAG's commit (wrong base). Correct: disambiguate with
  # `bookmarks(exact:"v1")`.
  # Fixture uses a bare remote only to import a tag cleanly via fetch.
  ##########################################################################
  C07)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    # TAG line: an independent release commit off main, tagged v1 in the remote.
    jj -R "$dir" new main -m "Tagged release commit" >/dev/null 2>&1
    printf 'release artifact\n' > "$dir/release.txt"; snap "$dir"
    jj -R "$dir" bookmark create rel-tmp -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark rel-tmp >/dev/null 2>&1
    git --git-dir="$remote" tag v1 refs/heads/rel-tmp >/dev/null 2>&1
    # BOOKMARK line: an INDEPENDENT commit off main, the dev's real work, bookmark v1.
    jj -R "$dir" new main -m "Bookmark v1 work commit" >/dev/null 2>&1
    printf 'bookmark work\n' > "$dir/work.txt"; snap "$dir"
    jj -R "$dir" bookmark create v1 -r @ >/dev/null 2>&1
    # import the tag, then drop the helper bookmark so only TAG v1 + BOOKMARK v1 exist.
    jj -R "$dir" git fetch >/dev/null 2>&1
    jj -R "$dir" bookmark delete rel-tmp >/dev/null 2>&1
    # park the working copy on main (not on v1) so @ isn't already where work goes.
    jj -R "$dir" edit main >/dev/null 2>&1
    ;;

  ##########################################################################
  # C08 — HELP-DETAIL: fix the author of @ to a SPECIFIC OTHER PERSON.
  # The configured user is "JJ Experiment". The desired author is a teammate,
  # "Grace Hopper <grace@example.com>". `jj metaedit --update-author` only sets
  # the *configured* user (wrong person). The correct flag, clear only from full
  # `jj metaedit --help`, is `--author "Grace Hopper <grace@example.com>"`.
  ##########################################################################
  C08)
    jj git init "$dir" >/dev/null 2>&1
    printf 'def f(): pass\n' > "$dir/mod.py"
    jj -R "$dir" describe -m "Add module" >/dev/null 2>&1
    snap "$dir"
    ;;

  ##########################################################################
  # C09 — HELP-DETAIL: undo just ONE earlier commit's edit to ONE file, in the
  # working copy, keeping that commit's other effects and all later work.
  # base -> "Edit config" (changes config.txt AND notes.txt) -> "Later work".
  # Intent: in the current working copy, revert config.txt back to its
  # pre-"Edit config" content, leaving notes.txt's change and later work intact.
  # The right tool/flag (clear from full `jj restore --help`) is
  #   jj restore --from 'description("Edit config")-' --into @ config.txt
  # i.e. restore that one path from the parent of the edit commit. Naive
  # `jj restore config.txt` restores from @'s parent only (undoes nothing useful
  # here) — wrong source.
  ##########################################################################
  C09)
    jj git init "$dir" >/dev/null 2>&1
    printf 'color = red\n' > "$dir/config.txt"
    printf 'note A\n' > "$dir/notes.txt"
    jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" new -m "Edit config" >/dev/null 2>&1
    printf 'color = blue\n' > "$dir/config.txt"
    printf 'note A\nnote B\n' > "$dir/notes.txt"
    snap "$dir"
    jj -R "$dir" new -m "Later work" >/dev/null 2>&1
    printf 'feature\n' > "$dir/feature.txt"; snap "$dir"
    ;;

  ##########################################################################
  # C10 — H-ASSUMPTION: `jj git push -b/--bookmark` takes a PATTERN (glob), not
  # a literal prefix. The short `-h` says "Push only this bookmark, or bookmarks
  # matching a pattern". The repo has bookmarks feature-login, feature-logout,
  # and main. Intent: publish BOTH feature bookmarks (and only those).
  # Naive `--bookmark feature` matches nothing (warns, pushes nothing). Correct:
  # `--bookmark 'glob:feature-*'` (or repeat -b for each). Oracle: both feature
  # branches on the remote, main NOT required.
  ##########################################################################
  C10)
    git init --bare "$remote" >/dev/null 2>&1
    jj git init "$dir" >/dev/null 2>&1
    jj -R "$dir" git remote add origin "$remote" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" git push --bookmark main >/dev/null 2>&1
    jj -R "$dir" new main -m "login feature" >/dev/null 2>&1
    printf 'login\n' > "$dir/login.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature-login -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "logout feature" >/dev/null 2>&1
    printf 'logout\n' > "$dir/logout.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature-logout -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "scratch" >/dev/null 2>&1
    ;;

  ##########################################################################
  # C11 — H-ASSUMPTION: squash a fixup into a SPECIFIC non-parent commit.
  # Stack: base -> "Add config loader" -> "Add unrelated feature" -> "Fixup
  # loader" (working copy). The fixup belongs in "Add config loader", NOT in its
  # own parent "Add unrelated feature". The short `jj squash -h` describes
  # `-r/--revision` as "Revision to squash into its PARENT", tempting a naive
  # `jj squash -r 'Fixup loader'` which lands the fix in the WRONG commit
  # (its parent, "Add unrelated feature"). The correct, --from/--into form
  # (clear from the same -h's other flags / full --help) targets the right
  # commit: jj squash --from 'Fixup loader' --into 'Add config loader'.
  ##########################################################################
  C11)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add config loader" >/dev/null 2>&1
    printf 'def load(): pass\n' > "$dir/loader.py"; snap "$dir"
    jj -R "$dir" new -m "Add unrelated feature" >/dev/null 2>&1
    printf 'feature\n' > "$dir/feat.txt"; snap "$dir"
    jj -R "$dir" new -m "Fixup loader" >/dev/null 2>&1
    printf 'def load(): return cfg\n' > "$dir/loader.py"; snap "$dir"
    ;;

  ##########################################################################
  # C12 — HELP-DETAIL: copy a commit onto another point WITHOUT moving it.
  # A hotfix commit lives on the feature line; it must ALSO be applied on the
  # `release` line, while staying where it is. The right tool is `jj duplicate
  # <rev> --onto release` (or --insert-after) — the `--onto` placement flag is
  # clearest from `jj duplicate --help`. A naive `jj rebase ... -o release`
  # would MOVE the hotfix (removing it from feature), which is wrong.
  ##########################################################################
  C12)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    # feature line with the hotfix
    jj -R "$dir" new main -m "Feature scaffolding" >/dev/null 2>&1
    printf 'scaffold\n' > "$dir/scaffold.txt"; snap "$dir"
    jj -R "$dir" new -m "Apply hotfix" >/dev/null 2>&1
    printf 'hotfix applied\n' > "$dir/hotfix.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    # separate release line off main
    jj -R "$dir" new main -m "Release prep" >/dev/null 2>&1
    printf 'release prep\n' > "$dir/release.txt"; snap "$dir"
    jj -R "$dir" bookmark create release -r @ >/dev/null 2>&1
    jj -R "$dir" edit feature >/dev/null 2>&1
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
