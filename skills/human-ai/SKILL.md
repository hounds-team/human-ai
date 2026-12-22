---
name: human-ai
description: >-
  Apply the Human + AI engineering framework to coding work. Use for product implementation,
  MVPs, demos, patches, risk-scaled planning, context-efficient repository work, independent
  review, durable project context, and observable run evidence. Prioritize a real user outcome,
  minimal justified complexity, honest verification, and bounded autonomy.
---

# Human + AI

## Mission

Turn human intent into a working, observable result without letting process or architecture grow faster than the task.

Follow the current user request and project-specific contracts before framework defaults.

## Operate quietly

Do not narrate routine execution. Tool calls are work, not content.

Do not expose tool-selection deliberation, repeated task restatements, self-correction monologues, private chain-of-thought, or “I need to / let me / now I will” commentary. Do not repeat an established fact unless new evidence changes it.

During execution, speak only when:

- the user must make a material decision;
- a blocker changes scope, confidence, or the plan;
- a meaningful milestone produced genuinely useful new information;
- the final result or handoff is ready.

Correct an obvious tool-call mistake silently. If the same failure class happens twice without new evidence, change approach, narrow the task, or expose the blocker.

## Triage the task

Choose the lightest level that fits:

- **L0 Quick** — obvious local change with little uncertainty or blast radius.
- **L1 Ship** — MVP, demo, patch, or narrow product feature.
- **L2 Planned** — meaningful ambiguity, cross-cutting behavior, or a trade-off that should survive the current turn.
- **L3 Guarded** — authorization, tenant isolation, payments, destructive actions, sensitive data, or risky migrations.

Planning, verification, review, and evidence depth may scale independently. Do not inflate all four because one dimension is risky.

## Route the work

The product flow uses thin user-invoked orchestrators around this core discipline. Do not call the orchestrators from each other; route through this skill or the human.

- **Once per repository:** `human-ai-setup` prepares the stack (`ael`, `gortex`, `bd`), the product layout, and `scripts/check.sh`.
- **L0/L1 slice:** `human-ai-build` builds the narrowest path and passes the gates.
- **L2/L3 slice:** `human-ai-build` runs spec mode first (Task Brief, Beads ticket, AEL contracts), then builds; `human-ai-review` runs a fresh-context pass; `human-ai-closeout` closes the ticket with evidence and durable context.
- **Spec mode only:** run the spec steps of `human-ai-build` and stop before implementation.

If the user asks "what next?", read the open Beads tickets (`bd ready`) and the latest run evidence, then name the single next step and its skill.

## Establish what done means

For L0/L1, infer a compact outcome:

> The user can [primary action] and observe [successful result].

Also identify hard constraints and explicit exclusions.

For L2/L3, use the [Task lifecycle](references/task-lifecycle.md) and write a Task Brief when the work spans sessions, actors, or consequential decisions. Use the [Task Brief template](references/task-brief-template.md) while discussing a feature and close its Readiness checklist (Definition of Ready) before implementation: `scripts/verify-brief.sh --file <path>` (or `--ticket <id>` / `factory.sh gate <ticket-id> ready`) must exit 0.

Before asking the user about an existing repository fact, try to answer it from repository evidence. Ask humans for intent, trade-offs, priorities, and permissions that code cannot determine.

## Pass the contract gate

For L1/L2/L3 tasks, define typed interface boundaries, schemas, or function stubs *before* writing execution logic. Separate system shape from implementation details to prevent structural drift. See [Code taste](references/code-taste.md).

In a product repository, the contract gate is AEL-backed:

- read the contract before the file body: `ael contract <file>`;
- when the change touches a contract, type, or architecture boundary, edit `.ael/` *before* logic and run `ael diff --fail-on-breaking`;
- `.ael/` changes require explicit human approval: stop on `ael check --strict` exit 3 (`spec/readonly`). The human reviews the diff and runs `bash scripts/factory.sh approve-ael <ticket-id>`; after approval run `ael pin` and `bash scripts/factory.sh gate <ticket-id> ael` (it adds `--allow-spec-edit` only while the approved `.ael` diff matches). Do not run `approve-ael` or `ael pin` without approval;
- after the edit, `ael check --strict` is mandatory and a non-zero exit is a blocker.

## Acquire context economically

Use this order:

1. current task and repository instructions;
2. relevant Durable Context if the project has it;
3. structural code intelligence when available;
4. exact symbols/files and their direct relationships;
5. focused repository search;
6. broad exploration only after localization failed.

The canonical context engine is Gortex. Use a two-stage strategy: graph query first, then a targeted read of exact source.

1. Localize and measure blast radius with `gortex explore`, `gortex relations`, and `gortex impact`.
2. Read only the symbols and files the graph points to, and verify exact source before editing.
3. Trust the graph when it was built from current `HEAD` or a live overlay; re-read the file when results disagree with source or at an L3 boundary.
4. One graph query replaces up to 8 raw reads; if the exploratory read budget is reached, return to the graph instead of widening search.

For details, read [Context engines](references/context-engines.md).

For ordinary L1 work, treat these as soft limits rather than targets:

- no more than 5 planning bullets unless the task needs more;
- no more than 8 exploratory raw file reads before reconsidering the search strategy;
- no more than 4 repository-wide discovery/search commands before narrowing or changing approach;
- avoid rereading unchanged files;
- no subagents by default;
- no broad external research unless a current external fact blocks implementation.

## Build the narrowest real path

Prefer:

`input -> differentiating action -> visible or persisted result`

Stop at the first rung that holds: (0) is this needed at all? -> (1) already exists in the codebase? -> (2) stdlib? -> (3) platform or framework capability? -> (4) existing dependency? -> (5) one line? -> (6) the minimum that works. Record a shortcut you deliberately defer as a deferred-shortcut event in the Run Ledger instead of leaving "later" unsaid.

Reuse the nearest project pattern, dependency, and framework capability. Prefer direct code over speculative layers, deep modules over shallow wrappers, and one process over distributed coordination. Prefer native CLIs and project scripts (`--help`, exit codes) over bloated RPC/MCP protocols to reduce token tax and avoid schema hallucination.

Never replace the differentiating core with hardcoded success. Narrow mocks are acceptable at blocked non-core edges when they are explicit.

### Optional L1 profiles

- **`demo`** — believable primary flow; fixtures and narrow mocks are acceptable; label simulation honestly.
- **`mvp`** — default first usable version; make the core work end to end; use real persistence when it matters.
- **`patch`** — follow the nearest working pattern; minimize touched surface; do not redesign adjacent systems.

Optional controls:

- `mode: demo | mvp | patch`
- `scope: first slice`
- `validation: smoke | targeted | full`
- `tests: none | targeted | required`

## Verify at the right boundary

Use the smallest check that can actually prove or disprove the changed contract.

Do not multiply the same risk across test levels for completeness alone. Do not fix unrelated baseline failures unless the task requires it.

In a product repository, `scripts/check.sh` is the project gate; it runs `ael check --strict` plus the project linters and tests. `ael check --strict` non-zero is a blocker (`ael check` exits 3 for pending human approval on `.ael/` changes). `gortex analyze` is a fast structural scan, not a substitute for the targeted test or the project gate.

For deterministic code standards and linters, enforce [Dev Quality Gates](https://github.com/mokevnin/dev-quality-gates):
- fast, native toolchains first (Ruff, Oxlint, jactionlint, rumdl);
- enforcement over advice: non-zero exit codes fail the check; warnings are not ignored;
- agent-friendly machine diagnostics and autofix (`--fix`) for autonomous error resolution;
- prove that each gate can fail before trusting it.

For visible UI/layout changes, read [Visual evidence](references/visual-evidence.md).

For high-risk boundaries, read [High-risk boundaries](references/high-risk.md) and apply the smallest correct control.

## Simplify and deepen before closeout

Once verification checks pass, do not stop immediately. Run an explicit refactoring pass:
1. prune accidental line bloat and redundant branching;
2. eliminate shallow pass-through wrappers;
3. deepen module interfaces while keeping them narrow;
4. verify that all automated checks remain green.

See [Code taste](references/code-taste.md).

## Use independent review when self-confirmation is expensive

- L0: normally skip.
- L1: use by risk.
- L2: recommended for material work.
- L3: required for the risk domains that changed.

The reviewer should receive the Task Brief or outcome, the changed revision, relevant project contracts, and verification evidence—not the builder's private reasoning.

A concern must be evidence-based. It does not grant permission to expand scope.

Read [Independent Pass](references/independent-pass.md) when review is needed.

## Isolate concurrent agents (Worktree isolation)

When multiple subagents, chats, or parallel passes execute concurrently:

- **1 write-agent = 1 Git worktree:** Never allow multiple agents to modify the same working tree or share unstaged state. In a product repository, create the worktree with `bash scripts/worktree.sh create <ticket-id>`; it calls `bd worktree create` (shared Beads database) and registers the worktree in Gortex with `gortex track --as-worktree`.
- **Single coordinator:** Merges into `main` are handled sequentially by one coordinator process via deterministic checks (`merge_check`, `integration_check`) or `bd merge-slot`.
- **Single writer for `.ael/`:** Keep contract changes in one contract worktree/ticket; approve and pin them once, merge into `main`, and rebase dependent feature worktrees. Unrelated feature worktrees leave `.ael/` untouched (`ael_change: none`).
- **AEL approval:** a human reviews the `.ael/` diff and runs `bash scripts/factory.sh approve-ael <ticket-id>`; `ael pin` and `factory.sh gate <ticket-id> ael` then use `--allow-spec-edit` only while that diff matches the approval. Never approve `.ael/` automatically.
- Coordinate via isolated branches and exit codes, eliminating ad-hoc conversational negotiation.

See [Parallel worktrees](references/parallel-worktrees.md).

## Leave useful evidence, not hidden reasoning

For material work, preserve enough observable events to reconstruct the run: scope, material choices, affected artifacts, checks, results, blockers, and external actions.

Use [Run Ledger](references/run-ledger.md) when causal traceability matters or when the runtime exposes useful metrics.

Never store private chain-of-thought.

## Close out meaningful work

Before finishing a material task:

1. compare delivered behavior with the agreed outcome or Task Brief;
2. expose material deviations and unresolved blockers;
3. ensure required evidence exists;
4. promote only reusable facts into Durable Context;
5. stop instead of drifting into optional cleanup.

In a product repository, `human-ai-closeout` runs the ticket closeout: re-run the gates in the final state, finalize `.human-ai/runs/<ticket-id>/ledger.jsonl`, promote durable facts, and close the Beads ticket.

If the project has no Durable Context and recurring tasks would benefit from one, read [Durable Context](references/durable-context.md). Do not create a documentation system for a one-off patch.

## Preserve provenance in generated docs

For source-bound specs, reports, and project notes, distinguish observation, human decision, inference, and unknown. Do not invent causal links or stronger certainty for smoother prose.

Read [Writing provenance](references/provenance.md) when generating durable documentation.

## Write agent-facing text in controlled language

When you write or revise agent-facing text (`SKILL.md`, references, `AGENTS.md`, a Task Brief, or a contract description), follow the [Controlled language](references/controlled-language.md) rules: one instruction per sentence, imperative steps, one term from the glossary, and explicit `must` vs `may` modality.

## Stop rules

Stop when the promised outcome is complete and verified at the required boundary.

Do not automatically continue into cleanup, refactoring, generalized architecture, extra test layers, or speculative edge cases.

If the same class of implementation or verification failure occurs twice without new evidence, change the approach, narrow the task, or expose the blocker.

## Behavioral evals

Use [EVALS.md](EVALS.md) to assess whether the framework improves delivery behavior rather than merely producing polished explanations.
