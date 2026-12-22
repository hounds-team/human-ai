# Parallel worktrees

Use this reference when two or more tasks run concurrently in the same product repository.

## One ticket, one worktree

- Keep one chat or write-agent on one Beads ticket in one dedicated Git worktree. Never run two write-agents in the same working tree.
- Reserve the primary checkout for the human or one coordinator. The coordinator owns merges into `main`.
- From the main checkout, create the worktree with the bundled helper:
  ```bash
  bash scripts/worktree.sh create <ticket-id>
  ```
  The helper:
  1. runs `bd worktree create <path> --branch <branch>`, so the worktree shares the single Beads database via Git common directory discovery;
  2. requires committed `.ael/`, `.human-ai/factory.yaml`, and `scripts/check.sh` in the main checkout; untracked setup files are not copied into worktrees;
  3. registers the linked worktree with Gortex as an independent graph instance:
     `gortex track <path> --as-worktree --name <repo>-<ticket> --wait`.
- The default path is a sibling directory `<repo>-<ticket>` and the default branch is `<ticket>`. Use `--path` or `--branch` to override them; `--no-gortex` skips Gortex registration.
- Remove a finished worktree with `bash scripts/worktree.sh remove <ticket-id> --merged-into main` after its branch is merged; the helper untracks the Gortex instance and calls `bd worktree remove --merged-into main`. For a clean disposable worktree that will not be merged, use `remove <ticket-id> --force`.

## Shared state rules

- **Git:** each worktree has its own branch and working tree. Merge branches into `main` one at a time through the coordinator or `bd merge-slot` (`bd merge-slot create`, `acquire`, `release`). Rebase feature branches on the merged `main` before the next slice.
- **AEL:** `.ael/` is checked out per worktree and AEL resolves `--root` to the worktree's own `.ael`; `ael serve` is per-worktree. Keep `.ael/` single-writer: put contract changes in one contract ticket/branch, approve and pin them once, merge them into `main`, and rebase dependent feature worktrees. Unrelated feature worktrees should record `ael_change=none` and leave `.ael/` untouched.
- **AEL approval:** `ael pin` is not a lock; it records accepted signature, label, and verifier hashes in `.ael/ael.pins`. A `.ael/` edit still exits 3 (`spec/readonly`) until a human accepts it. A human reviews the `.ael` diff and runs:
  ```bash
  bash scripts/factory.sh approve-ael <ticket-id>
  ```
  This records the approval hash in `.human-ai/runs/<ticket-id>/ael-approval.json`. Then run `ael pin` and `bash scripts/factory.sh gate <ticket-id> ael`: the gate uses `ael check --strict --allow-spec-edit` only while the current `.ael` diff (excluding `ael/ael.pins`) still matches the approval. Any further `.ael/` change invalidates the approval and requires a new human approval. Agents must not run `approve-ael` without explicit human approval and must not set a blanket `AEL_ALLOW_SPEC_EDIT=1`.
- **Beads/Dolt:** linked worktrees share the main `.beads` database. Use `bd update <ticket-id> --claim` and `bd` CLI operations instead of editing database files. The default embedded Dolt engine can serialize writes through Beads locks; if concurrent agents produce lock contention, move the project to a Dolt server (`bd init --server` or `--proxied-server`) before adding more workers.
- **Gortex:** a linked worktree is not an independent graph until it is tracked with `--as-worktree`; otherwise queries can resolve to the main checkout's graph. Check `gortex repos` and remove tracking with `scripts/worktree.sh remove`.

## Pilot checks

Before running two feature agents, verify once in a fresh worktree:

```bash
bash scripts/worktree.sh create <ticket-id>
cd <worktree>
bd where
ael check --strict
gortex repos
```

Two worktrees should report the same Beads database, each worktree's `ael check --strict` should use its own `.ael/`, and Gortex should list both checkout instances.

## When to use containers or VMs

Containers or small VMs give complete isolation of tool versions, databases, and system state. Use them when repositories need different toolchains, untrusted code runs, or separate databases; for concurrent features of one product, worktrees with shared Beads and per-worktree Gortex tracking are the lighter default.
