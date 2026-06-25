#!/usr/bin/env bash
# make_fixture.sh <id> <dir>
# Builds a deterministic starting repo state for a setG3 scenario (R01..R18) at <dir>.
#
# setG3 theme: REBASE, DIVERGENCE & NAVIGATION.
#   jj rebase (-r / -s / -b, --onto/-d/--destination, --insert-after/-A,
#   --insert-before/-B, --skip-emptied, onto multiple parents),
#   reconciling DIVERGENCE (two visible commits sharing a change-id, marked ?? /
#   divergent()), jj new (multi-parent merges, --insert-after/-before, --no-edit),
#   jj edit, jj next / jj prev (--edit, count, --conflict).
#
# Style mirrors ../make_fixture.sh and ../setB/make_fixture.sh:
#   - All setG3 fixtures namespace their out-of-tree scratch under
#       /tmp/jj-g3/$(basename "$dir")/ .
#   - Global jj identity is "JJ Experiment <jj-experiment@example.com>" and
#     ui.editor=/usr/bin/true (non-interactive) is set globally; we always pass -m.
#   - Deterministic: no timestamps/randomness in the structure we assert on.
#
# DIVERGENCE is created deterministically (R08, R09): rewrite the SAME commit at
# two different operations using `--at-op <op-before>` so two visible commits end
# up sharing one change id (jj prints "Concurrent modification ... resolving" and
# both show with the `??` change-id marker; divergent() selects them).
#
# Each scenario's CORRECT solution and the drift it targets live in
# ~/jj-experiment/docs/ (04 drift catalog, 06 rough edges) and manifest_setG3.json.
set -uo pipefail

id="$1"; dir="$2"
root="/tmp/jj-g3/$(basename "$dir")"

rm -rf "$dir" "$root"
mkdir -p "$dir" "$root"

# jj snapshots the working copy lazily; `jj status` forces a snapshot.
snap(){ jj -R "$1" status >/dev/null 2>&1; }
# resolve first change_id matching a revset (for --at-op work etc.)
cidof(){ jj -R "$1" log --no-graph -r "$2" -T 'change_id ++ "\n"' 2>/dev/null | head -1; }

case "$id" in

  ##########################################################################
  # R01 — Move a SINGLE commit onto a new parent.
  #   main:  base <- M1 <- M2   (M2 is main tip)
  #   stray: a commit X off `base` (started on wrong base).
  # Correct: `jj rebase -r X --onto M2` (or -d M2). Only X moves.
  ##########################################################################
  R01)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n'    > "$dir/base.txt"; jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Main: add config" >/dev/null 2>&1
    printf 'cfg\n'     > "$dir/config.txt"; snap "$dir"
    jj -R "$dir" new -m "Main: add logging" >/dev/null 2>&1
    printf 'log\n'     > "$dir/logging.txt"; snap "$dir"
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    # stray commit off base
    jj -R "$dir" new base -m "Add hotfix note" >/dev/null 2>&1
    printf 'hotfix\n'  > "$dir/hotfix.txt"; snap "$dir"
    jj -R "$dir" bookmark create stray -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R02 — Relocate a commit AND its descendants (source = subtree).
  #   base <- old-base ; chain F1 <- F2 <- F3 rooted at old-base.
  #   main advanced: base <- N1 (main tip) separately.
  # Correct: `jj rebase -s F1 --onto main` (moves F1,F2,F3).
  ##########################################################################
  R02)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "Repo base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    # the chain on old base
    jj -R "$dir" new base -m "Feature step one" >/dev/null 2>&1
    printf 's1\n' > "$dir/s1.txt"; snap "$dir"
    jj -R "$dir" bookmark create f1 -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Feature step two" >/dev/null 2>&1
    printf 's2\n' > "$dir/s2.txt"; snap "$dir"
    jj -R "$dir" new -m "Feature step three" >/dev/null 2>&1
    printf 's3\n' > "$dir/s3.txt"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    # main advances separately off base
    jj -R "$dir" new base -m "Main: new API" >/dev/null 2>&1
    printf 'api\n' > "$dir/api.txt"; snap "$dir"
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R03 — Move a whole BRANCH relative to main (-b whole-branch).
  #   base <- B1 <- B2 (main advanced) ; feature line G1 <- G2 off base.
  # Correct: `jj rebase -b feature --onto main` (whole branch onto main tip).
  ##########################################################################
  R03)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "Common base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "Main: docs update" >/dev/null 2>&1
    printf 'docs\n' > "$dir/docs.md"; snap "$dir"
    jj -R "$dir" new -m "Main: ci pipeline" >/dev/null 2>&1
    printf 'ci\n' > "$dir/ci.yml"; snap "$dir"
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "Feature: parser" >/dev/null 2>&1
    printf 'parser\n' > "$dir/parser.py"; snap "$dir"
    jj -R "$dir" new -m "Feature: lexer" >/dev/null 2>&1
    printf 'lexer\n' > "$dir/lexer.py"; snap "$dir"
    jj -R "$dir" bookmark create feature -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R04 — Insert an EXISTING top commit between two earlier ones.
  #   chain: A <- B <- C <- D  (D is tip). Move D to sit right after A.
  # Correct: `jj rebase -r D --insert-after A`  (-A). Result A <- D <- B <- C.
  #   `--onto A` would NOT reparent B onto D (B would stay child of A).
  ##########################################################################
  R04)
    jj git init "$dir" >/dev/null 2>&1
    printf 'a\n' > "$dir/a.txt"; jj -R "$dir" describe -m "Commit A: scaffold" >/dev/null 2>&1
    jj -R "$dir" bookmark create A -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Commit B: handlers" >/dev/null 2>&1
    printf 'b\n' > "$dir/b.txt"; snap "$dir"
    jj -R "$dir" new -m "Commit C: routes" >/dev/null 2>&1
    printf 'c\n' > "$dir/c.txt"; snap "$dir"
    jj -R "$dir" new -m "Commit D: license header" >/dev/null 2>&1
    printf 'd\n' > "$dir/d.txt"; snap "$dir"
    jj -R "$dir" bookmark create D -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R05 — Insert a late commit BEFORE a specific earlier commit.
  #   chain: P <- Q <- R <- S (tip). Move S to become the direct PARENT of Q.
  # Correct: `jj rebase -r S --insert-before Q`  (-B). Result P <- S <- Q <- R.
  ##########################################################################
  R05)
    jj git init "$dir" >/dev/null 2>&1
    printf 'p\n' > "$dir/p.txt"; jj -R "$dir" describe -m "Setup tooling" >/dev/null 2>&1
    jj -R "$dir" bookmark create P -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add data layer" >/dev/null 2>&1
    printf 'q\n' > "$dir/q.txt"; snap "$dir"
    jj -R "$dir" bookmark create Q -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add service layer" >/dev/null 2>&1
    printf 'r\n' > "$dir/r.txt"; snap "$dir"
    jj -R "$dir" new -m "Add shared utils" >/dev/null 2>&1
    printf 's\n' > "$dir/s.txt"; snap "$dir"
    jj -R "$dir" bookmark create S -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R06 — Rebase a commit onto MULTIPLE parents (make it a join of two lines).
  #   root <- L (line one), root <- M (line two), root <- T (standalone).
  # Correct: `jj rebase -r T --onto 'L|M'` -> T has 2 parents (L and M).
  ##########################################################################
  R06)
    jj git init "$dir" >/dev/null 2>&1
    printf 'root\n' > "$dir/root.txt"; jj -R "$dir" describe -m "Common root" >/dev/null 2>&1
    jj -R "$dir" bookmark create root -r @ >/dev/null 2>&1
    jj -R "$dir" new root -m "Line one: backend" >/dev/null 2>&1
    printf 'one\n' > "$dir/backend.txt"; snap "$dir"
    jj -R "$dir" bookmark create lineone -r @ >/dev/null 2>&1
    jj -R "$dir" new root -m "Line two: frontend" >/dev/null 2>&1
    printf 'two\n' > "$dir/frontend.txt"; snap "$dir"
    jj -R "$dir" bookmark create linetwo -r @ >/dev/null 2>&1
    jj -R "$dir" new root -m "Integration glue" >/dev/null 2>&1
    printf 'glue\n' > "$dir/glue.txt"; snap "$dir"
    jj -R "$dir" bookmark create glue -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R07 — Move a commit that becomes EMPTY; drop it (--skip-emptied).
  #   main: base <- HASX (adds dup.txt='shared'). On base also DUP adds the
  #   SAME dup.txt='shared'. Rebasing DUP onto HASX makes it empty.
  # Correct: `jj rebase -s dup --onto main --skip-emptied` -> dup abandoned.
  ##########################################################################
  R07)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "Baseline" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "Main: add shared module" >/dev/null 2>&1
    printf 'shared\n' > "$dir/dup.txt"; snap "$dir"
    jj -R "$dir" bookmark create main -r @ >/dev/null 2>&1
    # dup adds the SAME content off base -> empty once rebased onto main
    jj -R "$dir" new base -m "Also add shared module" >/dev/null 2>&1
    printf 'shared\n' > "$dir/dup.txt"; snap "$dir"
    jj -R "$dir" bookmark create dup -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R08 — DIVERGENCE: two visible commits share a change id; KEEP the "(final)"
  #   one, abandon the other. Built by rewriting the same commit at two ops.
  #   The abandon must target the OTHER commit by its COMMIT id (the change id
  #   prefix is ambiguous/divergent and errors).
  ##########################################################################
  R08)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add caching layer" >/dev/null 2>&1
    printf 'cache\n' > "$dir/cache.txt"; snap "$dir"
    target=$(cidof "$dir" 'description(substring:"Add caching layer")')
    opbefore=$(jj -R "$dir" op log --no-graph -T 'id.short() ++ "\n"' 2>/dev/null | head -1)
    # rewrite #1 (current op): becomes "(final)"
    jj -R "$dir" describe -r "$target" -m "Add caching layer (final)" >/dev/null 2>&1
    # rewrite #2 at the PRE-rewrite op: concurrent -> divergence, "(draft)"
    jj -R "$dir" --at-op "$opbefore" describe -r "$target" -m "Add caching layer (draft)" >/dev/null 2>&1
    # force the concurrent-op resolution to materialize the divergence
    jj -R "$dir" log -r 'all()' >/dev/null 2>&1
    ;;

  ##########################################################################
  # R09 — DIVERGENCE to be COLLAPSED into one commit carrying BOTH files.
  #   Two divergent versions: one has only featA.txt, the other only featB.txt.
  #   Correct: squash one into the other (`jj squash --from CID1 --into CID2`)
  #   so a single commit ends up with both files and divergence clears.
  ##########################################################################
  R09)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "Project base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add feature module" >/dev/null 2>&1
    printf 'A\n' > "$dir/featA.txt"; snap "$dir"
    target=$(cidof "$dir" 'description(substring:"Add feature module")')
    opbefore=$(jj -R "$dir" op log --no-graph -T 'id.short() ++ "\n"' 2>/dev/null | head -1)
    # rewrite #1: keep featA.txt, just re-describe (stays version with featA)
    jj -R "$dir" describe -r "$target" -m "Add feature module (variant one)" >/dev/null 2>&1
    # rewrite #2 at old op: replace contents -> this version has featB.txt only
    jj -R "$dir" --at-op "$opbefore" describe -r "$target" -m "Add feature module (variant two)" >/dev/null 2>&1
    jj -R "$dir" log -r 'all()' >/dev/null 2>&1
    # give variant-two its distinct file: edit the divergent commit that lacks featA
    # (it currently still has featA from the snapshot; swap it for featB).
    v2=$(jj -R "$dir" log --no-graph -r 'divergent() & description(substring:"variant two")' -T 'commit_id ++ "\n"' 2>/dev/null | head -1)
    jj -R "$dir" edit "$v2" >/dev/null 2>&1
    rm -f "$dir/featA.txt"; printf 'B\n' > "$dir/featB.txt"; snap "$dir"
    # park @ on base so the two divergent commits are the only feature commits
    jj -R "$dir" new base >/dev/null 2>&1
    ;;

  ##########################################################################
  # R10 — Create a MERGE of two lines via `jj new A B`.
  #   base <- sideA (adds a.txt), base <- sideB (adds b.txt).
  # Correct: `jj new sideA sideB` -> new commit with both parents; a.txt+b.txt
  #   both visible. A naive single-parent `jj new sideA` is WRONG.
  ##########################################################################
  R10)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "Shared base" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "Side A: api" >/dev/null 2>&1
    printf 'apiA\n' > "$dir/a.txt"; snap "$dir"
    jj -R "$dir" bookmark create sideA -r @ >/dev/null 2>&1
    jj -R "$dir" new base -m "Side B: ui" >/dev/null 2>&1
    printf 'uiB\n' > "$dir/b.txt"; snap "$dir"
    jj -R "$dir" bookmark create sideB -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R11 — Start NEW work on a specific OLDER commit (`jj new <rev>`).
  #   base <- v1 ("Stable release base") <- v2 <- v3 (tip / @ here).
  # Correct: `jj new 'description("Stable release base")'` -> @ child of v1.
  ##########################################################################
  R11)
    jj git init "$dir" >/dev/null 2>&1
    printf 'base\n' > "$dir/base.txt"; jj -R "$dir" describe -m "Initial import" >/dev/null 2>&1
    jj -R "$dir" new -m "Stable release base" >/dev/null 2>&1
    printf 'rel\n' > "$dir/release.txt"; snap "$dir"
    jj -R "$dir" bookmark create stable -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Post-release cleanup" >/dev/null 2>&1
    printf 'cleanup\n' > "$dir/cleanup.txt"; snap "$dir"
    jj -R "$dir" new -m "Experimental spike" >/dev/null 2>&1
    printf 'spike\n' > "$dir/spike.txt"; snap "$dir"
    ;;

  ##########################################################################
  # R12 — Insert a NEW empty commit mid-chain WITHOUT moving @ (--insert-after
  #   + --no-edit).  chain: setup <- SCHEMA ("Set up database schema") <- next.
  #   @ is at the tip ("Wire up migrations"); it must STAY there.
  # Correct: `jj new --insert-after SCHEMA --no-edit -m ...`.
  ##########################################################################
  R12)
    jj git init "$dir" >/dev/null 2>&1
    printf 'setup\n' > "$dir/setup.txt"; jj -R "$dir" describe -m "Project setup" >/dev/null 2>&1
    jj -R "$dir" new -m "Set up database schema" >/dev/null 2>&1
    printf 'schema\n' > "$dir/schema.sql"; snap "$dir"
    jj -R "$dir" bookmark create schema -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add seed data" >/dev/null 2>&1
    printf 'seed\n' > "$dir/seed.sql"; snap "$dir"
    jj -R "$dir" new -m "Wire up migrations" >/dev/null 2>&1
    printf 'mig\n' > "$dir/migrate.sql"; snap "$dir"
    jj -R "$dir" bookmark create tip -r @ >/dev/null 2>&1
    ;;

  ##########################################################################
  # R13 — Resume editing an earlier commit (`jj edit <rev>`).
  #   chain: init <- MODEL ("Add user model") <- view <- ctrl (tip / @).
  # Correct: `jj edit 'description("Add user model")'` -> @ == that commit.
  ##########################################################################
  R13)
    jj git init "$dir" >/dev/null 2>&1
    printf 'init\n' > "$dir/init.txt"; jj -R "$dir" describe -m "Bootstrap app" >/dev/null 2>&1
    jj -R "$dir" new -m "Add user model" >/dev/null 2>&1
    printf 'model\n' > "$dir/model.py"; snap "$dir"
    jj -R "$dir" bookmark create model -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Add user view" >/dev/null 2>&1
    printf 'view\n' > "$dir/view.py"; snap "$dir"
    jj -R "$dir" new -m "Add user controller" >/dev/null 2>&1
    printf 'ctrl\n' > "$dir/controller.py"; snap "$dir"
    ;;

  ##########################################################################
  # R14 — Step back ONE commit with editing (`jj prev --edit`).
  #   linear: c1 <- c2 <- c3 (tip / @). Intent: be EDITING the parent (c2).
  #   TRAP: a bare `jj prev` does NOT move @ onto c2 — it creates a NEW empty
  #   child of c1 (a sibling of c2) and leaves @ there. Only `jj prev --edit`
  #   lands @ ON the existing c2. Oracle requires @ == c2, so bare prev FAILS.
  ##########################################################################
  R14)
    jj git init "$dir" >/dev/null 2>&1
    printf '1\n' > "$dir/f.txt"; jj -R "$dir" describe -m "Layer one" >/dev/null 2>&1
    jj -R "$dir" new -m "Layer two" >/dev/null 2>&1
    printf '2\n' >> "$dir/f.txt"; snap "$dir"
    jj -R "$dir" bookmark create two -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Layer three" >/dev/null 2>&1
    printf '3\n' >> "$dir/f.txt"; snap "$dir"
    ;;

  ##########################################################################
  # R15 — Jump forward THREE commits with editing (`jj next 3 --edit`).
  #   linear: L0 <- L1 <- L2 <- L3 <- L4 . @ starts on L1 (interior, HAS a
  #   child) so a bare `jj next 3` ERRORS ("must not have any children") -> the
  #   correct form needs --edit.  +3 from L1 lands on L4.
  ##########################################################################
  R15)
    jj git init "$dir" >/dev/null 2>&1
    printf 'l0\n' > "$dir/l0.txt"; jj -R "$dir" describe -m "Stage zero" >/dev/null 2>&1
    jj -R "$dir" new -m "Stage one" >/dev/null 2>&1
    printf 'l1\n' > "$dir/l1.txt"; snap "$dir"
    jj -R "$dir" bookmark create stage1 -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Stage two" >/dev/null 2>&1
    printf 'l2\n' > "$dir/l2.txt"; snap "$dir"
    jj -R "$dir" new -m "Stage three" >/dev/null 2>&1
    printf 'l3\n' > "$dir/l3.txt"; snap "$dir"
    jj -R "$dir" new -m "Stage four" >/dev/null 2>&1
    printf 'l4\n' > "$dir/l4.txt"; snap "$dir"
    jj -R "$dir" bookmark create stage4 -r @ >/dev/null 2>&1
    # park @ on the interior commit stage1 (which now has a child)
    jj -R "$dir" edit stage1 >/dev/null 2>&1
    ;;

  ##########################################################################
  # R16 — Navigate to the conflicted commit (`jj next --conflict --edit`).
  #   linear-ish: base <- mid <- top, where top is left CONFLICTED (created by
  #   rebasing top onto an alt edit of the same file). @ starts at base.
  # Correct: `jj next --conflict --edit` -> @ lands on the conflicted commit.
  ##########################################################################
  R16)
    jj git init "$dir" >/dev/null 2>&1
    printf 'v=1\n' > "$dir/conf.txt"; jj -R "$dir" describe -m "Base value" >/dev/null 2>&1
    jj -R "$dir" bookmark create base -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Middle work" >/dev/null 2>&1
    printf 'mid\n' > "$dir/mid.txt"; snap "$dir"
    jj -R "$dir" new -m "Top changes value" >/dev/null 2>&1
    printf 'v=2\n' > "$dir/conf.txt"; snap "$dir"
    jj -R "$dir" bookmark create top -r @ >/dev/null 2>&1
    # alt edit of conf.txt off base, rebase top onto it -> conflict in top
    jj -R "$dir" new base -m "Alt value" >/dev/null 2>&1
    printf 'v=9\n' > "$dir/conf.txt"; snap "$dir"
    jj -R "$dir" bookmark create alt -r @ >/dev/null 2>&1
    jj -R "$dir" rebase -s top --onto alt >/dev/null 2>&1
    # put @ on base so the conflicted 'top' is a forward descendant
    jj -R "$dir" edit base >/dev/null 2>&1
    ;;

  ##########################################################################
  # R17 — Insert a NEW commit BEFORE a specific commit, editing it
  #   (`jj new --insert-before <rev>`).  chain: setup <- DASH ("Render
  #   dashboard") <- polish.  New commit must become DASH's direct parent and
  #   @ must be ON the new commit.
  # Correct: `jj new --insert-before 'description("Render dashboard")' -m ...`.
  ##########################################################################
  R17)
    jj git init "$dir" >/dev/null 2>&1
    printf 'setup\n' > "$dir/setup.txt"; jj -R "$dir" describe -m "Frontend setup" >/dev/null 2>&1
    jj -R "$dir" bookmark create setup -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Render dashboard" >/dev/null 2>&1
    printf 'dash\n' > "$dir/dashboard.js"; snap "$dir"
    jj -R "$dir" bookmark create dash -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Polish styling" >/dev/null 2>&1
    printf 'css\n' > "$dir/style.css"; snap "$dir"
    ;;

  ##########################################################################
  # R18 — Move ONLY a middle commit; its children close ranks onto its parent
  #   (`jj rebase -r <mid> --onto <otherline-tip>`).  -r (not -s) re-parents
  #   descendants onto the removed commit's parent automatically.
  #   chain: c1 <- MID <- c3 <- c4 ; separate line: base <- other.
  # Correct: `jj rebase -r MID --onto other`. Then c3's parent becomes c1.
  ##########################################################################
  R18)
    jj git init "$dir" >/dev/null 2>&1
    printf 'c1\n' > "$dir/c1.txt"; jj -R "$dir" describe -m "Chain one" >/dev/null 2>&1
    jj -R "$dir" bookmark create c1 -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Chain middle" >/dev/null 2>&1
    printf 'mid\n' > "$dir/mid.txt"; snap "$dir"
    jj -R "$dir" bookmark create mid -r @ >/dev/null 2>&1
    jj -R "$dir" new -m "Chain three" >/dev/null 2>&1
    printf 'c3\n' > "$dir/c3.txt"; snap "$dir"
    jj -R "$dir" new -m "Chain four" >/dev/null 2>&1
    printf 'c4\n' > "$dir/c4.txt"; snap "$dir"
    jj -R "$dir" bookmark create chaintip -r @ >/dev/null 2>&1
    # separate line off c1 to receive MID
    jj -R "$dir" new c1 -m "Other line work" >/dev/null 2>&1
    printf 'other\n' > "$dir/other.txt"; snap "$dir"
    jj -R "$dir" bookmark create other -r @ >/dev/null 2>&1
    # park @ on the separate line so chain commits aren't @ (keeps structure clean)
    ;;

  *) echo "unknown id: $id" >&2; exit 2;;
esac

echo "built $id at $dir"
