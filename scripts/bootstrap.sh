#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${HUMAN_AI_REPO_URL:-https://github.com/hounds-team/human-ai.git}"
REF="${HUMAN_AI_REF:-main}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/human-ai.XXXXXX")"

cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

if ! command -v git >/dev/null 2>&1; then
  echo "git is required to install Human + AI." >&2
  exit 1
fi

git clone --quiet --depth 1 --branch "$REF" "$REPO_URL" "$TMP_DIR/repo"
"$TMP_DIR/repo/scripts/install.sh" "$@"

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

echo
echo "Required tool stack (canonical, not optional):"
missing=0
check_tool ael "curl -fsSL https://ael.sh/install.sh | sh" || missing=1
check_tool gortex "curl -fsSL https://get.gortex.dev | sh" || missing=1
check_tool bd "brew install gastownhall/beads/beads" || missing=1

if [[ "$missing" -ne 0 ]]; then
  echo "Install the missing tools before running human-ai-setup. See docs/INSTALL.md 'Required tool stack'." >&2
fi
