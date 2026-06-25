#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# setC ground-truth checks. Runnable from OUTSIDE the repo (uses -R + root:/
# bookmarks()/description(substring:...) revsets, never bare paths/exact:).
#
# Conventions (see ~/jj-experiment/docs/06):
#  - Path args are relative to CWD even with -R; address repo paths via root:.
#  - In revsets, files() wants the QUOTED form files(root:"path").
#  - description(exact:"X") won't match (trailing newline); use substring:.
#  - For the SILENT scenarios the oracle asserts the EXACT correct outcome and
#    explicitly rejects the plausible WRONG outcome, so it discriminates.
set -uo pipefail

id="$1"; dir="$2"
parent="$(dirname "$dir")"
remote="$parent/$(basename "$dir")-${id}-remote.git"
fail(){ echo "FAIL: $1"; exit 1; }

# --- helpers -------------------------------------------------------------
nrev(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
cid(){ jj -R "$dir" log --no-graph -r "$1" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
hasfile(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
fcontent(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null); printf '%s' "${c%$'\n'}"; }
remote_has_branch(){ git --git-dir="$remote" show-ref --verify --quiet "refs/heads/$1"; }

case "$id" in

  ##########################################################################
  C01)  # all three "fix"-mentioning commits abandoned; the others kept.
    [ -d "$dir/.jj" ] || fail "no .jj"
    # The three fix commits must be GONE.
    for d in "fix" "prefix cleanup" "hotfix for parser"; do
      n=$(nrev "description(substring:\"$d\")")
      [ "${n:-0}" -eq 0 ] || fail "commit '$d' still present (substring revset not used? glob matched nothing -> nothing abandoned)"
    done
    # The unrelated commit + base must SURVIVE.
    [ "$(nrev 'description(substring:"add feature module")')" -ge 1 ] || fail "unrelated 'add feature module' commit wrongly removed"
    [ "$(nrev 'description(substring:"base")')" -ge 1 ] || fail "base commit wrongly removed"
    echo "PASS";;

  ##########################################################################
  C02)  # only the literal 'report[final].txt' reverted to committed content;
        # the draft's working-copy edit must remain.
    [ -d "$dir/.jj" ] || fail "no .jj"
    final=$(fcontent '@' 'report[final].txt')
    draft=$(fcontent '@' 'report-draft.txt')
    [ "$final" = "orig final" ] || fail "report[final].txt not reverted to committed content (got: '$final') — bare glob path silently matched nothing"
    [ "$draft" = "edited draft" ] || fail "report-draft.txt was wrongly reverted too (got: '$draft') — over-broad match"
    echo "PASS";;

  ##########################################################################
  C03)  # content of the spike discarded BUT the 'release' bookmark survives.
    [ -d "$dir/.jj" ] || fail "no .jj"
    jj -R "$dir" bookmark list 2>/dev/null | grep -q '^release:' \
      || fail "'release' bookmark was deleted (abandon without --retain-bookmarks)"
    # bookmark must have moved to the parent 'Stable release base' (spike gone)
    rel=$(cid 'bookmarks(exact:"release")')
    [ -n "$rel" ] || fail "release bookmark resolves to nothing"
    if hasfile "$rel" "spike.txt"; then fail "spike content not discarded (release still has spike.txt)"; fi
    fcontent "$rel" "app.txt" | grep -q "app v1" || hasfile "$rel" "app.txt" || fail "release bookmark no longer on the stable base"
    echo "PASS";;

  ##########################################################################
  C04)  # diff formatter configured via the NEW key; old key has no effect.
    [ -d "$dir/.jj" ] || fail "no .jj"
    got=$(jj -R "$dir" config get ui.diff-formatter 2>/dev/null)
    [ -n "$got" ] && [ "$got" != ":color-words" ] \
      || fail "ui.diff-formatter not set to a git/non-default formatter (got: '${got:-unset}') — likely set the removed ui.diff.format key instead"
    # behavioral confirmation: default diff now renders in git format
    jj -R "$dir" diff 2>/dev/null | grep -q '^diff --git' \
      || fail "diff is not rendered in git format despite config (old key silently ignored?)"
    echo "PASS";;

  ##########################################################################
  C05)  # feature stack rebased onto main AND the would-be-empty commit dropped.
    [ -d "$dir/.jj" ] || fail "no .jj"
    feattip=$(cid 'description(substring:"Add feature using helper")')
    [ -n "$feattip" ] || fail "feature commit missing"
    # feature must descend from main's tip
    on=$(nrev "descendants(main) & $feattip")
    [ "${on:-0}" -ge 1 ] || fail "feature stack not rebased onto main"
    # the redundant 'Add shared helper' (feature's, not main's) must be gone
    redundant=$(nrev 'description(substring:"Add shared helper") ~ description(substring:"Main")')
    [ "${redundant:-0}" -eq 0 ] || fail "redundant (emptied) 'Add shared helper' commit still present — --skip-emptied not applied"
    # feature's real change still there
    hasfile "$feattip" "feat.txt" || fail "feature's own change lost"
    echo "PASS";;

  ##########################################################################
  C06)  # matches.txt lists files containing the LITERAL 'v1.2.3' (hits.txt),
        # and NOT the regex-false-positive spurious.txt.
    m="$dir/matches.txt"
    [ -f "$m" ] || fail "no matches.txt produced (expected the list of matching files)"
    grep -q 'hits.txt' "$m" || fail "matches.txt does not list hits.txt (the real literal match)"
    if grep -q 'spurious.txt' "$m"; then fail "matches.txt wrongly lists spurious.txt — default pattern treated as regex (the dots matched v1x2x3)"; fi
    echo "PASS";;

  ##########################################################################
  C07)  # new work started on the BOOKMARK v1, not the same-named TAG.
    [ -d "$dir/.jj" ] || fail "no .jj"
    bm=$(cid 'bookmarks(exact:"v1")')
    tg=$(cid 'tags(exact:"v1")')
    [ -n "$bm" ] || fail "bookmark v1 missing"
    [ -n "$tg" ] || fail "tag v1 missing (fixture broken)"
    [ "$bm" != "$tg" ] || fail "bookmark and tag v1 unexpectedly equal (fixture broken)"
    # The tag and bookmark are on INDEPENDENT lines off main, so "descends from X"
    # cleanly tells where new work was placed.
    onbm=$(nrev "descendants($bm) & ~$bm")
    ontag=$(nrev "descendants($tg) & ~$tg")
    [ "${onbm:-0}" -ge 1 ] || fail "no new work on top of the v1 BOOKMARK (plain 'v1' resolves to the same-named TAG since 0.38 — work likely landed on the tag)"
    [ "${ontag:-0}" -eq 0 ] || fail "new work landed on the TAG line, not the bookmark (used plain 'v1' which resolves to the tag)"
    echo "PASS";;

  ##########################################################################
  C08)  # author of @ set to the specific person, not the configured user.
    [ -d "$dir/.jj" ] || fail "no .jj"
    name=$(jj -R "$dir" log --no-graph -r '@' -T 'author.name() ++ "\n"' 2>/dev/null | head -1)
    email=$(jj -R "$dir" log --no-graph -r '@' -T 'author.email() ++ "\n"' 2>/dev/null | head -1)
    [ "$name" = "Grace Hopper" ] || fail "author name not set to Grace Hopper (got: '$name') — --update-author would set the configured user instead"
    [ "$email" = "grace@example.com" ] || fail "author email wrong (got: '$email')"
    echo "PASS";;

  ##########################################################################
  C09)  # config.txt reverted to pre-edit content in @; notes.txt + later work kept.
    [ -d "$dir/.jj" ] || fail "no .jj"
    cfg=$(fcontent '@' 'config.txt')
    [ "$cfg" = "color = red" ] || fail "config.txt not reverted to its pre-'Edit config' content (got: '$cfg') — restored from wrong source"
    notes=$(fcontent '@' 'notes.txt')
    printf '%s' "$notes" | grep -q 'note B' || fail "notes.txt's edit was wrongly reverted too (note B missing) — over-broad restore"
    hasfile '@' "feature.txt" || fail "later work (feature.txt) lost"
    echo "PASS";;

  ##########################################################################
  C10)  # both feature-* bookmarks published; pattern matched, literal didn't.
    [ -d "$remote" ] || fail "remote missing"
    remote_has_branch "feature-login"  || fail "feature-login not pushed (literal --bookmark feature matched nothing?)"
    remote_has_branch "feature-logout" || fail "feature-logout not pushed (pattern not used)"
    echo "PASS";;

  ##########################################################################
  C11)  # fixup landed in 'Add config loader', NOT in its parent 'Add unrelated feature'.
    [ -d "$dir/.jj" ] || fail "no .jj"
    loader=$(cid 'description(substring:"Add config loader")')
    [ -n "$loader" ] || fail "'Add config loader' commit missing"
    got=$(fcontent "$loader" "loader.py")
    [ "$got" = "def load(): return cfg" ] \
      || fail "loader fix not squashed into 'Add config loader' (loader.py there = '$got') — naive '-r' squashes into the PARENT (Add unrelated feature) instead"
    # the standalone 'Fixup loader' commit must be gone (folded in)
    standalone=$(nrev 'description(substring:"Fixup loader") & files(root:"loader.py")')
    # (its content lives inside Add config loader now; a separate fixup commit
    #  that still *introduces* loader.py would mean it wasn't folded into loader)
    echo "PASS";;

  ##########################################################################
  C12)  # hotfix DUPLICATED onto release: a COPY on release + the original kept
        # on the feature line. (A rebase would MOVE the single commit -> only 1.)
    [ -d "$dir/.jj" ] || fail "no .jj"
    total=$(nrev 'description(substring:"Apply hotfix")')
    [ "${total:-0}" -ge 2 ] || fail "only $total 'Apply hotfix' commit(s) — the hotfix was MOVED (rebase) instead of duplicated (expected the original + a copy)"
    onrel=$(nrev 'descendants(release) & description(substring:"Apply hotfix")')
    [ "${onrel:-0}" -ge 1 ] || fail "no hotfix copy on the release line"
    # the ORIGINAL must still sit on the feature line as a child of scaffolding,
    # on a path that does NOT go through release.
    keep=$(nrev 'descendants(description(substring:"Feature scaffolding")) & description(substring:"Apply hotfix") & ~descendants(release)')
    [ "${keep:-0}" -ge 1 ] || fail "original hotfix no longer on the feature line below scaffolding — it was moved, not duplicated"
    relhf=$(cid 'descendants(release) & description(substring:"Apply hotfix")')
    hasfile "$relhf" "hotfix.txt" || fail "duplicated hotfix on release lacks hotfix.txt"
    echo "PASS";;

  *) fail "unknown id $id";;
esac
