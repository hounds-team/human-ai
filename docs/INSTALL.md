# Installation

Human + AI ships as five Agent Skills: `human-ai` (core), `human-ai-setup`, `human-ai-build`, `human-ai-review`, and `human-ai-closeout`. The bootstrap runs `scripts/preflight.sh` first: it checks the required stack (`ael`, `gortex`, `bd`) and stops with installation commands when a required binary is missing.

## One-line bootstrap

Replace `<agent>` with `codex`, `claude`, `pi`, `gemini`, `opencode`, `multitool`, or `all`.

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent <agent> --scope user
```

For project-local installation:

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent <agent> --scope project
```

Project scope writes into the current repository.

## Codex CLI

User scope:

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent codex --scope user
```

Project scope:

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent codex --scope project
```

Installed paths:

- user: `~/.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`
- project: `.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`

Invoke:

```text
$human-ai
```

## Claude Code

User scope:

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent claude --scope user
```

Project scope:

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent claude --scope project
```

Installed paths:

- user: `~/.claude/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`
- project: `.claude/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`

Invoke:

```text
/human-ai
```

## Pi

Direct package installation:

```bash
pi install git:github.com/hounds-team/human-ai
```

Project-local Pi installation:

```bash
pi install -l git:github.com/hounds-team/human-ai
```

The cross-agent bootstrap installer is also available. Direct installation uses the `pi.skills` list from `package.json`, which includes all five skills.

Installed paths with bootstrap:

- user: `~/.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`
- project: `.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`

Invoke:

```text
/skill:human-ai
```

## Gemini CLI

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent gemini --scope user
```

Project scope uses the same command with `--scope project`.

Installed paths:

- user: `~/.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`
- project: `.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`

Reload/list skills in Gemini CLI after installation if needed.

## OpenCode

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent opencode --scope user
```

Project scope uses the same command with `--scope project`.

Installed paths:

- user: `~/.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`
- project: `.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`

## MultiTool

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent multitool --scope user
```

Project scope uses the same command with `--scope project`.

MultiTool reads the OpenCode-format user config at `~/.config/gigatool/opencode.json` (plugins live in `~/.config/gigatool/plugin/`). The installer writes the five skills to both `~/.agents/skills` and `~/.claude/skills` (or the project equivalents) so the app discovers them. Use the `opencode` Gortex adapter; `verify-agent-config.sh --runtime multitool` checks `mcp.gortex`, a Gortex plugin, and the routing rule.

Installed paths:

- user: `~/.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/` and `~/.claude/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`
- project: `.agents/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/` and `.claude/skills/{human-ai,human-ai-setup,human-ai-build,human-ai-review,human-ai-closeout}/`

Invoke:

```text
/human-ai
```

## All supported agents

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent all --scope user
```

This installs the five shared Agent Skills plus Claude-compatible copies.

## Manual installation

```bash
git clone https://github.com/hounds-team/human-ai.git
cd human-ai
./scripts/install.sh --agent codex --scope user
```

Use `--project-dir /path/to/repo` with project scope when the target is not the current directory.

## Required tool stack

The tool stack is canonical: AEL for architecture and contracts, Gortex for the code graph, and Beads (`bd`) for work tickets. `human-ai-setup` checks the binaries and wires them to your runtime. A runtime without a supported integration stops at setup with the list of supported runtimes.

The bootstrap runs `scripts/preflight.sh` and stops with these install commands if a required binary is missing. Install the tools before setup:

```bash
curl -fsSL https://ael.sh/install.sh | sh
curl -fsSL https://get.gortex.dev | sh
brew install gastownhall/beads/beads
```

## Durable Context

From the repository clone:

```bash
./skills/human-ai/scripts/init-context.sh /path/to/project
```

Or let an installed Human + AI skill run its bundled `scripts/init-context.sh` when recurring project work actually needs Durable Context.

This creates only a minimal `.human-ai/context/INDEX.md` router and `.human-ai/runs/` directory. It does not generate a wiki or scan the project.

## Update

Re-run the bootstrap command. The installer replaces the `human-ai*` skill directories in the selected skill locations.

## Uninstall

From a clone:

```bash
./scripts/uninstall.sh --agent codex --scope user
```

Or remove the installed `human-ai*` skill directories manually.

Human + AI does not remove `.human-ai/` project context automatically because that directory may contain project-authored knowledge or retained run evidence.
