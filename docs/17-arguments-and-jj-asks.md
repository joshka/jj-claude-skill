# What the outcomes should be: discoverability, the narrow jj ask, and the debate

> The position half, separated from the findings (docs/16). Reads the results as a
> *discoverability* signal, states the one bounded change to jj they argue for, and
> engages the maintainer counterarguments at full strength — conceding what's right and
> defending only what the data supports. Findings and numbers: docs/15, docs/16.

## TL;DR

- An agent throwing hundreds of plausible-but-uninformed attempts at jj is a cheap,
  repeatable **discoverability probe**: it surfaces where jj's visible command surface
  diverges from what a competent actor expects. The LLM is a proxy for a normal human
  state — stale jj knowledge from memory, an old post, another VCS, or a training set.
- The **narrow ask of jj** is NOT aliases or reviving removed commands (jj#7389, which
  was reasonably rejected). It is: when jj *already* prints a suggestion for a rejected
  plausible-wrong command, make it accurate instead of misleading — and warn on the
  silent footguns. That's error-message correctness (jj#9700), and it helps humans too.
- The maintainer case against is principled and partly a genuine value judgment about
  surface-purity. It lands cleanly against aliases — but not against the narrow claim.

## The reframe: an agent is a discoverability probe, not a user to coddle

The useful way to read this is not "here's where jj fails agents." It's: **throwing
hundreds of plausible-but-uninformed attempts at jj surfaces the places where its
visible command surface diverges from what a competent actor expects** — gaps in
discoverability that happen to have been found with an agent. The LLM is an
inexpensive, repeatable approximation of a normal human state: plausible command
knowledge from memory, an old blog post, another VCS, or a model's training set, now
out of date for current jj.

This matters because the same failure modes predict the same trouble for **weaker
open-weight models and new human users coming from git** — exactly the population jj
wants to win over. The stratification is the evidence: the less a model knows, the more
its mistakes are git-isms. A git-background newcomer is the human analog of the weak
model.

## The narrow, defensible ask of jj

Two things are NOT being asked, and both are correct to refuse:
- **No reviving removed commands, and no migration aliases.** `jj branch`/
  `jj checkout`/`jj op undo` should keep failing. The request to map git/sapling
  command names onto jj (jj#7389) was reasonably rejected — that surface is unbounded.
  A clean surface beats an accreting one.
- **jj should not redesign itself around any model's training data.** Training corpora
  are out of jj's hands and shouldn't drive its design.

What *is* being asked is one thing, and it's an error-message correctness fix:

> When jj rejects a plausible-wrong command, and the likely intent is obvious, point
> to the correct jj-shaped next step instead of clap's nearest string match.

jj already does this well by hand and the models self-heal from it (`jj init` → "you
want `jj git init`"; `bookmark set` backward → "use `--allow-backwards`"). The failures
cluster where jj falls back to clap's generic suggestion, which is frequently
**missing or actively wrong** — and a wrong hint is worse than none, because it sends
the actor (human or agent) chasing the wrong fix:

| you type | jj's current hint | correct next step |
|---|---|---|
| `jj op undo` | "similar: `abandon`" | `jj undo` / `jj op revert` |
| `jj log --all` | "similar: `--ignore-all-space`" | `-r 'all()'` |
| `jj describe --reset-author` | "similar: `--repository`" | `jj metaedit --author` |
| `jj branch` / `checkout` / `cat` | (no suggestion) | `bookmark` / `edit`/`new` / `file show` |

These are wrong for a human too. Fixing them is plain correctness, not LLM-pandering.
(`jj op undo` is the subject of jj#9700 — it does not revive the command; it only
corrects the recovery text after clap has already rejected it.)

Bang-for-buck order (full breakdown in docs/14):
1. Curated "did you mean" for removed/git-named subcommands (biggest volume, cheapest).
2. Override clap's misleading flag hints (`--reset-author`, `--allow-new`).
3. Recognize `jj log --all`/`--oneline` (single biggest flag error, ~50×).
4. Warn when a revset pattern matches 0 commits (the `description("x")` glob default
   is a *silent* footgun — no hint can catch a silent wrong outcome, only a warning).
5. `jj config set` type-coercion / unknown-key warning.
6. Clearer `jj resolve` message with no TTY.

## The strongest case against (steelmanned)

Phillip Metzger's position on jj#9700 (and the earlier jj#7389) is more principled
than a one-line "won't fix," and the experiment does not refute it. At full strength:

1. **Removal is a design statement; re-surfacing the removed spelling — even in a
   hint — partially walks it back.** A curated "you typed `op undo`; use `jj undo`"
   keeps the dead spelling alive in the tool's discourse, invites "why did you remove
   it?" churn, and concedes the old name still has standing. A tool that doesn't carry
   its own history in its UI converges faster on the current form.
2. **The scope has no natural boundary.** jj#7389's wishlist already spans
   checkout/co/goto, fetch/pull, hide, graft, add, backout — and that's just
   git+sapling. Every VCS someone migrates from is a source of "plausible" inputs.
   Each curated hint is a bespoke judgment call and a permanent maintenance liability
   that must stay correct as the tool keeps changing. clap's generic fuzzy match is at
   least uniform and self-maintaining. A principled "no" is defensible precisely
   because "yes" doesn't stop anywhere obvious.
3. **The deprecation cycle is the designed migration affordance; the post-removal
   error is meant to be terminal.** Deprecated spellings warn before removal; an actor
   on a normal cadence migrates from the warning. Post-removal hints extend the
   migration surface past where the policy intends and soften the incentive to stay
   current — "we build stairs to discourage that."
4. **Optimizing for stale knowledge optimizes for a state that's supposed to age
   out.** jj is pre-1.0 and developer-audience, and the *right* hint changes as the
   tool changes — so curating migration text for a moving target is low-ROI now.
   (Metzger flagged this calculus would shift at 1.0.)
5. **The upstream cause isn't jj's to fix.** The wrong priors come from training data
   and old docs jj doesn't control; if clap's suggestions are the weak link, improving
   clap helps the whole ecosystem. And the operator can always supply a guiding doc.

These are real tradeoffs, not obstinacy. Part of the disagreement is a genuine value
judgment — surface-purity and maintenance-minimalism vs. teaching at the point of
error — where reasonable people land differently; part is about *timing* relative to
1.0.

## Where the line falls after taking that seriously

Granting all of it, one distinction survives — and it's the line jj#9700 actually
sits on, as opposed to jj#7389:

- **jj#7389 (foreign migration aliases) is reasonably rejected.** Mapping git/sapling
  names into jj is unbounded, isn't jj's own history, and is a genuinely accreting
  surface. Saying no keeps the tool clean.
- **jj#9700 (the error text for jj's *own* removed commands) is a different, bounded
  thing**, on three counts:
  - **The removed spelling is already surfaced.** clap already echoes `op undo` back
    and already prints a suggestion — today, the wrong one (`abandon`). "Keep removed
    commands invisible" is not on the table; clap mentions them regardless. The only
    choice is whether that suggestion is accurate or misleading.
  - **The scope is jj's own removal record** — finite and self-derivable, not every
    other VCS's vocabulary. It grows only as jj itself removes things, which it already
    tracks.
  - **Nothing is revived.** The command still fails. "This is the jj way to do that" is
    not the old command coming back.
- **Several current hints are just wrong, independent of any of this.** `op undo` →
  `abandon`, `--reset-author` → `--repository`, `log --all` → `--ignore-all-space` are
  incorrect suggestions a *human* is also misled by. Correcting a wrong hint to a right
  one is plain correctness; it needs no philosophy.
- **The silent footguns aren't about removed commands at all** — a revset matching 0
  commits, a `config set` value silently coerced to a bool. No surface-purity argument
  touches these; they're missing warnings.

So the steelman lands cleanly against jj#7389 and against aliases, and it lands on a
real-but-contestable value judgment about surface-purity. It does **not** reach the
narrow claim: *when clap is already going to print a suggestion for a removed jj
command, that suggestion should be right rather than wrong — and the silent footguns
should warn.* That is the part the data supports and the part worth pursuing now.

## The remaining counterarguments, briefly

- **"14-month-old is niche; deprecation warnings cover the rest."** Warnings only reach
  an actor who passes *through* the versions. A model trained on old data, a user back
  after a year, or a git newcomer who never knew old jj never saw them — the error text
  is the only surface they touch. Pre-1.0 monthly churn makes "stale by N versions"
  common, not rare.
- **"A human would've asked in Discord in 5s."** Only the ~0.5–1% of users who are in
  Discord (a maintainer's own estimate). The rest meet the CLI's error text.
- **"The operator can supply a guiding doc."** Yes — that's the skill, the operator's
  job, not jj's. Separate axis from the error-message question, which is about actors
  who *don't* have such a doc.
- **"This is just your token/round-trip goal."** The round-trip is the same cost a
  confused human pays; tokens make it legible. Better error text cuts it for both.

## Division of labor (what belongs where)

- **The tool (jj):** reject wrong input cleanly; when intent is obvious, teach the
  correct jj-shaped next step; warn on silent footguns. In scope, cheap, helps everyone.
- **The environment (agent/CI config):** non-interactive settings like `JJ_PAGER=cat`,
  identity, etc. Not the tool's host-wide default, not a skill rule.
- **The operator (skill / guiding doc):** model-specific post-training context that
  corrects an actor's stale priors. The user's responsibility, not jj's. Three tiers
  because three models need different amounts.

## Pointers
- Findings (what was measured, results, the skill): `docs/16-findings.md`.
- Prioritized jj fixes: `docs/14-jj-improvements-prioritized.md`.
- The economics, quantified: `docs/15-grounded-writeup.md`.
- The example PR (error text only): jj-vcs/jj#9700. The rejected alias request: jj#7389.
