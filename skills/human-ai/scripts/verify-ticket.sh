#!/usr/bin/env bash
# Human + AI observable gate. Runs the ticket's Observable commands and checks
# that Evidence references resolve to real files or passing gate evidence.
# Usage: verify-ticket.sh <ticket-id>
# Env: HUMAN_AI_ROOT (repository root), HUMAN_AI_SELF_DIR (script directory).
set -euo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${HUMAN_AI_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
cd "$ROOT"

if ! command -v python3 >/dev/null 2>&1; then
  echo "verify-ticket: python3 is required" >&2
  exit 2
fi

HUMAN_AI_ROOT="$ROOT" HUMAN_AI_SELF_DIR="$SELF_DIR" exec python3 - "$@" <<'PY'
import hashlib
import json
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(os.environ["HUMAN_AI_ROOT"])
SELF_DIR = Path(os.environ["HUMAN_AI_SELF_DIR"])
BEADS_META = SELF_DIR / "beads_meta"
if not BEADS_META.is_file():
    BEADS_META = SELF_DIR / "beads_meta.py"
RUNS_DIR = ROOT / ".human-ai" / "runs"


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, cwd=ROOT)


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


def ticket_meta(ticket_id):
    if not BEADS_META.is_file():
        raise RuntimeError(f"beads_meta not found at {BEADS_META}")
    proc = subprocess.run(
        [sys.executable, str(BEADS_META), ticket_id],
        capture_output=True, text=True, cwd=ROOT, env=dict(os.environ, BD_JSON_ENVELOPE="1"),
    )
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or f"cannot read ticket {ticket_id}")
    return json.loads(proc.stdout)


def parse_list(value):
    if isinstance(value, list):
        return [v for v in value if v not in (None, "")]
    if isinstance(value, str):
        return [line.strip() for line in value.splitlines() if line.strip()]
    return []


def normalize_commands(value):
    entries = value if isinstance(value, list) else (parse_list(value) if value else [])
    if isinstance(value, str):
        entries = parse_list(value)
    commands = []
    for item in entries:
        if isinstance(item, str):
            commands.append({"cmd": item, "expect_exit": 0})
        elif isinstance(item, dict):
            cmd = item.get("cmd") or item.get("command")
            if not cmd:
                continue
            try:
                expect = int(item.get("expect_exit", 0))
            except (TypeError, ValueError):
                expect = 0
            commands.append({"cmd": str(cmd), "expect_exit": expect})
    return commands


def resolve_evidence_refs(ticket_id, refs):
    unresolved = []
    resolved = []
    evidence_dir = RUNS_DIR / ticket_id / "evidence"
    known = []
    if evidence_dir.is_dir():
        for path in sorted(evidence_dir.glob("*.json")):
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError):
                continue
            known.append((path.name[:-5], data))
    for raw in refs:
        ref = str(raw).strip()
        if not ref:
            continue
        cand = Path(ref)
        if cand.is_absolute():
            exists = cand.exists()
        else:
            exists = (ROOT / ref).exists()
        if exists:
            resolved.append(ref)
            continue
        matched = False
        for check_name, data in known:
            if data.get("exit") != 0:
                continue
            cmd = str(data.get("cmd", ""))
            if ref == check_name or ref in cmd:
                matched = True
                break
        if matched:
            resolved.append(ref)
        else:
            unresolved.append(ref)
    return resolved, unresolved


def run_one(entry):
    proc = subprocess.run(
        ["bash", "-c", entry["cmd"]], capture_output=True, text=True, cwd=ROOT,
    )
    output = (proc.stdout or "") + (proc.stderr or "")
    ok = proc.returncode == entry["expect_exit"]
    return ok, output


def write_evidence(ticket_id, payload, exit_code):
    path = RUNS_DIR / ticket_id / "evidence" / "observable.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    ledger = RUNS_DIR / ticket_id / "ledger.jsonl"
    event = {
        "ts": payload["ts"],
        "ticket": ticket_id,
        "event": "gate",
        "check": "observable",
        "exit": exit_code,
        "evidence": str(path.relative_to(ROOT)),
        "stamp": payload["stamp"],
    }
    with ledger.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(event, ensure_ascii=False) + "\n")


def main(argv):
    if len(argv) < 2:
        print("usage: verify-ticket.sh <ticket-id>", file=sys.stderr)
        return 2
    ticket_id = argv[1]
    try:
        ticket = ticket_meta(ticket_id)
    except Exception as exc:  # noqa: BLE001
        print(f"verify-ticket: {exc}", file=sys.stderr)
        return 2

    ha = ticket.get("human_ai") or {}
    commands = normalize_commands(ha.get("observable"))
    stamp_value = current_stamp()
    head = git("rev-parse", "HEAD").stdout.strip()
    payload = {
        "check": "observable",
        "cmd": "verify-ticket.sh " + ticket_id,
        "exit": 0,
        "ts": now_ts(),
        "stamp": stamp_value,
        "head": head,
        "commands": [],
        "resolved_evidence": [],
        "unresolved_evidence": [],
        "output_tail": "",
        "output_sha256": "",
    }

    if not commands:
        payload["exit"] = 1
        payload["output_tail"] = "Observable is empty in the Task Brief"
        write_evidence(ticket_id, payload, 1)
        print("observable gate failed: Observable is empty in the Task Brief", file=sys.stderr)
        return 1

    transcript = []
    failed = []
    for entry in commands:
        ok, output = run_one(entry)
        tail = output[-400:]
        payload["commands"].append({
            "cmd": entry["cmd"],
            "expect_exit": entry["expect_exit"],
            "passed": ok,
        })
        transcript.append(f"$ {entry['cmd']}\n{tail}")
        if not ok:
            failed.append(entry["cmd"])

    refs = parse_list(ha.get("evidence"))
    resolved, unresolved = resolve_evidence_refs(ticket_id, refs)
    payload["resolved_evidence"] = resolved
    payload["unresolved_evidence"] = unresolved

    full_output = "\n".join(transcript)
    payload["output_tail"] = full_output[-800:]
    payload["output_sha256"] = hashlib.sha256(full_output.encode("utf-8", "replace")).hexdigest()

    exit_code = 0
    if failed or unresolved:
        exit_code = 1
    payload["exit"] = exit_code
    write_evidence(ticket_id, payload, exit_code)

    if failed:
        print("observable gate failed: command exit did not match expected", file=sys.stderr)
        for cmd in failed:
            print(f"  {cmd}", file=sys.stderr)
    if unresolved:
        print("observable gate failed: Evidence references do not resolve", file=sys.stderr)
        for ref in unresolved:
            print(f"  {ref}", file=sys.stderr)
    if exit_code == 0:
        print(f"observable gate passed: {len(commands)} command(s), {len(resolved)} evidence ref(s)")
    return exit_code


if __name__ == "__main__":
    sys.exit(main(sys.argv))
PY
