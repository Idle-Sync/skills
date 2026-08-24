# Skills by IdleSync

A collection of [agent skills](https://skills.sh) — modular instructions that extend Claude Code (and other compatible agents) with domain-specific workflows. A skill is a folder containing a `SKILL.md`; the agent loads its body on demand, only when the skill is relevant, so long reference material costs nothing until it is needed. These skills follow the [Agent Skills](https://agentskills.io) open standard.

## Available skills

### codebase-deep-audit

A deterministic, project-type-aware audit of an entire repository that produces a 0-100 score and a prioritized fix list — no nitpicks, no style opinions, no "consider..." hedging. The skill detects the project type first (frontend, backend, CLI, mobile, ML pipeline, infra-heavy, etc.) and selects a matching category set so a CLI tool isn't graded on accessibility and a data script isn't graded on HTTP threat surface. It runs a mandatory reconnaissance phase before recording any findings, grounds every finding in `path/to/file.ext:line_number` with a one-line code excerpt, and assigns severity (P0 / P1 / P2) using fixed rules so two runs on the same commit produce the same score. Six base categories — security, reliability, correctness, maintainability, performance, dependency hygiene — apply to every audit, with conditional categories (accessibility, data integrity, API design, etc.) layered on per detected project type. Output is a fixed-shape report: project profile, score, P0/P1/P2 findings, top-10 prioritized fixes with S/M/L effort estimates, and an explicit "What was NOT audited" section.

### context-check

Reports the **real** context-window usage of the current session instead of estimating it, and installs its own measurement hook the first time it runs. A watchdog hook fires on every `UserPromptSubmit` and `Stop`, reads the latest assistant turn's actual footprint (`input_tokens + cache_read_input_tokens + cache_creation_input_tokens`) from the session transcript, and appends one line per firing to a per-session log — so concurrent sessions never mix numbers. The window is detected from the turn's model (1M for Opus and for Fable pinned to the `[1m]` long-context model, 500k otherwise) and is overridable with `CLAUDE_CONTEXT_WINDOW`; when usage crosses the threshold (`CLAUDE_CONTEXT_WARN_PCT`, default 70) the hook warns both the user and the model. Setup is idempotent and bundled: `scripts/setup.sh` installs the hook, registers it for both events in the matching `settings.json` without disturbing other hooks, backs up anything it replaces, refuses to write malformed JSON, and prints `up-to-date` on an already-wired machine — so the skill can simply run it every invocation. Ships two interchangeable hooks with identical behaviour and log format: a bash one for macOS, Linux, WSL and Git Bash (registered with `shell: "bash"` so Windows never routes it to PowerShell, and needing `jq`), and a PowerShell one for native Windows without Git Bash (registered as `powershell.exe -NoProfile -ExecutionPolicy Bypass -File …`, needing neither `jq` nor Git for Windows). `scripts/setup.sh` installs the first, `scripts/setup.ps1` the second; both are idempotent, and the PowerShell installer warns if the bash hook is already registered.

## Install

Two ways: the `skills` CLI, or copying the folder yourself. Both end with the skill folder sitting in a directory the agent watches.

### With the skills CLI

Install one skill from this repo:

```
npx skills add Idle-Sync/skills/context-check
```

Install into the current project (the default) or for your whole user account:

```
npx skills add Idle-Sync/skills/context-check           # project
npx skills add Idle-Sync/skills/context-check --global  # user account
```

The CLI keeps the real files in an agent-neutral location and links them into each
agent's own directory, so one install serves every tool you have:

| Scope | Files land in | Claude Code sees them at |
|---|---|---|
| Project | `./.agents/skills/<skill-name>/` | `./.claude/skills/<skill-name>` (symlink) |
| `--global` | `~/.agents/skills/<skill-name>/` | `~/.claude/skills/<skill-name>` (symlink) |

Other useful forms:

```
npx skills add Idle-Sync/skills --list        # show what's in the repo, install nothing
npx skills add Idle-Sync/skills --all         # every skill in the repo, no prompts
npx skills add Idle-Sync/skills --copy        # copy the files instead of symlinking them
npx skills list                               # what's installed
npx skills update                             # pull newer versions
npx skills remove                             # uninstall interactively
```

Pass `--copy` to write real files into each agent directory instead of symlinks — do that if you plan to edit your copy of the skill, since editing through a symlink changes the shared original.

### If the install looks stuck

It is almost certainly finished. A normal run takes two to four seconds, cold npm cache or warm; the only network-bound step is `Cloning repository…`.

The CLI draws progress as an animated spinner using cursor-control escape sequences, and has no line-by-line output mode — `CI=1` and `NO_COLOR=1` do not change it. So:

- Piped or captured — an agent's shell tool, a CI log — nothing appears until the process exits.
- In a terminal that does not handle those escapes, the cursor is hidden and each frame overwrites the previous one, so a working run looks like a frozen blank line.

Pass `--yes` and no prompt can block it. To check the result without watching a spinner:

```
npx skills list
ls .agents/skills .claude/skills        # or ~/.agents/skills with --global
```

If it genuinely does not return, skip the CLI and copy the folder by hand — the manual route below has no spinner and no network step beyond the clone.

### Manually

Clone the repo and copy the skill folder into whichever directory should own it:

```
git clone https://github.com/Idle-Sync/skills.git
cp -R skills/context-check ~/.claude/skills/       # available in every project
cp -R skills/context-check /path/to/project/.claude/skills/   # this project only
```

On Windows PowerShell:

```powershell
git clone https://github.com/Idle-Sync/skills.git
Copy-Item -Recurse skills\context-check "$env:USERPROFILE\.claude\skills\"
```

Copy the **whole folder**, not just `SKILL.md` — skills here ship supporting files (hooks, scripts, references) that the instructions expect to find beside it.

## Where skills live

| Scope | Path | Visible in |
|---|---|---|
| Personal | `~/.claude/skills/<skill-name>/SKILL.md` | all your projects |
| Project | `<repo>/.claude/skills/<skill-name>/SKILL.md` | that repo, for everyone who clones it |

Those are the paths Claude Code reads, whether the entry is a real directory (manual install) or a symlink (CLI install).

If the same skill name exists in both, the **personal** one wins. Project skills also load from `.claude/skills/` in any parent directory up to the repo root, so starting the agent in a subdirectory still picks them up.

## Verify it loaded

Run `/skills` in Claude Code — the skill appears by name, and `/context` shows it too. Adding, editing, or removing a skill under a directory the agent already watches is picked up **in the current session, no restart**. The one exception: if you created `~/.claude/skills/` or `.claude/skills/` for the first time and it did not exist when the session started, restart so the agent begins watching it.

## Use it

Type `/<skill-name>` to invoke a skill directly, or just describe the task — each `SKILL.md` carries a `description` that tells the agent when to load it on its own.

## Update and uninstall

```
npx skills update context-check    # or: git pull, then re-copy the folder
npx skills remove                  # or: delete the skill's directory
```

Deleting the directory is a complete uninstall; the agent drops the skill from `/skills` in the current session.

## Cloud and Cowork sessions

Cloud and Cowork sessions do not read `~/.claude/skills/` from your machine. To use a skill there, commit it to the repository's `.claude/skills/` so it travels with the clone.

## Per-skill requirements

Most skills need nothing beyond the agent. Exceptions:

- **context-check** — the bash hook needs `jq`; on native Windows without Git Bash it installs a PowerShell hook that needs nothing at all. It wires up its own hook on first invocation, so there is no separate setup step.

## Contributing a skill

One directory per skill at the repo root, containing `SKILL.md` plus any supporting files (`hooks/`, `scripts/`, `references/`, `templates/`). The frontmatter needs a `name` matching the directory and a `description` saying when to use the skill — and when not to.

The frontmatter must be **valid YAML under a strict parser**, which is stricter than what the agent itself accepts. A plain unquoted `description:` containing a colon-space parses as a nested mapping and the tooling skips the whole skill, so use a block scalar for anything non-trivial:

```yaml
---
name: my-skill
description: >-
  What it does, when to reach for it. Colons: safe inside a block scalar.
---
```

Before opening a PR, confirm the tooling can actually see your skill:

```
npx skills add <your-fork>/skills --list
```

Your skill must be listed. If it prints a `Skipped … YAML parse error` warning instead, the frontmatter is malformed.

## About

Built and maintained by [IdleSync](https://idlesync.in).

---

MIT License.
