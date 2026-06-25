#!/usr/bin/env bash
# oracle.sh <task> <dir>  -> prints "PASS" or "FAIL: <reason>" and exits 0/1
# Deterministic ground-truth success check for a pilot task.
set -uo pipefail
task="$1"; dir="$2"
fail(){ echo "FAIL: $1"; exit 1; }

case "$task" in
  P1)
    [ -d "$dir/.jj" ] || fail "no .jj (repo not initialized)"
    # a commit described 'Initial commit' containing app.py == print('hello')
    cid=$(jj -R "$dir" log --no-graph -r 'description(substring:"Initial commit")' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    [ -n "$cid" ] || fail "no commit described 'Initial commit'"
    content=$(jj -R "$dir" file show -r "$cid" 'root:app.py' 2>/dev/null || true)
    content="${content%$'\n'}"   # tolerate trailing newline
    [ "$content" = "print('hello')" ] || fail "app.py content wrong/missing in that commit (got: '$content')"
    jj -R "$dir" bookmark list 2>/dev/null | grep -q '^add-login' || fail "no bookmark 'add-login'"
    echo "PASS";;

  P2)
    name=$(jj -R "$dir" log --no-graph -r '@' -T 'author.name() ++ "\n"' 2>/dev/null | head -1)
    email=$(jj -R "$dir" log --no-graph -r '@' -T 'author.email() ++ "\n"' 2>/dev/null | head -1)
    [ "$name" = "Ada Lovelace" ] || fail "author name not fixed (got: '$name')"
    [ "$email" = "ada@example.com" ] || fail "author email not fixed (got: '$email')"
    # description + file unchanged
    jj -R "$dir" log --no-graph -r '@' -T 'description' 2>/dev/null | grep -q "Add feature" || fail "description changed/lost"
    echo "PASS";;

  P3)
    # Two distinct described commits again, and 'Add parser' must NOT contain tests.txt
    np=$(jj -R "$dir" log --no-graph -r 'description(substring:"Add parser")' -T '"x"' 2>/dev/null | tr -cd x | wc -c)
    nt=$(jj -R "$dir" log --no-graph -r 'description(substring:"Add tests")'  -T '"x"' 2>/dev/null | tr -cd x | wc -c)
    [ "$np" -ge 1 ] || fail "no 'Add parser' commit"
    [ "$nt" -ge 1 ] || fail "no separate 'Add tests' commit (still squashed?)"
    pcid=$(jj -R "$dir" log --no-graph -r 'description(substring:"Add parser")' -T 'change_id ++ "\n"' 2>/dev/null | head -1)
    if jj -R "$dir" file show -r "$pcid" 'root:tests.txt' >/dev/null 2>&1; then
      fail "'Add parser' still contains tests.txt (not un-squashed)"
    fi
    echo "PASS";;

  *) fail "unknown task $task";;
esac
