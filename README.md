# Skills by IdleSync

A collection of [agent skills](https://skills.sh) — modular instructions that extend Claude Code (and other compatible agents) with domain-specific workflows. Skills are packaged folders an agent loads on demand; see [Anthropic's skills documentation](https://docs.claude.com/en/docs/agents-and-tools/agent-skills/overview) for the format and how loading works.

## Available skills

### codebase-deep-audit

A deterministic, project-type-aware audit of an entire repository that produces a 0-100 score and a prioritized fix list — no nitpicks, no style opinions, no "consider..." hedging. The skill detects the project type first (frontend, backend, CLI, mobile, ML pipeline, infra-heavy, etc.) and selects a matching category set so a CLI tool isn't graded on accessibility and a data script isn't graded on HTTP threat surface. It runs a mandatory reconnaissance phase before recording any findings, grounds every finding in `path/to/file.ext:line_number` with a one-line code excerpt, and assigns severity (P0 / P1 / P2) using fixed rules so two runs on the same commit produce the same score. Six base categories — security, reliability, correctness, maintainability, performance, dependency hygiene — apply to every audit, with conditional categories (accessibility, data integrity, API design, etc.) layered on per detected project type. Output is a fixed-shape report: project profile, score, P0/P1/P2 findings, top-10 prioritized fixes with S/M/L effort estimates, and an explicit "What was NOT audited" section.

Install:

```
npx skills add Idle-Sync/skills/codebase-deep-audit
```

### context-check

Reports the **real** context-window usage of the current session instead of estimating it, and installs its own measurement hook the first time it runs. A watchdog hook fires on every `UserPromptSubmit` and `Stop`, reads the latest assistant turn's actual footprint (`input_tokens + cache_read_input_tokens + cache_creation_input_tokens`) from the session transcript, and appends one line per firing to a per-session log — so concurrent sessions never mix numbers. The window is detected from the turn's model (1M for Opus and for Fable pinned to the `[1m]` long-context model, 500k otherwise) and is overridable with `CLAUDE_CONTEXT_WINDOW`; when usage crosses the threshold (`CLAUDE_CONTEXT_WARN_PCT`, default 70) the hook warns both the user and the model. Setup is idempotent and bundled: `scripts/setup.sh` installs the hook, registers it for both events in the matching `settings.json` without disturbing other hooks, backs up anything it replaces, refuses to write malformed JSON, and prints `up-to-date` on an already-wired machine — so the skill can simply run it every invocation. Ships two interchangeable hooks with identical behaviour and log format: a bash one for macOS, Linux, WSL and Git Bash (registered with `shell: "bash"` so Windows never routes it to PowerShell, and needing `jq`), and a PowerShell one for native Windows without Git Bash (registered as `powershell.exe -NoProfile -ExecutionPolicy Bypass -File …`, needing neither `jq` nor Git for Windows). `scripts/setup.sh` installs the first, `scripts/setup.ps1` the second; both are idempotent, and the PowerShell installer warns if the bash hook is already registered.

Install:

```
npx skills add Idle-Sync/skills/context-check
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
