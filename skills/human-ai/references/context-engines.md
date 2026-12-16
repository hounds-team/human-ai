# Context engines

Gortex is the canonical context engine of Human + AI. It reduces the cost of understanding a repository before raw source is loaded.

## Capabilities mapped to Gortex commands

### Locate

`gortex explore` — find the symbols and files that own a concept, flow, or change surface.

### Relate

`gortex relations` — show relevant structural edges: callers, callees, imports, implementations, ownership, or dependencies.

### Impact

`gortex impact` — estimate the surface directly affected by a proposed change before an edit.

### Diagnose

`gortex analyze` — inspect the changed symbols after edits for structural problems, missing co-changes, broken contracts, or suspicious dead paths.

## Setup

The `human-ai-setup` skill installs and initializes Gortex for the project. It runs:

```bash
gortex install
gortex init
```

After initialization the graph is served by the Gortex runtime; a project does not rebuild it by hand.

## Usage rule

Choose the cheapest reliable operation that answers the next unresolved question. Gortex capabilities are conditional, not a checklist.

If the exact file and symbol are already known, read the current source directly. Use `gortex relations` or `gortex impact` only when dependency uncertainty can change the implementation or verification plan. Use `gortex analyze` only when a concrete post-change risk justifies it.

A healthy path often looks like:

```text
localize if needed -> read exact source -> edit -> verify
```

Add relationship, impact, or diagnostic queries only when they close a specific uncertainty. Do not run them merely because the capability exists.

## Compression rule

When the graph is available and fresh, one graph query replaces a batch of raw reads: up to eight raw file reads of the same surface. When a question would otherwise need more than that, query the graph first.

## Freshness rule

The graph is navigation and compression, not authority.

Trust the graph when it was built from the current `HEAD` or the runtime serves it through a live overlay. If the graph may be stale, or the change sits on an L3 boundary, verify the exact current source or configuration before changing it.

## Runtime mapping

When the runtime renames or wraps Gortex tools, inspect the mounted tool schema once and use the actual callable name. Do not spend user-visible output narrating tool-name mapping. On a schema error, correct the call once; repeated schema confusion is a signal to change approach or surface an integration problem.

## Architecture guards

If a project already defines Gortex architecture or co-change guards, treat them as project contracts. Do not invent a large guard system merely because the tool supports it.
