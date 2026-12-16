#!/usr/bin/env bash
# Human + AI readiness gate. Checks that a Task Brief is complete enough to
# start work: the markdown brief must pass the Definition of Ready checklist,
# and a Beads ticket must contain every required Task Brief field.
# Usage: verify-brief.sh --file <path> | --ticket <ticket-id>
# Env: HUMAN_AI_ROOT (repository root), HUMAN_AI_SELF_DIR (script directory).
set -euo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${HUMAN_AI_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
export HUMAN_AI_ROOT="$ROOT" HUMAN_AI_SELF_DIR="$SELF_DIR"

if ! command -v python3 >/dev/null 2>&1; then
  echo "verify-brief: python3 is required" >&2
  exit 2
fi

exec python3 - "$@" <<'PY'
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(os.environ["HUMAN_AI_ROOT"])
SELF_DIR = Path(os.environ["HUMAN_AI_SELF_DIR"])
BEADS_META = SELF_DIR / "beads_meta"
if not BEADS_META.is_file():
    BEADS_META = SELF_DIR / "beads_meta.py"
TEMPLATE = "skills/human-ai/references/task-brief-template.md"

FIELD_KEYS = {
    "outcome",
    "level",
    "mode",
    "observable",
    "boundary",
    "constraints",
    "acceptance",
    "evidence",
    "ael_change",
    "open_choices",
}
LABELS = {
    "outcome": "Outcome",
    "level": "Level",
    "mode": "Mode",
    "observable": "Observable",
    "boundary": "Boundary",
    "constraints": "Constraints",
    "acceptance": "Acceptance",
    "evidence": "Evidence",
    "ael_change": "AEL change",
    "open_choices": "Open choices",
}
LEVELS = ("L0", "L1", "L2", "L3")
MODES = ("demo", "mvp", "patch")
COMMAND_PREFIXES = {
    "bash",
    "sh",
    "zsh",
    "npm",
    "pnpm",
    "yarn",
    "npx",
    "node",
    "python",
    "python3",
    "pytest",
    "make",
    "go",
    "cargo",
    "bundle",
    "rake",
    "ael",
    "bd",
    "gortex",
    "vitest",
    "tsc",
    "oxlint",
    "eslint",
    "ruff",
    "true",
    "false",
    "test",
    "exit",
    "just",
    "mise",
    "dotnet",
    "mvn",
    "gradle",
    "docker",
    "sqlite3",
    "curl",
}
PLACEHOLDERS = {"tbd", "todo", "fixme", "???", "...", "-", "—", "–"}


def raw_text(value):
    if value is None:
        return ""
    if isinstance(value, list):
        return "\n".join(str(v).strip() for v in value if str(v).strip())
    return str(value).strip()


def is_placeholder(text):
    t = str(text).strip()
    if not t:
        return True
    if t.lower() in PLACEHOLDERS:
        return True
    if re.search(r"<[^>]+>", t):
        return True
    return False


def is_none_word(value):
    return re.match(r"^(none|n/a)\b", str(value).strip().lower()) is not None


def open_choices_resolved(value):
    text = raw_text(value)
    if is_placeholder(text):
        return False
    return re.match(r"^(none|n/a|resolved)\b", text.lower()) is not None


def parse_fields(text):
    text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    fields = {}
    for line in text.splitlines():
        m = re.match(
            r"^\s*(?:[-*]\s*)?(?:\*\*)?([A-Za-z][A-Za-z0-9 _-]{0,30}?)(?:\*\*)?\s*:\s*(.*?)\s*$",
            line,
        )
        if not m:
            continue
        key = re.sub(r"[\s-]+", "_", m.group(1).strip().lower())
        if key in FIELD_KEYS and key not in fields:
            fields[key] = m.group(2).strip()
    return fields


def checklist_items(text):
    text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    return [
        (m.group(1).lower() == "x", m.group(2).strip())
        for m in re.finditer(r"^\s*[-*]\s*\[([ xX])\]\s+(.*)$", text, re.M)
    ]


def command_segments(line):
    return [seg.strip() for seg in re.split(r"&&|\|\||;|\|", line) if seg.strip()]


def is_executable_command(value):
    lines = [ln.strip() for ln in str(value).splitlines() if ln.strip()]
    if not lines:
        return False
    for line in lines:
        for segment in command_segments(line):
            tokens = segment.split()
            first = tokens[0].strip("\"'")
            if first in COMMAND_PREFIXES or first.startswith("./"):
                continue
            if first.endswith((".sh", ".py", ".js", ".mjs", ".ts", ".rb", ".go", ".pl")) or "/" in first:
                rest = tokens[1:]
                if all(
                    t.startswith("-") or "/" in t or t.replace(".", "", 1).isdigit()
                    for t in rest
                ):
                    continue
            return False
    return True


def check_required(problems, fields, key, allow_none=False):
    if key not in fields:
        problems.append(
            (
                f"{LABELS[key]}: missing",
                f"add `{LABELS[key]}: ...` to the brief (see {TEMPLATE})",
            )
        )
        return None
    value = fields.get(key, "").strip()
    if is_placeholder(value):
        problems.append(
            (
                f"{LABELS[key]}: empty or still a placeholder",
                f"fill `{LABELS[key]}` in the brief; replace <...> with the real value (see {TEMPLATE})",
            )
        )
        return None
    if not allow_none and is_none_word(value):
        problems.append(
            (
                f"{LABELS[key]}: must not be none",
                f"fill `{LABELS[key]}` with the concrete value",
            )
        )
        return None
    return value


def validate_file(path):
    problems = []
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        print(f"verify-brief: cannot read {path}: {exc}", file=sys.stderr)
        return None, 2
    fields = parse_fields(text)

    outcome = check_required(problems, fields, "outcome")
    level_value = check_required(problems, fields, "level")
    level = "L2"
    if level_value is not None:
        if level_value.upper() in LEVELS:
            level = level_value.upper()
        else:
            problems.append(
                (
                    f"Level: invalid value {level_value!r}",
                    "set Level to one of L0, L1, L2, L3",
                )
            )
            level = "L2"
    mode = check_required(problems, fields, "mode")
    if mode is not None and mode.lower() not in MODES:
        problems.append(
            (
                f"Mode: invalid value {mode!r}",
                "set Mode to one of demo, mvp, patch",
            )
        )
    observable = check_required(problems, fields, "observable")
    if observable is not None and not is_executable_command(observable):
        problems.append(
            (
                f"Observable: not an executable command: {observable!r}",
                "write the check as a command, e.g. `bash scripts/check.sh`",
            )
        )
    boundary = fields.get("boundary", "").strip()
    if level == "L0":
        if "boundary" in fields and is_placeholder(boundary):
            problems.append(
                (
                    "Boundary: empty or still a placeholder",
                    "fill Boundary or write `none` with a reason for L0",
                )
            )
    else:
        boundary_value = check_required(problems, fields, "boundary")
        if boundary_value is not None and is_none_word(boundary_value):
            problems.append(
                (
                    "Boundary: must name what is out of scope",
                    "list excluded paths or behaviors; only L0 may use `none`",
                )
            )
    if level in ("L2", "L3"):
        check_required(problems, fields, "constraints", allow_none=True)
    elif "constraints" in fields and is_placeholder(fields.get("constraints", "").strip()):
        problems.append(
            (
                "Constraints: empty or still a placeholder",
                "fill Constraints or write `none`",
            )
        )
    acceptance = check_required(problems, fields, "acceptance")
    evidence = check_required(problems, fields, "evidence")
    check_required(problems, fields, "ael_change", allow_none=True)
    if "open_choices" not in fields:
        problems.append(
            (
                "Open choices: missing",
                "add `Open choices: none` after resolving decisions with the human",
            )
        )
    elif not open_choices_resolved(fields.get("open_choices", "")):
        problems.append(
            (
                f"Open choices: unresolved decisions: {fields.get('open_choices', '')!r}",
                "resolve them with the human and write `Open choices: none`",
            )
        )

    items = checklist_items(text)
    if not items:
        problems.append(
            (
                "Readiness checklist: not found",
                "copy the Readiness checklist from the Task Brief template and mark every item [x]",
            )
        )
    else:
        for checked, label_text in items:
            if not checked:
                problems.append(
                    (
                        f"Readiness checklist item is open: {label_text}",
                        "close the item with the human or mark `[x] N/A - <reason>`",
                    )
                )
    return problems, 0


def ticket_observable_entries(value):
    if isinstance(value, list):
        entries = value
    elif isinstance(value, str):
        entries = [value] if value.strip() else []
    else:
        return []
    result = []
    for item in entries:
        if isinstance(item, str):
            if item.strip():
                result.append(item.strip())
        elif isinstance(item, dict):
            cmd = item.get("cmd") or item.get("command")
            if isinstance(cmd, str) and cmd.strip():
                result.append(cmd.strip())
    return result


def ticket_parse_list(value):
    if isinstance(value, list):
        return [str(v).strip() for v in value if str(v).strip()]
    if isinstance(value, str):
        return [v.strip() for v in re.split(r"[,\n]+", value) if v.strip()]
    return []


def validate_ticket(data, ticket_id):
    problems = []
    ha = data.get("human_ai") or {}

    def fix_field(hint):
        return (
            f"bd update {ticket_id} --metadata "
            + "'{\"human_ai\":{...all Task Brief fields...}}' "
            + f"({hint}; bd replaces the human_ai object)"
        )

    title = raw_text(data.get("title"))
    if is_placeholder(title):
        problems.append(
            (
                "Outcome: ticket title is empty",
                f"bd update {ticket_id} --title \"<outcome>\"",
            )
        )

    level_raw = raw_text(ha.get("level"))
    level = "L2"
    if not level_raw or is_placeholder(level_raw):
        problems.append(
            (
                "Level: missing",
                fix_field("set level to L2 (L0-L3)"),
            )
        )
    elif level_raw.upper() in LEVELS:
        level = level_raw.upper()
    else:
        problems.append(
            (
                f"Level: invalid value {level_raw!r}",
                fix_field("set level to L2 (one of L0, L1, L2, L3)"),
            )
        )

    mode_raw = raw_text(ha.get("mode"))
    if not mode_raw or is_placeholder(mode_raw):
        problems.append(
            (
                "Mode: missing",
                fix_field("set mode to mvp (demo, mvp, or patch)"),
            )
        )
    elif mode_raw.lower() not in MODES:
        problems.append(
            (
                f"Mode: invalid value {mode_raw!r}",
                fix_field("set mode to mvp (demo, mvp, or patch)"),
            )
        )

    observable_entries = ticket_observable_entries(ha.get("observable"))
    if not observable_entries:
        problems.append(
            (
                "Observable: missing in metadata.human_ai",
                fix_field("set observable to \"bash scripts/check.sh\""),
            )
        )
    else:
        for entry in observable_entries:
            if not is_executable_command(entry):
                problems.append(
                    (
                        f"Observable: not an executable command: {entry!r}",
                        fix_field("set observable to an executable command, e.g. \"bash scripts/check.sh\""),
                    )
                )

    if level == "L0":
        boundary_raw = raw_text(ha.get("boundary"))
        if boundary_raw and is_placeholder(boundary_raw):
            problems.append(
                (
                    "Boundary: empty or still a placeholder",
                    fix_field("set boundary to \"src/\" or none with a reason for L0"),
                )
            )
    else:
        boundary_list = ticket_parse_list(ha.get("boundary"))
        boundary_text = raw_text(ha.get("boundary"))
        if not boundary_list or is_placeholder(boundary_text) or is_none_word(boundary_text):
            problems.append(
                (
                    "Boundary: missing or none in metadata.human_ai",
                    fix_field("set boundary to \"src/, docs/\""),
                )
            )

    if level in ("L2", "L3"):
        constraints_raw = raw_text(ha.get("constraints"))
        if not constraints_raw or is_placeholder(constraints_raw):
            problems.append(
                (
                    "Constraints: missing in metadata.human_ai",
                    fix_field("set constraints to the rules that matter, or none"),
                )
            )

    evidence_raw = raw_text(ha.get("evidence"))
    if not evidence_raw or is_placeholder(evidence_raw):
        problems.append(
            (
                "Evidence: missing in metadata.human_ai",
                fix_field("set evidence to \"scripts/check.sh\""),
            )
        )

    ael_raw = raw_text(ha.get("ael_change"))
    if not ael_raw or is_placeholder(ael_raw):
        problems.append(
            (
                "AEL change: missing in metadata.human_ai",
                fix_field("set ael_change to none or the affected contract"),
            )
        )

    if "open_choices" not in ha:
        problems.append(
            (
                "Open choices: missing in metadata.human_ai",
                fix_field("resolve decisions with the human first, then set open_choices to none"),
            )
        )
    elif not open_choices_resolved(ha.get("open_choices")):
        problems.append(
            (
                f"Open choices: unresolved decisions: {raw_text(ha.get('open_choices'))!r}",
                fix_field("resolve decisions with the human first, then set open_choices to none"),
            )
        )

    acceptance = raw_text(data.get("acceptance_criteria"))
    if not acceptance or is_placeholder(acceptance):
        problems.append(
            (
                "Acceptance: acceptance criteria are missing",
                f"bd update {ticket_id} --acceptance \"scripts/check.sh exits 0\"",
            )
        )
    return problems


def main(argv):
    if len(argv) != 3 or argv[1] not in ("--file", "--ticket"):
        print(
            "usage: verify-brief.sh --file <path> | --ticket <ticket-id>",
            file=sys.stderr,
        )
        return 2
    mode, target = argv[1], argv[2]
    if mode == "--file":
        path = Path(target).expanduser()
        if not path.is_absolute():
            path = Path.cwd() / path
        if not path.is_file():
            print(f"verify-brief: file not found: {target}", file=sys.stderr)
            return 2
        problems, code = validate_file(path)
        if problems is None:
            return code
        label = str(path)
    else:
        if not BEADS_META.is_file():
            print(f"verify-brief: beads_meta not found at {BEADS_META}", file=sys.stderr)
            return 2
        proc = subprocess.run(
            [sys.executable, str(BEADS_META), target],
            capture_output=True,
            text=True,
            cwd=ROOT,
            env=dict(os.environ, BD_JSON_ENVELOPE="1"),
        )
        if proc.returncode != 0:
            print(proc.stderr.strip() or f"verify-brief: cannot read ticket {target}", file=sys.stderr)
            return 2
        try:
            data = json.loads(proc.stdout)
        except json.JSONDecodeError as exc:
            print(f"verify-brief: invalid ticket JSON: {exc}", file=sys.stderr)
            return 2
        problems = validate_ticket(data, target)
        label = target

    print(f"brief: {label}")
    for message, fix in problems:
        print(f"problem: {message}")
        if fix:
            print(f"  fix: {fix}")
    if problems:
        print(f"brief is not ready: {len(problems)} problem(s)")
        return 1
    print("brief ready for work")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
PY
