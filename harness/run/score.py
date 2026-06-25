#!/usr/bin/env python3
"""Score the two-arm cost-instrumented run.
Usage: score.py <help_output.json> <nohelp_output.json>
Reads each workflow's result array, runs the deterministic oracle on each fixture
dir for ground-truth success, and reports per-arm + per-scenario cost/latency.
Token totals come from the completion notifications (added by hand to the report).
"""
import json, sys, subprocess, os, re
from collections import defaultdict

SCEN = {x["id"]: x for x in json.load(open(os.path.expanduser(
    "~/jj-experiment/harness/scenarios/all_scenarios.json")))}
SCROOT = os.path.expanduser("~/jj-experiment/harness/scenarios")

def oracle(idd, d):
    s = idd[0]
    try:
        r = subprocess.run(["bash", f"{SCROOT}/set{s}/oracle.sh", idd, d],
                           capture_output=True, text=True, timeout=60)
        return r.stdout.strip().startswith("PASS")
    except Exception:
        return False

def load(path):
    return json.load(open(path))["result"]

def arm_stats(results):
    rows = []
    for r in results:
        if r.get("_dead"):
            rows.append(dict(id=r["_id"], rep=r.get("_rep"), dead=True)); continue
        cmds = r.get("commands", [])
        rows.append(dict(
            id=r["_id"], rep=r.get("_rep"), dead=False,
            success=oracle(r["_id"], r["_dir"]),
            ncmd=len(cmds),
            nhelp=sum(1 for c in cmds if c.get("category") == "help"),
            nerr=sum(1 for c in cmds if c.get("errored")),
            self_done=r.get("completed"),
            fw=(r.get("first_wrong_command") or "none"),
            false_start=(r.get("first_wrong_command") or "none").strip().lower() not in ("none", ""),
        ))
    return rows

def summarize(name, rows):
    live = [r for r in rows if not r["dead"]]
    n = len(live)
    succ = sum(r["success"] for r in live)
    print(f"\n=== {name} arm: {n} live runs ({len(rows)-n} dead) ===")
    print(f"  oracle success : {succ}/{n} ({100*succ/n:.0f}%)")
    print(f"  avg cmds       : {sum(r['ncmd'] for r in live)/n:.1f}")
    print(f"  avg help-cmds  : {sum(r['nhelp'] for r in live)/n:.2f}  (TAX)")
    print(f"  avg errors     : {sum(r['nerr'] for r in live)/n:.2f}  (rerun latency)")
    print(f"  false-starts   : {sum(r['false_start'] for r in live)}/{n}")
    return {r['id']+'_'+str(r['rep']): r for r in live}

def main():
    help_raw = load(sys.argv[1])
    nohelp_raw = load(sys.argv[2])
    # optional backfill file(s) containing BOTH arms (split by _arm); merged in.
    for extra in sys.argv[3:]:
        bf = load(extra)
        help_raw += [r for r in bf if r.get("_arm") == "help"]
        nohelp_raw += [r for r in bf if r.get("_arm") == "nohelp"]
    H = arm_stats(help_raw)
    N = arm_stats(nohelp_raw)
    hmap = summarize("HELP", H)
    nmap = summarize("NOHELP", N)

    # per-scenario comparison -> rank skill-line candidates
    print("\n=== per-scenario: help vs nohelp (sorted by nohelp pain) ===")
    print(f"{'id':5} {'src':14} {'H.ok':5} {'N.ok':5} {'H.help':6} {'N.err':6} {'signal'}")
    agg = defaultdict(lambda: defaultdict(list))
    for arm, rows in (("H", H), ("N", N)):
        for r in rows:
            if not r["dead"]:
                agg[r["id"]][arm].append(r)
    scored = []
    for idd, d in agg.items():
        h, nn = d["H"], d["N"]
        h_ok = sum(x["success"] for x in h); n_ok = sum(x["success"] for x in nn)
        h_help = sum(x["nhelp"] for x in h)/max(len(h),1)
        n_err = sum(x["nerr"] for x in nn)/max(len(nn),1)
        # signal: nohelp fails (knowledge gap) > nohelp errors a lot (latency) > help-tax (skip-help win)
        n_fail = len(nn) - n_ok
        pain = n_fail*100 + n_err*10 + h_help
        sig = []
        if n_fail: sig.append("KNOWLEDGE-GAP(nohelp fails)")
        if n_err >= 1: sig.append("nohelp-rerun-cost")
        if h_help >= 1.5: sig.append("help-tax(skip-help win)")
        if h_ok < len(h): sig.append("HELP-ALSO-FAILS(silent?)")
        scored.append((pain, idd, SCEN[idd].get("source"), h_ok, len(h), n_ok, len(nn), h_help, n_err, ", ".join(sig) or "fluent"))
    for pain, idd, src, h_ok, hN, n_ok, nN, h_help, n_err, sig in sorted(scored, reverse=True):
        print(f"{idd:5} {str(src):14} {h_ok}/{hN}  {n_ok}/{nN}  {h_help:<6.1f} {n_err:<6.1f} {sig}")

if __name__ == "__main__":
    main()
