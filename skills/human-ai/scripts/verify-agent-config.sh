#!/usr/bin/env bash
set -euo pipefail

exec python3 - "$@" <<'PY'
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

SUPPORTED = ["claude-code", "codex", "opencode", "gemini", "pi", "multitool"]
MIN_VERSION = (0, 64, 14)
ROUTING_FILE = {
    "claude-code": "CLAUDE.md",
    "codex": "AGENTS.md",
    "opencode": "AGENTS.md",
    "gemini": "GEMINI.md",
    "pi": "AGENTS.md",
    "multitool": "AGENTS.md",
}
ROUTING_PATCH = (
    "## Gortex routing\n"
    "\n"
    "Use Gortex graph tools before reading files: start with `gortex explore`, "
    "`gortex relations`, `gortex impact`, or `gortex analyze`. Fall back to "
    "grep/read only when the graph has no answer.\n"
)
ROUTING_MARKERS = (
    "must",
    "mandatory",
    "prefer",
    "instead of",
    "gortex-first",
    "before reading",
    "use gortex",
)
LIFECYCLE_EVENTS = (
    "PostToolUse",
    "SessionStart",
    "Stop",
    "UserPromptSubmit",
    "SubagentStart",
    "SubagentStop",
)

problems = []
warnings = []


def problem(message, fix):
    problems.append((message, fix))


def warn(message, fix=None):
    warnings.append((message, fix))


def load_json(path):
    try:
        return json.loads(Path(path).read_text())
    except Exception:
        return None


def agent_section(doctor, runtime):
    for item in doctor.get("runtime", {}).get("agents", []) or []:
        if item.get("agent") == runtime:
            return item
    return {}


def install_info(agent):
    install = agent.get("install") if isinstance(agent, dict) else None
    return install if isinstance(install, dict) else {}


def doctor_install_mcp(doctor, runtime):
    return bool(install_info(agent_section(doctor, runtime)).get("mcp_server"))


def doctor_agent_configured(doctor, runtime):
    for item in doctor.get("agents", []) or []:
        if item.get("name") == runtime:
            return bool(item.get("configured"))
    return False


def hook_events(path):
    data = load_json(path) or {}
    hooks = data.get("hooks")
    if not isinstance(hooks, dict):
        return {}
    result = {}
    for event, entries in hooks.items():
        commands = []
        if isinstance(entries, list):
            for entry in entries:
                if not isinstance(entry, dict):
                    continue
                for hook in entry.get("hooks") or []:
                    if isinstance(hook, dict) and isinstance(hook.get("command"), str):
                        commands.append(hook["command"])
        if commands:
            result[event] = result.get(event, []) + commands
    return result


def has_gortex_hook(events, names):
    for event in names:
        if any("gortex hook" in cmd for cmd in events.get(event, [])):
            return True
    return False


def routing_ok(path):
    if not path.is_file():
        return False
    for line in path.read_text(errors="replace").splitlines():
        low = line.lower()
        if "gortex" in low and any(marker in low for marker in ROUTING_MARKERS):
            return True
    return False


def check_routing(candidates, runtime):
    if any(routing_ok(path) for path in candidates):
        return
    target = ROUTING_FILE[runtime]
    existing = next((p for p in candidates if p.is_file()), None)
    where = str(existing) if existing else target
    problem(
        "no Gortex routing rule found in " + ", ".join(str(p) for p in candidates),
        "add this block to {}:\n\n{}".format(where, ROUTING_PATCH),
    )


def detect_runtime(root):
    if (
        os.environ.get("__CFBundleIdentifier") == "ai.gigatool.desktop"
        or os.environ.get("GIGATOOL_APP_VERSION")
        or os.environ.get("MULTITOOL_APP_VERSION")
    ):
        return "multitool"
    if (root / ".claude").is_dir() or (root / "CLAUDE.md").is_file():
        return "claude-code"
    if (root / ".codex").is_dir():
        return "codex"
    if (root / "opencode.json").is_file() or (root / "opencode.jsonc").is_file():
        return "opencode"
    if (root / ".gemini" / "settings.json").is_file():
        return "gemini"
    if (root / ".pi" / "settings.json").is_file():
        return "pi"
    return None


def parse_opencode_config(root):
    for name in ("opencode.json", "opencode.jsonc"):
        path = root / name
        if not path.is_file():
            continue
        data = load_json(path)
        if isinstance(data, dict):
            return data
        text = path.read_text(errors="replace")
        return {
            "_raw": text,
            "mcp": {"gortex": True} if re.search(r'"gortex"\s*:', text) and '"mcp"' in text else {},
        }
    return {}


def check_claude_code(root, home, doctor):
    mcp = False
    if (load_json(root / ".mcp.json") or {}).get("mcpServers", {}).get("gortex"):
        mcp = True
    if (load_json(home / ".claude.json") or {}).get("mcpServers", {}).get("gortex"):
        mcp = True
    if doctor_install_mcp(doctor, "claude-code"):
        mcp = True
    if not mcp:
        problem(
            "claude-code has no Gortex MCP server configured",
            "run `gortex init --analyze --hook-mode deny --agents=claude-code --yes` in the project or `gortex install --hook-mode deny`",
        )

    events = {}
    for path in (
        root / ".claude" / "settings.json",
        root / ".claude" / "settings.local.json",
        home / ".claude" / "settings.json",
    ):
        for event, commands in hook_events(path).items():
            events.setdefault(event, []).extend(commands)
    if not has_gortex_hook(events, ("PreToolUse",)):
        problem(
            "claude-code has no Gortex PreToolUse deny hook",
            "run `gortex init --analyze --hook-mode deny --agents=claude-code --yes` in the project or `gortex install --hook-mode deny`",
        )
    elif not has_gortex_hook(events, LIFECYCLE_EVENTS):
        problem(
            "claude-code has no Gortex lifecycle hooks",
            "run `gortex init --analyze --hook-mode deny --agents=claude-code --yes` in the project or `gortex install --hook-mode deny`",
        )

    check_routing(
        [root / "CLAUDE.md", root / "AGENTS.md", home / ".claude" / "CLAUDE.md"],
        "claude-code",
    )


def check_codex(root, home, doctor, raw_doctor):
    config = home / ".codex" / "config.toml"
    hooks_json = home / ".codex" / "hooks.json"
    config_text = config.read_text(errors="replace") if config.is_file() else ""
    hooks_text = hooks_json.read_text(errors="replace") if hooks_json.is_file() else ""

    mcp = bool(re.search(r"(?m)^\s*\[mcp_servers\.gortex(?:\.|\])", config_text))
    if doctor_install_mcp(doctor, "codex"):
        mcp = True
    if not mcp:
        problem(
            "codex has no Gortex MCP server in ~/.codex/config.toml",
            "run `gortex init --analyze --hook-mode deny --agents=codex --yes` in the project or `gortex install --hook-mode deny`",
        )

    in_config = "gortex hook" in config_text
    in_hooks = "gortex hook" in hooks_text
    if in_config and in_hooks:
        warn(
            "~/.codex/hooks.json and ~/.codex/config.toml both declare Gortex hooks; consolidate them into one representation",
            "remove the duplicate hook declaration, then run `gortex install --hook-mode deny`",
        )
    elif not (in_config or in_hooks):
        problem(
            "codex has no Gortex hooks configured",
            "run `gortex init --analyze --hook-mode deny --agents=codex --yes` in the project or `gortex install --hook-mode deny`",
        )

    posture = os.environ.get("GORTEX_CODEX_HOOK_MODE", "").strip().lower()
    if posture != "deny":
        problem(
            "GORTEX_CODEX_HOOK_MODE is not set to deny (current posture is advisory)",
            "export GORTEX_CODEX_HOOK_MODE=deny before starting Codex",
        )

    section = agent_section(doctor, "codex")
    blob = json.dumps(section, ensure_ascii=False).lower()
    if "trust" in blob and "hook" in blob:
        problem(
            "codex hooks need user trust in Codex before they enforce anything",
            "open Codex, run `/hooks`, review the gortex entries, and trust them",
        )

    check_routing([root / "AGENTS.md", home / ".codex" / "AGENTS.md"], "codex")


def config_text_and_data(path):
    if not path.is_file():
        return None, ""
    text = path.read_text(errors="replace")
    try:
        data = json.loads(text)
    except Exception:
        data = None
    if not isinstance(data, dict):
        data = None
    return data, text


def multitool_config_has_mcp(path):
    data, text = config_text_and_data(path)
    if isinstance(data, dict):
        if "gortex" in (data.get("mcp") or {}):
            return True
        if "gortex" in (data.get("mcpServers") or {}):
            return True
    if text:
        return bool(re.search(r'"mcp(?:Servers)?"\s*:\s*\{[^{}]*"gortex"\s*:', text, re.S))
    return False


def multitool_config_has_plugin(path):
    data, _ = config_text_and_data(path)
    if isinstance(data, dict):
        plugins = data.get("plugin") or data.get("plugins")
        if isinstance(plugins, list) and any("gortex" in str(item).lower() for item in plugins):
            return True
    return False


def check_multitool(root, home, doctor):
    mt_home = home / ".config" / "gigatool"
    configs = [
        root / "opencode.json",
        root / "opencode.jsonc",
        mt_home / "opencode.json",
        mt_home / "opencode.jsonc",
    ]
    mcp = any(multitool_config_has_mcp(path) for path in configs)
    if not mcp:
        problem(
            "multitool has no Gortex MCP server in ~/.config/gigatool/opencode.json or project opencode.json",
            "add `mcp.gortex` to ~/.config/gigatool/opencode.json (OpenCode-format config) and rerun this check; see skills/human-ai/references/gortex-agent-setup.md",
        )

    plugin = any(multitool_config_has_plugin(path) for path in configs)
    for directory in (
        mt_home / "plugin",
        mt_home / "plugins",
        root / ".opencode" / "plugin",
        root / ".opencode" / "plugins",
    ):
        if not directory.is_dir():
            continue
        for entry in directory.iterdir():
            if not entry.is_file():
                continue
            if "gortex" in entry.name.lower():
                plugin = True
            elif entry.suffix in (".js", ".ts", ".mjs", ".cjs") and "gortex" in entry.read_text(errors="replace").lower():
                plugin = True
    if not plugin:
        warn(
            "multitool has no Gortex JS plugin bridge (fail-open: tool calls are not routed through Gortex)",
            "register a Gortex plugin in the `plugin` list of ~/.config/gigatool/opencode.json (see skills/human-ai/references/gortex-agent-setup.md)",
        )

    check_routing(
        [root / "AGENTS.md", root / "CLAUDE.md", mt_home / "AGENTS.md"],
        "multitool",
    )


def check_opencode(root, home, doctor):
    config = parse_opencode_config(root)
    user_config = {}
    for name in ("opencode.json", "opencode.jsonc"):
        candidate = home / ".config" / "opencode" / name
        if candidate.is_file():
            loaded = load_json(candidate)
            if isinstance(loaded, dict):
                user_config = loaded
                break

    def has_mcp(data):
        mcp = data.get("mcp") if isinstance(data, dict) else None
        servers = data.get("mcpServers") if isinstance(data, dict) else None
        return bool("gortex" in (mcp or {})) or bool("gortex" in (servers or {}))

    mcp = has_mcp(config) or has_mcp(user_config) or doctor_install_mcp(doctor, "opencode")
    if not mcp:
        problem(
            "opencode has no Gortex MCP server configured",
            "run `gortex init --analyze --hook-mode deny --agents=opencode --yes` in the project or `gortex install --hook-mode deny`",
        )

    plugin = False
    for directory in (root / ".opencode" / "plugin", root / ".opencode" / "plugins"):
        if directory.is_dir():
            for entry in directory.iterdir():
                if not entry.is_file():
                    continue
                if "gortex" in entry.name.lower():
                    plugin = True
                elif entry.suffix in (".js", ".ts", ".mjs", ".cjs") and "gortex" in entry.read_text(errors="replace").lower():
                    plugin = True
    if (home / ".config" / "opencode" / "plugin" / "gortex.js").is_file():
        plugin = True
    for data in (config, user_config):
        plugins = data.get("plugin") or data.get("plugins") if isinstance(data, dict) else None
        if isinstance(plugins, list) and any("gortex" in str(item).lower() for item in plugins):
            plugin = True
    if not plugin:
        warn(
            "opencode has no Gortex JS plugin bridge (fail-open: tool calls are not routed through Gortex)",
            "run `gortex install --hook-mode deny` to install the user-level plugin bridge",
        )

    check_routing([root / "AGENTS.md", root / "CLAUDE.md"], "opencode")


def check_gemini(root, home, doctor):
    settings = load_json(root / ".gemini" / "settings.json") or {}
    mcp = bool((settings.get("mcpServers") or {}).get("gortex"))
    if doctor_install_mcp(doctor, "gemini"):
        mcp = True
    if not mcp:
        problem(
            "gemini has no Gortex MCP server in .gemini/settings.json",
            "run `gortex init --analyze --hook-mode deny --agents=gemini --yes` in the project or `gortex install --hook-mode deny`",
        )

    events = hook_events(root / ".gemini" / "settings.json")
    if not has_gortex_hook(events, ("PreToolUse", "AfterTool", "BeforeTool", "SessionStart")):
        warn(
            "gemini has no Gortex hooks (rules-only mode; acceptable only with MCP and routing rules written)",
            "run `gortex init --analyze --hook-mode deny --agents=gemini --yes` in the project",
        )

    check_routing(
        [root / "GEMINI.md", root / "AGENTS.md", home / ".gemini" / "GEMINI.md"],
        "gemini",
    )


def check_pi(root, home, doctor):
    def has_package(path):
        data = load_json(path) or {}
        packages = data.get("packages") if isinstance(data, dict) else None
        if isinstance(packages, list):
            return any("pi-gortex" in str(item) for item in packages)
        return False

    ok = has_package(root / ".pi" / "settings.json") or has_package(home / ".pi" / "settings.json")
    if doctor_agent_configured(doctor, "pi"):
        ok = True
    if not ok:
        problem(
            "pi has no pi-gortex package registered in .pi/settings.json",
            "run `gortex init --analyze --hook-mode deny --agents=pi --yes` in the project or `gortex install --hook-mode deny`",
        )

    check_routing([root / "AGENTS.md"], "pi")


CHECKS = {
    "claude-code": check_claude_code,
    "codex": check_codex,
    "opencode": check_opencode,
    "gemini": check_gemini,
    "pi": check_pi,
    "multitool": check_multitool,
}


def main():
    parser = argparse.ArgumentParser(description="Verify Gortex agent configuration for the Human + AI stack.")
    parser.add_argument("--runtime", default=os.environ.get("HUMAN_AI_RUNTIME", ""), help="agent runtime adapter name")
    parser.add_argument("--root", default=".", help="project root to verify")
    args = parser.parse_args()

    runtime = args.runtime.strip()
    if runtime and runtime not in SUPPORTED:
        print(
            "unsupported runtime: {}. Supported runtimes: {}".format(runtime, ", ".join(SUPPORTED)),
            file=sys.stderr,
        )
        return 2

    root = Path(args.root).expanduser().resolve()
    if not root.is_dir():
        print("project root does not exist: {}".format(root), file=sys.stderr)
        return 2

    if not runtime:
        runtime = detect_runtime(root)

    gortex = shutil.which("gortex")
    if not gortex:
        print(
            "gortex binary not found on PATH; install the Human + AI tool stack as described in docs/INSTALL.md",
            file=sys.stderr,
        )
        return 3

    proc = subprocess.run([gortex, "doctor", "--json"], cwd=str(root), capture_output=True, text=True)
    try:
        doctor = json.loads(proc.stdout)
    except Exception:
        print("gortex doctor --json did not return valid JSON (exit {})".format(proc.returncode), file=sys.stderr)
        if proc.stderr.strip():
            print(proc.stderr.strip(), file=sys.stderr)
        return 1

    environment = doctor.get("environment") or {}
    version_text = str(environment.get("cli_version") or environment.get("daemon_version") or "")
    match = re.search(r"v?(\d+)\.(\d+)\.(\d+)", version_text)
    if not match:
        print("could not determine gortex version from `gortex doctor --json` (environment.cli_version)", file=sys.stderr)
        return 3
    version = tuple(int(part) for part in match.groups())
    if version < MIN_VERSION:
        print(
            "gortex {} is older than {}; upgrade with `gortex upgrade --run`".format(
                version_text, ".".join(str(p) for p in MIN_VERSION)
            ),
            file=sys.stderr,
        )
        return 3

    if not runtime:
        for candidate in SUPPORTED:
            if doctor_agent_configured(doctor, candidate):
                runtime = candidate
                break
    if not runtime:
        print(
            "could not detect the agent runtime; pass --runtime <{}>".format("|".join(SUPPORTED)),
            file=sys.stderr,
        )
        return 2

    home = Path.home()
    if runtime == "codex":
        check_codex(root, home, doctor, doctor)
    else:
        CHECKS[runtime](root, home, doctor)

    agent = agent_section(doctor, runtime)
    hook_log = doctor.get("runtime", {}).get("hooks") or {}
    status_lines = ["runtime: {}".format(runtime), "root: {}".format(root)]
    status_lines.append("gortex: {} ({})".format(gortex, version_text))
    status_lines.append(
        "doctor: hook_log={} hook_events={}".format(
            "present" if hook_log.get("present") else "absent",
            len(agent.get("hook_events") or []),
        )
    )
    print("\n".join(status_lines))

    for message, fix in warnings:
        print("warning: {}".format(message))
        if fix:
            print("  fix: {}".format(fix))
    for message, fix in problems:
        print("problem: {}".format(message))
        if fix:
            print("  fix: {}".format(fix))

    if problems:
        print("agent config incomplete for {}: {} problem(s)".format(runtime, len(problems)))
        return 1
    print("agent config verified: {}".format(runtime))
    return 0


if __name__ == "__main__":
    sys.exit(main())
PY
