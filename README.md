# Skills by IdleSync

A collection of [agent skills](https://skills.sh) — modular instructions that extend Claude Code (and other compatible agents) with domain-specific workflows. Skills are packaged folders an agent loads on demand; see [Anthropic's skills documentation](https://docs.claude.com/en/docs/agents-and-tools/agent-skills/overview) for the format and how loading works.

## Available skills

### codebase-deep-audit

A deterministic, project-type-aware audit of an entire repository that produces a 0-100 score and a prioritized fix list — no nitpicks, no style opinions, no "consider..." hedging. The skill detects the project type first (frontend, backend, CLI, mobile, ML pipeline, infra-heavy, etc.) and selects a matching category set so a CLI tool isn't graded on accessibility and a data script isn't graded on HTTP threat surface. It runs a mandatory reconnaissance phase before recording any findings, grounds every finding in `path/to/file.ext:line_number` with a one-line code excerpt, and assigns severity (P0 / P1 / P2) using fixed rules so two runs on the same commit produce the same score. Six base categories — security, reliability, correctness, maintainability, performance, dependency hygiene — apply to every audit, with conditional categories (accessibility, data integrity, API design, etc.) layered on per detected project type. Output is a fixed-shape report: project profile, score, P0/P1/P2 findings, top-10 prioritized fixes with S/M/L effort estimates, and an explicit "What was NOT audited" section.

Install:

```
npx skills add Idle-Sync/skills/codebase-deep-audit
```

## Installation

### Via the skills CLI

```
npx skills add Idle-Sync/skills/<skill-name>
```

### Manually

Clone the repo and copy the skill folder to wherever your agent loads skills from:

```
git clone https://github.com/Idle-Sync/skills.git
```

- **Globally** (available in every project): copy the folder into `~/.claude/skills/`
- **Per-project** (committed alongside the project): copy the folder into `.claude/skills/` in the project root

For example:

```
cp -r skills/codebase-deep-audit ~/.claude/skills/
```

## About

Built and maintained by [IdleSync](https://idlesync.in).

---

MIT License.
