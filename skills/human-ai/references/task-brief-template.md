# Task Brief

> Copy this template to `.human-ai/templates/task-brief.md` or to the brief's own file while discussing a feature, before creating the Beads ticket and before implementation. Replace every `<...>` placeholder. Remove this note when the brief is ready.

- **Outcome**: <one observable change the user will be able to see>
- **Level**: <L0|L1|L2|L3>
- **Mode**: <demo|mvp|patch>
- **Observable**: <executable command that proves success, e.g. bash scripts/check.sh>
- **Boundary**: <what is explicitly not part of this task; L0 may use none with a reason>
- **Constraints**: <project or safety rules that matter; none if there are none>
- **Acceptance**: <checkable acceptance criteria, separated by semicolons>
- **Evidence**: <checks or artifacts that will close the task, separated by semicolons>
- **AEL change**: <none, or the affected contract and risk R0-R4>
- **Open choices**: <none when every decision is resolved, otherwise list what still needs the human>

## Readiness checklist

- [ ] Outcome is one observable change; there is no hidden scope.
- [ ] Observable is an executable command (or a checkable command list), not a sentence.
- [ ] Boundary names what is out of scope (L0: `none` with a reason is enough).
- [ ] Constraints and safety rules are recorded.
- [ ] Open choices are resolved with the human or marked `none`.
- [ ] Acceptance and Evidence are concrete and resolvable.
- [ ] AEL change is declared (`none` or the affected contract and R0-R4).
- [ ] Level and Mode are set; scope over the level budget has a `budget_exception`.
- [ ] Dependencies and preconditions are named or marked `none`.

The brief is ready for work only when every checklist item is `[x]` (mark a truly
non-applicable item `[x] N/A - <reason>`) and the fields are filled. Check it
before creating the ticket and again after the Beads ticket exists:

```bash
bash scripts/verify-brief.sh --file path/to/brief.md
bash scripts/verify-brief.sh --ticket <ticket-id>
bash scripts/factory.sh gate <ticket-id> ready
```

Each command exits 0 only when the brief is ready for implementation. A non-zero
exit lists the missing fields and unanswered checklist items with the fix to apply.
