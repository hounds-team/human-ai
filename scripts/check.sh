#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "[1/5] shell syntax"
for f in scripts/*.sh skills/*/scripts/*.sh; do
  bash -n "$f"
done

echo "[2/5] skill validation"
if command -v skills-ref >/dev/null 2>&1; then
  for d in skills/*/; do
    skills-ref validate "$d"
  done
else
  echo "skills-ref not installed; skipping spec validator"
fi

echo "[3/5] markdown links and originality guard"
python3 - <<'PY'
from pathlib import Path
import re, sys
root=Path('.').resolve()
errors=[]

for skill_md in sorted(root.glob('skills/*/SKILL.md')):
    lines=skill_md.read_text(encoding='utf-8').splitlines()
    if not lines or lines[0].strip() != '---':
        errors.append(f'{skill_md}: missing YAML front matter')
        continue
    try:
        end=next(i for i, line in enumerate(lines[1:], start=1) if line.strip() == '---')
    except StopIteration:
        errors.append(f'{skill_md}: unterminated YAML front matter')
        continue
    front='\n'.join(lines[1:end])
    name_match=re.search(r'^name:\s*(\S+)\s*$', front, re.M)
    if not name_match:
        errors.append(f'{skill_md}: missing front matter name')
    elif name_match.group(1) != skill_md.parent.name:
        errors.append(f'{skill_md}: name {name_match.group(1)!r} does not match directory {skill_md.parent.name!r}')
    if not re.search(r'^description:\s*\S', front, re.M):
        errors.append(f'{skill_md}: missing front matter description')
link_re=re.compile(r'\[[^\]]+\]\(([^)]+)\)')
for md in root.rglob('*.md'):
    text=md.read_text(encoding='utf-8')
    for raw in link_re.findall(text):
        target=raw.strip().split('#',1)[0]
        if not target or target.startswith(('http://','https://','mailto:','#')):
            continue
        p=(md.parent/target).resolve()
        try:
            p.relative_to(root)
        except ValueError:
            errors.append(f'{md}: link escapes repo: {raw}')
            continue
        if not p.exists():
            errors.append(f'{md}: missing link target: {raw}')

# Terms from retired/internal or external workflow structures should not leak into canonical policy.
# INSPIRATIONS.md is intentionally allowed to name referenced concepts for attribution.
blocked=[
    'founder-mvp',
    'work/completed/',
]
for p in root.rglob('*'):
    if not p.is_file() or p.name in {'INSPIRATIONS.md'} or p.as_posix().endswith('/scripts/check.sh') or '.git' in p.parts:
        continue
    try: text=p.read_text(encoding='utf-8')
    except UnicodeDecodeError: continue
    low=text.lower()
    for term in blocked:
        if term.lower() in low:
            errors.append(f'{p}: retired/external structure term found: {term}')

if errors:
    print('\n'.join(errors))
    sys.exit(1)
print('markdown/originality checks passed')
PY

echo "[4/5] installation matrix"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/human-ai-check.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/home" "$TMP/project"
skills=(human-ai human-ai-setup human-ai-build human-ai-review human-ai-closeout)
for agent in codex claude pi gemini opencode all; do
  case "$agent" in
    claude) dests=("$TMP/home/.claude/skills" "$TMP/project/.claude/skills") ;;
    all) dests=("$TMP/home/.agents/skills" "$TMP/home/.claude/skills" "$TMP/project/.agents/skills" "$TMP/project/.claude/skills") ;;
    *) dests=("$TMP/home/.agents/skills" "$TMP/project/.agents/skills") ;;
  esac
  HOME="$TMP/home" ./scripts/install.sh --agent "$agent" --scope user >/dev/null
  ./scripts/install.sh --agent "$agent" --scope project --project-dir "$TMP/project" >/dev/null
  for dest in "${dests[@]}"; do
    for skill in "${skills[@]}"; do
      test -f "$dest/$skill/SKILL.md"
    done
  done
  HOME="$TMP/home" ./scripts/uninstall.sh --agent "$agent" --scope user >/dev/null
  ./scripts/uninstall.sh --agent "$agent" --scope project --project-dir "$TMP/project" >/dev/null
  for dest in "${dests[@]}"; do
    for skill in "${skills[@]}"; do
      test ! -e "$dest/$skill"
    done
  done
done

echo "[5/5] bundled context initializer and project check template"
"$ROOT/skills/human-ai/scripts/init-context.sh" "$TMP/project" >/dev/null
test -f "$TMP/project/.human-ai/context/INDEX.md"
for script in project-check.sh stub-detector.sh factory.sh verify-ticket.sh verify-brief.sh gate-self-test.sh verify-agent-config.sh; do
  test -x "$ROOT/skills/human-ai/scripts/$script"
done
test -f "$ROOT/skills/human-ai/references/task-brief-template.md"
test -x "$ROOT/scripts/preflight.sh"
if bash "$ROOT/skills/human-ai/scripts/verify-agent-config.sh" --runtime cursor --root "$TMP/project" >/dev/null 2>&1; then
  echo "verify-agent-config.sh accepted an unsupported runtime" >&2
  exit 1
fi
rc=0
bash "$ROOT/skills/human-ai/scripts/verify-agent-config.sh" --runtime cursor --root "$TMP/project" >/dev/null 2>&1 || rc=$?
test "$rc" -eq 2
test -f "$ROOT/skills/human-ai/scripts/factory.yaml"
python3 -c 'import ast, pathlib; ast.parse(pathlib.Path("skills/human-ai/scripts/beads_meta").read_text())'
grep -q "stub-detector" "$ROOT/skills/human-ai/scripts/project-check.sh"
bash "$ROOT/skills/human-ai/scripts/gate-self-test.sh" >/dev/null
test -f "$ROOT/skills/human-ai-setup/SKILL.md"
test -f "$ROOT/skills/human-ai-build/SKILL.md"
test -f "$ROOT/skills/human-ai-review/SKILL.md"
test -f "$ROOT/skills/human-ai-closeout/SKILL.md"

echo "Human + AI checks passed."
