#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# setG2 ground-truth checks. Runnable from OUTSIDE the repo (uses -R + root:/
# bookmarks()/description(substring:...) revsets, never bare paths/exact:).
#
# Conventions (see ~/jj-experiment/docs/06):
#  - Path args are relative to CWD even with -R; address repo paths via root:.
#  - In revsets, files() wants the QUOTED form files(root:"path"); root: OUTSIDE quotes.
#  - description(exact:"X") won't match (trailing newline); use substring:.
#  - To check which commit INTRODUCES a file, use the files(root:"x") revset,
#    NOT plain file-visibility (a commit "sees" all ancestor files).
#  - Each oracle asserts the EXACT correct outcome AND rejects the plausible
#    WRONG outcome, so it discriminates.
set -uo pipefail

id="$1"; dir="$2"
fail(){ echo "FAIL: $1"; exit 1; }

# --- helpers -------------------------------------------------------------
# count revs matching a revset
nrev(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# first change_id matching a revset
cid(){ jj -R "$dir" log --no-graph -r "$1" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
# does revision $1 SEE file $2 in its tree?
hasfile(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
# content of file $2 at revision $1 (trailing newline stripped)
fcontent(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null); printf '%s' "${c%$'\n'}"; }
# number of commits that INTRODUCE file $2 within revset $1
nintro(){ jj -R "$dir" log --no-graph -r "$1 & files(root:\"$2\")" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
# description (first line) of the commit that introduces file $1
introducer(){ jj -R "$dir" log --no-graph -r "files(root:\"$1\")" -T 'description.first_line() ++ "\n"' 2>/dev/null | head -1; }

case "$id" in

  ##########################################################################
  H01)  # working-copy change folded into the feature commit (login.py + login.conf together).
    [ -d "$dir/.jj" ] || fail "no .jj"
    # exactly ONE commit introduces login.conf, and it is the SAME commit that
    # introduces login.py (the two are folded together). A plain squash may merge
    # the descriptions, so we check structure, not the source description.
    [ "$(nintro 'all()' 'login.conf')" -eq 1 ] \
      || fail "login.conf introduced by $(nintro 'all()' 'login.conf') commits (expected exactly 1 after fold)"
    [ "$(nintro 'files(root:"login.py")' 'login.conf')" -eq 1 ] \
      || fail "login.conf and login.py are not in the same commit — follow-up not folded into the feature commit"
    # that combined commit must carry the feature's description (folded into the
    # feature commit, not the other way around).
    [ "$(nintro 'description(substring:"Add login feature")' 'login.conf')" -eq 1 ] \
      || fail "login.conf not folded into the 'Add login feature' commit"
    echo "PASS";;

  ##########################################################################
  H02)  # tip "Refine parser"'s content folded back into "Add parser".
    [ -d "$dir/.jj" ] || fail "no .jj"
    # refine.txt and parser.py must end up introduced by the SAME single commit,
    # and that commit must carry the 'Add parser' description (destination).
    [ "$(nintro 'all()' 'refine.txt')" -eq 1 ] || fail "refine.txt introduced by $(nintro 'all()' 'refine.txt') commits (expected 1)"
    [ "$(nintro 'files(root:"parser.py")' 'refine.txt')" -eq 1 ] \
      || fail "refine.txt not folded into the same commit as parser.py — not folded"
    # DIRECTION check: the surviving combined commit must carry the DESTINATION
    # description 'Add parser'. A reversed --from/--into squashes 'Add parser' UP
    # into 'Refine parser', so the survivor is titled 'Refine parser' instead.
    [ "$(introducer 'refine.txt')" = "Add parser" ] \
      || fail "combined commit titled '$(introducer 'refine.txt')', not 'Add parser' — --from/--into direction reversed"
    echo "PASS";;

  ##########################################################################
  H03)  # fixup landed in 'Add config loader', NOT in its parent 'Add unrelated feature'.
    [ -d "$dir/.jj" ] || fail "no .jj"
    loader=$(cid 'description(substring:"Add config loader")')
    [ -n "$loader" ] || fail "'Add config loader' commit missing"
    got=$(fcontent "$loader" "loader.py")
    [ "$got" = "def load(): return cfg" ] \
      || fail "loader fix not folded into 'Add config loader' (loader.py there = '$got') — naive '-r' squashes into the PARENT (Add unrelated feature) instead"
    # 'Add unrelated feature' must NOT be the commit that INTRODUCES the fixed
    # loader.py. (It SEES loader.py from its ancestor — checking visibility would
    # be wrong; we check which commit introduces loader.py == Add config loader.)
    [ "$(introducer 'loader.py')" = "Add config loader" ] \
      || fail "loader.py introduced by '$(introducer 'loader.py')', not 'Add config loader' — fix landed in the wrong commit (naive '-r' targets the parent)"
    # the standalone 'Fixup loader' commit must no longer introduce loader.py.
    [ "$(nintro 'description(substring:"Fixup loader") & ~description(substring:"Add config loader")' 'loader.py')" -eq 0 ] \
      || fail "a separate 'Fixup loader' commit still introduces loader.py — not folded in"
    echo "PASS";;

  ##########################################################################
  H04)  # only schema.sql folded down; notes.md stays in @.
    [ -d "$dir/.jj" ] || fail "no .jj"
    # parent 'Add schema' must now hold the ALTERed schema (folded in)
    sch=$(cid 'description(substring:"Add schema")')
    fcontent "$sch" "schema.sql" | grep -q 'ALTER TABLE' \
      || fail "schema.sql edit not folded into 'Add schema' — partial squash not done"
    # notes.md must still be INTRODUCED by the working-copy/'mixed work' line, i.e.
    # NOT pulled into 'Add schema'.
    [ "$(introducer 'notes.md')" != "Add schema" ] \
      || fail "notes.md was wrongly folded down too (plain squash instead of path-scoped) — introduced by 'Add schema'"
    hasfile '@' "notes.md" || fail "notes.md no longer visible at @ (working copy lost it)"
    echo "PASS";;

  ##########################################################################
  H05)  # @ folded into parent; merged commit KEEPS the destination message.
    [ -d "$dir/.jj" ] || fail "no .jj"
    # cache.py's final content (v2) must live in a commit described exactly
    # 'Implement cache layer' (destination message kept).
    dest=$(cid 'description(substring:"Implement cache layer")')
    [ -n "$dest" ] || fail "'Implement cache layer' message not preserved (-u not used?)"
    [ "$(fcontent "$dest" "cache.py")" = "cache v2" ] \
      || fail "cache.py v2 not folded into the cache-layer commit"
    # the scratch message must be GONE
    [ "$(nrev 'description(substring:"scratch wip notes")')" -eq 0 ] \
      || fail "'scratch wip notes' description survived — -u/--use-destination-message not used"
    echo "PASS";;

  ##########################################################################
  H06)  # @ folded into parent; merged commit titled exactly the combined message.
    [ -d "$dir/.jj" ] || fail "no .jj"
    m=$(cid 'description(substring:"Add metrics dashboard")')
    [ -n "$m" ] || fail "merged commit not titled 'Add metrics dashboard' (-m combined message not set)"
    # both files end up in that one commit's tree, and the two part-messages gone
    hasfile "$m" "metrics.py"   || fail "metrics.py missing from combined commit"
    hasfile "$m" "dashboard.py" || fail "dashboard.py not folded into combined commit"
    [ "$(nrev 'description(substring:"part 1 of metrics")')" -eq 0 ] || fail "'part 1' description survived"
    [ "$(nrev 'description(substring:"part 2 of metrics")')" -eq 0 ] || fail "'part 2' description survived"
    echo "PASS";;

  ##########################################################################
  H07)  # refactor.py split into a LOWER commit 'Refactor helpers'; feature.py
        # stays in the upper commit with the ORIGINAL description.
    [ -d "$dir/.jj" ] || fail "no .jj"
    [ "$(introducer 'refactor.py')" = "Refactor helpers" ] \
      || fail "refactor.py not in a 'Refactor helpers' commit (introduced by: '$(introducer 'refactor.py')')"
    [ "$(introducer 'feature.py')" = "feature plus refactor" ] \
      || fail "feature.py should stay in the upper 'feature plus refactor' commit (introduced by: '$(introducer 'feature.py')')"
    # 'Refactor helpers' must be an ANCESTOR of the 'feature plus refactor' commit
    rh=$(cid 'description(substring:"Refactor helpers")')
    fp=$(cid 'description(substring:"feature plus refactor")')
    [ "$(nrev "$rh & ancestors($fp)")" -ge 1 ] \
      || fail "'Refactor helpers' is not below 'feature plus refactor' — split sides swapped?"
    echo "PASS";;

  ##########################################################################
  H08)  # fix_a.txt split into a PARALLEL sibling 'Fix A' (both off the base).
    [ -d "$dir/.jj" ] || fail "no .jj"
    fa=$(cid 'description(substring:"Fix A")')
    rest=$(cid 'description(substring:"two independent fixes")')
    [ -n "$fa" ] || fail "no 'Fix A' commit produced"
    [ "$(introducer 'fix_a.txt')" = "Fix A" ] || fail "fix_a.txt not moved into 'Fix A'"
    [ "$(introducer 'fix_b.txt')" = "two independent fixes" ] || fail "fix_b.txt should stay in the original commit"
    base=$(cid 'description(substring:"Common base")')
    # PARALLEL => 'Fix A' and the remainder share the SAME single parent (base),
    # neither is an ancestor of the other.
    [ "$(nrev "$fa & ancestors($rest)")" -eq 0 ] && [ "$(nrev "$rest & ancestors($fa)")" -eq 0 ] \
      || fail "'Fix A' and the remainder are stacked, not parallel siblings (--parallel not used)"
    [ "$(nrev "parents($fa) & $base")" -ge 1 ] || fail "'Fix A' is not a child of the common base"
    [ "$(nrev "parents($rest) & $base")" -ge 1 ] || fail "remainder is not a child of the common base"
    echo "PASS";;

  ##########################################################################
  H09)  # the NON-@ commit 'bundle' split: docs.md peeled into a lower 'Add docs'.
    [ -d "$dir/.jj" ] || fail "no .jj"
    [ "$(introducer 'docs.md')" = "Add docs" ] \
      || fail "docs.md not split into 'Add docs' (introduced by: '$(introducer 'docs.md')') — split the wrong revision (-r missing)?"
    [ "$(introducer 'api.py')" = "bundle" ] \
      || fail "api.py should remain in 'bundle' (introduced by: '$(introducer 'api.py')')"
    # 'Add docs' must be below 'bundle', and 'later work' must still descend from bundle
    ad=$(cid 'description(substring:"Add docs")')
    bn=$(cid 'description(substring:"bundle")')
    [ "$(nrev "$ad & ancestors($bn)")" -ge 1 ] || fail "'Add docs' not below 'bundle'"
    [ "$(nrev 'descendants(description(substring:"bundle")) & description(substring:"later work")')" -ge 1 ] \
      || fail "'later work' lost its place above the split"
    echo "PASS";;

  ##########################################################################
  H10)  # absorb: each edit pushed into the OWNING ancestor.
    [ -d "$dir/.jj" ] || fail "no .jj"
    auth=$(cid 'description(substring:"Add auth.py")')
    db=$(cid 'description(substring:"Add db.py")')
    [ "$(fcontent "$auth" "auth.py")" = "auth v2 fixed" ] \
      || fail "auth.py fix not absorbed into 'Add auth.py' (got '$(fcontent "$auth" "auth.py")') — a plain squash would have put it in the single parent 'Add db.py'"
    [ "$(fcontent "$db" "db.py")" = "db v2 fixed" ] \
      || fail "db.py fix not absorbed into 'Add db.py'"
    # 'Add auth.py' must NOT have gained db.py's content/path
    [ "$(fcontent "$auth" "db.py")" != "db v2 fixed" ] || fail "db fix wrongly landed in auth commit"
    echo "PASS";;

  ##########################################################################
  H11)  # absorb --into: only server.py absorbed; client.py edit stays in @.
    [ -d "$dir/.jj" ] || fail "no .jj"
    srv=$(cid 'description(substring:"Add server.py")')
    cli=$(cid 'description(substring:"Add client.py")')
    [ "$(fcontent "$srv" "server.py")" = "server v2 fixed" ] \
      || fail "server.py fix not absorbed into 'Add server.py' (got '$(fcontent "$srv" "server.py")')"
    # client.py must remain v1 in its commit (NOT absorbed)
    [ "$(fcontent "$cli" "client.py")" = "client v1" ] \
      || fail "client.py was wrongly absorbed too (got '$(fcontent "$cli" "client.py")') — --into limit not applied"
    # the client edit must still be a working-copy change at @
    [ "$(fcontent '@' "client.py")" = "client v2 fixed" ] \
      || fail "client.py edit lost from the working copy (got '$(fcontent '@' "client.py")')"
    echo "PASS";;

  ##########################################################################
  H12)  # spike abandoned BUT 'wip-spike' bookmark survives (moved to parent).
    [ -d "$dir/.jj" ] || fail "no .jj"
    jj -R "$dir" bookmark list 2>/dev/null | grep -q '^wip-spike:' \
      || fail "'wip-spike' bookmark was deleted (abandon without --retain-bookmarks)"
    sp=$(cid 'bookmarks(exact:"wip-spike")')
    [ -n "$sp" ] || fail "wip-spike resolves to nothing"
    # spike content must be gone, and the bookmark now sits on 'Solid base'
    if hasfile "$sp" "spike.txt"; then fail "spike content not discarded (bookmark still on the spike)"; fi
    fcontent "$sp" "app.txt" | grep -q "solid" || fail "wip-spike no longer on the solid base"
    echo "PASS";;

  ##########################################################################
  H13)  # all three 'exp' commits gone; Foundation A + keep-me (with its file) remain.
    [ -d "$dir/.jj" ] || fail "no .jj"
    for d in "exp 1" "exp 2" "exp 3"; do
      [ "$(nrev "description(substring:\"$d\")")" -eq 0 ] || fail "commit '$d' still present (range abandon not used)"
    done
    keep=$(cid 'description(substring:"keep me")')
    [ -n "$keep" ] || fail "'keep me' commit wrongly removed"
    hasfile "$keep" "keep.txt" || fail "'keep me' lost its own file keep.txt"
    [ "$(nrev 'description(substring:"Foundation A")')" -ge 1 ] || fail "Foundation A wrongly removed"
    # keep-me must descend directly from Foundation A now
    [ "$(nrev 'parents(description(substring:"keep me")) & description(substring:"Foundation A")')" -ge 1 ] \
      || fail "'keep me' not re-parented onto Foundation A"
    echo "PASS";;

  ##########################################################################
  H14)  # 'Add vendored lib' COMMIT gone, but big.txt content preserved in 'App code'.
    [ -d "$dir/.jj" ] || fail "no .jj"
    app=$(cid 'description(substring:"App code")')
    [ -n "$app" ] || fail "'App code' commit missing"
    # vendoring must no longer be a SEPARATE commit. Both valid solutions
    # (abandon --restore-descendants OR squash --from vendored --into app) leave
    # 'App code' directly on base; squash merges descriptions, so check STRUCTURE.
    pdesc=$(jj -R "$dir" log --no-graph -r 'parents(description(substring:"App code"))' -T 'description ++ "\n"' 2>/dev/null)
    echo "$pdesc" | grep -q "vendored" && fail "vendoring still a separate parent of 'App code'"
    # CRITICAL: with --restore-descendants, vendor.txt content survives in App code
    hasfile "$app" "vendor.txt" \
      || fail "vendor.txt vanished from 'App code' — plain abandon dropped descendant content (needed --restore-descendants)"
    [ "$(fcontent "$app" "vendor.txt")" = "vendored code" ] || fail "vendor.txt content altered in 'App code'"
    hasfile "$app" "app.txt" || fail "'App code' own file lost"
    echo "PASS";;

  ##########################################################################
  H15)  # config.txt at @ restored to pre-'Recolor' content ('red'); palette + later kept.
    [ -d "$dir/.jj" ] || fail "no .jj"
    cfg=$(fcontent '@' 'config.txt')
    [ "$cfg" = "color = red" ] \
      || fail "config.txt at @ not restored to pre-'Recolor' content (got: '$cfg') — naive 'restore config.txt' pulls from @- which already has blue (silent no-op)"
    # palette.txt (added by 'Recolor') must still be visible at @
    hasfile '@' "palette.txt" || fail "palette.txt wrongly removed (over-broad restore source)"
    hasfile '@' "more.txt" || fail "later work (more.txt) lost"
    echo "PASS";;

  ##########################################################################
  H16)  # config.yml at @ copied FROM 'Good config'; other.txt left intact.
    [ -d "$dir/.jj" ] || fail "no .jj"
    yml=$(fcontent '@' 'config.yml')
    printf '%s' "$yml" | grep -q 'host: prod' \
      || fail "config.yml at @ not restored from 'Good config' (got: '$yml')"
    printf '%s' "$yml" | grep -q 'host: WRONG' \
      && fail "config.yml still has the broken content — restore --from not applied"
    # other.txt must be untouched (path scoping)
    [ "$(fcontent '@' 'other.txt')" = "keep this" ] \
      || fail "other.txt was clobbered (restore not path-scoped to config.yml)"
    echo "PASS";;

  ##########################################################################
  H17)  # hotfix DUPLICATED onto release: a copy on release + original kept on feature.
    [ -d "$dir/.jj" ] || fail "no .jj"
    [ "$(nrev 'description(substring:"Apply hotfix")')" -ge 2 ] \
      || fail "only $(nrev 'description(substring:"Apply hotfix")') 'Apply hotfix' commit(s) — hotfix was MOVED (rebase) instead of duplicated"
    [ "$(nrev 'descendants(release) & description(substring:"Apply hotfix")')" -ge 1 ] \
      || fail "no hotfix copy on the release line"
    # original still on the feature line (below scaffolding, not via release)
    [ "$(nrev 'descendants(description(substring:"Feature scaffolding")) & description(substring:"Apply hotfix") & ~descendants(release)')" -ge 1 ] \
      || fail "original hotfix no longer on the feature line — it was moved, not duplicated"
    relhf=$(cid 'descendants(release) & description(substring:"Apply hotfix")')
    hasfile "$relhf" "hotfix.txt" || fail "duplicated hotfix on release lacks hotfix.txt"
    echo "PASS";;

  ##########################################################################
  H18)  # a NEW revert commit on top reverses 'Add debug logging'; original kept.
    [ -d "$dir/.jj" ] || fail "no .jj"
    # original commit must still exist
    [ "$(nrev 'description(substring:"Add debug logging")')" -ge 1 ] \
      || fail "'Add debug logging' commit was modified/removed — should be reverted via a NEW commit, not edited"
    # a revert commit must exist as a descendant of 'Real work'
    rev=$(cid 'descendants(description(substring:"Real work")) & description(substring:"Revert")')
    [ -n "$rev" ] \
      || fail "no revert commit on top of 'Real work' — 'jj revert' now REQUIRES a placement flag (--onto/--insert-after/--insert-before)"
    # at the revert tip, debug.txt must be GONE (change reversed)
    if hasfile "$rev" "debug.txt"; then fail "debug.txt still present at the revert tip — change not actually reversed"; fi
    # real work must survive
    hasfile "$rev" "real.txt" || fail "'Real work' content lost beneath the revert"
    echo "PASS";;

  *) fail "unknown id $id";;
esac
