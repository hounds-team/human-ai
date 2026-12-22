---
name: human-ai-setup
description: >-
  Set up a product repository for the Human + AI delivery flow once per repository.
  Use when starting a new product or adopting an existing codebase: verify the required
  AEL, Gortex, and Beads binaries, initialize the tool stack for the selected agent
  runtime, create the product layout and durable context index, and install the project
  check script. Stops on missing binaries, unsupported runtimes, or unwired agent config
  instead of falling back silently.
---

# Human + AI Setup

## Goal

Make a repository ready for the Human + AI product flow: the canonical stack (`ael`, `gortex`, `bd`) is installed, initialized in the repository, wired into the agent runtime, and verified, and the product layout exists.

Run setup once per repository. Setup does not build features and does not replace `human-ai`, `human-ai-build`, `human-ai-review`, or `human-ai-closeout`.

## Boundaries

- The tool stack is mandatory: AEL for architecture and contracts, Gortex for the code graph, Beads (`bd`) for work tickets. Do not offer an "optional" path and do not silently fall back to plain `grep`/`glob` if a tool or runtime is unsupported.
- Do not copy AEL specification files into this framework; call the AEL CLI.
- Do not create `.human-ai/tickets/*.md`; tickets live in Beads.
- Ask the user once for the repository type: **greenfield** (new product) or **brownfield** (existing codebase). Ask which agent runtime is used if it cannot be determined from the active environment or the repository. When running inside MultiTool (`GIGATOOL_*`/`MULTITOOL_*` environment variables or `~/.config/gigatool/opencode.json`), use the `multitool` runtime even if the repository has markers for another runtime.
- Do not auto-accept AEL changes. `ael pin` requires explicit human approval.
- If a required binary is missing, a runtime is outside the official runtime list, or the agent config was not written, stop and report the exact command or blocker. Do not continue with a degraded setup.

## Preflight: required binaries

Check versions before writing anything. Minimums: `ael` 0.3.0, `gortex` 0.64.14, `bd` 1.4.0.

```bash
command -v ael gortex bd
ael --version
bd --version
gortex doctor --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["environment"]["cli_version"])'
```

`gortex --version` is not supported; read `environment.cli_version` from `gortex doctor --json` (it may exit non-zero while still printing JSON). The repository `scripts/bootstrap.sh` runs the binary check through `scripts/preflight.sh`.

If a binary is missing or older than the minimum, print the install commands from [docs/INSTALL.md](../../docs/INSTALL.md) and stop. Do not upgrade tools automatically.

## Supported agent runtimes

The official matrix covers exactly six runtimes. Map the detected runtime to its Gortex adapter name and Beads recipe:

| Runtime | Gortex adapter (`--agents`) | Beads recipe | Notes |
|---|---|---|---|
| Claude Code | `claude-code` | `claude` | native hooks |
| Codex CLI | `codex` | `codex` | native hooks; trust via `/hooks` |
| OpenCode | `opencode` | `opencode` | MCP + JS plugin bridge |
| Gemini CLI | `gemini` | `gemini` | MCP + rules/skills; no enforcement hooks |
| Pi | `pi` | no recipe | package `pi-gortex`; Beads via `bd onboard` snippet |
| MultiTool | `opencode` | `opencode` | OpenCode-compatible config `~/.config/gigatool/opencode.json`; plugin in `~/.config/gigatool/plugin/`; skills in `~/.agents/skills` and `~/.claude/skills` |

Per-runtime config files, what gets written, and how verification checks it are in [gortex-agent-setup.md](../human-ai/references/gortex-agent-setup.md).

If the runtime is outside this list, stop with the list of supported runtimes.

## Product layout

After setup, the repository has:

```text
project/
  AGENTS.md                  # pointer: skills, bd/ael/gortex commands, rules
  .human-ai/
    context/INDEX.md         # durable context: only facts not found in code or graph
    runs/                    # run ledger (JSONL) and evidence, committed by project policy
    factory.yaml             # L0-L3 budget limits and ticket flow settings
    templates/task-brief.md  # Task Brief template and Readiness checklist (Definition of Ready)
  .beads/                    # Beads tickets, dependencies, claims (Dolt, local)
  .ael/                      # intent, architecture, impl.Bind, check rules, ael.pins
  scripts/
    check.sh                 # ael check --strict + stub detector + project linters and tests
    stub-detector.sh         # fails on placeholder work in the diff
    verify-brief.sh          # checks the Task Brief readiness gate before work
    verify-ticket.sh         # runs the ticket's Observable commands and writes evidence
    factory.sh               # ticket state, readiness/boundary/budget/check gates, ledger events
    beads_meta               # reads ticket metadata through `bd show --json` (extensionless for AEL)
    worktree.sh              # creates isolated ticket worktrees (bd worktree + Gortex --as-worktree)
    gate-self-test.sh        # proves the gates fire in a throwaway repository
```

Each tool owns its directory: `ael` owns `.ael/`, `bd` owns `.beads/`, Gortex owns its graph and agent config. `.human-ai/context/INDEX.md` routes residual durable facts only; it does not duplicate `.ael/` signatures or the graph. For parallel feature work, keep `.ael/`, `.human-ai/`, and `scripts/` committed; `scripts/worktree.sh create <ticket-id>` creates one isolated worktree per ticket (shared Beads database, per-worktree Gortex instance). See [parallel-worktrees.md](../human-ai/references/parallel-worktrees.md).

## Branch A: new product (greenfield)

1. Run the binary preflight above.
2. Configure the agent runtime with Gortex. Run `gortex install --hook-mode deny` once per machine if it has not been run, then in the repository:
   ```bash
   gortex init --analyze --hook-mode deny --agents=<adapter> --yes
   ```
   Gortex init does not write the routing block for OpenCode (also used for MultiTool), Gemini CLI, or Pi: add the `## Gortex routing` block from [gortex-agent-setup.md](../human-ai/references/gortex-agent-setup.md) to the runtime instruction file (`AGENTS.md`, `CLAUDE.md`, or `GEMINI.md`). For MultiTool, use `--agents=opencode` and ensure `~/.config/gigatool/opencode.json` contains `mcp.gortex` and a registered Gortex plugin; verify with `--runtime multitool`. Verify with:
   ```bash
   bash ../human-ai/scripts/verify-agent-config.sh --runtime <adapter> --root .
   ```
   and the runtime-specific checks in [gortex-agent-setup.md](../human-ai/references/gortex-agent-setup.md). If the script exits non-zero, apply the printed `fix:` command or routing patch and rerun it; do not continue while it reports problems.
3. Initialize Beads:
   ```bash
   bd init --skip-agents --non-interactive
   bd setup <recipe>
   bd setup <recipe> --check
   ```
   For Pi, append the `bd onboard` snippet to `AGENTS.md` instead of a recipe. Confirm the Beads marker section in `AGENTS.md` does not conflict with the Gortex block; if a tool would overwrite the other's section, merge manually preserving both.
4. Initialize AEL:
   ```bash
   ael setup --non-interactive --skills auto
   ```
   This creates the `.ael/` scaffold (`kcl.mod` with auto-ignores) and installs the four AEL skills (`ael-understand`, `ael-init`, `ael-edit`, `ael-code`). Use `ael init` only when authoring spec files by hand.
5. Create durable context: run `../human-ai/scripts/init-context.sh <project>` (or `skills/human-ai/scripts/init-context.sh` from this repository's clone). It creates `.human-ai/context/INDEX.md` and `.human-ai/runs/`.
6. Add the product pointer to `AGENTS.md` using [agents-pointer.md](references/agents-pointer.md), then install the project check and gate scripts:
   ```bash
   mkdir -p scripts .human-ai/templates
   cp ../human-ai/scripts/project-check.sh scripts/check.sh        # from this repository's clone
   cp ../human-ai/scripts/stub-detector.sh ../human-ai/scripts/verify-brief.sh \
      ../human-ai/scripts/verify-ticket.sh ../human-ai/scripts/factory.sh \
      ../human-ai/scripts/beads_meta ../human-ai/scripts/worktree.sh \
      ../human-ai/scripts/gate-self-test.sh scripts/
   cp ../human-ai/scripts/factory.yaml .human-ai/factory.yaml
   cp ../human-ai/references/task-brief-template.md .human-ai/templates/task-brief.md
   chmod +x scripts/check.sh scripts/*.sh scripts/beads_meta
   bash scripts/gate-self-test.sh
   ```
   Replace section `[3/4]` in `scripts/check.sh` with the project's real lint, typecheck, and test commands (keep `ael check --strict` and the stub detector as mandatory steps). `gate-self-test.sh` must print `gate self-test passed` before setup is complete.

## Branch B: existing product (brownfield)

1. Run the binary preflight above.
2. Prepare AEL from the current codebase:
   ```bash
   ael scan
   ael init
   ```
   Write the ownership-only draft in `.ael/` (intent, architecture, and ownership bindings only; do not invent contracts that the code does not have), then:
   ```bash
   ael vet
   ael check --strict
   ```
   If an unmigrated `.ael/ael.lock` exists (AEL 0.2.0 name), rename it to `.ael/ael.pins` before checking; AEL 0.3.0 rejects an unmigrated lock.
3. **Human approval gate.** `ael check --strict` exits 3 (`spec/readonly`) while `.ael/` differs from the base revision and the change is not accepted. Show the user the AEL diff (`ael diff`) and the draft summary, and ask for explicit approval. Do not run `ael pin` until the user approves. After approval:
   ```bash
   ael pin
   ael check --strict
   ```
   A zero exit confirms the accepted specification.
4. Configure the agent runtime with Gortex: `gortex install --hook-mode deny` if needed, then `gortex init --analyze --hook-mode deny --agents=<adapter> --yes`. For OpenCode (also used for MultiTool), Gemini CLI, and Pi add the `## Gortex routing` block from [gortex-agent-setup.md](../human-ai/references/gortex-agent-setup.md) to the runtime instruction file. For MultiTool, use `--agents=opencode` and ensure `~/.config/gigatool/opencode.json` contains `mcp.gortex` and a registered Gortex plugin; verify with `--runtime multitool`. Verify with `bash ../human-ai/scripts/verify-agent-config.sh --runtime <adapter> --root .` and the runtime-specific checks in [gortex-agent-setup.md](../human-ai/references/gortex-agent-setup.md); resolve every reported problem before continuing.
5. Initialize Beads: `bd init --skip-agents --non-interactive`, `bd setup <recipe>`, `bd setup <recipe> --check` (Pi: `bd onboard` snippet in `AGENTS.md`). Confirm the Gortex and Beads sections of `AGENTS.md` do not conflict.
6. Create durable context with `../human-ai/scripts/init-context.sh <project>`, add [agents-pointer.md](references/agents-pointer.md) to `AGENTS.md`, and install the project check and gate scripts:
   ```bash
   mkdir -p scripts .human-ai/templates
   cp ../human-ai/scripts/project-check.sh scripts/check.sh
   cp ../human-ai/scripts/stub-detector.sh ../human-ai/scripts/verify-brief.sh \
      ../human-ai/scripts/verify-ticket.sh ../human-ai/scripts/factory.sh \
      ../human-ai/scripts/beads_meta ../human-ai/scripts/worktree.sh \
      ../human-ai/scripts/gate-self-test.sh scripts/
   cp ../human-ai/scripts/factory.yaml .human-ai/factory.yaml
   cp ../human-ai/references/task-brief-template.md .human-ai/templates/task-brief.md
   chmod +x scripts/check.sh scripts/*.sh scripts/beads_meta
   bash scripts/gate-self-test.sh
   ```
   Adapt section `[3/4]` of `scripts/check.sh` to the project linters and tests, and run it. The first run of the project check script is expected to pass after `ael pin`.

## Verification checklist

Setup is complete only when every item passes or, for the brownfield approval gate, is explicitly pending human approval:

- `ael check --strict` exits 0. On brownfield before approval, the only acceptable state is exit 3 (`spec/readonly`) with the pending approval reported to the user.
- `gortex doctor --json` reports the repository tracked with hooks configured/running, or the runtime's documented limitation from [gortex-agent-setup.md](../human-ai/references/gortex-agent-setup.md) is stated explicitly.
- `bash ../human-ai/scripts/verify-agent-config.sh --runtime <adapter> --root .` exits 0 with `agent config verified: <adapter>`. For Codex, a trust blocker is reported as pending `/hooks` trust; the runtime is complete only after the user trusts the hooks or accepts advisory posture. For MultiTool, use `--runtime multitool`; the script auto-detects MultiTool from `GIGATOOL_*`/`MULTITOOL_*` environment variables before project markers.
- `bd setup <recipe> --check` passes (Pi: `bd onboard` snippet present in `AGENTS.md` and `bd` commands usable).
- `scripts/check.sh` exists, is executable, contains `ael check --strict` and the stub detector, and exits 0.
- `scripts/stub-detector.sh`, `scripts/verify-brief.sh`, `scripts/verify-ticket.sh`, `scripts/factory.sh`, `scripts/beads_meta`, `scripts/worktree.sh`, `scripts/gate-self-test.sh` exist in the project, `.human-ai/factory.yaml` and `.human-ai/templates/task-brief.md` exist, and `bash scripts/gate-self-test.sh` prints `gate self-test passed`.
- `.human-ai/context/INDEX.md` and `.human-ai/runs/` exist.
- `AGENTS.md` contains the Human + AI pointer, the Gortex routing block, and the Beads section without conflicts.
- `git status` shows only the expected new files and edits; no user files were deleted or overwritten.

## Report

List the artifacts created, the commands executed with their exit codes, the selected runtime, and any unresolved blocker or pending approval. Do not claim success for a check that was not run.
