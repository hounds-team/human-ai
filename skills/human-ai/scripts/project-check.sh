#!/usr/bin/env bash
# Human + AI project check template. Copy to <project>/scripts/check.sh and adapt section [3/4].
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "[1/4] AEL check"
ael check --strict

echo "[2/4] stub detector"
if [ -x scripts/stub-detector.sh ]; then
  bash scripts/stub-detector.sh
else
  echo "scripts/stub-detector.sh is missing; copy it from the human-ai skill templates" >&2
  exit 1
fi

echo "[3/4] project linters and tests"
# Replace this block with the project's real typecheck, lint, format, and test commands.
if [ -f package.json ] && command -v npm >/dev/null 2>&1; then
  for script in typecheck lint test; do
    if command -v node >/dev/null 2>&1 && node -e "const s=(require('./package.json').scripts||{});process.exit(s['$script']?0:1)"; then
      npm run "$script"
    fi
  done
else
  echo "No project check commands configured; add linters and tests here."
fi

echo "[4/4] project check passed"
