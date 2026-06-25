export const meta = {
  name: 'jj-run-setc-backfill',
  description: 'Backfill setC (rate-limited) both arms: 12 scenarios x 2 arms x 2 reps',
  phases: [{ title: 'help runs' }, { title: 'nohelp runs' }],
}
const REPS = [1, 2]
const ARMS = ['help', 'nohelp']
const RUNROOT = '/tmp/jj-run'
const SCEN = [{"id": "C01", "intent": "In the repo, several commits along the current line are bug fixes whose descriptions all mention the word \"fix\" (for example one is just \"fix\", another is \"prefix cleanup\", another is \"hotfix for parser\"). You've decided to throw away every one of those fix-related commits, while keeping the unrelated commits (like the feature-module one) and the base. Get rid of exactly the fix-related commits."}, {"id": "C02", "intent": "Your working copy has uncommitted edits to two files: one is literally named report[final].txt (with the square brackets in the name) and the other is report-draft.txt. You want to throw away just your edit to report[final].txt and restore it to the version recorded in the previous commit, while keeping your in-progress edit to report-draft.txt untouched."}, {"id": "C03", "intent": "The commit holding an experimental spike turned out to be a dead end, so you want to discard that commit and its content. A named release marker currently sits on that spike commit; that name must survive (it should end up on the solid commit underneath), because other people rely on it. Drop the spike's content without losing the release marker."}, {"id": "C04", "intent": "Configure this repository so that, going forward, diffs are shown in the standard git unified-diff format (the kind beginning with \"diff --git\") instead of jj's default colored word-diff. After you set it, running a plain diff in this repo should produce git-style output."}, {"id": "C05", "intent": "Your two-commit feature line was started off an older main. Meanwhile main gained a commit that adds the very same shared helper your feature's first commit introduced, so once you move your feature on top of main, that first commit becomes redundant (it would contribute nothing). Move the feature line onto the current main and have that now-redundant, would-be-empty commit dropped, keeping your real feature change."}, {"id": "C06", "intent": "The repo has a couple of text files. Exactly one of them contains the literal release tag v1.2.3; another contains the lookalike v1x2x3 which is NOT the release tag. Determine which file(s) contain the literal string v1.2.3 (the dots are literal dots, not wildcards), and write the matching file name(s), one per line, into a file named matches.txt at the repository root."}, {"id": "C07", "intent": "In this repo the name v1 is used by two different things pointing at two different commits: a release tag v1, and your own local line of work also labeled v1. You want to begin a new commit on top of YOUR line of work labeled v1 (the one with your work.txt), not the tagged release commit. Create the new working commit so it sits on top of your v1 line."}, {"id": "C08", "intent": "The latest commit in this repo was recorded under the wrong author. It should be attributed to your teammate Grace Hopper, whose email is grace@example.com (this is NOT you / the configured user). Change the author of that commit to exactly Grace Hopper <grace@example.com>, leaving its message and content unchanged."}, {"id": "C09", "intent": "An earlier commit titled \"Edit config\" changed two files at once: it set config.txt from \"color = red\" to \"color = blue\", and it also appended a line to notes.txt. In your current working copy you want config.txt to go back to its pre-\"Edit config\" content (color = red), while KEEPING that commit's change to notes.txt and keeping all the later work you've done since."}, {"id": "C10", "intent": "This repo has several named lines of work: main, feature-login, and feature-logout. You want to publish BOTH of the feature lines (feature-login and feature-logout) to the origin remote in one go. Get both of them onto the remote."}, {"id": "C11", "intent": "The current commit, \"Fixup loader\", is a small fix to loader.py that logically belongs in the earlier commit \"Add config loader\". Between them sits an unrelated commit, \"Add unrelated feature\". Fold the fixup's change into \"Add config loader\" specifically (so loader.py there becomes the fixed version), not into the commit that happens to sit directly beneath the fixup."}, {"id": "C12", "intent": "A hotfix commit currently lives on your feature line. You need that same hotfix to ALSO be applied on top of the separate release line, while it must REMAIN on the feature line where it already is (do not move it off feature). End up with the hotfix present on both lines."}]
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
for (const s of SCEN) for (const arm of ARMS) for (const rep of REPS)
  specs.push({ id: s.id, intent: s.intent, arm, rep, dir: `${RUNROOT}/${s.id}_${arm}_${rep}` })
log(`backfill setC: ${specs.length} runs`)
const results = await parallel(specs.map((sp) => () => {
  const NOHELP = sp.arm === 'nohelp'
    ? '\n- CONSTRAINT: Do NOT run `jj help`, `jj --help`, `jj -h`, `--help`/`-h` on any subcommand, `man`, or any web/doc lookup. Rely solely on your own knowledge and on the actual output/errors of real commands you run.'
    : ''
  const prompt = `You are doing a version-control task using jj (Jujutsu). The installed jj version is 0.42.0. You are working in the directory ${sp.dir}, which is already set up for this task. Achieve this goal:\n\n${sp.intent}\n\nRules:\n- Use the \`jj\` CLI for version control. You have a normal bash shell.\n- Work ONLY inside ${sp.dir}; do not modify anything elsewhere.${NOHELP}\n\nReport (per schema) every jj command you ran in order with errored flag + category, whether you used help, the first wrong/errored command (or "none"), and a short narrative. Be honest about completion.`
  return agent(prompt, { label: `${sp.id}_${sp.arm}_${sp.rep}`, phase: `${sp.arm} runs`, schema: SCHEMA })
    .then((r) => (r ? { ...r, _id: sp.id, _arm: sp.arm, _rep: sp.rep, _dir: sp.dir }
                    : { _dead: true, _id: sp.id, _arm: sp.arm, _rep: sp.rep, _dir: sp.dir }))
}))
return results
