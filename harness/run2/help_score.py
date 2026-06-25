import json,sys,os,subprocess
ROOT=os.path.expanduser("~/jj-experiment/harness/run2"); SCROOT=os.path.expanduser("~/jj-experiment/harness/scenarios")
SC={s["id"]:s for s in json.load(open(ROOT+"/scenarios.json"))}
def load(p):
    d=json.load(open(p)); return d["result"] if isinstance(d,dict) and "result" in d else d
def orac(idd,d):
    sd=SC[idd]["setdir"]
    try: return subprocess.run(["bash",f"{SCROOT}/{sd}/oracle.sh",idd,d],capture_output=True,text=True,timeout=60).stdout.strip().startswith("PASS")
    except: return False
rec=0; n=0; helped=0; helpcmds=0; errs=0; cleanwo=0; failed=[]
for r in load(sys.argv[1]):
    idd=r.get("_id")
    if not idd or r.get("_dead"): continue
    n+=1
    cmds=r.get("commands",[]); nh=sum(1 for c in cmds if c.get("category")=="help"); ne=sum(1 for c in cmds if c.get("errored"))
    ok=orac(idd,r["_dir"])
    rec+= 1 if ok else 0
    if ok and (nh>0): helped+=1
    if ok and nh==0 and ne==0: cleanwo+=1
    helpcmds+=nh; errs+=ne
    if not ok: failed.append(idd)
print(f"failing-set re-run WITH help allowed (no skill): {n} scenarios")
print(f"  RECOVERED (oracle PASS):           {rec}/{n} ({100*rec/n:.0f}%)")
print(f"  recovered using >=1 help lookup:   {helped}/{n}")
print(f"  recovered with NO help, no error:  {cleanwo}/{n}")
print(f"  avg help-lookups/run (TAX):        {helpcmds/n:.2f}")
print(f"  avg errors/run:                    {errs/n:.2f}")
print(f"  STILL FAILING with help:           {len(failed)}/{n}  {sorted(failed)}")
