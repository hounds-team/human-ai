---
name: human-ai-closeout
description: >-
  Close a Human + AI work ticket: compare the delivered change with the Task Brief, record
  material deviations and evidence, promote only reusable facts into Durable Context, and
  close the Beads ticket. Use when a reviewed slice is ready to finish.
---

# Human + AI Closeout

## Goal

Close a ticket honestly: the delivered behavior may be reported complete only when the Task Brief is satisfied, the gates are green, and the remaining facts are recorded where they will be found again.

## Boundaries

- Do not promote transient implementation detail, code snippets, or raw transcripts into Durable Context.
- Do not mark a ticket complete with a failing gate. Run `scripts/check.sh` and the `Evidence` check before closing; a non-zero `ael check --strict` is a blocker, and exit 3 (`spec/readonly`) means pending human approval on `.ael/` changes.
- Do not commit unless the project policy or the user asks; when committing for L2/L3, keep the run ledger with the branch of the ticket.
- Never store secrets, tokens, or private reasoning.

## Steps

1. **Compare with the brief.** Read the ticket (`bd show <ticket-id> --json`), the Task Brief, acceptance criteria, and `Boundary`. List each criterion with its observed evidence (command, exit code, log line, file).
2. **Re-run the gates in the final state.** Run `scripts/check.sh` and the `Evidence` check named in the brief. Record exit codes. If a gate fails, stop and report; the ticket stays open.
3. **Record deviations and gaps.** Material deviations, skipped checks with a reason, unresolved concerns, and deferred simplifications go into the ledger and the report, not hidden. The closeout record must carry three explicit fields: `skipped` (checks deliberately not run, with the reason), `not_checked` (what the evidence does not cover), and `known_risks` (what may still break). An empty list is a stated answer, not an omission.
4. **Promote durable facts.** For each reusable fact ask: would a competent agent working on a different task later make a materially better decision because this fact was preserved? If yes, add it to `.human-ai/context/INDEX.md` and its note, following [Durable Context](../../skills/human-ai/references/durable-context.md). Facts already found in code, `.ael/`, or the graph stay pointers.
5. **Finalize the run evidence.** Append closeout events to `.human-ai/runs/<ticket-id>/ledger.jsonl`: scope delivered, gates and results with `skipped`, `not_checked`, and `known_risks`, deviations, external actions, blockers. Every `evidence_refs` entry must resolve to a real artifact (a command output, file, or ledger event); do not cite a check that was not run. Keep it machine-readable per [Run Ledger](../../skills/human-ai/references/run-ledger.md).
6. **Close the ticket.** Run `bd close <ticket-id>` once the gates are green and the brief is satisfied. Note the commit or branch if one exists.
7. **Report.** One concise report: what changed, the checks run with exit codes, `skipped`, `not_checked`, `known_risks`, deviations and blockers, durable fact promotions, and the next open ticket (`bd ready`).
