#!/usr/bin/env bash
# Human + AI parallel worktree helper. Creates one isolated Git worktree per
# ticket, keeps the shared Beads database, and registers the worktree with
# Gortex as an independent graph instance.
# Usage: worktree.sh <create|info|list|remove> ...
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  worktree.sh create <ticket-id> [--path PATH] [--branch BRANCH] [--no-gortex]
  worktree.sh info
  worktree.sh list
  worktree.sh remove <path-or-ticket> [--force | --merged-into REF]

create runs `bd worktree create` (shared Beads database), checks that the main
checkout has committed AEL/.human-ai/scripts setup, and registers the new
worktree in Gortex with `gortex track --as-worktree`.
EOF
}

die() {
  echo "worktree: $*" >&2
  exit 1
}

repo_root() {
  git rev-parse --show-toplevel 2>/dev/null || die "not inside a Git repository"
}

main_root() {
  local common="$1"
  (
    cd "$common" >/dev/null 2>&1 || exit 1
    cd "$(dirname "$(pwd)")" && pwd
  )
}

committed() {
  [ -n "$(git -C "$MAIN_ROOT" ls-files -- "$1" 2>/dev/null)" ]
}

resolve_path() {
  local value="$1"
  case "$value" in
    /*) printf '%s\n' "$value" ;;
    *) printf '%s\n' "$PWD/$value" ;;
  esac
}

init_repo() {
  repo_root >/dev/null
  local common
  common="$(git rev-parse --git-common-dir)"
  case "$common" in
    /*) ;;
    *) common="$PWD/$common" ;;
  esac
  MAIN_ROOT="$(main_root "$common")" || die "cannot locate the main Git checkout"
}

create_worktree() {
  local ticket="${1:-}"
  [ -n "$ticket" ] || { usage >&2; exit 2; }
  shift
  local path="" branch="$ticket" no_gortex=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --path)
        [ $# -ge 2 ] || die "--path needs a value"
        path="$2"
        shift 2
        ;;
      --branch)
        [ $# -ge 2 ] || die "--branch needs a value"
        branch="$2"
        shift 2
        ;;
      --no-gortex)
        no_gortex=1
        shift
        ;;
      *)
        die "unknown option: $1"
        ;;
    esac
  done

  init_repo
  command -v bd >/dev/null 2>&1 || die "bd is required (install Beads first)"
  if [ -z "$path" ]; then
    path="$(dirname "$MAIN_ROOT")/$(basename "$MAIN_ROOT")-$ticket"
  else
    path="$(resolve_path "$path")"
  fi

  if [ -e "$path" ]; then
    die "path already exists: $path"
  fi
  if ! (cd "$MAIN_ROOT" && BD_JSON_ENVELOPE=1 bd show "$ticket" --json >/dev/null 2>&1); then
    die "ticket not found in Beads: $ticket"
  fi

  local missing=""
  committed ".ael" || missing="$missing .ael"
  committed ".human-ai/factory.yaml" || missing="$missing .human-ai/factory.yaml"
  committed "scripts/check.sh" || missing="$missing scripts/check.sh"
  if [ -n "$missing" ]; then
    echo "worktree: main checkout has no committed Human + AI setup:$missing" >&2
    echo "  Commit .ael/, .human-ai/, and scripts/ in $MAIN_ROOT before creating parallel worktrees." >&2
    exit 1
  fi
  [ -d "$MAIN_ROOT/.beads" ] || die "Beads is not initialized in $MAIN_ROOT (run bd init)"

  (cd "$MAIN_ROOT" && bd worktree create "$path" --branch "$branch") \
    || die "bd worktree create failed for $path"

  local required
  for required in .ael .human-ai/factory.yaml scripts/check.sh; do
    [ -e "$path/$required" ] || die "worktree is missing $required; commit the project setup in main and retry"
  done

  local gortex_name=""
  if [ "$no_gortex" -eq 0 ]; then
    command -v gortex >/dev/null 2>&1 \
      || die "gortex is required to register the worktree (use --no-gortex to skip)"
    gortex_name="$(basename "$MAIN_ROOT")-$ticket"
    gortex track "$path" --as-worktree --name "$gortex_name" --wait \
      || die "gortex track failed for $path; run it manually or rerun with --no-gortex"
  fi

  echo "created worktree: $path"
  echo "  ticket: $ticket"
  echo "  branch: $branch"
  echo "  beads: $(cd "$path" && bd where 2>/dev/null | head -1)"
  if [ -n "$gortex_name" ]; then
    echo "  gortex: $gortex_name"
  fi
  echo "  next: cd $path"
}

remove_worktree() {
  local target="${1:-}"
  [ -n "$target" ] || { usage >&2; exit 2; }
  shift
  local force=0 merged_into=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --force)
        force=1
        shift
        ;;
      --merged-into)
        [ $# -ge 2 ] || die "--merged-into needs a value"
        merged_into="$2"
        shift 2
        ;;
      *)
        die "unknown option: $1"
        ;;
    esac
  done
  if [ "$force" -eq 1 ] && [ -n "$merged_into" ]; then
    die "--force and --merged-into are mutually exclusive"
  fi
  init_repo
  command -v bd >/dev/null 2>&1 || die "bd is required (install Beads first)"

  local abs=""
  if [ -d "$target" ]; then
    abs="$(cd "$target" && pwd)"
  elif [ -d "$(dirname "$MAIN_ROOT")/$(basename "$MAIN_ROOT")-$target" ]; then
    abs="$(cd "$(dirname "$MAIN_ROOT")/$(basename "$MAIN_ROOT")-$target" && pwd)"
  elif [ -d "$MAIN_ROOT/$target" ]; then
    abs="$(cd "$MAIN_ROOT/$target" && pwd)"
  else
    die "worktree not found: $target"
  fi

  if command -v gortex >/dev/null 2>&1; then
    gortex untrack "$abs" --confirm >/dev/null 2>&1 || true
  fi
  if [ "$force" -eq 1 ]; then
    (cd "$MAIN_ROOT" && bd worktree remove "$abs" --force) \
      || die "bd worktree remove failed for $abs"
  elif [ -n "$merged_into" ]; then
    (cd "$MAIN_ROOT" && bd worktree remove "$abs" --merged-into "$merged_into") \
      || die "bd worktree remove failed for $abs"
  else
    (cd "$MAIN_ROOT" && bd worktree remove "$abs") \
      || die "bd worktree remove failed for $abs (merge the branch first with --merged-into main, or pass --force for a clean disposable worktree)"
  fi
  echo "removed worktree: $abs"
}

case "${1:-}" in
  create)
    shift
    create_worktree "$@"
    ;;
  remove)
    shift
    remove_worktree "$@"
    ;;
  info)
    command -v bd >/dev/null 2>&1 || die "bd is required (install Beads first)"
    git rev-parse --show-toplevel >/dev/null 2>&1 || die "not inside a Git repository"
    bd worktree info
    ;;
  list)
    command -v bd >/dev/null 2>&1 || die "bd is required (install Beads first)"
    repo_root >/dev/null
    bd worktree list
    ;;
  -h|--help|help|"")
    usage
    ;;
  *)
    echo "worktree: unknown command: $1" >&2
    usage >&2
    exit 2
    ;;
esac
