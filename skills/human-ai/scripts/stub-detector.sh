#!/usr/bin/env bash
# Human + AI stub detector. Scans added diff lines for placeholder implementation and fails on matches.
# Env: HUMAN_AI_BASE (diff base), HUMAN_AI_BOUNDARY (allowed path prefixes, comma or newline),
#      HUMAN_AI_ALLOWED_STUBS (JSON array [{path, symbol, reason}]), HUMAN_AI_TICKET (Beads id),
#      HUMAN_AI_ROOT (repository root).
set -euo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${HUMAN_AI_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
cd "$ROOT"

if ! command -v python3 >/dev/null 2>&1; then
  echo "stub-detector: python3 is required" >&2
  exit 2
fi

HUMAN_AI_ROOT="$ROOT" HUMAN_AI_SELF_DIR="$SELF_DIR" python3 - <<'PY'
import json
import os
import re
import subprocess
import sys

ROOT = os.environ["HUMAN_AI_ROOT"]
SELF_DIR = os.environ["HUMAN_AI_SELF_DIR"]
EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

EXCLUDED_PATH = re.compile(
    r"(^|/)(vendor|node_modules|dist|build|generated|coverage|__generated__|\.git)(/|$)"
    r"|\.min\.(js|css)$"
    r"|(package-lock\.json|pnpm-lock\.yaml|yarn\.lock|Cargo\.lock|poetry\.lock)$"
)
CODE_EXT = {
    ".js", ".jsx", ".ts", ".tsx", ".mjs", ".cjs", ".rs", ".py", ".go",
    ".java", ".kt", ".kts", ".swift", ".cs", ".rb", ".php", ".c", ".cc",
    ".cpp", ".h", ".hpp", ".m", ".mm", ".scala",
}
TEST_PATH = re.compile(r"(^|/)(tests?|__tests__|spec)/|\.(test|spec)\.[A-Za-z0-9]+$")


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, cwd=ROOT)


def resolve_base():
    base = os.environ.get("HUMAN_AI_BASE", "").strip()
    if base:
        return base
    for ref in ("origin/main", "main", "origin/master", "master"):
        p = git("merge-base", "HEAD", ref)
        if p.returncode == 0 and p.stdout.strip():
            return p.stdout.strip()
    if git("rev-parse", "HEAD~1").returncode == 0:
        return "HEAD~1"
    return EMPTY_TREE


def parse_list(value):
    if isinstance(value, list):
        return [str(v).strip() for v in value if str(v).strip()]
    if isinstance(value, str):
        return [v.strip() for v in re.split(r"[,\n]+", value) if v.strip()]
    return []


def read_ticket_meta():
    ticket = os.environ.get("HUMAN_AI_TICKET", "").strip()
    if not ticket:
        return {}
    helper = os.path.join(SELF_DIR, "beads_meta")
    if not os.path.isfile(helper):
        helper = os.path.join(SELF_DIR, "beads_meta.py")
    if not os.path.isfile(helper):
        return {}
    env = dict(os.environ, BD_JSON_ENVELOPE="1")
    p = subprocess.run(
        [sys.executable, helper, ticket], capture_output=True, text=True, cwd=ROOT, env=env
    )
    if p.returncode != 0:
        print(f"stub-detector: cannot read ticket {ticket}: {p.stderr.strip()}", file=sys.stderr)
        return {}
    try:
        return json.loads(p.stdout).get("human_ai") or {}
    except json.JSONDecodeError:
        return {}


human_ai = read_ticket_meta()

boundary = parse_list(os.environ.get("HUMAN_AI_BOUNDARY", "")) or parse_list(
    human_ai.get("boundary", [])
)

allow_raw = os.environ.get("HUMAN_AI_ALLOWED_STUBS", "").strip()
if allow_raw:
    try:
        allowed = json.loads(allow_raw)
    except json.JSONDecodeError:
        print("stub-detector: HUMAN_AI_ALLOWED_STUBS is not valid JSON", file=sys.stderr)
        sys.exit(2)
else:
    allowed = human_ai.get("allowed_stubs") or []
if not isinstance(allowed, list):
    allowed = []


def in_boundary(path):
    if not boundary:
        return True
    for prefix in boundary:
        p = prefix.rstrip("/")
        if p in (".", "") or path == p or path.startswith(p + "/"):
            return True
    return False


def is_allowed(path, symbol, context_lines):
    for item in allowed:
        if not isinstance(item, dict):
            continue
        apath = str(item.get("path", "")).rstrip("/")
        if not apath:
            continue
        if not (path == apath or path.startswith(apath + "/")):
            continue
        symbol_name = str(item.get("symbol", "")).strip()
        if not symbol_name:
            return True
        if symbol and symbol == symbol_name:
            return True
        if any(symbol_name in line for line in context_lines):
            return True
    return False


FUNC_DECL = re.compile(
    r"^\s*(?:export\s+)?(?:default\s+)?(?:public\s+|private\s+|protected\s+|static\s+|async\s+)*"
    r"(?:function\s+([A-Za-z_$][\w$]*)\b"
    r"|(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:async\s*)?(?:\([^)]*\)|[A-Za-z_$][\w$]*)\s*=>"
    r"|def\s+([A-Za-z_]\w*)\s*\([^)]*\)\s*(?:->\s*[^:]+)?:"
    r"|(?:pub\s+)?(?:async\s+)?fn\s+([A-Za-z_]\w*)\s*[<(]"
    r"|func\s+(?:\([^)]*\)\s*)?([A-Za-z_]\w*)\s*\("
    r"|(?:public|private|protected)\s+(?:static\s+)?[\w<>\[\]]+\s+([A-Za-z_]\w*)\s*\([^)]*\)\s*\{)"
)
TRIVIAL_BODY = re.compile(
    r"^\s*(?:return\s+(?:null|undefined|None|nil|\[\]|\{\}|true|false|0|''|\"\");?"
    r"|pass|\.\.\.)\s*;?\s*$"
)

GENERIC_PATTERNS = [
    (re.compile(r"\b(TODO|FIXME|XXX|HACK)\b"), "marker TODO/FIXME/XXX/HACK"),
    (re.compile(r"(?i)\bnot\s+implemented\b|\bcoming\s+soon\b"), "placeholder text"),
]

JS_PATTERNS = [
    (re.compile(r"throw\s+new\s+Error\(\s*['\"`][^'\"`]*(?:not\s+implemented|todo)", re.I), "throw not implemented"),
]
RUST_PATTERNS = [
    (re.compile(r"\b(?:unimplemented|todo)!\s*\("), "Rust unimplemented!/todo!()"),
    (re.compile(r"panic!\(\s*\"[^\"]*not\s+implemented", re.I), "panic! not implemented"),
]
PY_PATTERNS = [
    (re.compile(r"raise\s+NotImplementedError"), "Python NotImplementedError"),
]
GO_PATTERNS = [
    (re.compile(r"panic\(\s*\"[^\"]*not\s+implemented", re.I), "Go panic not implemented"),
    (re.compile(r"errors\.New\(\s*\"[^\"]*not\s+implemented", re.I), "Go errors.New not implemented"),
]
JVM_PATTERNS = [
    (re.compile(r"\bTODO\(\s*\)"), "TODO()"),
    (re.compile(r"UnsupportedOperationException"), "UnsupportedOperationException"),
]
MOCK_PATTERNS = [
    (re.compile(r"\b(?:jest|vi)\.mock\s*\("), "mock outside test code"),
    (re.compile(r"unittest\.mock|mock\.patch\s*\("), "mock outside test code"),
]

base = resolve_base()
diff = git("diff", "--unified=0", "--no-color", "--diff-filter=ACMR", base, "--", ".")
if diff.returncode != 0:
    print(f"stub-detector: git diff failed: {diff.stderr.strip()}", file=sys.stderr)
    sys.exit(2)

# Group added lines into per-file hunks: {path: [[(lineno, text), ...], ...]}
file_hunks = {}
current_file = None
current_hunk = []
new_line = None


def commit_hunk():
    global current_hunk
    if current_file is not None and current_hunk:
        file_hunks.setdefault(current_file, []).append(current_hunk)
    current_hunk = []


for raw in diff.stdout.splitlines():
    if raw.startswith("+++ b/"):
        commit_hunk()
        current_file = raw[6:]
        new_line = None
        continue
    if raw.startswith("+++ "):
        commit_hunk()
        current_file = None
        new_line = None
        continue
    if raw.startswith("@@") and current_file is not None:
        commit_hunk()
        m = re.match(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@", raw)
        new_line = int(m.group(1)) if m else None
        continue
    if raw.startswith("+") and not raw.startswith("+++") and current_file is not None and new_line is not None:
        current_hunk.append((new_line, raw[1:]))
        new_line += 1

commit_hunk()


def patterns_for(path):
    ext = os.path.splitext(path)[1].lower()
    if ext in (".js", ".jsx", ".ts", ".tsx", ".mjs", ".cjs"):
        return JS_PATTERNS
    if ext == ".rs":
        return RUST_PATTERNS
    if ext == ".py":
        return PY_PATTERNS
    if ext == ".go":
        return GO_PATTERNS
    if ext in (".java", ".kt", ".kts", ".swift", ".cs"):
        return JVM_PATTERNS
    return []


def scan_body(decl_text, hunk, index):
    """Find an empty or trivial one-line body after a function declaration."""
    inline = re.search(r"\{\s*\}", decl_text)
    if inline:
        return "empty function body"
    inline_trivial = re.search(r"\{[^{}]*\b(?:return\s+(?:null|undefined|None|nil|\[\]|\{\}|true|false|0|''|\"\");?|pass|\.\.\.)\s*;?\s*\}", decl_text)
    if inline_trivial:
        return "trivial function body"
    rest = hunk[index + 1:]
    if not rest:
        return None
    first = rest[0][1].strip()
    if first in ("}", "{ }") or first == "}":
        return "empty function body"
    if first == "{":
        rest = rest[1:]
        if not rest:
            return "empty function body"
        first = rest[0][1].strip()
    if first == "}":
        return "empty function body"
    if TRIVIAL_BODY.match(first):
        after = rest[1][1].strip() if len(rest) > 1 else "}"
        if after in ("}", "};") or after == "" or after.startswith("}") or after == ";":
            return "trivial function body"
    return None


findings = []
for path, hunks in sorted(file_hunks.items()):
    if os.path.splitext(path)[1].lower() not in CODE_EXT:
        continue
    if EXCLUDED_PATH.search(path):
        continue
    if not in_boundary(path):
        continue
    for hunk in hunks:
        context_lines = [t for _, t in hunk]
        if is_allowed(path, "", context_lines):
            continue
        for index, (lineno, text) in enumerate(hunk):
            if not text.strip():
                continue
            matched = False
            for regex, label in GENERIC_PATTERNS:
                if regex.search(text):
                    findings.append((path, lineno, label, text.strip()))
                    matched = True
                    break
            if matched:
                continue
            for regex, label in patterns_for(path):
                if regex.search(text):
                    findings.append((path, lineno, label, text.strip()))
                    matched = True
                    break
            if matched:
                continue
            if not TEST_PATH.search(path):
                for regex, label in MOCK_PATTERNS:
                    if regex.search(text):
                        findings.append((path, lineno, label, text.strip()))
                        matched = True
                        break
            if matched:
                continue
            m = FUNC_DECL.match(text)
            if m:
                symbol = next((g for g in m.groups() if g), "")
                if symbol and not is_allowed(path, symbol, context_lines):
                    issue = scan_body(text, hunk, index)
                    if issue:
                        findings.append((path, lineno, issue, text.strip()))

unique = []
seen = set()
for item in findings:
    key = (item[0], item[1], item[2])
    if key not in seen:
        seen.add(key)
        unique.append(item)

if unique:
    for path, lineno, label, text in unique:
        print(f"{path}:{lineno}: {label} :: {text[:120]}")
    print("stub detector failed: replace placeholders or declare allowed_stubs with a reason", file=sys.stderr)
    sys.exit(1)

print("stub detector passed")
PY
