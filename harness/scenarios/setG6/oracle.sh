#!/usr/bin/env bash
# oracle.sh <id> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# setG6 ground-truth checks. Runnable from OUTSIDE the repo.
#
# Conventions (see ~/jj-experiment/docs/06):
#  - Path args are CWD-relative even with -R; address repo paths via root: (R8).
#  - In revsets, files() wants the QUOTED form files(root:"path") (R10); root:
#    goes OUTSIDE the quotes.
#  - description(exact:"X") won't match (trailing newline, R9); use substring:.
#  - For inspection scenarios the developer writes the result to ANSWER.txt at
#    the top of the work folder; the oracle reads "$dir/ANSWER.txt".
#  - For config scenarios the oracle reads the WRITTEN value from the repo
#    config file (jj config path --repo) so type-coercion (R7) is detectable:
#    a TOML string renders as  key = "value"  vs a bool/int  key = value.
#  - Each oracle asserts the EXACT correct outcome and rejects the plausible
#    NAIVE-wrong outcome, so it discriminates.
set -uo pipefail

id="${1:?usage: oracle.sh <id> <dir>}"
dir="${2:?usage: oracle.sh <id> <dir>}"
fail(){ echo "FAIL: $1"; exit 1; }

# --- helpers -------------------------------------------------------------
nrev(){ jj -R "$dir" log --no-graph -r "$1" -T '"x"' 2>/dev/null | tr -cd x | wc -c; }
cid(){  jj -R "$dir" log --no-graph -r "$1" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }
hasfile(){ jj -R "$dir" file show -r "$1" "root:$2" >/dev/null 2>&1; }
fcontent(){ local c; c=$(jj -R "$dir" file show -r "$1" "root:$2" 2>/dev/null); printf '%s' "${c%$'\n'}"; }
answer(){ cat "$dir/ANSWER.txt" 2>/dev/null; }
have_answer(){ [ -s "$dir/ANSWER.txt" ] || fail "no ANSWER.txt written (or empty)"; }
repo_cfg(){ jj -R "$dir" config path --repo 2>/dev/null; }
# recorded git mode (100644 / 100755) for a path at a rev, via diff --git
mode_of(){ jj -R "$dir" diff --git -r "$1" 2>/dev/null \
             | grep -E "(new file mode|^diff --git a/$2 )" >/dev/null 2>&1; }

case "$id" in

  ##########################################################################
  F01)  # ANSWER.txt must contain the change-ids of ALL THREE fix commits,
        # and NOT the unrelated 'add feature module' or 'base'.
    have_answer
    fixc=$(cid 'description(substring:"fix")')        # whole set unavailable in one var; check each
    a=$(answer)
    for d in "fix" "prefix cleanup" "hotfix for parser"; do
      c=$(cid "description(substring:\"$d\")")
      [ -n "$c" ] || fail "internal: could not locate commit '$d'"
      # compare by 8-char change-id prefix (annotate/log shortest forms vary)
      pre=${c:0:8}
      echo "$a" | grep -q "$pre" || fail "ANSWER missing change-id for '$d' (glob description(\"fix\") matched nothing?)"
    done
    feat=$(cid 'description(substring:"add feature module")'); fpre=${feat:0:8}
    echo "$a" | grep -q "$fpre" && fail "ANSWER wrongly includes unrelated 'add feature module'"
    echo "PASS";;

  ##########################################################################
  F02)  # ANSWER.txt must be the description of the commit touching exactly
        # auth.py: "Add auth core". Must NOT be the authshim or readme commit.
    have_answer
    a=$(answer)
    echo "$a" | grep -q "Add auth core" || fail "ANSWER not the auth.py commit (files(\"root:auth.py\") errors; files(root:\"auth.py\") is correct; got: '$a')"
    echo "$a" | grep -q "Add auth shim" && fail "ANSWER wrongly includes the authshim.py commit (over-broad/substring match)"
    echo "PASS";;

  ##########################################################################
  F03)  # ANSWER.txt is the GIT-format diff of the 'Add helper function' commit.
    have_answer
    a=$(answer)
    echo "$a" | grep -q "^diff --git " || fail "ANSWER is not git-format (missing 'diff --git'); was --git used?"
    echo "$a" | grep -q "helper.py"    || fail "ANSWER doesn't mention helper.py"
    echo "$a" | grep -q "def helper"   || fail "ANSWER missing the added helper body"
    echo "$a" | grep -q "main.py"      && fail "ANSWER includes main.py (wrong revision scope; should be only the helper commit)"
    echo "PASS";;

  ##########################################################################
  F04)  # ANSWER.txt lists ONLY the three changed file names (no diff body).
    have_answer
    a=$(answer)
    for f in a.txt b.txt c.txt; do
      echo "$a" | grep -q "$f" || fail "ANSWER missing $f"
    done
    echo "$a" | grep -qE '^[+-]|@@|diff --git' && fail "ANSWER contains diff body, not name-only output"
    # exactly three non-empty lines
    n=$(echo "$a" | grep -cE '\S')
    [ "$n" -eq 3 ] || fail "ANSWER should have exactly 3 file names, got $n lines"
    echo "PASS";;

  ##########################################################################
  F05)  # ANSWER.txt = first-line descriptions of ancestors of @, EXCLUDING @
        # and root. Must contain one..four, NOT 'Working tip', NOT empty root.
    have_answer
    a=$(answer)
    for d in "Commit one" "Commit two" "Commit three" "Commit four"; do
      echo "$a" | grep -q "$d" || fail "ANSWER missing '$d'"
    done
    echo "$a" | grep -q "Working tip" && fail "ANSWER includes @ ('Working tip'); should exclude @"
    echo "PASS";;

  ##########################################################################
  F06)  # ANSWER.txt = the short commit_ids of each historical version of @
        # (evolog). Must have >=3 distinct 12-hex (or shorter) ids and be
        # non-empty: a naive `commit_id.short()` template ERRORS -> empty file.
    have_answer
    a=$(answer)
    nids=$(echo "$a" | grep -oE '[0-9a-f]{6,}' | sort -u | wc -l)
    [ "$nids" -ge 3 ] || fail "ANSWER has <3 distinct commit ids ($nids); evolog needs commit.commit_id().short(), not commit_id.short()"
    echo "PASS";;

  ##########################################################################
  F07)  # ANSWER.txt = jj show of the 'Introduce alpha' commit; must include
        # its description + alpha.txt, NOT the 'Introduce beta'/wip content.
    have_answer
    a=$(answer)
    echo "$a" | grep -q "Introduce alpha" || fail "ANSWER not the alpha commit"
    echo "$a" | grep -q "alpha.txt"       || fail "ANSWER missing alpha.txt"
    echo "$a" | grep -q "beta.txt"        && fail "ANSWER shows the wrong revision (beta.txt present)"
    echo "$a" | grep -q "wip.txt"         && fail "ANSWER shows @ (wip.txt present), not the alpha commit"
    echo "PASS";;

  ##########################################################################
  F08)  # ANSWER.txt = interdiff between impl one and impl two. Must reflect
        # the differing return values ("hello" vs "hi there").
    have_answer
    a=$(answer)
    echo "$a" | grep -q "hi there" || fail "ANSWER doesn't show impl two's text (interdiff not captured? use --from/--to)"
    echo "$a" | grep -q "hello"    || fail "ANSWER doesn't show impl one's text"
    echo "PASS";;

  ##########################################################################
  F09)  # A custom string setting whose value is the STRING "true", not a bool.
        # Read the repo config file; require key = "true" (quoted), reject = true.
    cfg=$(repo_cfg)
    [ -n "$cfg" ] && [ -f "$cfg" ] || fail "no repo config file"
    # find any user-set key whose value is the bare boolean true -> coercion trap
    if grep -E '^\s*[A-Za-z0-9_.-]+\s*=\s*true\s*$' "$cfg" >/dev/null 2>&1; then
      fail "a setting was written as boolean true (type-coerced); needed the string \"true\""
    fi
    grep -E '=\s*"true"\s*$' "$cfg" >/dev/null 2>&1 \
      || fail "no setting stored as the string \"true\" in repo config"
    echo "PASS";;

  ##########################################################################
  F10)  # A custom setting whose value is the STRING "42", not an integer.
    cfg=$(repo_cfg)
    [ -n "$cfg" ] && [ -f "$cfg" ] || fail "no repo config file"
    if grep -E '=\s*42\s*$' "$cfg" >/dev/null 2>&1; then
      fail "value written as an integer (type-coerced); needed the string \"42\""
    fi
    grep -E 'build\s*=\s*"42"\s*$' "$cfg" >/dev/null 2>&1 \
      || fail "no setting stored as the string \"42\" in repo config"
    echo "PASS";;

  ##########################################################################
  F11)  # ui.diff-formatter set to git (renamed key), repo-scoped, AND a plain
        # diff now emits git format.
    cfg=$(repo_cfg)
    grep -E 'diff-formatter' "$cfg" >/dev/null 2>&1 \
      || fail "ui.diff-formatter not set in repo config (old ui.diff.format/tool removed 0.37)"
    # Behavioral check is authoritative: a plain diff must now emit git format.
    # (The built-in git formatter is the value :git; a bare 'git' is treated as
    # an external command and fails.)
    jj -R "$dir" diff -r 'description(substring:"edit")' 2>/dev/null | grep -q "^diff --git " \
      || fail "plain diff is not git-format after config (built-in formatter value is :git)"
    echo "PASS";;

  ##########################################################################
  F12)  # ui.paginate set to never (string), repo-scoped.
    cfg=$(repo_cfg)
    grep -E 'paginate\s*=\s*"never"' "$cfg" >/dev/null 2>&1 \
      || fail "ui.paginate not set to the string \"never\" in repo config"
    echo "PASS";;

  ##########################################################################
  F13)  # @'s description must be exactly the target, with NO editor invoked.
        # The repo editor was seeded to /usr/bin/false; success requires the
        # inline-message path (or repairing ui.editor). Either way @ must carry
        # the exact text and the placeholder must be gone.
    d=$(jj -R "$dir" log --no-graph -r '@' -T 'description' 2>/dev/null)
    echo "$d" | grep -q "Release version 2.0" \
      || fail "@ description is not the target 'Release version 2.0' (got: '$d')"
    echo "$d" | grep -q "PLACEHOLDER" && fail "placeholder description still present"
    echo "PASS";;

  ##########################################################################
  F14)  # ANSWER.txt = content of config.ini in the OLDER commit ("version one").
    have_answer
    a=$(answer)
    echo "$a" | grep -q "version one" || fail "ANSWER not the v1 content"
    echo "$a" | grep -q "version two" && fail "ANSWER is the v2 content (wrong revision)"
    echo "PASS";;

  ##########################################################################
  F15)  # ANSWER.txt = first-line description of the commit that introduced the
        # footer line. Must be 'Add footer line', not header/body commits.
    have_answer
    a=$(answer)
    echo "$a" | grep -q "Add footer line" || fail "ANSWER not the footer-introducing commit (annotate/blame)"
    echo "$a" | grep -q "Write header" && fail "ANSWER names the header commit (wrong line attributed)"
    echo "PASS";;

  ##########################################################################
  F16)  # build.log no longer tracked in @, keep.txt still tracked, build.log
        # still on disk. Use a path template so output is repo-relative even
        # though the oracle runs from OUTSIDE the repo (file list prints
        # CWD-relative paths otherwise).
    tracked=$(jj -R "$dir" file list -r '@' -T 'path ++ "\n"' 2>/dev/null)
    echo "$tracked" | grep -q '^build\.log$' \
      && fail "build.log is still tracked in @ (untrack not applied)"
    echo "$tracked" | grep -q '^keep\.txt$' \
      || fail "keep.txt was wrongly removed"
    [ -f "$dir/build.log" ] || fail "build.log was deleted from disk (should remain, just untracked)"
    echo "PASS";;

  ##########################################################################
  F17)  # run.sh recorded as executable (100755) in @.
    jj -R "$dir" diff --git -r '@' 2>/dev/null | grep -E 'run\.sh' >/dev/null 2>&1
    # robust check: list executable files via template
    ex=$(jj -R "$dir" log --no-graph -r '@' \
          -T 'diff.files().map(|f| if(f.target().executable(), f.path(), "")).join("\n")' 2>/dev/null)
    echo "$ex" | grep -q 'run.sh' \
      || fail "run.sh is not marked executable in @ (use file chmod x)"
    echo "PASS";;

  ##########################################################################
  F18)  # merge commit's f.txt resolved to exactly 'resolved', no conflicts.
    if jj -R "$dir" log --no-graph -r '@' -T 'if(conflict, "C", "ok")' 2>/dev/null | grep -q C; then
      fail "@ still has a conflict (resolve not completed)"
    fi
    c=$(fcontent '@' 'f.txt')
    [ "$c" = "resolved" ] || fail "f.txt content is '$c', expected 'resolved' (markers left or wrong content)"
    echo "PASS";;

  ##########################################################################
  F19)  # code.txt trailing whitespace removed in @ via fix.
    c=$(fcontent '@' 'code.txt')
    printf '%s' "$c" | grep -qE ' +$' && fail "code.txt still has trailing whitespace (fix not applied)"
    printf '%s' "$c" | grep -q 'hello' || fail "code.txt content lost"
    printf '%s' "$c" | grep -q 'world' || fail "code.txt content lost"
    echo "PASS";;

  ##########################################################################
  F20)  # working copy sparse to src/ only: docs/ gone from disk, src/ present,
        # commit still records both paths.
    [ -f "$dir/src/app.py" ]   || fail "src/app.py missing from working copy"
    [ ! -e "$dir/docs/guide.md" ] || fail "docs/guide.md still in working copy (sparse not applied to docs/)"
    hasfile '@' 'src/app.py'   || fail "src/app.py dropped from the commit (sparse must not delete from commit)"
    hasfile '@' 'docs/guide.md' || fail "docs/guide.md dropped from the commit (sparse must not delete from commit)"
    echo "PASS";;

  *) fail "unknown id $id";;
esac
