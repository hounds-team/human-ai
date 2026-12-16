# Human + AI

**静默执行：** Human + AI 默认不向用户叙述工具选择、常规重试或内部推理，只在需要决策、遇到阻塞、出现有用里程碑或完成交付时沟通。

**一个面向人类与编程代理协作的风险分级工程框架。**

[English](README.md) · [Русский](README.ru.md)

Human + AI 的目标不是让代理生成更多代码，而是让它以更少的无效探索、更清晰的边界和可验证的结果完成真实任务。

核心原则：

- 先交付最小但真实的用户结果；
- 规划、测试和审查的深度随不确定性和风险增加；
- 优先定位相关代码，而不是扫描整个仓库；
- 不要向人询问可以从代码中可靠获得的事实；
- 产品的核心差异化能力必须真实工作；
- 保留可检查的工程证据，但不保存模型的私有思维链；
- 只保留未来任务仍然有价值的长期项目上下文；
- 只有在真实失败可以被 eval 重现时，才增加新的流程规则。

框架提供五个 Agent Skills：

- `human-ai` — 核心规则、风险等级、任务路由与交付准则；
- `human-ai-setup` — 一次性仓库配置：AEL、Gortex、Beads、项目脚本与代理配置；
- `human-ai-build` — spec 模式、Task Brief（Definition of Ready）与实现；
- `human-ai-review` — 独立上下文审查；
- `human-ai-closeout` — 最终关卡、证据与持久上下文。

这五个 skills 可用于 Codex、Claude Code、Pi、Gemini CLI、OpenCode 和 MultiTool。

## 工作循环

```text
intent
  -> triage
  -> context
  -> task brief
  -> contract gate (interfaces & types first)
  -> build
  -> dev quality gates (fast native enforcement)
  -> verify
  -> simplify & deepen (code taste & anti-slop pass)
  -> independent pass when justified
  -> closeout
  -> durable context
  -> evals
```

并非每个任务都需要全部步骤。

## 任务等级

| 等级 | 典型任务 | 默认流程 |
|---|---|---|
| L0 Quick | 明确的局部修改 | 直接修改 + 定向检查 |
| L1 Ship | MVP、demo、小功能 | 简短 outcome + 垂直交付 + smoke/targeted 验证 |
| L2 Planned | 有明显歧义或跨模块影响 | Task Brief + 定向验证 + 独立审查 |
| L3 Guarded | 授权、多租户、支付、破坏性操作、敏感数据、高风险迁移 | 明确风险 + 风险驱动验证 + 独立审查 |

## L1 模式

```text
mode: demo | mvp | patch
validation: smoke | targeted | full
tests: none | targeted | required
```

## 上下文经济

优先：

```text
定位
-> 查看关系和影响范围
-> 阅读精确源码
-> 修改
-> 诊断改动区域
```

工具栈是标准配置，不是可选项：[AEL](https://ael.sh/) 用于架构与契约，[Gortex](https://gortex.dev/) 用于代码图，[Beads](https://github.com/gastownhall/beads)（`bd`）用于工作票据。`human-ai-setup` 会检查这些工具并配置到你的代理运行时。

## 确定性质量关卡 (Quality Gates) 与工作区隔离

- **确定性质量把关：** 采用原生 Rust 工具链（Ruff, Oxlint, rumdl 等），非零退出码即阻断流程，支持 `--fix` 自动修复；
- **Worktree 隔离：** 多 Agent 并发时遵循「1 个可写 Agent = 1 个独立 Git Worktree」，严禁在未提交的同一目录下冲突；
- **单一协调者集成：** 各分支通过确定性检查依次合入 `main`，消除 Agent 之间的无意义对话开销；
- **CLI 优先工具链：** 借助 Unix CLI、`--help` 和标准管道与外部工具交互，避免庞大 RPC/MCP 协议带来的上下文与 Token 浪费。

## 安装

安装程序会添加五个 Agent Skills：`human-ai`、`human-ai-setup`、`human-ai-build`、`human-ai-review`、`human-ai-closeout`。Bootstrap 会检查标准工具栈（`ael`、`gortex`、`bd`），缺少时给出安装命令并停止。

### Codex

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent codex --scope user
```

### Claude Code

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent claude --scope user
```

### Pi

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent pi --scope user
```

或：

```bash
pi install git:github.com/hounds-team/human-ai
```

### Gemini CLI

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent gemini --scope user
```

### OpenCode

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent opencode --scope user
```

### MultiTool

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent multitool --scope user
```

MultiTool 使用 OpenCode 格式的配置文件 `~/.config/gigatool/opencode.json`；安装程序会把五个 skills 放到 `~/.agents/skills` 和 `~/.claude/skills`，以便应用发现它们。调用核心 skill：`/human-ai`。

### 全部支持的代理

```bash
curl -fsSL https://raw.githubusercontent.com/hounds-team/human-ai/main/scripts/bootstrap.sh | bash -s -- --agent all --scope user
```

项目级安装请将 `--scope user` 改为 `--scope project`。

更多说明见 [docs/INSTALL.md](docs/INSTALL.md)。

## 原创性与引用

Human + AI 会研究公开的代理工程项目，但不会把它们当作模板。外部项目的文字、代理角色名称、目录结构和 workflow taxonomy 不应被直接复制。

[INSPIRATIONS.md](INSPIRATIONS.md) 记录了哪些公开思想影响了本框架，以及这些思想如何被重新设计为 Human + AI 自己的机制。

## 状态

**v0.8.1 — 早期版本，并且有意保持轻量。**
