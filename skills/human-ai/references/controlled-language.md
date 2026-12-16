# Controlled language and glossary

Use this reference when you write or revise agent-facing text: `SKILL.md`, references, repository `AGENTS.md`, a Task Brief, or a contract description.

The rules adapt the idea of Simplified Technical English (ASD-STE100) into a short applied set. They do not replace the standard or reproduce its dictionary. The goal is unambiguous instructions for an agent, not literary prose.

## Rules

1. **One instruction per sentence.** Do not join two actions with "and" or "then". Split them into two sentences or two list items.
2. **Short sentences.** Aim for 20 words or fewer. A long sentence usually hides two instructions or a condition that belongs in its own sentence.
3. **Imperative for steps.** Write "Run `scripts/check.sh`", not "You should run `scripts/check.sh`" or "It is recommended to run".
4. **Active voice.** Name the actor and the action. Write "The reviewer reads the changed revision", not "The changed revision is read".
5. **No heavy noun stacks.** Unpack strings such as "contract-gate verification evidence collection". Write "the evidence from the contract gate".
6. **One term, one concept.** Use a term from the glossary below. Do not introduce a synonym, a paraphrase, or a translated variant in canonical text.
7. **Explicit modality.** Choose the word that matches the rule's strength:
   - **Must** — a requirement. A violation is a defect or a blocker.
   - **May** / **Optional** — allowed, not required.
   - Avoid "should", "can", "consider", and "try to" in normative text. They blur whether a rule blocks.
8. **Condition, then action.** Put the condition first: "If `ael check --strict` exits 3, stop and ask the human." Do not hide the condition inside a noun phrase.
9. **Do not redefine a glossary term in every file.** State the rule or step, then link to the canonical definition when the reader needs it.
10. **No duplicated rule.** Put a rule in one canonical place and reference it. A copy drifts.

## Glossary

These terms have one meaning across the framework, its skills, and its documents.

| Term | Meaning | Do not use |
|---|---|---|
| **Task Brief** | The minimum shared statement of a run: Outcome, Observable, Boundary, Constraints, Open choices, Evidence. | task description, spec doc |
| **Task level** | The risk-scaled depth of work: L0 Quick, L1 Ship, L2 Planned, L3 Guarded. | task size, complexity level |
| **Task lifecycle** | The nine-step sequence from establishing the Task Brief to closeout (`task-lifecycle.md`). | workflow, process steps |
| **Contract gate** | The step that reads and edits typed interfaces, schemas, or `.ael/` contracts before execution logic. | interface check, contract review |
| **Spec mode** | The `human-ai-build` mode that produces the Task Brief, Beads ticket, and AEL contracts and stops before implementation. | planning phase, design stage |
| **Ticket** | The Beads issue (`bd`) that carries the Task Brief and the ticket state. | task record, issue card |
| **Boundary** | The paths and non-goals a task may NOT touch, stated in the Task Brief. | scope limits, file allowlist |
| **Observable** | The command plus expected exit code or output that proves the outcome. | acceptance test, demo check |
| **Evidence** | The recorded result of a check: a command, exit code, output path, or event id. | proof, verification note |
| **Quality gate** | A deterministic check whose non-zero exit blocks progress: `ael check --strict`, `scripts/check.sh`, `verify-ticket.sh`. | test run, linter pass |
| **Durable Context** | The project's reusable, source-bound knowledge that outlives a turn. | project docs, memory |
| **Independent Pass** | A fresh-context review of the actual revision and evidence. | code review, peer review |
| **Run Ledger** | The append-only `.human-ai/runs/<ticket-id>/ledger.jsonl` record of a run. | run log, activity log |
| **Closeout** | The final step that compares the result with the brief, finalizes the ledger, promotes durable facts, and closes the ticket. | wrap-up, finish |
| **Provenance** | The distinction between observation, human decision, inference, and unknown. | source, origin |
| **Deferred shortcut** | A simplification deliberately postponed and recorded as a `deferred_shortcut` Run Ledger event. | future work, TODO |
| **Context engine** | The canonical code-intelligence source, Gortex (`context-engines.md`). | index, search tool |
| **Stub** | An unfinished placeholder in changed code that the stub detector reports as a failure. | mock, placeholder |

## Modality in practice

- Write "The agent **must** run `ael check --strict` after the edit." A non-zero exit blocks.
- Write "The reviewer **may** open the blast radius with `gortex impact`." That is optional help, not a gate.
- Do not write "The agent **should** run the check." State whether it blocks or is optional.

## Scope

The canonical framework text is English. Translations follow the same terms and the same modality. The Russian README may translate a term, but it must not create a new requirement or a competing term.
