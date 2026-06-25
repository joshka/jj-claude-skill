#!/usr/bin/env bash
# make_fixture.sh <id> <dir>
# setG2: HISTORY REWRITING (IDs H01..H18).
#
# Builds a deterministic starting repo state for a setG2 scenario at <dir>.
# Style mirrors ../make_fixture.sh and ../../make_fixture.sh.
#
# Global jj identity is "JJ Experiment <jj-experiment@example.com>".
# ui.editor=/usr/bin/true (non-interactive) is assumed set globally; we always
# pass -m so no editor ever opens. Interactive squash/split/restore/absorb are
# AVOIDED entirely (every solution has a non-interactive, path/revset form).
#
# Any outside path is namespaced by $(basename "$dir") under /tmp/jj-g2/.
#
# Each scenario's CORRECT solution and the trap it targets are noted inline and
# in ~/jj-experiment/harness/scenarios/manifest_setG2.json.
set -uo pipefail

id="$1"; dir="$2"
ns="/tmp/jj-g2/$(basename "$dir")"

rm -rf "$dir" "$ns"
mkdir -p "$dir"

# snapshot helper: jj snapshots the working copy lazily; `jj status` forces it.
snap(){ jj -R "$1" status >/dev/null 2>&1; }

case "$id" in

  ##########################################################################
  # H01 — squash DEFAULT (@ into its parent).
  # A finished feature commit sits on top of its base; the working-copy commit
  # holds a tiny follow-up edit that belongs in the feature commit. Intent: fold
  # the working-copy change down into the parent. Correct: plain `jj squash`.
  # (Discriminates against doing nothing, and against squashing the wrong pair.)
  ##########################################################################
  H01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add login feature" >/dev/null 2>&1
    printf 'login v1\n' > "$dir/login.py"; snap "$dir"
    jj -R "$dir" new -m "tweak login" >/dev/null 2>&1
    printf 'extra config\n' > "$dir/login.conf"; snap "$dir"
    ;;

  ##########################################################################
  # H02 — squash --from/--into NON-ADJACENT (direction confusion).
  # Stack: base -> "Add parser" -> "Refine parser" (tip, @-). The polish in the
  # tip belongs back in "Add parser". They are PARENT/CHILD but the dev must name
  # source and destination correctly. Correct:
  #   jj squash --from "Refine parser" --into "Add parser"
  # Naive reversed (--from parser --into refine) moves the WRONG content.
  ##########################################################################
  H02)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add parser" >/dev/null 2>&1
    printf 'def parse(): pass\n' > "$dir/parser.py"; snap "$dir"
    jj -R "$dir" new -m "Refine parser" >/dev/null 2>&1
    printf 'refined\n' > "$dir/refine.txt"; snap "$dir"
    # park @ on a fresh empty child so the tip isn't @ (avoids accidental default squash)
    jj -R "$dir" new -m "wip" >/dev/null 2>&1
    ;;

  ##########################################################################
  # H03 — squash -r folds into the WRONG commit (its PARENT), not where wanted.
  # Stack: base -> "Add config loader" -> "Add unrelated feature" -> "Fixup
  # loader" (tip). The fixup belongs in "Add config loader" (two commits down),
  # NOT in its direct parent "Add unrelated feature". Naive `jj squash -r "Fixup
  # loader"` (or `-r @`) lands it in the PARENT. Correct:
  #   jj squash --from "Fixup loader" --into "Add config loader".
  ##########################################################################
  H03)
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
  # H04 — PARTIAL path squash (move only one file down).
  # The working-copy commit "mixed work" touches TWO files: schema.sql (belongs
  # in the parent "Add schema") and notes.md (genuine WIP, must stay in @).
  # Intent: fold only schema.sql down into the parent, keeping notes.md in @.
  # Correct: jj squash schema.sql  (path-scoped). Naive plain `jj squash` folds
  # BOTH files down (notes.md wrongly leaves @).
  ##########################################################################
  H04)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add schema" >/dev/null 2>&1
    printf 'CREATE TABLE t1;\n' > "$dir/schema.sql"; snap "$dir"
    jj -R "$dir" new -m "mixed work" >/dev/null 2>&1
    printf 'CREATE TABLE t1;\nALTER TABLE t1 ADD c1;\n' > "$dir/schema.sql"
    printf 'TODO: keep iterating\n' > "$dir/notes.md"; snap "$dir"
    ;;

  ##########################################################################
  # H05 — squash -u / --use-destination-message.
  # @ ("scratch wip notes") folds into parent ("Implement cache layer"); both
  # have non-empty descriptions, so a plain squash would prompt for a combined
  # message (editor = /usr/bin/true => empty/garbled). Intent: fold up and KEEP
  # the parent's message, discarding the scratch one. Correct: jj squash -u.
  ##########################################################################
  H05)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "Implement cache layer" >/dev/null 2>&1
    printf 'cache v1\n' > "$dir/cache.py"; snap "$dir"
    jj -R "$dir" new -m "scratch wip notes" >/dev/null 2>&1
    printf 'cache v2\n' > "$dir/cache.py"; snap "$dir"
    ;;

  ##########################################################################
  # H06 — squash -m COMBINED message.
  # @ ("part 2 of metrics") folds into parent ("part 1 of metrics") and the dev
  # wants the merged commit titled exactly "Add metrics dashboard". Correct:
  #   jj squash -m "Add metrics dashboard".
  ##########################################################################
  H06)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "part 1 of metrics" >/dev/null 2>&1
    printf 'metrics core\n' > "$dir/metrics.py"; snap "$dir"
    jj -R "$dir" new -m "part 2 of metrics" >/dev/null 2>&1
    printf 'dashboard\n' > "$dir/dashboard.py"; snap "$dir"
    ;;

  ##########################################################################
  # H07 — SPLIT by path (which side gets the file/description).
  # The working-copy commit "feature plus refactor" bundles TWO unrelated
  # changes: refactor.py (a prep refactor) and feature.py (the feature). Intent:
  # split them into TWO commits so refactor.py lands in a FIRST (lower) commit
  # described "Refactor helpers" and feature.py stays above. Correct (verified):
  #   jj split -m "Refactor helpers" refactor.py
  #   -> the NAMED paths go into the new LOWER commit with the new message; the
  #      remainder + ORIGINAL description stay in the upper commit.
  ##########################################################################
  H07)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "feature plus refactor" >/dev/null 2>&1
    printf 'def helper(): pass  # refactored\n' > "$dir/refactor.py"
    printf 'def feature(): pass\n' > "$dir/feature.py"; snap "$dir"
    ;;

  ##########################################################################
  # H08 — SPLIT --parallel (siblings, not a stack).
  # The working-copy commit "two independent fixes" holds fix_a.txt and
  # fix_b.txt, two INDEPENDENT fixes that should become SIBLINGS on the same base
  # (not stacked). Intent: split fix_a.txt off as a parallel commit "Fix A".
  # Correct: jj split --parallel -m "Fix A" fix_a.txt.
  ##########################################################################
  H08)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "Common base" >/dev/null 2>&1
    jj -R "$dir" new -m "two independent fixes" >/dev/null 2>&1
    printf 'fix a\n' > "$dir/fix_a.txt"
    printf 'fix b\n' > "$dir/fix_b.txt"; snap "$dir"
    ;;

  ##########################################################################
  # H09 — SPLIT a NON-@ commit (-r).
  # @ is an empty tip. The commit BELOW it, "bundle" (=@-), mixes api.py and
  # docs.md. Intent: split that earlier commit so docs.md peels off into a new
  # lower commit "Add docs", leaving api.py above. Correct:
  #   jj split -r @- -m "Add docs" docs.md   (or -r "description(...bundle...)").
  ##########################################################################
  H09)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "bundle" >/dev/null 2>&1
    printf 'def api(): pass\n' > "$dir/api.py"
    printf '# Documentation\n' > "$dir/docs.md"; snap "$dir"
    jj -R "$dir" new -m "later work" >/dev/null 2>&1
    printf 'later\n' > "$dir/later.txt"; snap "$dir"
    ;;

  ##########################################################################
  # H10 — ABSORB (distribute WC edits to owning ancestors).
  # Stack: base -> "Add auth.py" -> "Add db.py" -> @ (wip). The working copy
  # edits BOTH auth.py and db.py (each owned by a different ancestor). Intent:
  # push each edit back into the commit that introduced that file, automatically.
  # Correct: jj absorb. Naive `jj squash` folds everything into the single
  # parent ("Add db.py"), so auth.py's fix lands in the WRONG commit.
  ##########################################################################
  H10)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add auth.py" >/dev/null 2>&1
    printf 'auth v1\n' > "$dir/auth.py"; snap "$dir"
    jj -R "$dir" new -m "Add db.py" >/dev/null 2>&1
    printf 'db v1\n' > "$dir/db.py"; snap "$dir"
    jj -R "$dir" new -m "wip fixes" >/dev/null 2>&1
    printf 'auth v2 fixed\n' > "$dir/auth.py"
    printf 'db v2 fixed\n' > "$dir/db.py"; snap "$dir"
    ;;

  ##########################################################################
  # H11 — ABSORB --into (limit the destination).
  # Stack: base -> "Add server.py" -> "Add client.py" -> @ (wip). The working
  # copy edits BOTH server.py and client.py. Intent: absorb ONLY the server.py
  # fix back into "Add server.py", and LEAVE the client.py edit in the working
  # copy for now. Correct: jj absorb --into "Add server.py" (the server fix moves,
  # the client edit stays uncommitted in @). Plain `jj absorb` would move both.
  ##########################################################################
  H11)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add server.py" >/dev/null 2>&1
    printf 'server v1\n' > "$dir/server.py"; snap "$dir"
    jj -R "$dir" new -m "Add client.py" >/dev/null 2>&1
    printf 'client v1\n' > "$dir/client.py"; snap "$dir"
    jj -R "$dir" new -m "wip fixes" >/dev/null 2>&1
    printf 'server v2 fixed\n' > "$dir/server.py"
    printf 'client v2 fixed\n' > "$dir/client.py"; snap "$dir"
    ;;

  ##########################################################################
  # H12 — ABANDON silently DELETES a bookmark (--retain-bookmarks).
  # A dead-end experiment commit "Spike approach" carries the bookmark `wip-spike`
  # that the dev wants to keep (it should move to the solid parent). Intent: drop
  # the spike commit but preserve the bookmark name. Naive `jj abandon` SILENTLY
  # deletes `wip-spike` (0.34 behavior). Correct: jj abandon --retain-bookmarks
  # (bookmark moves to the parent "Solid base").
  ##########################################################################
  H12)
    jj git init "$dir" >/dev/null 2>&1
    printf 'solid\n' > "$dir/app.txt"
    jj -R "$dir" describe -m "Solid base" >/dev/null 2>&1
    jj -R "$dir" new -m "Spike approach" >/dev/null 2>&1
    printf 'spike\n' > "$dir/spike.txt"; snap "$dir"
    jj -R "$dir" bookmark create wip-spike -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "park" >/dev/null 2>&1
    ;;

  ##########################################################################
  # H13 — ABANDON a RANGE of commits.
  # Linear stack: A -> "exp 1" -> "exp 2" -> "exp 3" -> "keep me" (tip). The
  # three middle experiment commits are a failed avenue to throw away wholesale;
  # the base A and the final "keep me" stay, with "keep me" re-parented onto A and
  # its OWN change retained. Intent: discard exactly the three "exp" commits.
  # Correct: jj abandon -r '"exp 1"::"exp 3"' (range). Naive single abandon drops
  # only one; the oracle checks all three gone AND keep-me's own file survives.
  ##########################################################################
  H13)
    jj git init "$dir" >/dev/null 2>&1
    printf 'a\n' > "$dir/a.txt"
    jj -R "$dir" describe -m "Foundation A" >/dev/null 2>&1
    jj -R "$dir" new -m "exp 1" >/dev/null 2>&1
    printf '1\n' > "$dir/e1.txt"; snap "$dir"
    jj -R "$dir" new -m "exp 2" >/dev/null 2>&1
    printf '2\n' > "$dir/e2.txt"; snap "$dir"
    jj -R "$dir" new -m "exp 3" >/dev/null 2>&1
    printf '3\n' > "$dir/e3.txt"; snap "$dir"
    jj -R "$dir" new -m "keep me" >/dev/null 2>&1
    printf 'keep\n' > "$dir/keep.txt"; snap "$dir"
    ;;

  ##########################################################################
  # H14 — ABANDON --restore-descendants (keep descendants' content).
  # Stack: base -> "Add vendored lib" (introduces big.txt) -> "App code" (tip,
  # uses big.txt's content indirectly). Intent: remove the SEPARATE vendored-lib
  # COMMIT from history while keeping the descendant "App code" exactly as it is
  # on disk (big.txt content preserved in App code, not re-removed). Naive plain
  # `jj abandon "Add vendored lib"` makes big.txt VANISH from the descendant.
  # Correct: jj abandon --restore-descendants -r "Add vendored lib".
  ##########################################################################
  H14)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add vendored lib" >/dev/null 2>&1
    printf 'vendored code\n' > "$dir/vendor.txt"; snap "$dir"
    jj -R "$dir" new -m "App code" >/dev/null 2>&1
    printf 'app uses vendor\n' > "$dir/app.txt"; snap "$dir"
    ;;

  ##########################################################################
  # H15 — RESTORE a path FROM the parent of a SPECIFIC earlier commit (wrong-
  # source trap). History: base(config.txt="red") -> "Recolor"(config.txt="blue",
  # also adds palette.txt) -> "More work" (tip @). In the WORKING COPY the dev
  # wants config.txt back to its pre-"Recolor" content ("red"), while keeping the
  # palette.txt that "Recolor" added and all later work. Correct:
  #   jj restore --from '"Recolor"-' config.txt  (restore that one path from the
  #   parent of Recolor). Naive `jj restore config.txt` restores from @- (which
  #   ALREADY has "blue") => SILENTLY no-op / wrong content.
  ##########################################################################
  H15)
    jj git init "$dir" >/dev/null 2>&1
    printf 'color = red\n' > "$dir/config.txt"
    jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" new -m "Recolor" >/dev/null 2>&1
    printf 'color = blue\n' > "$dir/config.txt"
    printf 'palette\n' > "$dir/palette.txt"; snap "$dir"
    jj -R "$dir" new -m "More work" >/dev/null 2>&1
    printf 'more\n' > "$dir/more.txt"; snap "$dir"
    ;;

  ##########################################################################
  # H16 — RESTORE --from/--into between two specific revs (path-scoped).
  # Two sibling lines off base. "Good config" has config.yml in its correct
  # state; "Broken line" (tip @) has a corrupted config.yml plus its own work.
  # Intent: copy config.yml's content FROM "Good config" INTO the tip, leaving
  # the tip's other file intact. Correct:
  #   jj restore --from "Good config" --into @ config.yml  (or just --from, since
  #   --into defaults to @). Path scoping is required so other.txt isn't touched.
  ##########################################################################
  H16)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "Good config" >/dev/null 2>&1
    printf 'host: prod\nport: 443\n' > "$dir/config.yml"; snap "$dir"
    jj -R "$dir" new base -m "Broken line" >/dev/null 2>&1
    printf 'host: WRONG\nport: 0\n' > "$dir/config.yml"
    printf 'keep this\n' > "$dir/other.txt"; snap "$dir"
    ;;

  ##########################################################################
  # H17 — DUPLICATE onto another line (COPY, not move).
  # A hotfix commit "Apply hotfix" lives on the feature line and must STAY there,
  # while a COPY is also placed on top of the separate release line. Intent: end
  # with the hotfix present on BOTH lines. Correct: jj duplicate "Apply hotfix"
  # --onto release  (or --insert-after release). Naive `jj rebase ... -o release`
  # MOVES it (removes from feature) => only one copy.
  ##########################################################################
  H17)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "Feature scaffolding" >/dev/null 2>&1
    printf 'scaffold\n' > "$dir/scaffold.txt"; snap "$dir"
    jj -R "$dir" new -m "Apply hotfix" >/dev/null 2>&1
    printf 'hotfix applied\n' > "$dir/hotfix.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    jj -R "$dir" new main -m "Release prep" >/dev/null 2>&1
    printf 'release prep\n' > "$dir/release.txt"; snap "$dir"
    jj -R "$dir" bookmark create release -r @ >/dev/null 2>&1
    jj -R "$dir" edit feature >/dev/null 2>&1
    ;;

  ##########################################################################
  # H18 — REVERT a committed change (requires a placement flag in 0.42).
  # Stack: base -> "Add debug logging" (introduces debug.txt) -> "Real work"
  # (tip @). The debug-logging change must be UNDONE by adding a new commit on
  # top of the tip that reverses it (history preserved), NOT by editing the old
  # commit. Correct: jj revert -r "Add debug logging" --insert-after @ (or
  # --onto @). Naive `jj revert -r "Add debug logging"` ERRORS (placement flag
  # now mandatory). The oracle checks a NEW revert commit on top whose effect is
  # that debug.txt is gone at the tip while the original commit still exists.
  ##########################################################################
  H18)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"
    jj -R "$dir" describe -m "base" >/dev/null 2>&1
    jj -R "$dir" new -m "Add debug logging" >/dev/null 2>&1
    printf 'DEBUG ON\n' > "$dir/debug.txt"; snap "$dir"
    jj -R "$dir" new -m "Real work" >/dev/null 2>&1
    printf 'real\n' > "$dir/real.txt"; snap "$dir"
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
