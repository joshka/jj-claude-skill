#!/usr/bin/env python3
"""Full-set with-skill sweep: run ALL 216 scenarios WITH the model's skill prepended,
no-help, so the token/tool-call total is directly comparable to the no-skill baseline.
Usage: gen_skillfull.py <opus|sonnet|haiku>
"""
import json, os, sys, re
model = sys.argv[1]
ROOT = os.path.expanduser("~/jj-experiment/harness/run2")
SC = json.load(open(ROOT+"/scenarios.json"))
sk = open(os.path.expanduser(f"~/jj-experiment/jj-skill/SKILL-{model}.md")).read()
sk = re.sub(r'^---.*?---\s*', '', sk, flags=re.S)              # strip frontmatter
SCEN = [{"id": s["id"], "intent": s["intent"]} for s in SC]
RUNROOT = f"/tmp/jj-skf_{model}"
MODEL_OPT = "" if model == "opus" else f", model: '{model}'"
SCHEMA = """{ type:'object', additionalProperties:false, properties:{
  completed:{type:'boolean'},
  commands:{type:'array',items:{type:'object',additionalProperties:false,properties:{command:{type:'string'},errored:{type:'boolean'},category:{type:'string',enum:['help','mutate','inspect','other']}},required:['command','errored','category']}},
  help_used:{type:'boolean'}, first_wrong_command:{type:'string'}, narrative:{type:'string'} },
  required:['completed','commands','help_used','first_wrong_command','narrative'] }"""

js = f"""export const meta = {{ name:'jj-skf-{model}', description:'full 216 set WITH {model} skill, no-help (token A/B vs baseline)', phases:[{{title:'skill'}}] }}
const SKILL = {json.dumps(sk)};
const SCEN = {json.dumps(SCEN, ensure_ascii=False)};
const RUNROOT = {json.dumps(RUNROOT)};
const SCHEMA = {SCHEMA};
const specs = SCEN.map(s => ({{ id:s.id, intent:s.intent, dir:`${{RUNROOT}}/${{s.id}}_1` }}));
log(`skillfull {model}: ${{specs.length}} runs`);
const results = await parallel(specs.map(sp => () => {{
  const prompt = `You are doing a version-control task using the jj (Jujutsu) CLI, version 0.42.0, in the directory ${{sp.dir}} (already set up).\\n\\n=== jj quick reference (trust this for jj 0.42) ===\\n${{SKILL}}\\n=== end reference ===\\n\\nTask: ${{sp.intent}}\\n\\nRules: use the \\`jj\\` CLI; work ONLY inside ${{sp.dir}}; do NOT run jj help/--help/-h. Report every command (errored flag + category), help_used, the first wrong/errored command (or "none"), and a brief narrative.`;
  return agent(prompt, {{ label:`${{sp.id}}`, phase:'skill', schema:SCHEMA{MODEL_OPT} }})
    .then(r => r ? {{ ...r, _id:sp.id, _rep:1, _dir:sp.dir }} : {{ _dead:true, _id:sp.id, _rep:1, _dir:sp.dir }});
}}));
return results
"""
open(f"{ROOT}/wf_skf_{model}.js", "w").write(js)
with open(f"{ROOT}/buildlist_skf_{model}.txt", "w") as f:
    for s in SC:
        f.write(f"{s['setdir']} {s['id']} {RUNROOT}/{s['id']}_1\n")
print(f"{model}: full set {len(SC)} scenarios with skill -> wf_skf_{model}.js (skill ~{len(sk)} chars)")
