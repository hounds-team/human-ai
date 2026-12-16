# Inspirations and boundaries

Human + AI is an original synthesis built from internal workflow experiments and public ideas from the broader coding-agent ecosystem.

This file makes the boundary explicit: we cite projects that influenced our thinking, but Human + AI does not reuse their prose, file layouts, role names, workflow taxonomies, or agent definitions unless a future contribution is explicitly marked as third-party material with its license.

As of v0.7, this repository does not vendor source code from the projects below.

## Gortex

- https://gortex.dev/
- https://gortex.dev/docs

What influenced us:

- structural localization before broad repository reading;
- code-relationship and impact analysis as context-compression tools;
- restoring compact orientation after context loss;
- post-change structural diagnostics.

Human + AI adopts these ideas as the canonical **context-engine capabilities**. Gortex is the framework's context engine, wired by `human-ai-setup`.

## AEL (ael.sh)

- https://ael.sh/

What influenced us:

- a machine-readable specification and contract layer (`.ael/`) before implementation;
- deterministic contract checks (`ael check`, `ael diff`) as a build gate rather than a report;
- typed, narrow contracts that make architectural boundaries explicit;
- pinned specification state (`.ael/ael.pins`) so contract drift is detected mechanically.

Human + AI adopts AEL as its canonical contract layer and wires it into the contract gate, review, and closeout flow.

## mattpocock/skills

- https://github.com/mattpocock/skills

What influenced us:

- splitting one monolithic skill into small, task-shaped skills with explicit routing between them;
- setup as a one-time project initializer that writes durable project conventions instead of repeating them in every task;
- designing skills so they work against an existing product as well as a greenfield build;
- using project-local configuration and docs as the source of truth for skill behavior.

Human + AI adopts the multi-skill flow (`human-ai-setup`, `human-ai-build`, `human-ai-review`, `human-ai-closeout`) with routing inside the core `human-ai` skill. We do not copy their skill names, prompt text, or repository layout.

## OpenSpec

- https://github.com/Fission-AI/OpenSpec

What influenced us:

- exploring the problem before proposing a change (map first, spec second);
- a change as a durable unit of work that carries intent and contract together;
- explicit verification of "implementation matches the spec" as a step separate from tests;
- keeping specification artifacts lightweight and local to the repository.

Human + AI adopts the change-as-unit idea through `.ael/change` and AEL's contract checks, verified in `human-ai-review` and closed in `human-ai-closeout`. We do not use their command names, file layout, or document formats.

## BMad Method

- https://docs.bmad-method.org/

What influenced us:

- routing the next step from installed state (which skills and binaries actually exist) instead of a list the agent holds in mind;
- two delivery lanes: a small self-contained change goes straight to build, a large or ambiguous one goes through a specification phase;
- a ticket as the carrier of the decision: it links the task brief, the contract, and the evidence rather than restating them;
- the structure of an eval scenario: input, expected behavior, checks.

Human + AI adopts the two-lane routing in the core `human-ai` skill, Beads tickets as carriers of the task brief, and the eval scenario shape in `EVALS.md`. We do not adopt their named personas, module ecosystem, or document templates.

## Spec Kit

- https://speckit.org/

What influenced us:

- a project constitution: standing principles and canonical quality commands recorded once during setup;
- a clarify gate before the contract and plan when requirements are ambiguous;
- an analyze step that checks consistency between specification, contract, and tasks before code;
- tasks as an actionable, ordered list for slicing work.

Human + AI adopts these as the project setup section in `AGENTS.md`, the `Open choices` field of the task brief, contract/task consistency checks, and slice-based work lists. We do not use their slash-command names or their linear pipeline without risk levels.

## Ponytail

- https://ponytail.dev/

What influenced us:

- a ladder of restraint: stop at the first rung that holds before adding code or abstractions;
- reviews that read the affected code, not just the diff;
- a closeout that states what was skipped, not checked, and what risk remains;
- a ledger of deferred simplifications instead of a silent "later";
- a fresh reviewer with no chat history, findings in the form: what it does, what breaks, how to fix, what happens if unfixed;
- a rule must beat the baseline: a new framework rule needs evidence of benefit.

Human + AI adopts the restraint ladder in the build policy, skipped/not-checked/known-risks lines in closeout, and the fresh-reviewer finding format. We do not adopt their benchmark numbers, "lazy" modes, or cost UI.

## ASD-STE100 (Simplified Technical English)

- https://www.asd-ste100.org/

What influenced us:

- controlled language for text addressed to agents: short sentences, one instruction per sentence, imperative for steps;
- one term for one concept across skills and documents;
- explicit modality: distinguish "must" (mandatory) from "may/optional" (allowed).

Human + AI adopts a short applied rule set for agent-facing instructions and a framework glossary. We do not copy the standard's dictionary or reproduce its text.

## AI-First Development Framework by Pavel Molyanov

- https://github.com/pavel-molyanov/molyanov-ai-dev

What influenced us:

- scaling process to the task instead of forcing one workflow everywhere;
- keeping long-lived project facts separate from transient task artifacts;
- using fresh review contexts for meaningful verification;
- refusing to let review findings silently enlarge user scope;
- treating tests as protection for concrete behavior rather than a coverage ritual.

Human + AI uses a different composition and vocabulary: Durable Context, Task Brief, Independent Pass, Run Ledger, and Closeout. It does not reproduce Molyanov's user-spec lifecycle, Project Knowledge layout, reviewer taxonomy, Claude/Codex source hierarchy, or feature-folder workflow.

The referenced project is MIT-licensed. If Human + AI ever incorporates its source code rather than merely ideas, the required copyright and license notice must be preserved.

## Trace Engineering article

- https://x.com/uncleshampoO/status/2099505399644684655

What influenced us:

- distinguishing individual events from an actor trajectory and a cross-actor trace;
- treating observability of agent work as an engineering input rather than merely debug logging.

Human + AI expresses this through its own Run Ledger event model and causal parent references. It explicitly excludes private chain-of-thought.

## Slopotron

- https://github.com/beaverbeard/slopotron

What influenced us:

- checking source provenance before polishing language;
- avoiding unsupported causal links or stronger conclusions than the source warrants;
- treating editorial cleanup as a separate pass from semantic correctness.

Human + AI generalizes provenance rules to generated engineering documentation. Slopotron remains an optional editorial tool for Russian public-facing prose, not a runtime dependency.

Slopotron is MIT-licensed. If its source is ever copied into this repository, its license notice must travel with that code.

## A Philosophy of Software Design (John Ousterhout)

- Book: *A Philosophy of Software Design* (Yaknyam Press)

What influenced us:

- the Deep Module principle: designing modules that have a small, narrow interface while encapsulating rich, cohesive capability;
- identifying and rejecting shallow pass-through wrappers and interface bloat;
- treating code simplification and architectural deepening as an explicit phase distinct from initial functional implementation.

## Dev Quality Gates by Kirill Mokevnin

- https://github.com/mokevnin/dev-quality-gates

What influenced us:

- **Enforcement over advice:** tools must fail a build (non-zero exit code) when standards are violated; passive reports that nobody reads do not count;
- **Fast native toolchains first:** modern stacks converge on Rust-native tools (Ruff, Oxlint, rumdl, jactionlint) that do linting, formatting, and analysis in single binaries with sub-second feedback loops;
- **Agent-friendly machine diagnostics:** machine-readable structured output (JSON, SARIF) and safe autofix (`--fix`) as first-class primitives for coding agents;
- **Coverage over quantity:** one unified high-coverage tool per job beats a sprawl of narrow legacy checks;
- **Negative proof:** requiring that a gate is proven capable of failing before it is trusted.

Human + AI adopts these principles as the deterministic quality gate layer of its Engineering Harness. We reference Dev Quality Gates as the curated standard for tool selection rather than duplicating or maintaining our own separate tool index.

Dev Quality Gates is MIT-licensed.

## Coloph Works & clx by Max Yankov (golergka)

- https://github.com/golergka/coloph-sync
- https://github.com/golergka/coloph-works
- https://github.com/golergka/clx

What influenced us:

- **Worktree isolation:** 1 write-agent = 1 dedicated Git worktree. Parallel coding agents must not share a dirty working directory or collide in the same tree;
- **Single coordinator integration:** all branches merge back to clean `main` through a single coordinator via deterministic checks (`commit`, `merge`, `integration`), eliminating the $N(N-1)/2$ peer-to-peer coordination explosion;
- **CLI-first tooling over protocol overhead:** coding agents already know Unix CLI, read `--help`, inspect stdout, and pipe into `jq`/`grep`. Native terminal binaries and project scripts beat bloated RPC/MCP protocols in token cost, latency, and determinism.

Human + AI incorporates worktree isolation into its multi-agent concurrency policy and adopts the Unix Interface Principle for tool design.

Coloph Works and clx are GPL-3.0 and MIT-licensed respectively. Their source code is not vendored in this repository.

## Agent Skills

Human + AI uses the public Agent Skills format where supported by coding agents.

Relevant runtime documentation:

- Codex: https://developers.openai.com/codex/
- Claude Code: https://code.claude.com/docs/en/skills
- Pi: https://pi.dev/docs/latest/skills
- Gemini CLI: https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/skills.md
- OpenCode: https://opencode.ai/docs/skills

## Contribution rule

When adding a new external reference:

1. record the source here;
2. describe the idea in our own words;
3. redesign it to fit Human + AI rather than cloning its surrounding workflow;
4. do not copy prose, prompts, agent definitions, or directory structures by convenience;
5. if actual third-party code or text is incorporated, include the required license/attribution beside it.
