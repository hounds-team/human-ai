#!/usr/bin/env python3
"""Read a Beads ticket and print its Human + AI metadata as JSON on one line.

Usage: beads_meta.py <ticket-id>

Reads `bd show <ticket-id> --json` with BD_JSON_ENVELOPE=1 and normalizes the
array/envelope shapes so factory.sh, verify-ticket.sh, and stub-detector.sh
parse the same ticket fields.
"""
import json
import os
import subprocess
import sys


def normalize(payload):
    if isinstance(payload, dict) and "data" in payload and (
        "schema_version" in payload or set(payload) <= {"schema_version", "data"}
    ):
        payload = payload["data"]
    if isinstance(payload, list):
        payload = payload[0] if payload else {}
    return payload


def main():
    if len(sys.argv) != 2:
        print("usage: beads_meta.py <ticket-id>", file=sys.stderr)
        return 2
    ticket_id = sys.argv[1]
    env = dict(os.environ, BD_JSON_ENVELOPE="1")
    try:
        proc = subprocess.run(
            ["bd", "show", ticket_id, "--json"],
            capture_output=True,
            text=True,
            env=env,
        )
    except FileNotFoundError:
        print("beads_meta: bd is not installed", file=sys.stderr)
        return 2
    if proc.returncode != 0:
        print(
            proc.stderr.strip() or f"beads_meta: bd show failed for {ticket_id}",
            file=sys.stderr,
        )
        return 1
    try:
        payload = json.loads(proc.stdout)
    except json.JSONDecodeError as exc:
        print(f"beads_meta: invalid JSON from bd show: {exc}", file=sys.stderr)
        return 1
    data = normalize(payload)
    if not isinstance(data, dict):
        print("beads_meta: unexpected ticket JSON shape", file=sys.stderr)
        return 1
    meta = data.get("metadata") or {}
    if isinstance(meta, str):
        try:
            meta = json.loads(meta)
        except json.JSONDecodeError:
            meta = {}
    if not isinstance(meta, dict):
        meta = {}
    human_ai = meta.get("human_ai") or {}
    if not isinstance(human_ai, dict):
        human_ai = {}
    labels = data.get("labels") or []
    if not isinstance(labels, list):
        labels = [str(labels)]
    out = {
        "id": data.get("id", ticket_id),
        "title": data.get("title", ""),
        "status": data.get("status") or data.get("state") or "",
        "labels": labels,
        "acceptance_criteria": data.get("acceptance_criteria")
        or data.get("acceptance")
        or "",
        "metadata": meta,
        "human_ai": human_ai,
    }
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
