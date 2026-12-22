#!/usr/bin/env bash
# Human + AI factory coordinator. Computes ticket state from machine evidence in
# .human-ai/runs/<ticket-id>/ledger.jsonl, runs the required gate, and records the result.
#
# Usage:
#   factory.sh state <ticket-id>            print state and missing checks
#   factory.sh ready                        list ready Beads tickets that carry human_ai metadata
#   factory.sh claim <ticket-id>            claim the ticket in Beads
#   factory.sh approve-ael <ticket-id>       record human approval for the current .ael diff
#   factory.sh gate <ticket-id> <check> [-- <command...>]
#                                           run a gate (ready|boundary|check|observable|ael|budget|review|<custom>)
#                                           gate ael uses --allow-spec-edit only while the approved .ael diff matches
#   factory.sh record <ticket-id> <check> pass|fail
#                                           record an external gate verdict manually
#   factory.sh close <ticket-id>            close the ticket when every required gate passed
#   factory.sh ledger <ticket-id>           print the run ledger
#
# Env: HUMAN_AI_BASE (diff base), HUMAN_AI_BOUNDARY (comma-separated path prefixes),
#      HUMAN_AI_ROOT (repository root), HUMAN_AI_TICKET (defaults to the positional ticket).
set -euo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${HUMAN_AI_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
cd "$ROOT"

if ! command -v python3 >/dev/null 2>&1; then
  echo "factory: python3 is required" >&2
  exit 2
fi

HUMAN_AI_ROOT="$ROOT" HUMAN_AI_SELF_DIR="$SELF_DIR" exec python3 - "$@" <<'PY'
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(os.environ["HUMAN_AI_ROOT"])
SELF_DIR = Path(os.environ["HUMAN_AI_SELF_DIR"])
BEADS_META = SELF_DIR / "beads_meta"
if not BEADS_META.is_file():
    BEADS_META = SELF_DIR / "beads_meta.py"
EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
LEVELS_DEFAULT = {
    "L0": {"max_files": 1, "max_lines": 50, "max_new_files": 1, "max_new_deps": 0},
    "L1": {"max_files": 5, "max_lines": 300, "max_new_files": 2, "max_new_deps": 0},
    "L2": {"max_files": 20, "max_lines": 1000, "max_new_files": 10, "max_new_deps": 1},
    "L3": {"max_files": None, "max_lines": None, "max_new_files": None, "max_new_deps": None},
}
RUNS_DIR = ROOT / ".human-ai" / "runs"


def fail(msg, code=2):
    print(f"factory: {msg}", file=sys.stderr)
    sys.exit(code)


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, cwd=ROOT)


# --- minimal YAML reader for factory.yaml (nested maps only, no lists needed) ---

def parse_scalar(value):
    value = value.strip()
    if value in ("null", "~", ""):
        return None
    if value in ("true", "True"):
        return True
    if value in ("false", "False"):
        return False
    if value.startswith(('"', "'")) and value.endswith(('"', "'")) and len(value) >= 2:
        return value[1:-1]
    try:
        return int(value)
    except ValueError:
        return value


def parse_yaml(text):
    root = {}
    stack = [(-1, root)]
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].rstrip()
        if not line.strip():
            continue
        indent = len(line) - len(line.lstrip())
        key, sep, value = line.strip().partition(":")
        if not sep:
            continue
        while stack and indent <= stack[-1][0]:
            stack.pop()
        parent = stack[-1][1]
        if value.strip() == "":
            node = {}
            parent[key.strip()] = node
            stack.append((indent, node))
        else:
            parent[key.strip()] = parse_scalar(value)
    return root


def load_factory():
    path = ROOT / ".human-ai" / "factory.yaml"
    cfg = {"levels": {}}
    if path.is_file():
        cfg = parse_yaml(path.read_text(encoding="utf-8"))
        if not isinstance(cfg, dict):
            cfg = {"levels": {}}
    levels = dict(LEVELS_DEFAULT)
    overrides = cfg.get("levels") or {}
    if isinstance(overrides, dict):
        for name, limits in overrides.items():
            if name in levels and isinstance(limits, dict):
                merged = dict(levels[name])
                merged.update(limits)
                levels[name] = merged
    cfg["levels"] = levels
    return cfg


def resolve_base():
    base = os.environ.get("HUMAN_AI_BASE", "").strip()
    if base:
        return base
    base = load_factory().get("base")
    if base:
        return str(base)
    for ref in ("origin/main", "main", "origin/master", "master"):
        p = git("merge-base", "HEAD", ref)
        if p.returncode == 0 and p.stdout.strip():
            return p.stdout.strip()
    if git("rev-parse", "HEAD~1").returncode == 0:
        return "HEAD~1"
    return EMPTY_TREE


# --- ticket metadata ---

def ticket_meta(ticket_id):
    p = subprocess.run(
        [sys.executable, str(BEADS_META), ticket_id],
        capture_output=True, text=True, cwd=ROOT, env=dict(os.environ, BD_JSON_ENVELOPE="1"),
    )
    if p.returncode != 0:
        raise RuntimeError(p.stderr.strip() or f"cannot read ticket {ticket_id}")
    return json.loads(p.stdout)


# --- run directory, stamp, evidence, ledger ---

def run_dir(ticket_id):
    return RUNS_DIR / ticket_id


def now_ts():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def current_stamp():
    head = git("rev-parse", "HEAD").stdout.strip()
    diff = git("diff", "HEAD", "--binary").stdout
    untracked = git("ls-files", "--others", "--exclude-standard").stdout.splitlines()
    h = hashlib.sha256()
    h.update(head.encode())
    h.update(diff.encode())
    for rel in sorted(untracked):
        h.update(rel.encode())
        p = ROOT / rel
        if p.is_file():
            try:
                data = p.read_bytes()
            except OSError:
                continue
            if len(data) > 1_000_000:
                data = data[:1_000_000]
            h.update(data)
    return h.hexdigest()[:16]


def ledger_path(ticket_id):
    return run_dir(ticket_id) / "ledger.jsonl"


def append_ledger(ticket_id, event):
    path = ledger_path(ticket_id)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(event, ensure_ascii=False) + "\n")


def evidence_path(ticket_id, check):
    return run_dir(ticket_id) / "evidence" / f"{check}.json"


def write_evidence(ticket_id, check, cmd, exit_code, output):
    path = evidence_path(ticket_id, check)
    path.parent.mkdir(parents=True, exist_ok=True)
    st = current_stamp()
    head = git("rev-parse", "HEAD").stdout.strip()
    payload = {
        "check": check,
        "cmd": cmd,
        "exit": exit_code,
        "ts": now_ts(),
        "stamp": st,
        "head": head,
        "output_tail": output[-800:],
        "output_sha256": hashlib.sha256(output.encode("utf-8", "replace")).hexdigest(),
    }
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    append_ledger(ticket_id, {
        "ts": payload["ts"],
        "ticket": ticket_id,
        "event": "gate",
        "check": check,
        "exit": exit_code,
        "evidence": str(path.relative_to(ROOT)),
        "stamp": st,
    })
    return path


# --- AEL approval ---

AEL_PINS = ".ael/ael.pins"


def ael_change_present():
    p = git("status", "--porcelain", "--", ".ael")
    if p.returncode != 0:
        return False
    for line in p.stdout.splitlines():
        path = line[3:].strip() if len(line) > 3 else ""
        if path and not path.startswith(".ael/.gen"):
            return True
    return False


def ael_diff_digest():
    h = hashlib.sha256()
    diff = git("diff", "HEAD", "--binary", "--", ".ael", ":(exclude).ael/ael.pins")
    if diff.returncode != 0:
        diff = git("diff", "HEAD", "--binary", "--", ".ael")
    h.update(diff.stdout.encode("utf-8", "replace"))
    untracked = git("ls-files", "--others", "--exclude-standard", "--", ".ael")
    for rel in sorted(untracked.stdout.splitlines()):
        if rel == AEL_PINS or rel.startswith(".ael/.gen/"):
            continue
        path = ROOT / rel
        if path.is_file():
            h.update(rel.encode())
            h.update(path.read_bytes())
    return h.hexdigest()


def ael_approval_status(ticket_id):
    path = run_dir(ticket_id) / "ael-approval.json"
    if not path.is_file():
        return False, "no approved .ael diff; ask the human to run scripts/factory.sh approve-ael <ticket-id>"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return False, "invalid .ael approval record"
    if data.get("diff_sha256") != ael_diff_digest():
        return False, ".ael changed after approval; ask the human to run scripts/factory.sh approve-ael <ticket-id> again"
    return True, ""


# --- state ---

def parse_list(value):
    if isinstance(value, list):
        return [str(v).strip() for v in value if str(v).strip()]
    if isinstance(value, str):
        return [v.strip() for v in re.split(r"[,\n]+", value) if v.strip()]
    return []


def missing_brief_fields(ticket):
    ha = ticket.get("human_ai") or {}
    missing = []
    if not str(ticket.get("title", "")).strip():
        missing.append("outcome")
    if not ha.get("observable"):
        missing.append("observable")
    if not ha.get("evidence"):
        missing.append("evidence")
    level = ha.get("level") or ""
    if not level:
        missing.append("level")
    if level != "L0" and not parse_list(ha.get("boundary", [])):
        missing.append("boundary")
    return missing


def required_checks(ticket):
    ha = ticket.get("human_ai") or {}
    level = ha.get("level") or "L2"
    checks = ["boundary", "check", "observable"]
    if str(ha.get("ael_change", "none") or "none").strip().lower() not in ("none", "false", "no"):
        checks.append("ael")
    if level in ("L2", "L3"):
        checks.append("review")
    return checks


def check_status(ticket_id, check, stamp_value):
    path = evidence_path(ticket_id, check)
    if not path.is_file():
        return "missing"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return "invalid"
    if data.get("exit") != 0:
        return "failed"
    if data.get("stamp") != stamp_value:
        return "stale"
    return "pass"


def compute_state(ticket):
    ticket_id = ticket["id"]
    if str(ticket.get("status", "")).lower() in ("closed", "done"):
        return "closed", []
    missing = missing_brief_fields(ticket)
    if missing:
        return "spec_incomplete", missing
    stamp_value = current_stamp()
    checks = required_checks(ticket)
    statuses = {c: check_status(ticket_id, c, stamp_value) for c in checks}
    ha = ticket.get("human_ai") or {}
    ael_needed = "ael" in checks
    if ael_needed and statuses.get("ael") != "pass":
        return "contract", ["ael"]
    gate_failures = [c for c in checks if c not in ("review", "ael") and statuses[c] != "pass"]
    if gate_failures:
        return "gates", gate_failures
    if "review" in checks and statuses.get("review") != "pass":
        return "review", ["review"]
    if any(statuses[c] != "pass" for c in checks):
        return "gates", [c for c in checks if statuses[c] != "pass"]
    return "ready_for_closeout", []


# --- changed files and gates ---

def excluded_rel(path):
    return path.startswith((".human-ai/", ".beads/", ".git/"))


def changed_files(base):
    files = set()
    p = git("diff", "--name-only", base, "--", ".")
    if p.returncode == 0:
        files.update(x for x in p.stdout.splitlines() if x.strip())
    p = git("ls-files", "--others", "--exclude-standard")
    if p.returncode == 0:
        files.update(x for x in p.stdout.splitlines() if x.strip())
    return sorted(f for f in files if not excluded_rel(f))


def boundary_list(ticket):
    value = os.environ.get("HUMAN_AI_BOUNDARY", "").strip()
    if value:
        return parse_list(value)
    return parse_list((ticket.get("human_ai") or {}).get("boundary", []))


def run_boundary_gate(ticket):
    base = resolve_base()
    files = changed_files(base)
    boundary = boundary_list(ticket)
    if not boundary:
        print("boundary gate failed: Boundary is empty in the Task Brief", file=sys.stderr)
        return ["Boundary is empty"], files
    violations = []
    for path in files:
        if not any(path == p.rstrip("/") or path.startswith(p.rstrip("/") + "/") for p in boundary):
            violations.append(path)
    return violations, files


def file_stats(base):
    added = 0
    new_files = set()
    p = git("diff", "--numstat", base, "--", ".")
    if p.returncode == 0:
        for line in p.stdout.splitlines():
            parts = line.split("\t")
            if len(parts) != 3:
                continue
            a, _, path = parts
            if excluded_rel(path):
                continue
            if a.isdigit():
                added += int(a)
            # new relative to base: numstat alone cannot tell; checked via name-status below
    p = git("diff", "--name-status", base, "--", ".")
    if p.returncode == 0:
        for line in p.stdout.splitlines():
            parts = line.split("\t")
            if len(parts) >= 2 and parts[0].startswith("A") and not excluded_rel(parts[-1]):
                new_files.add(parts[-1])
    p = git("ls-files", "--others", "--exclude-standard")
    if p.returncode == 0:
        for rel in p.stdout.splitlines():
            if not rel.strip() or excluded_rel(rel):
                continue
            new_files.add(rel)
            fp = ROOT / rel
            try:
                if fp.is_file():
                    added += len(fp.read_text(encoding="utf-8", errors="replace").splitlines())
            except OSError:
                pass
    return added, new_files


def new_dependency_count(base):
    total = 0
    manifests = {"package.json", "Cargo.toml", "pyproject.toml", "go.mod", "Gemfile", "requirements.txt"}
    for rel in changed_files(base):
        name = os.path.basename(rel)
        if name not in manifests:
            continue
        old = git("show", f"{base}:{rel}")
        old_text = old.stdout if old.returncode == 0 else ""
        path = ROOT / rel
        if not path.is_file():
            continue
        new_text = path.read_text(encoding="utf-8", errors="replace")
        if name == "package.json":
            try:
                old_d = json.loads(old_text) if old_text.strip() else {}
            except json.JSONDecodeError:
                old_d = {}
            try:
                new_d = json.loads(new_text)
            except json.JSONDecodeError:
                continue
            if not isinstance(old_d, dict):
                old_d = {}
            if not isinstance(new_d, dict):
                continue
            for section in ("dependencies", "devDependencies", "peerDependencies", "optionalDependencies"):
                o = set((old_d.get(section) or {}).keys())
                n = set((new_d.get(section) or {}).keys())
                total += len(n - o)
        else:
            old_lines = {line.strip() for line in old_text.splitlines()}
            for line in new_text.splitlines():
                s = line.strip()
                if not s or s.startswith("#") or s in old_lines:
                    continue
                total += 1
    return total


def run_budget_gate(ticket):
    ha = ticket.get("human_ai") or {}
    level = ha.get("level") or "L2"
    cfg = load_factory()
    limits = cfg["levels"].get(level, LEVELS_DEFAULT["L2"])
    base = resolve_base()
    added, new_files = file_stats(base)
    files = changed_files(base)
    deps = new_dependency_count(base)
    stats = {
        "level": level,
        "files": len(files),
        "lines_added": added,
        "new_files": len(new_files),
        "new_deps": deps,
    }
    violations = []
    for key, value in (
        ("max_files", len(files)),
        ("max_lines", added),
        ("max_new_files", len(new_files)),
        ("max_new_deps", deps),
    ):
        limit = limits.get(key)
        if limit is None:
            continue
        if value > int(limit):
            violations.append(f"{key}: {value} > {limit}")
    if level == "L3" and deps > 0 and str(ha.get("budget_exception", "")).strip() == "":
        violations.append("L3 new dependency requires rationale in budget_exception")
    exception = str(ha.get("budget_exception", "")).strip()
    if violations and exception:
        print(f"budget gate covered by budget_exception: {stats}")
        return 0, violations, stats
    return (2 if violations else 0), violations, stats


def run_command_gate(ticket_id, check, cmd_args):
    if cmd_args:
        cmd = cmd_args
    elif check == "check":
        cmd = ["bash", "scripts/check.sh"]
        if not (ROOT / "scripts" / "check.sh").is_file():
            return 2, "scripts/check.sh not found", "scripts/check.sh missing"
    elif check == "ael":
        approved, reason = ael_approval_status(ticket_id)
        cmd = ["ael", "check", "--strict"]
        if approved:
            cmd.append("--allow-spec-edit")
        elif ael_change_present():
            print(f"factory: {reason}", file=sys.stderr)
    elif check == "observable":
        cmd = ["bash", str(SELF_DIR / "verify-ticket.sh"), ticket_id]
    elif check == "ready":
        cmd = ["bash", str(SELF_DIR / "verify-brief.sh"), "--ticket", ticket_id]
    else:
        return 2, f"check '{check}' needs an explicit command after --", f"manual:{check}"
    if check == "check" and not (ROOT / "scripts" / "check.sh").is_file():
        return 2, "scripts/check.sh not found", "scripts/check.sh"
    proc = subprocess.run(cmd, capture_output=True, text=True, cwd=ROOT)
    output = (proc.stdout or "") + (proc.stderr or "")
    sys.stdout.write(proc.stdout or "")
    sys.stderr.write(proc.stderr or "")
    return proc.returncode, " ".join(cmd), output


# --- CLI ---

def main(argv):
    if len(argv) < 2:
        print(
            "usage: factory.sh <state|ready|claim|approve-ael|gate|record|close|ledger> <ticket-id> ...",
            file=sys.stderr,
        )
        return 2
    command = argv[1]
    if command == "ready":
        env = dict(os.environ, BD_JSON_ENVELOPE="1")
        proc = subprocess.run(["bd", "ready", "--json"], capture_output=True, text=True, cwd=ROOT, env=env)
        if proc.returncode != 0:
            print(proc.stderr.strip() or "bd ready failed", file=sys.stderr)
            return 2
        try:
            payload = json.loads(proc.stdout)
        except json.JSONDecodeError:
            print("factory: invalid JSON from bd ready", file=sys.stderr)
            return 1
        if isinstance(payload, dict) and "data" in payload:
            payload = payload["data"]
        if isinstance(payload, dict):
            payload = payload.get("issues") or payload.get("items") or []
        for item in payload if isinstance(payload, list) else []:
            meta = item.get("metadata") or {}
            if isinstance(meta, str):
                try:
                    meta = json.loads(meta)
                except json.JSONDecodeError:
                    meta = {}
            if not isinstance(meta, dict) or not meta.get("human_ai"):
                continue
            print(f"{item.get('id','')}\t{(meta.get('human_ai') or {}).get('level','')}\t{item.get('title','')}")
        return 0

    if len(argv) < 3:
        print(f"factory: '{command}' needs a ticket id", file=sys.stderr)
        return 2
    ticket_id = argv[2]

    if command == "ledger":
        path = ledger_path(ticket_id)
        if not path.is_file():
            print(f"factory: no ledger for {ticket_id}", file=sys.stderr)
            return 1
        sys.stdout.write(path.read_text(encoding="utf-8"))
        return 0

    try:
        ticket = ticket_meta(ticket_id)
    except Exception as exc:  # noqa: BLE001
        print(f"factory: {exc}", file=sys.stderr)
        return 2

    if command == "state":
        state, missing = compute_state(ticket)
        detail = f" state={state}"
        if missing:
            detail += f" missing={','.join(missing)}"
        print(f"ticket={ticket_id}{detail}")
        return 0

    if command == "claim":
        env = dict(os.environ, BD_JSON_ENVELOPE="1")
        proc = subprocess.run(["bd", "update", ticket_id, "--claim"], capture_output=True, text=True, cwd=ROOT, env=env)
        if proc.returncode != 0:
            print(proc.stderr.strip() or "bd claim failed", file=sys.stderr)
            return proc.returncode
        append_ledger(ticket_id, {"ts": now_ts(), "ticket": ticket_id, "event": "claim"})
        print(f"claimed {ticket_id}")
        return 0

    if command == "approve-ael":
        if not ael_change_present():
            print(f"factory: no .ael changes to approve for {ticket_id}", file=sys.stderr)
            return 1
        digest = ael_diff_digest()
        path = run_dir(ticket_id) / "ael-approval.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        record = {
            "ticket": ticket_id,
            "diff_sha256": digest,
            "approved_at": now_ts(),
            "head": git("rev-parse", "HEAD").stdout.strip(),
            "worktree": str(ROOT),
            "approved_by": os.environ.get("BEADS_ACTOR") or os.environ.get("USER") or "",
        }
        path.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        append_ledger(ticket_id, {
            "ts": record["approved_at"],
            "ticket": ticket_id,
            "event": "ael_approval",
            "diff_sha256": digest,
            "approval": str(path.relative_to(ROOT)),
        })
        print(f"approved .ael diff for {ticket_id}: {digest}")
        print(f"next: run ael pin in this worktree, then scripts/factory.sh gate {ticket_id} ael")
        return 0

    if command == "gate":
        if len(argv) < 4:
            print("factory: gate needs <ticket-id> <check> [-- <command...>]", file=sys.stderr)
            return 2
        check = argv[3]
        rest = argv[4:]
        cmd_args = rest[1:] if rest and rest[0] == "--" else rest
        if check == "boundary":
            violations, files = run_boundary_gate(ticket)
            output = "changed files: " + ", ".join(files[:50]) + "\n" + "\n".join(violations)
            exit_code = 1 if violations else 0
            if violations:
                print("boundary gate failed: files outside Boundary:", file=sys.stderr)
                for v in violations:
                    print(f"  {v}", file=sys.stderr)
            write_evidence(ticket_id, check, "factory boundary", exit_code, output)
            print(f"boundary gate {'passed' if exit_code == 0 else 'failed'}")
            return exit_code
        if check == "budget":
            exit_code, violations, stats = run_budget_gate(ticket)
            output = json.dumps({"stats": stats, "violations": violations}, ensure_ascii=False)
            if violations and exit_code:
                print("budget gate failed: justify the scope or ask the human:", file=sys.stderr)
                for v in violations:
                    print(f"  {v}", file=sys.stderr)
            write_evidence(ticket_id, check, "factory budget", exit_code, output)
            if exit_code == 0 and not violations:
                print(f"budget gate passed: {json.dumps(stats)}")
            return exit_code
        exit_code, cmd_desc, output = run_command_gate(ticket_id, check, cmd_args)
        write_evidence(ticket_id, check, cmd_desc, exit_code, output if isinstance(output, str) else "")
        print(f"{check} gate {'passed' if exit_code == 0 else 'failed'} (exit {exit_code})")
        return exit_code

    if command == "record":
        if len(argv) < 5 or argv[4] not in ("pass", "fail"):
            print("factory: record needs <ticket-id> <check> pass|fail", file=sys.stderr)
            return 2
        check = argv[3]
        verdict = argv[4]
        exit_code = 0 if verdict == "pass" else 1
        write_evidence(ticket_id, check, f"manual:{check}", exit_code, f"manual verdict: {verdict}")
        print(f"recorded {check}={verdict} for {ticket_id}")
        return 0

    if command == "close":
        state, missing = compute_state(ticket)
        if state != "ready_for_closeout":
            print(
                f"factory: cannot close {ticket_id}: state={state} missing={','.join(missing) or 'none'}",
                file=sys.stderr,
            )
            return 1
        env = dict(os.environ, BD_JSON_ENVELOPE="1")
        proc = subprocess.run(["bd", "close", ticket_id], capture_output=True, text=True, cwd=ROOT, env=env)
        if proc.returncode != 0:
            print(proc.stderr.strip() or "bd close failed", file=sys.stderr)
            return proc.returncode
        append_ledger(ticket_id, {"ts": now_ts(), "ticket": ticket_id, "event": "close"})
        print(f"closed {ticket_id}")
        return 0

    print(f"factory: unknown command '{command}'", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
PY
