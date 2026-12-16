#!/usr/bin/env bash
set -euo pipefail

check_tool() {
  local name="$1"
  local hint="$2"
  if command -v "$name" >/dev/null 2>&1; then
    echo "Found $name: $(command -v "$name")"
    return 0
  fi
  echo "Missing required tool '$name'. Install it before running human-ai-setup:" >&2
  echo "  $hint" >&2
  return 1
}

echo "Required tool stack (canonical, not optional):"
missing=0
check_tool ael "curl -fsSL https://ael.sh/install.sh | sh" || missing=1
check_tool gortex "curl -fsSL https://get.gortex.dev | sh" || missing=1
check_tool bd "brew install gastownhall/beads/beads" || missing=1

if [[ "$missing" -ne 0 ]]; then
  echo "Install the missing tools before running human-ai-setup. See docs/INSTALL.md 'Required tool stack'." >&2
  exit 1
fi
echo "Required tool stack is available."
