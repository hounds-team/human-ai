# Task lifecycle

Use this reference for L2/L3 work or any task whose important decisions must survive the current turn.

## 1. Establish the Task Brief

Keep it short enough to read before implementation.

```text
Outcome       What should become possible?
Observable    What evidence will show success?
Boundary      What is not part of this task?
Constraints   Which project/safety rules matter?
Open choices  Which decisions still belong to the human?
Evidence      Which checks will close the task?
```

Do not ask the human to describe repository facts that can be inspected reliably.

Use [task-brief-template.md](task-brief-template.md) while discussing a feature, before creating the ticket. Close its Readiness checklist (Definition of Ready) before handing the brief to implementation: every item is `[x]` (or `[x] N/A - <reason>`), every field is filled, and `Open choices` is `none` or explicitly resolved with the human. Check the markdown brief with:

```bash
bash scripts/verify-brief.sh --file path/to/brief.md
```

In a product repository, the Task Brief lives in the Beads ticket (`bd create`, `bd update`):

```bash
bd create "<skill>: <outcome>" \
  --description "<Task Brief>" \
  --metadata '{"human_ai":{"level":"L2","mode":"mvp","boundary":"src/, docs/","constraints":"none","observable":"bash scripts/check.sh","evidence":"scripts/check.sh","ael_change":"none","open_choices":"none"}}' \
  --acceptance "bash scripts/check.sh exits 0"
```

Record `level`, `mode`, `boundary`, `constraints`, `observable`, `evidence`, `ael_change`, `open_choices`, and `allowed_stubs` in `metadata.human_ai` (and `budget_exception` when scope exceeds the level budget); label the ticket `human-ai:level:L2` and `human-ai:mode:mvp`. The ticket id (for example `kusok-42`) names the run directory `.human-ai/runs/<ticket-id>/`.

`bd create --metadata` and `bd update --metadata` take one JSON object. `bd update --metadata` merges top-level metadata keys but replaces the `human_ai` object, so include every Task Brief field when updating it. `--set-metadata key=value` writes a top-level metadata key, not a `human_ai` field.

Before implementation starts, run the readiness gate and fix every reported problem:

```bash
bash scripts/verify-brief.sh --ticket <ticket-id>
bash scripts/factory.sh gate <ticket-id> ready
```

A non-zero exit lists the missing fields and open checklist items with the fix; do not start implementation while it fails.

## 2. Resolve only blocking uncertainty

Start only after the readiness gate exits 0. Research the current code and contracts first. Then ask about choices that materially affect behavior, data, architecture, irreversible effects, or scope.

Do not turn optional edge cases into mandatory requirements without a decision.

## 3. Pass the Contract Gate

For L1/L2/L3 work, write typed interfaces, schemas, or function signatures first. Ensure the boundary is deep and minimal before filling in implementation. See [Code taste](code-taste.md).

In a product repository, the contract gate is AEL-backed:

1. read the contract before the file body: `ael contract <file>`;
2. measure blast radius: `gortex impact <symbol>`;
3. when the change touches a contract, type, or architecture boundary, edit `.ael/` *before* logic and run `ael diff --fail-on-breaking`;
4. `.ael/` changes require explicit human approval — stop on `ael check --strict` exit 3 (`spec/readonly`). The human reviews `ael diff` and runs `bash scripts/factory.sh approve-ael <ticket-id>` in that worktree; this records the approved `.ael` diff hash. After approval, run `ael pin`, then `bash scripts/factory.sh gate <ticket-id> ael` (it uses `ael check --strict --allow-spec-edit` only while the current `.ael` diff matches the approval). Do not run `approve-ael` or `ael pin` without approval; any further `.ael` edit requires a new approval;
5. after the edit, `ael check --strict` is mandatory and a non-zero exit is a blocker.

## 4. Execute against the brief

Build the narrowest implementation that satisfies the outcome, contracts, and constraints. Prefer native project CLIs and scripts over bloated RPC/MCP protocols.

Localize through Gortex first (`gortex explore`, `gortex relations`, `gortex impact`), then read only the pointed-to source. One graph query replaces up to 8 raw reads; trust the graph when it was built from current `HEAD` or a live overlay, and re-read source at an L3 boundary or when results disagree.

Create the run ledger at `.human-ai/runs/<ticket-id>/ledger.jsonl` and record each material step with its evidence path under `.human-ai/runs/<ticket-id>/evidence/`. The bundled `factory.sh` template maintains the ledger: inspect the ticket with `factory.sh state <ticket-id>`, and enforce scope gates with `factory.sh gate <ticket-id> boundary`, `factory.sh gate <ticket-id> budget`, and `factory.sh gate <ticket-id> check` (`.human-ai/factory.yaml` holds the L0–L3 budgets).

If execution runs concurrently across multiple subagents or chats, assign 1 dedicated Git worktree per write-agent with `bash scripts/worktree.sh create <ticket-id>` (shared Beads database, Gortex tracked per worktree). Never let parallel agents share uncommitted working trees. Keep `.ael/` single-writer and use `scripts/factory.sh approve-ael <ticket-id>` for approved contract changes; see [Parallel worktrees](parallel-worktrees.md).

If new evidence invalidates the brief, stop at the decision boundary. Local corrections that preserve the agreed behavior are allowed; new behavior is not implied by discovery.

## 5. Pass Quality Gates

In a product repository, `scripts/check.sh` is the project gate: it runs `ael check --strict`, the stub detector, and the project linters and tests. A non-zero exit is a blocker (`ael check` exits 3 while `.ael/` changes await human approval). `gortex analyze` is a fast structural scan, not a substitute for the targeted test or the project gate.

The stub detector fails when the diff adds placeholders (`TODO`, `throw new Error("not implemented")`, empty or trivial bodies) inside the ticket Boundary. Remove them or declare `metadata.human_ai.allowed_stubs` with an explicit reason. `factory.sh gate <ticket-id> observable` runs the brief's Observable commands through `verify-ticket.sh` and writes `.human-ai/runs/<ticket-id>/evidence/observable.json`; a failing or stale evidence record blocks closeout.

Before passing to functional verification, run the project's configured deterministic quality gates ([Dev Quality Gates](https://github.com/mokevnin/dev-quality-gates)):
- run fast native toolchains (Ruff, Oxlint, jactionlint, rumdl);
- enforce non-zero exit codes for all violations without ignoring warnings;
- leverage machine diagnostics and `--fix` for autonomous self-correction.

## 6. Verify

Run the evidence named in the brief or the smallest reliable substitute if the planned check is unavailable.

Record why a substitute is adequate.

## 7. Simplify and Deepen

Before passing to review or closeout, conduct a code-taste pass: remove shallow wrappers, prune redundant branches, and ensure modules remain deep. Verify tests remain green.

## 8. Independent Pass when warranted

Use a fresh review context for L2 material work and L3 affected risk domains. In a product repository, that is the `human-ai-review` skill: it re-runs `scripts/check.sh`, checks the revision against the Task Brief and boundary, and reports evidence-based concerns with a `pass` or `fail` verdict.

The reviewer should evaluate the actual revision and evidence, not trust the builder's summary.

## 9. Closeout

Before handoff:

- compare the result with the brief;
- list unresolved material deviations;
- promote reusable facts to Durable Context only when they will matter again;
- leave transient implementation detail in code/history rather than permanent documentation.

In a product repository, `human-ai-closeout` runs the ticket closeout: re-run the gates in the final state (`scripts/check.sh`, `verify-ticket.sh`, and `factory.sh gate <ticket-id> …` plus `factory.sh gate <ticket-id> review` for L2/L3), finalize `.human-ai/runs/<ticket-id>/ledger.jsonl`, promote durable facts, and close the Beads ticket through `factory.sh close <ticket-id>` (which requires `ready_for_closeout` from `factory.sh state <ticket-id>`).
