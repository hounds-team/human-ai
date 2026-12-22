---
name: human-ai-build
description: >-
  Build a product slice under the Human + AI flow: turn the request into a Beads ticket,
  run spec mode (Task Brief plus AEL contracts) for L2/L3 work, localize with Gortex,
  edit contracts before logic, implement the narrowest path, and pass the project check.
  Use when the user asks to build a slice, implement a ticket, or write a spec for a
  feature before coding.
---

# Human + AI Build

## Goal

Turn a user request or a Beads ticket into a verified change: the narrowest implementation that satisfies the agreed Task Brief and passes `scripts/check.sh` (`ael check --strict` plus project linters and tests).

This skill is the entry point for slice work and for spec mode. It applies the core [human-ai](../../skills/human-ai/SKILL.md) discipline and hands off to `human-ai-review` and `human-ai-closeout` when the change is ready.

## Boundaries

- Tickets live in Beads (`.beads/`), never in markdown files.
- The project stack is canonical: `gortex` for localization and blast radius, `ael` for contracts and architecture checks, `bd` for tickets, `scripts/check.sh` for the quality gate.
- Ask the human only for intent, trade-offs, priorities, and permissions that code cannot determine. Inspect repository facts with the stack instead of asking.
- Do not touch `.ael/` without the contract gate: edit the contract before logic, run `ael diff`, and stop for human approval before `ael pin`.
- Do not weaken or skip a failing gate. A non-zero `ael check --strict` is a blocker; exit 3 (`spec/readonly`) means pending human approval on `.ael/` changes.

## Steps

1. **Load or create the ticket.** If the user names a Beads ticket, read it with `bd show <id> --json`. Otherwise create one:
   ```bash
   bd create --title "<title>" --description "<Task Brief>" \
     --metadata '{"human_ai":{"level":"L2","mode":"mvp","boundary":"src/","constraints":"none","observable":"bash scripts/check.sh","evidence":"scripts/check.sh","ael_change":"none","open_choices":"none"}}' \
     --acceptance "bash scripts/check.sh exits 0" --json
   ```
   Store the Task Brief fields in ticket metadata under `human_ai` (`level`, `mode`, `boundary`, `constraints`, `observable`, `evidence`, `ael_change`, `open_choices`, `allowed_stubs`, `budget_exception`) and the acceptance criteria with `--acceptance`. `bd update --metadata` replaces the `human_ai` object, so include every field; `--set-metadata key=value` writes a top-level metadata key. Set labels such as `human-ai:level:L2` and `human-ai:mode:mvp`. Claim the ticket with `bd update <id> --claim` before editing. For parallel work, create the isolated worktree with `bash scripts/worktree.sh create <ticket-id>` and work only there; see [Parallel worktrees](../../skills/human-ai/references/parallel-worktrees.md).
2. **Classify the risk (L0–L3).** Use [Triage the task](../../skills/human-ai/SKILL.md) from the core skill. L0 and L1 use the compact fields of [task-brief-template.md](../../skills/human-ai/references/task-brief-template.md) and go to step 5 after the readiness gate; L2 and L3 run steps 3–4 first.
3. **Spec mode (L2/L3) and readiness gate.** Fill the [task-brief-template.md](../../skills/human-ai/references/task-brief-template.md) while discussing the feature: Outcome, Observable, Boundary, Constraints, Open choices, Acceptance, Evidence, AEL change (R0–R4), Level, and Mode. The `Observable` must be executable or checkable, not a sentence. Close the Readiness checklist (Definition of Ready) and pass the gate before any code:
   ```bash
   bash scripts/verify-brief.sh --file <brief.md>        # before the ticket exists
   bash scripts/verify-brief.sh --ticket <ticket-id>     # after Beads creation
   bash scripts/factory.sh gate <ticket-id> ready
   ```
   A non-zero exit lists the missing fields and open checklist items with the fix; do not start implementation or the contract gate while it fails.
4. **Contract gate.** If the change touches a contract, type, or architecture boundary, localize with one Gortex query, then read the contract before the file body and update `.ael/` first:
   ```bash
   gortex impact <target> --repo .
   ael contract <file>
   ael diff --fail-on-breaking
   ```
   Stop for human approval before `ael pin`: the human reviews the diff and runs `bash scripts/factory.sh approve-ael <ticket-id>` in this worktree. Then run `ael pin` and `bash scripts/factory.sh gate <ticket-id> ael` (the gate adds `--allow-spec-edit` while the approved `.ael` diff matches). Any further `.ael` edit requires a new approval. Implementation logic never precedes the contract edit.
5. **Localize.** Prefer graph queries over raw reads: `gortex explore`, `gortex relations`, `gortex impact`, `gortex analyze`. Trust the graph when it was built from current HEAD or a live overlay; re-read the file at an L3 boundary or when results disagree with source.
6. **Implement the narrowest real path.** Walk the ladder and stop at the first rung that holds: is this needed at all? -> already in the codebase? -> stdlib? -> platform or framework capability? -> existing dependency? -> one line? -> the minimum that works. Follow [Build the narrowest real path](../../skills/human-ai/SKILL.md) and [Code taste](../../skills/human-ai/references/code-taste.md). Reuse the nearest project pattern and keep the change inside `Boundary`. If you deliberately defer a simplification or a known shortcut, append a `deferred_shortcut` event to the Run Ledger (see step 9) and name it in the handoff, never "later" silently.
7. **Pass the gates.** Run `scripts/check.sh` (it runs `ael check --strict` plus project linters and tests) and the check named in `Evidence`. `gortex analyze` is a structural scan, not a substitute for the targeted test.
8. **Simplify and deepen.** Before handing off to review or closeout, run the code-taste pass and re-run the gates.
9. **Record run evidence.** Append events to `.human-ai/runs/<ticket-id>/ledger.jsonl` per [Run Ledger](../../skills/human-ai/references/run-ledger.md): localization that changed the approach, material decisions, edits, gate results, blockers, and `deferred_shortcut` events. Every `evidence_refs` entry must resolve to a real artifact. Never store private reasoning or secrets.
10. **Hand off.** L2 and L3 changes go to `human-ai-review` with a fresh context; after a passing review, `human-ai-closeout` closes the ticket.

## Stop rules

Stop when the promised outcome is complete and the gates are green, or when the same failure class repeats twice without new evidence. Do not drift into optional cleanup, extra test layers, or a redesign of adjacent systems.
