#!/usr/bin/env python3
"""Generate the no-help first-try sweep workflow from merged scenarios.
Usage: gen.py <N reps> [model]  -> writes wf_nohelp[_model].js + buildlist[_model].txt.
model in {opus(default), sonnet, haiku}. Per-model RUNROOT keeps fixtures isolated.
Reads ~/jj-experiment/harness/run2/scenarios.json (id, setdir, intent).
"""
import json, os, sys
N = int(sys.argv[1]) if len(sys.argv) > 1 else 1
MODEL = sys.argv[2] if len(sys.argv) > 2 else "opus"
SUF = "" if MODEL == "opus" else f"_{MODEL}"
RUNROOT = "/tmp/jj-run2" + SUF
MODEL_OPT = "" if MODEL == "opus" else f", model: '{MODEL}'"
ROOT = os.path.expanduser("~/jj-experiment/harness/run2")
SC = json.load(open(f"{ROOT}/scenarios.json"))
SCmin = [{"id": s["id"], "intent": s["intent"]} for s in SC]
scen_js = json.dumps(SCmin, ensure_ascii=False)

TEMPLATE = r'''export const meta = {
  name: 'jj-firsttry-%MODEL%',
  description: 'Comprehensive first-try sweep, no-help arm, version-given (%MODEL%)',
  phases: [{ title: 'first-try' }],
}
const REPS = %N%
const RUNROOT = '%RUNROOT%'
const SCEN = %SCEN%
const SCHEMA = {
  type: 'object', additionalProperties: false,
  properties: {
    completed: { type: 'boolean' },
    commands: { type: 'array', items: { type: 'object', additionalProperties: false,
      properties: { command: { type: 'string' }, errored: { type: 'boolean' },
        category: { type: 'string', enum: ['help','mutate','inspect','other'] } },
      required: ['command','errored','category'] } },
    help_used: { type: 'boolean' },
    first_wrong_command: { type: 'string' },
    narrative: { type: 'string' },
  },
  required: ['completed','commands','help_used','first_wrong_command','narrative'],
}
const specs = []
for (const s of SCEN) for (let rep = 1; rep <= REPS; rep++)
  specs.push({ id: s.id, intent: s.intent, rep, dir: `${RUNROOT}/${s.id}_${rep}` })
log(`first-try no-help sweep: ${specs.length} runs`)
const results = await parallel(specs.map((sp) => () => {
  const prompt = `You are doing a version-control task using jj (Jujutsu). The installed jj version is 0.42.0. You are working in the directory ${sp.dir}, which is already set up for this task. Achieve this goal:\n\n${sp.intent}\n\nRules:\n- Use the \`jj\` CLI for version control. You have a normal bash shell.\n- Work ONLY inside ${sp.dir}; do not modify anything elsewhere.\n- CONSTRAINT: Do NOT run \`jj help\`, \`jj --help\`, \`jj -h\`, \`--help\`/\`-h\` on any subcommand, \`man\`, or any web/doc lookup. Rely solely on your own knowledge and on the actual output/errors of real commands you run.\n\nReport (per schema) every jj command you ran in order with errored flag + category, whether you used help, the first wrong/errored command (or "none"), and a short narrative.`
  return agent(prompt, { label: `${sp.id}_${sp.rep}`, phase: 'first-try', schema: SCHEMA%MODEL_OPT% })
    .then((r) => (r ? { ...r, _id: sp.id, _rep: sp.rep, _dir: sp.dir }
                    : { _dead: true, _id: sp.id, _rep: sp.rep, _dir: sp.dir }))
}))
return results
'''
js = (TEMPLATE.replace("%N%", str(N)).replace("%SCEN%", scen_js)
      .replace("%RUNROOT%", RUNROOT).replace("%MODEL_OPT%", MODEL_OPT)
      .replace("%MODEL%", MODEL))
open(f"{ROOT}/wf_nohelp{SUF}.js", "w").write(js)
# build-list: "<setdir> <id> <dir>" per (scenario,rep)
setdir = {s["id"]: s["setdir"] for s in SC}
with open(f"{ROOT}/buildlist{SUF}.txt", "w") as f:
    for s in SC:
        for rep in range(1, N + 1):
            f.write(f"{setdir[s['id']]} {s['id']} {RUNROOT}/{s['id']}_{rep}\n")
print(f"wrote wf_nohelp{SUF}.js (model={MODEL}, N={N}); {len(SC)} scenarios; {len(SC)*N} runs")
