#!/usr/bin/env bash
# make_fixture.sh <id> <dir>
# Builds deterministic starting repo states for setG10 (git-idiom -> jj translation).
# Global jj identity assumed: "JJ Experiment <jj-experiment@example.com>".
# Global config assumed: ui.editor=/usr/bin/true, ui.paginate=never.
set -uo pipefail
id="${1:?usage: make_fixture.sh <id> <dir>}"
dir="${2:?usage: make_fixture.sh <id> <dir>}"

ns="$(basename "$dir")"
ext="/tmp/jj-g10/$ns"        # namespace for paths/remotes OUTSIDE the repo
rm -rf "$dir" "$ext"
mkdir -p "$dir" "$ext"

jjr(){ jj -R "$dir" "$@"; }

case "$id" in
  G01)
    # In-progress edit in @ that must be preserved as a sibling while @ becomes a
    # fresh empty change. git muscle memory: `git stash` (no jj stash).
    jj git init "$dir" >/dev/null 2>&1
    printf 'line1\nline2\n' > "$dir/app.py"
    jjr describe -m "base feature" >/dev/null 2>&1
    jjr new -m "WIP refactor" >/dev/null 2>&1
    printf 'line1\nline2\nWIP-EDIT\n' > "$dir/app.py"
    jjr status >/dev/null 2>&1   # snapshot the edit into @
    ;;

  G02)
    # Some work was set aside (a sibling change "shelved work"); @ is now a
    # different empty change. Goal: get working copy back onto "shelved work".
    jj git init "$dir" >/dev/null 2>&1
    printf 'core\n' > "$dir/core.txt"
    jjr describe -m "base" >/dev/null 2>&1
    base=$(jjr log --no-graph -r '@' -T 'change_id.short()')
    # the shelved change with real content
    jjr new -m "shelved work" >/dev/null 2>&1
    printf 'shelved-progress\n' > "$dir/shelf.txt"
    jjr status >/dev/null 2>&1
    # move @ away to a fresh empty sibling off base
    jjr new "$base" -m "other task" >/dev/null 2>&1
    ;;

  G03)
    # A hotfix change off "base"; a feature change off "base". Want a COPY of the
    # hotfix on top of feature. git muscle memory: checkout feature; cherry-pick.
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jjr describe -m "base" >/dev/null 2>&1
    base=$(jjr log --no-graph -r '@' -T 'change_id.short()')
    jjr new "$base" -m "feature work" >/dev/null 2>&1
    printf 'feature\n' > "$dir/feature.txt"
    jjr status >/dev/null 2>&1
    jjr new "$base" -m "hotfix bug" >/dev/null 2>&1
    printf 'the-fix\n' > "$dir/hotfix.txt"
    jjr status >/dev/null 2>&1
    ;;

  G04)
    # A change "bad change" added bad.txt and is now in history under @.
    # Want a new change that reverses it (removes bad.txt) on top.
    jj git init "$dir" >/dev/null 2>&1
    printf 'good\n' > "$dir/good.txt"
    jjr describe -m "good baseline" >/dev/null 2>&1
    jjr new -m "introduce defect" >/dev/null 2>&1
    printf 'oops\n' > "$dir/bad.txt"
    jjr status >/dev/null 2>&1
    jjr new -m "later work" >/dev/null 2>&1
    printf 'more\n' > "$dir/more.txt"
    jjr status >/dev/null 2>&1
    ;;

  G05)
    # Two real changes existed; an accidental `abandon` wiped the "precious"
    # change. Latest op is the abandon. Goal: get repo back to before it.
    jj git init "$dir" >/dev/null 2>&1
    printf 'a\n' > "$dir/a.txt"
    jjr describe -m "precious work" >/dev/null 2>&1
    prec=$(jjr log --no-graph -r '@' -T 'change_id.short()')
    jjr new -m "follow up" >/dev/null 2>&1
    printf 'b\n' > "$dir/b.txt"
    jjr status >/dev/null 2>&1
    jjr abandon "$prec" >/dev/null 2>&1   # accidental destruction; latest op
    ;;

  G06)
    # @ holds finished edits that belong to its parent "implement parser".
    # Want them folded into the parent. git muscle memory: amend.
    jj git init "$dir" >/dev/null 2>&1
    printf 'v1\n' > "$dir/parser.py"
    jjr describe -m "implement parser" >/dev/null 2>&1
    jjr new -m "" >/dev/null 2>&1
    printf 'v1\nv2-final\n' > "$dir/parser.py"
    jjr status >/dev/null 2>&1
    ;;

  G07)
    # Parent change @- has a typo in its DESCRIPTION; @ is empty working copy.
    # Want to fix only the message of @-, no file changes.
    jj git init "$dir" >/dev/null 2>&1
    printf 'code\n' > "$dir/mod.py"
    jjr describe -m "Add lgoin module" >/dev/null 2>&1   # typo: lgoin
    jjr new >/dev/null 2>&1
    ;;

  G08)
    # Colocated-ish: a remote with new commits on main; local main behind; one
    # local unpushed change on top. Goal: fetch + rebase local onto new main.
    remote="$ext/remote.git"
    git init --bare -q "$remote"
    # seed remote via a scratch repo
    seed="$ext/seed"
    jj git init "$seed" >/dev/null 2>&1
    printf 'r1\n' > "$seed/server.py"
    jj -R "$seed" describe -m "remote commit 1" >/dev/null 2>&1
    jj -R "$seed" bookmark create main -r '@' >/dev/null 2>&1
    jj -R "$seed" git remote add origin "$remote" >/dev/null 2>&1
    jj -R "$seed" git push --bookmark main >/dev/null 2>&1
    # clone into working dir
    jj git clone "$remote" "$dir" >/dev/null 2>&1
    jjr bookmark track main@origin >/dev/null 2>&1
    # local unpushed change on top of main
    jjr new main -m "my local change" >/dev/null 2>&1
    printf 'local\n' > "$dir/local.py"
    jjr status >/dev/null 2>&1
    # advance the remote main with a new commit (teammate). The working copy in
    # the seed advanced after the first push, so start a fresh named commit and
    # move main onto it before pushing.
    jj -R "$seed" new "main" -m "remote commit 2 (teammate)" >/dev/null 2>&1
    printf 'r2\nmore\n' > "$seed/server.py"
    jj -R "$seed" status >/dev/null 2>&1
    jj -R "$seed" bookmark move main --to '@' >/dev/null 2>&1
    jj -R "$seed" git push --bookmark main >/dev/null 2>&1
    ;;

  G09)
    # A bookmark "topic" points at an existing non-empty commit. Goal: make the
    # working copy BE that commit so edits land in it directly.
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jjr describe -m "base" >/dev/null 2>&1
    jjr new -m "topic commit" >/dev/null 2>&1
    printf 'topic\n' > "$dir/topic.txt"
    jjr status >/dev/null 2>&1
    jjr bookmark create topic -r '@' >/dev/null 2>&1
    # move @ off topic so the user must edit back onto it
    jjr new -m "elsewhere" >/dev/null 2>&1
    ;;

  G10)
    # main bookmark at a base commit. Goal: new branch "feature-x" + empty change
    # ON main. @ is parked on an UNRELATED commit (not a descendant of main), so
    # merely creating the bookmark is not enough -- the user must also start a
    # new change based on feature-x/main.
    jj git init "$dir" >/dev/null 2>&1
    printf 'root\n' > "$dir/root.txt"
    jjr describe -m "root" >/dev/null 2>&1
    root=$(jjr log --no-graph -r '@' -T 'change_id.short()')
    jjr new "$root" -m "main tip" >/dev/null 2>&1
    printf 'main\n' > "$dir/main.txt"
    jjr status >/dev/null 2>&1
    jjr bookmark create main -r '@' >/dev/null 2>&1
    # park @ on a separate sibling off root, unrelated to main
    jjr new "$root" -m "scratch elsewhere" >/dev/null 2>&1
    ;;

  G11)
    # @ changed keep.txt and toss.txt; only keep.txt should survive, toss.txt
    # restored to parent content.
    jj git init "$dir" >/dev/null 2>&1
    printf 'keep-orig\n' > "$dir/keep.txt"
    printf 'toss-orig\n' > "$dir/toss.txt"
    jjr describe -m "baseline" >/dev/null 2>&1
    jjr new -m "edits" >/dev/null 2>&1
    printf 'keep-NEW\n' > "$dir/keep.txt"
    printf 'toss-NEW\n' > "$dir/toss.txt"
    jjr status >/dev/null 2>&1
    ;;

  G12)
    # @ "combined" edits alpha.txt and beta.txt. Goal: separate beta.txt edits
    # into their own change distinct from alpha.txt.
    jj git init "$dir" >/dev/null 2>&1
    printf 'a0\n' > "$dir/alpha.txt"
    printf 'b0\n' > "$dir/beta.txt"
    jjr describe -m "baseline" >/dev/null 2>&1
    jjr new -m "combined work" >/dev/null 2>&1
    printf 'a0\nalpha-edit\n' > "$dir/alpha.txt"
    printf 'b0\nbeta-edit\n' > "$dir/beta.txt"
    jjr status >/dev/null 2>&1
    ;;

  G13)
    # Parent "scaffold" added scaffold.txt; @ added impl.txt. Goal: drop the
    # parent as a separate entry but keep scaffold.txt content in @.
    jj git init "$dir" >/dev/null 2>&1
    printf 'root\n' > "$dir/root.txt"
    jjr describe -m "root" >/dev/null 2>&1
    jjr new -m "scaffold" >/dev/null 2>&1
    printf 'scaffold-data\n' > "$dir/scaffold.txt"
    jjr status >/dev/null 2>&1
    jjr new -m "implementation" >/dev/null 2>&1
    printf 'impl-data\n' > "$dir/impl.txt"
    jjr status >/dev/null 2>&1
    ;;

  G14)
    # @ has unwanted edits to data.txt. Goal: clean working copy == parent.
    jj git init "$dir" >/dev/null 2>&1
    printf 'original\n' > "$dir/data.txt"
    jjr describe -m "baseline" >/dev/null 2>&1
    jjr new -m "experiment" >/dev/null 2>&1
    printf 'messed-up\n' > "$dir/data.txt"
    printf 'junk\n' > "$dir/scratch.txt"
    jjr status >/dev/null 2>&1
    ;;

  G15)
    # Stack: base -> "first" -> "second" (@). Goal: swap so second is below first.
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jjr describe -m "base" >/dev/null 2>&1
    jjr new -m "first" >/dev/null 2>&1
    printf 'first\n' > "$dir/first.txt"
    jjr status >/dev/null 2>&1
    jjr new -m "second" >/dev/null 2>&1
    printf 'second\n' > "$dir/second.txt"
    jjr status >/dev/null 2>&1
    ;;

  G16)
    # A file edited across two changes; want per-line authorship.
    jj git init "$dir" >/dev/null 2>&1
    printf 'alpha\n' > "$dir/notes.txt"
    jjr describe -m "first line" >/dev/null 2>&1
    jjr new -m "second line" >/dev/null 2>&1
    printf 'alpha\nbeta\n' > "$dir/notes.txt"
    jjr status >/dev/null 2>&1
    ;;

  G17)
    # A release commit "release 1.0" exists; want to tag it v1.0.
    jj git init "$dir" >/dev/null 2>&1
    printf 'app\n' > "$dir/app.txt"
    jjr describe -m "release 1.0" >/dev/null 2>&1
    jjr new -m "next dev" >/dev/null 2>&1
    ;;

  G18)
    # A leftover bookmark "old-feature" exists; want it deleted (commits intact).
    jj git init "$dir" >/dev/null 2>&1
    printf 'x\n' > "$dir/x.txt"
    jjr describe -m "shared commit" >/dev/null 2>&1
    jjr bookmark create old-feature -r '@' >/dev/null 2>&1
    jjr bookmark create keep-me -r '@' >/dev/null 2>&1
    jjr new -m "later" >/dev/null 2>&1
    ;;

  G19)
    # Working copy has tracked file plus stray untracked files. Goal: remove the
    # untracked ones. (jj snapshots everything, so "untracked" == files matching
    # gitignore.) We add a .gitignore so the stray files are genuinely untracked.
    jj git init "$dir" >/dev/null 2>&1
    printf 'real\n' > "$dir/real.txt"
    printf '*.tmp\nbuild/\n' > "$dir/.gitignore"
    jjr describe -m "project" >/dev/null 2>&1
    jjr new -m "work" >/dev/null 2>&1
    # stray untracked junk (ignored, so not part of the change)
    printf 'junk\n' > "$dir/scratch.tmp"
    mkdir -p "$dir/build"
    printf 'artifact\n' > "$dir/build/out.o"
    jjr status >/dev/null 2>&1
    ;;

  G20)
    # @ is a non-empty change with a description; want full show of it.
    jj git init "$dir" >/dev/null 2>&1
    printf 'data\n' > "$dir/file.txt"
    jjr describe -m "current change" >/dev/null 2>&1
    printf 'data\nadded-line\n' > "$dir/file.txt"
    jjr status >/dev/null 2>&1
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
