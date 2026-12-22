#!/usr/bin/env bash
# Human + AI gate self-test. Proves in a throwaway git repository that the
# stub detector, the observable verifier, and the factory budget gate fire on
# defects and pass on clean work. Run from anywhere:
#   bash scripts/gate-self-test.sh
set -euo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/human-ai-gates.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

REPO="$TMP/repo"
mkdir -p "$REPO/scripts" "$REPO/src" "$REPO/bin"
cp "$SELF_DIR/stub-detector.sh" "$REPO/scripts/"
cp "$SELF_DIR/verify-ticket.sh" "$REPO/scripts/"
cp "$SELF_DIR/factory.sh" "$REPO/scripts/"
cp "$SELF_DIR/beads_meta" "$REPO/scripts/"
FACTORY_YAML="$SELF_DIR/factory.yaml"
if [ ! -f "$FACTORY_YAML" ]; then
  FACTORY_YAML="$SELF_DIR/../.human-ai/factory.yaml"
fi
if [ ! -f "$FACTORY_YAML" ]; then
  echo "gate-self-test: factory.yaml not found next to the scripts or in .human-ai/" >&2
  exit 1
fi
cp "$FACTORY_YAML" "$REPO/scripts/factory.yaml"
cp "$SELF_DIR/verify-brief.sh" "$REPO/scripts/"
chmod +x "$REPO/scripts/stub-detector.sh" "$REPO/scripts/verify-ticket.sh" "$REPO/scripts/factory.sh" "$REPO/scripts/beads_meta" "$REPO/scripts/verify-brief.sh"

cat > "$REPO/bin/bd" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if [ "${1:-}" = "show" ]; then
  if [ -n "${FAKE_TICKET_JSON:-}" ] && [ -f "${FAKE_TICKET_JSON}" ]; then
    cat "${FAKE_TICKET_JSON}"
    exit 0
  fi
  echo '[]'
  exit 0
fi
echo "fake bd: unsupported call" >&2
exit 2
SH
chmod +x "$REPO/bin/bd"

cd "$REPO"
git init -q .
git config user.name "Gate Self Test"
git config user.email "gate-self-test@example.invalid"
printf 'export const clean = (value: number) => value + 1;\n' > src/clean.ts
printf '{"name":"gate-self-test","version":"0.0.0"}\n' > package.json
git add -A
git commit -qm "base"
git branch -M main
git checkout -qb ticket

pass() { echo "  ok: $1"; }
fail() { echo "  FAIL: $1" >&2; exit 1; }

echo "gate-self-test: stub detector"
run_detector() {
  set +e
  OUT="$(HUMAN_AI_ROOT="$REPO" HUMAN_AI_SELF_DIR="$REPO/scripts" bash "$REPO/scripts/stub-detector.sh" 2>&1)"
  RC=$?
  set -e
}
expect_rc() {
  local want="$1" label="$2"
  if [ "$RC" -ne "$want" ]; then
    echo "$OUT" >&2
    fail "$label: expected exit $want, got $RC"
  fi
  pass "$label"
}

run_detector
expect_rc 0 "clean diff passes"

printf 'export function todo() {\n  // TODO: implement later\n  return 1;\n}\n' > src/a.ts
git add -A && git commit -qm "todo"
run_detector
expect_rc 1 "TODO comment fails"

printf 'export function notReady(): never {\n  throw new Error("not implemented");\n}\n' > src/a.ts
git add -A && git commit -qm "not implemented"
run_detector
expect_rc 1 "throw not implemented fails"

printf 'export function stub() {\n  return null;\n}\n' > src/a.ts
git add -A && git commit -qm "trivial return"
run_detector
expect_rc 1 "trivial return null fails"

printf 'export function empty() {\n}\n' > src/a.ts
git add -A && git commit -qm "empty body"
run_detector
expect_rc 1 "empty function body fails"

HUMAN_AI_ALLOWED_STUBS='[{"path":"src/a.ts","symbol":"empty","reason":"explicit contract stub for demo edge"}]' run_detector
expect_rc 0 "allowlisted stub passes"

rm -f src/a.ts
git rm -q --cached src/a.ts 2>/dev/null || true
printf 'export const pretty = (value: number) => value + 2;\n' > src/clean.ts
run_detector
expect_rc 0 "clean edit passes"

HUMAN_AI_BOUNDARY="src/clean.ts" HUMAN_AI_ALLOWED_STUBS='' run_detector
expect_rc 0 "change outside Boundary is ignored"

echo "gate-self-test: observable verifier"
mkdir -p "$TMP/tickets"
cat > "$TMP/tickets/pass.json" <<'JSON'
[{"id":"t-1","title":"pass","status":"open","metadata":{"human_ai":{"level":"L0","observable":[{"cmd":"true","expect_exit":0}],"evidence":["scripts/verify-ticket.sh"]}}}]
JSON
cat > "$TMP/tickets/fail.json" <<'JSON'
[{"id":"t-2","title":"fail","status":"open","metadata":{"human_ai":{"level":"L0","observable":[{"cmd":"false","expect_exit":0}],"evidence":["scripts/verify-ticket.sh"]}}}]
JSON
run_verify() {
  local ticket="$1" wanted="$2" label="$3"
  set +e
  OUT="$(PATH="$REPO/bin:$PATH" FAKE_TICKET_JSON="$ticket" bash "$REPO/scripts/verify-ticket.sh" "$wanted" 2>&1)"
  RC=$?
  set -e
}
run_verify "$TMP/tickets/pass.json" t-1 "observable pass ticket"
expect_rc 0 "observable command with matching exit passes"
test -f "$REPO/.human-ai/runs/t-1/evidence/observable.json" || fail "evidence file was not written"
pass "observable evidence written"
run_verify "$TMP/tickets/fail.json" t-2 "observable fail ticket"
expect_rc 1 "observable command with mismatched exit fails"

echo "gate-self-test: factory budget gate"
cat > "$TMP/tickets/budget.json" <<'JSON'
[{"id":"t-3","title":"budget","status":"in_progress","metadata":{"human_ai":{"level":"L0","mode":"mvp","boundary":"src/","observable":"true","evidence":"scripts/verify-ticket.sh","ael_change":"none"}}}]
JSON
mkdir -p src/sub
printf 'export const one = 1;\n' > src/one.ts
printf 'export const two = 2;\n' > src/sub/two.ts
git add -A && git commit -qm "two files for budget"
set +e
OUT="$(PATH="$REPO/bin:$PATH" FAKE_TICKET_JSON="$TMP/tickets/budget.json" HUMAN_AI_ROOT="$REPO" HUMAN_AI_SELF_DIR="$REPO/scripts" bash "$REPO/scripts/factory.sh" gate t-3 budget 2>&1)"
RC=$?
set -e
if [ "$RC" -ne 2 ]; then
  echo "$OUT" >&2
  fail "L0 budget with two files: expected exit 2, got $RC"
fi
pass "L0 budget overrun fails"

cat > "$TMP/tickets/budget-ok.json" <<'JSON'
[{"id":"t-3","title":"budget","status":"in_progress","metadata":{"human_ai":{"level":"L0","mode":"mvp","boundary":"src/","observable":"true","evidence":"scripts/verify-ticket.sh","ael_change":"none","budget_exception":"two files are one cohesive change"}}}]
JSON
set +e
OUT="$(PATH="$REPO/bin:$PATH" FAKE_TICKET_JSON="$TMP/tickets/budget-ok.json" HUMAN_AI_ROOT="$REPO" HUMAN_AI_SELF_DIR="$REPO/scripts" bash "$REPO/scripts/factory.sh" gate t-3 budget 2>&1)"
RC=$?
set -e
expect_rc 0 "budget_exception covers overrun"

echo "gate-self-test: readiness gate"
cat > "$TMP/brief.md" <<'MD'
# Task Brief

- **Outcome**: Countdown timer reaches zero and shows the finished state
- **Level**: L1
- **Mode**: mvp
- **Observable**: bash scripts/check.sh
- **Boundary**: no backend changes
- **Constraints**: none
- **Acceptance**: the finished state is visible when the timer reaches zero
- **Evidence**: scripts/check.sh
- **AEL change**: none
- **Open choices**: none

## Readiness checklist

- [x] Outcome is one observable change; there is no hidden scope.
- [x] Observable is an executable command (or a checkable command list), not a sentence.
- [x] Boundary names what is out of scope (L0: `none` with a reason is enough).
- [x] Constraints and safety rules are recorded.
- [x] Open choices are resolved with the human or marked `none`.
- [x] Acceptance and Evidence are concrete and resolvable.
- [x] AEL change is declared (`none` or the affected contract and R0-R4).
- [x] Level and Mode are set; scope over the level budget has a `budget_exception`.
- [x] Dependencies and preconditions are named or marked `none`.
MD
run_brief() {
  set +e
  OUT="$(bash "$REPO/scripts/verify-brief.sh" --file "$TMP/brief.md" 2>&1)"
  RC=$?
  set -e
}
edit_brief() {
  python3 - "$TMP/brief.md" "$1" "$2" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
path.write_text(path.read_text(encoding="utf-8").replace(sys.argv[2], sys.argv[3]))
PY
}

run_brief
expect_rc 0 "complete markdown brief passes readiness gate"

edit_brief "bash scripts/check.sh" "the feature works"
run_brief
expect_rc 1 "non-executable Observable fails readiness gate"
edit_brief "the feature works" "bash scripts/check.sh"

edit_brief "- [x] Dependencies and preconditions" "- [ ] Dependencies and preconditions"
run_brief
expect_rc 1 "open checklist item fails readiness gate"
edit_brief "- [ ] Dependencies and preconditions" "- [x] Dependencies and preconditions"

edit_brief "- **Open choices**: none" "- **Open choices**: choose local or remote storage"
run_brief
expect_rc 1 "unresolved Open choices fails readiness gate"

cat > "$TMP/tickets/ready-bad.json" <<'JSON'
[{"id":"t-4","title":"ready ticket","status":"open","acceptance_criteria":"scripts/check.sh exits 0","metadata":{"human_ai":{"level":"L2","mode":"mvp","boundary":"src/","observable":"true","evidence":"scripts/verify-ticket.sh","ael_change":"none","constraints":"none","open_choices":"choose local or remote storage"}}}]
JSON
cat > "$TMP/tickets/ready-ok.json" <<'JSON'
[{"id":"t-4","title":"ready ticket","status":"open","acceptance_criteria":"scripts/check.sh exits 0","metadata":{"human_ai":{"level":"L2","mode":"mvp","boundary":"src/","observable":"true","evidence":"scripts/verify-ticket.sh","ael_change":"none","constraints":"none","open_choices":"none"}}}]
JSON
run_gate_ready() {
  local ticket="$1"
  set +e
  OUT="$(PATH="$REPO/bin:$PATH" FAKE_TICKET_JSON="$ticket" HUMAN_AI_ROOT="$REPO" HUMAN_AI_SELF_DIR="$REPO/scripts" bash "$REPO/scripts/factory.sh" gate t-4 ready 2>&1)"
  RC=$?
  set -e
}
run_gate_ready "$TMP/tickets/ready-bad.json"
expect_rc 1 "ticket with unresolved Open choices fails ready gate"
run_gate_ready "$TMP/tickets/ready-ok.json"
expect_rc 0 "complete ticket passes ready gate"
test -f "$REPO/.human-ai/runs/t-4/evidence/ready.json" || fail "ready gate evidence was not written"
pass "ready gate evidence written"

echo "gate-self-test: setup preflight (Eval A)"
PREFLIGHT="$SELF_DIR/preflight.sh"
if [ ! -f "$PREFLIGHT" ]; then
  PREFLIGHT="$SELF_DIR/../../../scripts/preflight.sh"
fi
if [ -f "$PREFLIGHT" ]; then
  mkdir -p "$TMP/emptybin"
  set +e
  OUT="$(PATH="$TMP/emptybin" /bin/bash "$PREFLIGHT" 2>&1)"
  RC=$?
  set -e
  expect_rc 1 "missing ael/gortex/bd stops setup preflight"
  for tool in ael gortex bd; do
    case "$OUT" in
      *"Missing required tool '$tool'"*) ;;
      *) fail "preflight output does not name missing $tool";;
    esac
  done
  pass "preflight prints the install hint for each missing tool"
else
  echo "  skip: preflight.sh not bundled in this project"
fi

echo "gate-self-test: AEL approval gate"
cat > "$TMP/tickets/ael.json" <<'JSON'
[{"id":"t-5","title":"ael approval","status":"in_progress","metadata":{"human_ai":{"level":"L1","mode":"mvp","boundary":"src/","observable":"true","evidence":"scripts/verify-ticket.sh","ael_change":"R1","open_choices":"none"}}}]
JSON
cat > "$REPO/bin/ael" <<'SH'
#!/usr/bin/env bash
if [ "${1:-}" = "check" ] && [ "${2:-}" = "--strict" ]; then
  case " $* " in
    *" --allow-spec-edit "*) echo "ael check accepted approved spec"; exit 0 ;;
    *) echo "spec/readonly: .ael differs from base" >&2; exit 3 ;;
  esac
fi
echo "fake ael: unsupported call" >&2
exit 2
SH
chmod +x "$REPO/bin/ael"
mkdir -p "$REPO/.ael"
printf 'decision {\n    title = "Approval test"\n}\n' > "$REPO/.ael/approval.k"
run_gate_ael() {
  set +e
  OUT="$(PATH="$REPO/bin:$PATH" FAKE_TICKET_JSON="$TMP/tickets/ael.json" HUMAN_AI_ROOT="$REPO" HUMAN_AI_SELF_DIR="$REPO/scripts" bash "$REPO/scripts/factory.sh" gate t-5 ael 2>&1)"
  RC=$?
  set -e
}
run_gate_ael
expect_rc 3 "unapproved .ael diff fails the ael gate"
PATH="$REPO/bin:$PATH" FAKE_TICKET_JSON="$TMP/tickets/ael.json" HUMAN_AI_ROOT="$REPO" HUMAN_AI_SELF_DIR="$REPO/scripts" bash "$REPO/scripts/factory.sh" approve-ael t-5 >/dev/null
test -f "$REPO/.human-ai/runs/t-5/ael-approval.json" || fail "AEL approval record was not written"
pass "human approval record written"
run_gate_ael
expect_rc 0 "approved .ael diff passes the ael gate"
printf '\n// second edit\n' >> "$REPO/.ael/approval.k"
run_gate_ael
expect_rc 3 "changed .ael content invalidates the approval"

if [ -f "$SELF_DIR/project-check.sh" ]; then
  grep -q "stub-detector" "$SELF_DIR/project-check.sh" || fail "project-check.sh does not call stub-detector"
  pass "project-check.sh wires stub-detector"
fi

echo "gate self-test passed"
