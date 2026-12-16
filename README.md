# Human + AI

**Silent execution:** Human + AI keeps routine tool choice, retries, and internal deliberation out of user-visible output.

**A risk-scaled engineering framework for humans working with coding agents.**

[Русский](README.ru.md) · [简体中文](README.zh-CN.md)

Human + AI is for the point where giving an agent a task is easy, but keeping delivery fast, scoped, inspectable, and safe is not.

It provides five portable Agent Skills for coding agents:

- `human-ai` — core discipline, risk levels, task routing, and delivery rules;
- `human-ai-setup` — one-time repository setup: AEL, Gortex, Beads, project scripts, and agent config;
- `human-ai-build` — spec mode, Task Brief (Definition of Ready), and implementation;
- `human-ai-review` — independent fresh-context review;
- `human-ai-closeout` — final gates, evidence, and Durable Context.

The core skill:

- deliver the narrowest real user outcome;
- scale planning and review to uncertainty and risk;
- spend repository context deliberately;
- ask humans for decisions, not facts the code can answer;
- keep the differentiating product behavior real;
- leave inspectable evidence without storing private chain-of-thought;
- enforce interface contracts before code and eliminate shallow wrappers with a simplify pass;
- retain only project context that will matter again;
- turn repeated agent failures into evals before adding more policy.

The framework is runtime-neutral. The same five skills can be installed for Codex, Claude Code, Pi, Gemini CLI, OpenCode, and MultiTool.

## The operating loop

```text
intent
  -> triage
  -> context
  -> task brief
  -> contract gate (interfaces & types first)
  -> build
  -> quality gates (fast native enforcement)
  -> verify
  -> simplify & deepen (code taste & anti-slop pass)
  -> independent pass when justified
  -> closeout
  -> durable context
  -> evals
```

Not every task uses every step.

## Task levels

| Level | Typical work | Default process |
|---|---|---|
| L0 Quick | obvious local fix | direct edit + targeted check |
| L1 Ship | MVP, demo, narrow feature | compact outcome + vertical delivery + smoke/targeted verification |
| L2 Planned | ambiguity, cross-cutting behavior, meaningful trade-off | Task Brief + targeted verification + independent pass |
| L3 Guarded | authorization, tenancy, payments, destructive actions, sensitive data, risky migrations | explicit risk notes + risk-driven verification + independent pass |

Rigor scales by dimension. A task can need stronger security verification without needing a long planning document.

## Delivery profiles

For L1 work:

```text
mode: demo | mvp | patch
validation: smoke | targeted | full
tests: none | targeted | required
```

- `demo` — convincing primary flow; narrow mocks/fixtures are allowed at non-core edges.
- `mvp` — first usable end-to-end version; the default.
- `patch` — smallest change that fits the existing product.

## Context economy

Human + AI prefers:

```text
locate -> inspect relationships/impact -> read exact source -> edit -> diagnose
```

over repository-wide scanning.

The tool stack is canonical, not optional: [AEL](https://ael.sh/) for architecture and contracts, [Gortex](https://gortex.dev/) for the code graph, and [Beads](https://github.com/gastownhall/beads) (`bd`) for work tickets. `human-ai-setup` checks the binaries and wires them to your runtime.

## Dev Quality Gates

Human + AI adopts deterministic standards enforcement inspired by [Dev Quality Gates](https://github.com/mokevnin/dev-quality-gates):

- **Fast native toolchains first:** Sub-second Rust-native checks (Ruff, Oxlint, jactionlint, rumdl);
- **Enforcement over advice:** Non-zero exit codes fail the build; warnings are not ignored;
- **Agent self-correction:** Structured diagnostics and `--fix` let agents resolve syntax and style issues autonomously before human review.

## Worktree Isolation & CLI-First Tooling

Human + AI incorporates multi-agent coordination and tooling principles inspired by [Coloph Works & clx](https://github.com/golergka/coloph-works):

- **Worktree isolation:** 1 write-agent = 1 dedicated Git worktree. Parallel coding agents never share uncommitted state or collide in the same directory;
- **Single coordinator integration:** Branches merge sequentially into `main` through deterministic checks, avoiding peer-to-peer agent chatter;
- **CLI-first tooling:** Agents naturally read `--help` and inspect stdout. Deterministic project scripts and native CLIs beat bloated RPC/MCP protocols in token economy and reliability.

## Durable Context

For projects that benefit from cross-session context, Human + AI can use a small router under:

```text
.human-ai/context/INDEX.md
```

Initialize the skeleton from an installed skill or repository clone:

```bash
skills/human-ai/scripts/init-context.sh
```

The router should point to durable project facts, not duplicate the codebase.

## Run Ledger

Material work can record causal engineering events as JSONL: actors, actions, changed artifacts, evidence, status, and optional timing/token metrics.

Run Ledger records observable events. It does **not** store private chain-of-thought.

## Install

The installer adds five Agent Skills: `human-ai`, `human-ai-setup`, `human-ai-build`, `human-ai-review`, and `human-ai-closeout`. The bootstrap checks the canonical stack (`ael`, `gortex`, `bd`) and stops with installation commands when a required binary is missing.

### Codex

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent codex --scope user
```

Use:

```text
$human-ai Ship the first usable slice. mode: mvp.
```

### Claude Code

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent claude --scope user
```

Use:

```text
/human-ai Ship the first usable slice. mode: mvp.
```

### Pi

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent pi --scope user
```

Use:

```text
/skill:human-ai
```

Pi can also install the repository directly:

```bash
pi install git:github.com/hounds-team/human-ai
```

### Gemini CLI

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent gemini --scope user
```

Then reload/list skills in Gemini CLI.

### OpenCode

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent opencode --scope user
```

### MultiTool

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent multitool --scope user
```

MultiTool uses the OpenCode-format config at `~/.config/gigatool/opencode.json`; the installer puts the five skills in `~/.agents/skills` and `~/.claude/skills` so the app discovers them. Use `/human-ai` to invoke the core skill.

### All supported agents

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent all --scope user
```

For project-local installation replace `--scope user` with `--scope project`.

See [Installation](docs/INSTALL.md).

## Repository map

```text
MANIFESTO.md                 principles
FRAMEWORK.md                 operating model
FAQ.md                       common questions
INSPIRATIONS.md              attribution and originality boundary
NOTICE.md                    third-party notice
AGENTS.md                    maintenance rules for this repository
skills/human-ai/             core Agent Skill: discipline, references, templates, and scripts
skills/human-ai-setup/       one-time repository setup orchestrator
skills/human-ai-build/       build and spec-mode orchestrator
skills/human-ai-review/      independent review orchestrator
skills/human-ai-closeout/    closeout orchestrator
scripts/                     installer, preflight, and release checks
docs/INSTALL.md              installation details
```

## Originality and attribution

Human + AI is an original synthesis. We study public agent-engineering projects, but external work is treated as inspiration rather than a template.

We do not copy their prose, agent definitions, directory layouts, or workflow taxonomies by default. If third-party code or substantial text is ever incorporated, it must be identified with its required license and attribution.

See [INSPIRATIONS.md](INSPIRATIONS.md) and [NOTICE.md](NOTICE.md).

## Status

**v0.8.1 — early and intentionally lightweight.**

The framework should earn new complexity from observed failures, not from a desire to look complete.
