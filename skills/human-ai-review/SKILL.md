---
name: human-ai-review
description: >-
  Run an independent review pass with a fresh context under the Human + AI flow: inspect the
  actual revision, diff, and blast radius, check the change against the Task Brief and AEL
  contracts, and report evidence-based concerns. Use after L2 and L3 changes, or when the user
  asks for an independent review.
---

# Human + AI Review

## Goal

Produce an independent, evidence-based verdict on a change: does the actual revision satisfy the Task Brief, respect the project contracts, and pass the gates? The reviewer works from the revision and evidence, not from the builder's explanation.

## Boundaries

- The reviewer does not inherit the builder's private reasoning and does not trust the builder's summary.
- A concern is not an instruction to redesign. Apply a fix autonomously only when it is local, inside the agreed task, and preserves the intended behavior, architecture, and data contract. Everything else becomes a human decision.
- Do not expand scope and do not edit unrelated files.
- A review does not replace `scripts/check.sh` or the targeted test.

## Inputs

- `bd show <ticket-id> --json` — the Task Brief, acceptance criteria, `Boundary`, `Evidence`, and risk level.
- The exact revision: `git diff <base>...HEAD` and `git status --short`, or the named commit.
- Verification evidence: `.human-ai/runs/<ticket-id>/ledger.jsonl` and the output of the checks the brief names.
- Project contracts relevant to the change: `ael contract <file>`, `ael check --strict` output, and the AEL diff if `.ael/` changed.

## Steps

1. **Verify the builder's state independently.** Run `scripts/check.sh` in the reviewed revision. If `ael check --strict` is non-zero, the verdict is fail unless the exit is 3 and the only pending item is an explicit human approval reported to the user.
2. **Inspect the change structurally.** Use the graph before raw reads:
   ```bash
   gortex analyze --repo .
   gortex impact <target> --repo .
   ```
   Then read the affected code itself, not only the diff: the changed files, their immediate callers and callees, and the touched contracts. A fresh reviewer without the builder's chat history must see the blast radius (Gortex helps map it) before judging the patch.
3. **Check against the brief.** Compare the delivered behavior with the `Observable`, `Boundary`, `Evidence`, and acceptance criteria. Flag deviations: a missing observable, scope outside `Boundary`, unverified claims, or contract changes without an approved `.ael/` edit.
4. **Check for stubs and placeholders.** Placeholder code in production paths — TODO/FIXME/HACK, "not implemented", empty or trivial return bodies, `unimplemented!()`, `NotImplementedError`, `panic("not implemented")` — is a concern unless the ticket's `allowed_stubs` names the path and symbol with a reason.
5. **Check the contracts and the risk boundary.** For L3 work, verify the risk-specific controls from [High-risk boundaries](../../skills/human-ai/references/high-risk.md).
6. **Write concerns** in the format from [Independent Pass](../../skills/human-ai/references/independent-pass.md):
   ```text
   Location     file:line
   Evidence     what is observed in the revision
   Contract     the agreed behavior or rule it conflicts with
   Trigger      realistic conditions that expose it
   Impact       what breaks or becomes unsafe
   Fix          the smallest change that resolves it
   ```
   For each concern, state what the code does -> what breaks -> how to fix -> what happens if it is not fixed. Severity follows consequence.
7. **Record the verdict.** Append verification, concerns, and dispositions to `.human-ai/runs/<ticket-id>/ledger.jsonl`. Report `pass` or `fail`, the exact commands run with exit codes, unresolved concerns, and what was skipped or not checked. One follow-up pass is allowed after material corrections; after that, stop automatic review and expose the remaining evidence.
