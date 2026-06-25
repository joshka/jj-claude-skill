#!/usr/bin/env python3
"""Treatment comparison: did the skill flip the model's failing scenarios?
Usage: treat_compare.py <treatment_output.json>
Reports, over the scenarios in the treatment run (= the model's baseline failures):
clean-flip / correct-but-not-clean / still-failing, excluding non-discriminating
harness artifacts (name-pinning, save-to-file, squash-description false-negative).
"""
import json, sys, os, subprocess
ROOT = os.path.expanduser("~/jj-experiment/harness/run2")
SCROOT = os.path.expanduser("~/jj-experiment/harness/scenarios")
SC = {s["id"]: s for s in json.load(open(ROOT+"/scenarios.json"))}
# verified non-discriminating (can't pass regardless of skill) — see docs/11
ARTIFACTS = set()  # all former artifacts fixed in oracles

def load(p):
    d = json.load(open(p)); return d["result"] if isinstance(d, dict) and "result" in d else d
def oracle(idd, d):
    sd = SC[idd]["setdir"]
    try: return subprocess.run(["bash", f"{SCROOT}/{sd}/oracle.sh", idd, d], capture_output=True, text=True, timeout=60).stdout.strip().startswith("PASS")
    except: return False

clean = []; correct = []; stillfail = []; art = []
for r in load(sys.argv[1]):
    idd = r.get("_id")
    if not idd or r.get("_dead"): continue
    if idd in ARTIFACTS: art.append(idd); continue
    cmds = r.get("commands", []); nerr = sum(1 for c in cmds if c.get("errored")); nhelp = sum(1 for c in cmds if c.get("category") == "help")
    fw = (r.get("first_wrong_command") or "none").strip().lower()
    ok = oracle(idd, r["_dir"])
    if ok and nerr == 0 and nhelp == 0 and fw in ("none", ""): clean.append(idd)
    elif ok: correct.append(idd)
    else: stillfail.append(idd)
g = len(clean)+len(correct)+len(stillfail)
print(f"genuine failing scenarios re-run with skill: {g}  (+{len(art)} harness-artifacts excluded)")
print(f"  CLEAN flip (first-try, no error):     {len(clean)}/{g} ({100*len(clean)/g:.0f}%)")
print(f"  correct but not first-try-clean:      {len(correct)}/{g}")
print(f"  STILL FAILING (skill didn't fix):     {len(stillfail)}/{g}  {sorted(stillfail)}")
print(f"  excluded artifacts: {sorted(art)}")
