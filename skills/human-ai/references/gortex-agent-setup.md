# Gortex agent setup matrix

Official runtime matrix for `human-ai-setup`. Six runtimes are supported: Claude Code, Codex CLI, OpenCode, Gemini CLI, Pi, and MultiTool. Any other runtime stops setup with this list.

`gortex install --hook-mode deny` runs once per machine and writes user-level MCP wiring, skills, commands, and hooks. `gortex init --analyze --hook-mode deny --agents=<adapter> --yes` runs per repository and writes project-level config: `.gortex.yaml`, the runtime MCP entry, and the hooks or rules supported by the adapter.

Gortex does not create a routing rule for every adapter: for OpenCode (also used for MultiTool), Gemini CLI, and Pi the observed init writes only the runtime config file (`.gitignore`-level settings), with no `AGENTS.md`/`GEMINI.md` routing block. Setup must add the routing block itself, and `verify-agent-config.sh` fails with the exact patch when the block is missing.

Routing block (use it verbatim or keep every marker word):

```markdown
## Gortex routing

Use Gortex graph tools before reading files: start with `gortex explore`, `gortex relations`, `gortex impact`, or `gortex analyze`. Fall back to grep/read only when the graph has no answer.
```

## Claude Code (`claude-code`)

- Adapter: `--agents=claude-code`; routing file: `CLAUDE.md`.
- Config written by Gortex: project `.claude/settings.json` (`permissions.allow` with `mcp__gortex__*`) and `.claude/settings.local.json` (`hooks`: `PreToolUse`/`PostToolUse`/`SessionStart`/`Stop`/`SubagentStart`/`SubagentStop`/`UserPromptSubmit` running `gortex hook`); the Gortex MCP server is usually registered in `~/.claude.json` (`mcpServers.gortex`) or project `.mcp.json`. `CLAUDE.md` gets the generated communities/overview block.
- Enforcement: native `PreToolUse` deny hooks redirect `Grep`/`Glob`/`Read` of indexed source to Gortex; `PostToolUse`, `Stop`, and `SessionStart` hooks enrich output.
- Verification: `gortex doctor --json` reports hooks configured and running (a finding such as "claude-code has no Gortex lifecycle hooks configured" with remedy `gortex install` means machine-level holes exist); `CLAUDE.md` (or `AGENTS.md`) contains the routing rule.
- Fix: `gortex init --analyze --hook-mode deny --agents=claude-code --yes`, then `gortex install --hook-mode deny` if doctor still reports missing hooks.

## Codex CLI (`codex`)

- Adapter: `--agents=codex`; routing file: `AGENTS.md`.
- Config written by Gortex: user `~/.codex/config.toml` (`[mcp_servers.gortex]` plus `[hooks.hooks...]` entries); hooks may also live in `~/.codex/hooks.json`. If both files declare hooks, `gortex init --dry-run` warns about the conflict: consolidate them, do not leave two copies.
- Enforcement: native hooks, but Codex requires the user to trust them via `/hooks`; posture is controlled by `GORTEX_CODEX_HOOK_MODE=deny` (default is advisory).
- Verification: `gortex doctor --json` may report hooks pending trust (a finding containing `trust` and `hook`). Treat that blocker as "trust required": print the `/hooks` instruction (open Codex, run `/hooks`, review the gortex entries, and trust them), not as working enforcement. Setup is complete only after the user trusts the hooks or explicitly accepts advisory posture.

## OpenCode (`opencode`)

- Adapter: `--agents=opencode`; routing file: `AGENTS.md`.
- Config written by Gortex: project `opencode.json` (`$schema` and `mcp.gortex` with `command: ["gortex", "mcp"]`). The plugin bridge is user-level: `~/.config/opencode/plugin/gortex.js` installed by `gortex install --hook-mode deny`; a project `.opencode/plugin*/` is not created by init.
- Enforcement: OpenCode has no hook system; the plugin bridge is fail-open and routes tool calls through Gortex.
- Verification: `gortex doctor --json`; `opencode.json` (or `~/.config/opencode/opencode.json(c)`) has the Gortex `mcp` entry; plugin file exists or is listed in `plugin`/`plugins`. A missing plugin is a warning (fail-open), a missing MCP entry or routing block is a problem.

## Gemini CLI (`gemini`)

- Adapter: `--agents=gemini`; routing file: `GEMINI.md`.
- Config written by Gortex: project `.gemini/settings.json` (`mcpServers.gortex` and `hooks.AfterTool`/`hooks.SessionStart` running `gortex hook --agent gemini`). `GEMINI.md` is not created by init; user `~/.gemini/GEMINI.md` may already exist.
- Enforcement: MCP plus rules/skills; Gortex init writes `AfterTool`/`SessionStart` hooks but no `PreToolUse` deny hook, so rules-only is acceptable only after verification confirms MCP and the routing block are written.
- Verification: `gortex doctor --json`; routing file contains the routing rule; `.gemini/settings.json` has the Gortex MCP server.

## Pi (`pi`)

- Adapter: `--agents=pi`; routing file: `AGENTS.md`.
- Config written by Gortex: project `.pi/settings.json` with `packages: ["npm:pi-gortex"]`; Pi has no MCP, so the package registers tools and reading discipline. `AGENTS.md` is not created by init.
- Enforcement: package level; rules-only is acceptable only with the package installed and the routing block present.
- Verification: `gortex doctor --json` reports the runtime configured; `.pi/settings.json` contains `pi-gortex`; `AGENTS.md` contains the routing rule.

## MultiTool (`multitool`)

- Adapter: `opencode`; runtime id: `multitool`; routing file: `AGENTS.md`. MultiTool is an OpenCode-compatible desktop runtime; Gortex has no separate MultiTool adapter.
- Config: MultiTool reads the OpenCode-format user config `~/.config/gigatool/opencode.json` (JSON or JSONC) and plugins from `~/.config/gigatool/plugin/`. Skills resolve from `~/.agents/skills` and `~/.claude/skills`.
- Required wiring: `mcp.gortex` in `~/.config/gigatool/opencode.json` (or in a project `opencode.json` if the build loads project config) and a Gortex plugin registered in the config's `plugin` list or present in `~/.config/gigatool/plugin/` (for example `gortex-redirect.js`). `gortex init --analyze --hook-mode deny --agents=opencode --yes` and `bd setup opencode` cover project-level wiring; keep the user-level MultiTool config pointing at Gortex MCP and the plugin.
- Enforcement: MCP plus JS plugin bridge; fail-open, no native hooks.
- Verification: `bash scripts/verify-agent-config.sh --runtime multitool --root .`; when no runtime is passed, the script detects MultiTool from `GIGATOOL_*`/`MULTITOOL_*` environment variables before project markers. It checks `mcp.gortex`, the plugin, and the routing rule. A missing plugin is a warning (fail-open); a missing MCP entry or routing block is a problem.
- Fix: add `mcp.gortex` to `~/.config/gigatool/opencode.json` (OpenCode format: `"mcp": {"gortex": {"type": "local", "command": ["gortex", "mcp"], "enabled": true}}`), register a Gortex plugin in `plugin`, and add the routing block to `AGENTS.md`.

## Verification script

`skills/human-ai/scripts/verify-agent-config.sh` is the single check for all six runtimes:

```bash
bash scripts/verify-agent-config.sh --runtime <claude-code|codex|opencode|gemini|pi|multitool> --root <project>
```

- `--runtime` defaults to `HUMAN_AI_RUNTIME`. When both are empty, the script auto-detects MultiTool from `GIGATOOL_*`/`MULTITOOL_*` environment variables, then from project markers (`.claude/` or `CLAUDE.md`; `.codex/`; `opencode.json` or `.opencode/`; `.gemini/` or `GEMINI.md`; `.pi/`), and falls back to `gortex doctor --json` `configured` agents.
- It reads the `gortex` binary version from `gortex doctor --json` (`environment.cli_version` or `daemon_version`): `gortex --version` is not supported by Gortex 0.64.14. A version older than `0.64.14` is an error, as is a missing binary.
- Per runtime it checks the MCP/package entry, the enforcement hooks or plugin, and the routing rule in the runtime instruction file (including the user-level instruction file when present).
- Exit codes: `0` verified; `1` config incomplete (problems listed with `fix:` commands and the routing patch); `2` usage error, unsupported runtime, unknown or non-existent root; `3` `gortex` missing, too old, or version unreadable.
- Output lists `runtime:`, `root:`, `gortex:`, `doctor:`, any `warning:` lines, any `problem:` lines with `fix:`, and ends with `agent config verified: <runtime>` or `agent config incomplete for <runtime>: N problem(s)`.

## Policy

- Claude Code and Codex CLI must reach hook-level enforcement (Codex after `/hooks` trust).
- Gemini, OpenCode, Pi, and MultiTool may use rules-only or plugin-level enforcement only when verification confirms MCP/plugin/rules/skills were actually written.
- If nothing was written, setup blocks and prints the exact fix command. There is no silent fallback to grep.

## Linked worktrees

A linked Git worktree is a separate checkout. Register it as an independent Gortex instance:

```bash
gortex track <worktree-path> --as-worktree --name <repo>-<ticket> --wait
```

The bundled `scripts/worktree.sh create <ticket-id>` runs this registration together with `bd worktree create`. Do not rely on the main checkout's graph while working in a linked worktree; remove the tracking entry when the worktree is removed.
