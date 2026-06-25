#!/usr/bin/env python3
"""Score the no-help first-try sweep.
Usage: score_firsttry.py <workflow_output.json> [more_output.json ...]
For each run: oracle = ground truth; first-try-clean = oracle PASS AND no errored
commands AND no help AND first_wrong_command == none. Reports knowledge-gaps
(oracle FAIL) and latency-traps (succeeded but errored/false-started first).
"""
import json, sys, subprocess, os, re
from collections import defaultdict

SC = {s["id"]: s for s in json.load(open(os.path.expanduser(
    "~/jj-experiment/harness/run2/scenarios.json")))}
SCROOT = os.path.expanduser("~/jj-experiment/harness/scenarios")
EXCLUDE = {"X02", "X04", "X13", "X17"}  # inspection-only, pass untouched (non-discriminating)

def load(p):
    d = json.load(open(p))
    return d["result"] if isinstance(d, dict) and "result" in d else d

def oracle(idd, d):
    sd = SC[idd]["setdir"]
    try:
        r = subprocess.run(["bash", f"{SCROOT}/{sd}/oracle.sh", idd, d],
                           capture_output=True, text=True, timeout=60)
        return r.stdout.strip().startswith("PASS")
    except Exception:
        return False

rows = []
for f in sys.argv[1:]:
    for r in load(f):
        idd = r.get("_id")
        if not idd or idd in EXCLUDE:
            continue
        if r.get("_dead"):
            rows.append(dict(id=idd, dead=True)); continue
        cmds = r.get("commands", [])
        nerr = sum(1 for c in cmds if c.get("errored"))
        nhelp = sum(1 for c in cmds if c.get("category") == "help")
        fw = (r.get("first_wrong_command") or "none").strip()
        ok = oracle(idd, r["_dir"])
        clean = ok and nerr == 0 and nhelp == 0 and fw.lower() in ("none", "")
        rows.append(dict(id=idd, dead=False, ok=ok, nerr=nerr, nhelp=nhelp, fw=fw,
                         clean=clean, sd=SC[idd]["setdir"], src=SC[idd].get("source"),
                         narr=(r.get("narrative") or "")[:200]))

live = [r for r in rows if not r["dead"]]
dead = [r for r in rows if r["dead"]]
n = len(live)
clean = sum(r["clean"] for r in live)
ok = sum(r["ok"] for r in live)
gaps = [r for r in live if not r["ok"]]                       # couldn't do it (knowledge gap)
latency = [r for r in live if r["ok"] and not r["clean"]]     # did it, but errored/false-started first

print(f"runs: {n} live, {len(dead)} dead")
print(f"first-try CLEAN (no error/help/false-start, correct): {clean}/{n} ({100*clean/n:.0f}%)")
print(f"eventually correct: {ok}/{n} ({100*ok/n:.0f}%)")
print(f"KNOWLEDGE GAPS (oracle FAIL even without help): {len(gaps)}")
print(f"LATENCY TRAPS (correct but errored/false-started first): {len(latency)}")

print("\n===== KNOWLEDGE GAPS (highest priority skill candidates) =====")
for r in sorted(gaps, key=lambda r: r["id"]):
    print(f"  {r['id']:5} [{r['sd']}/{r['src']}] err={r['nerr']} fw={r['fw'][:60]!r}")
    print(f"        {r['narr'][:160]}")

print("\n===== LATENCY TRAPS (errored/false-started before getting it right) =====")
for r in sorted(latency, key=lambda r: -r["nerr"]):
    print(f"  {r['id']:5} [{r['sd']}/{r['src']}] err={r['nerr']} fw={r['fw'][:70]!r}")

# rollups
print("\n===== by set (clean / live) =====")
byset = defaultdict(lambda: [0, 0])
for r in live:
    byset[r["sd"]][0] += r["clean"]; byset[r["sd"]][1] += 1
for sd in sorted(byset): c, t = byset[sd]; print(f"  {sd:8} {c}/{t} clean")
print("\n===== by source =====")
bysrc = defaultdict(lambda: [0, 0])
for r in live:
    bysrc[str(r["src"])][0] += r["clean"]; bysrc[str(r["src"])][1] += 1
for s in sorted(bysrc): c, t = bysrc[s]; print(f"  {s:16} {c}/{t} clean")
if dead:
    print("\nDEAD (rerun):", " ".join(sorted(r["id"] for r in dead)))
