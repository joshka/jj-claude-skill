#!/usr/bin/env python3
"""Realistic config: skill prepended AND jj help allowed (the fallback stays available).
Re-run a model's failing set; compare to help-alone — skill should never lower success
and should cut help-reads/round-trips.
Usage: gen_skillhelp.py <opus|sonnet|haiku>
"""
import json, os, sys, re, subprocess
model = sys.argv[1]
T = "/tmp/claude-1000/-home-vscode/84c5a2ec-53de-44f2-82b4-099687e1d26c/tasks/"
OUT = {"opus": T+"wcmlcil6z.output", "sonnet": T+"wxo9uhy8k.output", "haiku": T+"w4o13j2v3.output"}[model]
ROOT = os.path.expanduser("~/jj-experiment/harness/run2")
SCROOT = os.path.expanduser("~/jj-experiment/harness/scenarios")
SC = {s["id"]: s for s in json.load(open(ROOT+"/scenarios.json"))}
EXCLUDE = {"X02", "X04", "X13", "X17"}

def load(p):
    d = json.load(open(p)); return d["result"] if isinstance(d, dict) and "result" in d else d
def oracle(idd, d):
    sd = SC[idd]["setdir"]
    try: return subprocess.run(["bash", f"{SCROOT}/{sd}/oracle.sh", idd, d], capture_output=True, text=True, timeout=60).stdout.strip().startswith("PASS")
    except: return False

fails = []
for r in load(OUT):
    idd = r.get("_id")
    if not idd or idd in EXCLUDE or r.get("_dead"): continue
    cmds = r.get("commands", []); nerr = sum(1 for c in cmds if c.get("errored")); nhelp = sum(1 for c in cmds if c.get("category") == "help")
    fw = (r.get("first_wrong_command") or "none").strip().lower()
    clean = oracle(idd, r["_dir"]) and nerr == 0 and nhelp == 0 and fw in ("none", "")
    if not clean: fails.append(idd)
fails = sorted(set(fails))

sk = open(os.path.expanduser(f"~/jj-experiment/jj-skill/SKILL-{model}.md")).read()
sk = re.sub(r'^---.*?---\s*', '', sk, flags=re.S)
SCEN = [{"id": i, "intent": SC[i]["intent"]} for i in fails]
RUNROOT = f"/tmp/jj-sh_{model}"
MODEL_OPT = "" if model == "opus" else f", model: '{model}'"
SCHEMA = """{ type:'object', additionalProperties:false, properties:{
  completed:{type:'boolean'},
  commands:{type:'array',items:{type:'object',additionalProperties:false,properties:{command:{type:'string'},errored:{type:'boolean'},category:{type:'string',enum:['help','mutate','inspect','other']}},required:['command','errored','category']}},
  help_used:{type:'boolean'}, first_wrong_command:{type:'string'}, narrative:{type:'string'} },
  required:['completed','commands','help_used','first_wrong_command','narrative'] }"""

js = f"""export const meta = {{ name:'jj-sh-{model}', description:'skill + help allowed: {model} failing set (realistic config)', phases:[{{title:'skill+help'}}] }}
const SKILL = {json.dumps(sk)};
const SCEN = {json.dumps(SCEN, ensure_ascii=False)};
const RUNROOT = {json.dumps(RUNROOT)};
const SCHEMA = {SCHEMA};
const specs = SCEN.map(s => ({{ id:s.id, intent:s.intent, dir:`${{RUNROOT}}/${{s.id}}_1` }}));
log(`skill+help {model}: ${{specs.length}} runs`);
const results = await parallel(specs.map(sp => () => {{
  const prompt = `You are doing a version-control task using the jj (Jujutsu) CLI, version 0.42.0, in the directory ${{sp.dir}} (already set up).\\n\\n=== jj quick reference (trust this for jj 0.42) ===\\n${{SKILL}}\\n=== end reference ===\\n\\nTask: ${{sp.intent}}\\n\\nRules: use the \\`jj\\` CLI; work ONLY inside ${{sp.dir}}. You MAY also consult jj's built-in help (\\`jj help\\`, \\`jj <cmd> --help\\`) if the reference above doesn't cover something. Report every command (errored flag + category — mark help lookups as 'help'), help_used, the first wrong/errored command (or "none"), and a brief narrative.`;
  return agent(prompt, {{ label:`${{sp.id}}`, phase:'skill+help', schema:SCHEMA{MODEL_OPT} }})
    .then(r => r ? {{ ...r, _id:sp.id, _rep:1, _dir:sp.dir }} : {{ _dead:true, _id:sp.id, _rep:1, _dir:sp.dir }});
}}));
return results
"""
open(f"{ROOT}/wf_sh_{model}.js", "w").write(js)
with open(f"{ROOT}/buildlist_sh_{model}.txt", "w") as f:
    for i in fails:
        f.write(f"{SC[i]['setdir']} {i} {RUNROOT}/{i}_1\n")
print(f"{model}: {len(fails)} failing scn, skill+help -> wf_sh_{model}.js")
