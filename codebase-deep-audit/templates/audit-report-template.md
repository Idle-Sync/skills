# Codebase Audit Report

**Repository:** `<repo-name-or-path>`
**Commit:** `<short-sha-if-available>`
**Audited on:** `<YYYY-MM-DD>`
**Auditor:** codebase-deep-audit skill

---

## Project profile

- **Detected types:** `<comma-separated tags, e.g., frontend, backend-node, database-driven>`
- **Primary languages:** `<top 3 by LOC, e.g., TypeScript (62%), Python (28%), SQL (10%)>`
- **Total LOC (excluding generated/vendored):** `<number>`
- **Source files:** `<number>`
- **Tests present:** `<yes/no, count if yes>`
- **CI configured:** `<yes/no, runner name if yes>`
- **Lockfile present:** `<yes/no, name>`

### Threat surface

- HTTP endpoints: `<count or "none">`
- Database connections: `<yes/no, type>`
- Subprocess/shell execution: `<yes/no>`
- External API calls: `<yes/no>`
- File I/O on user paths: `<yes/no>`

---

## Score: <N> / 100 — <label>

### Per-category breakdown

| Category | Score | Findings (P0/P1/P2) |
|---|---|---|
| Security | <N> | <p0>/<p1>/<p2> |
| Reliability | <N> | <p0>/<p1>/<p2> |
| Maintainability | <N> | <p0>/<p1>/<p2> |
| Performance | <N> | <p0>/<p1>/<p2> |
| Testing | <N> | <p0>/<p1>/<p2> |
| Tech debt | <N> | <p0>/<p1>/<p2> |
| <conditional categories...> | <N> | <p0>/<p1>/<p2> |

---

## P0 findings — fix immediately

> If this list is non-empty, do not ship new features until these are resolved.

### P0-1: <Short title>

- **Category:** <category>
- **Check:** <check ID, e.g., S1>
- **Location:** `path/to/file.ext:42`
- **Evidence:**
  ```
  <one-line code excerpt from the file>
  ```
- **Why it matters:** <one sentence on impact>
- **Fix:** <one-sentence imperative action>

<repeat for each P0 finding, or write "None." if zero P0s>

---

## P1 findings — high priority

### P1-1: <Short title>

- **Category:** <category>
- **Check:** <check ID>
- **Location:** `path/to/file.ext:line` (and N other locations)
- **Evidence:**
  ```
  <one-line code excerpt>
  ```
- **Why it matters:** <one sentence>
- **Fix:** <one-sentence imperative action>

<repeat for each P1 finding, or write "None.">

---

## P2 findings — tech debt

For brevity, P2 findings are grouped by check. Each row lists the file:line locations.

| Check | Description | Locations | Suggested fix |
|---|---|---|---|
| <check ID> | <short desc> | `file_a:12`, `file_b:88` (+3 more) | <imperative fix> |

<or write "None.">

---

## Prioritized fix list

Top 10 actions in execution order. Effort: S = <2hr, M = half-day, L = >1 day.

| # | Action | Severity | Effort | File(s) |
|---|---|---|---|---|
| 1 | <imperative action> | P0 | S | `file:line` |
| 2 | ... | ... | ... | ... |

---

## What was NOT audited

Be explicit about scope limits — this list is required, never empty:

- <e.g., "Runtime behavior: this is static analysis only. Race conditions confirmed only when statically detectable.">
- <e.g., "Dependency CVEs: `npm audit` was not run because no lockfile was present.">
- <e.g., "Accessibility: skipped because the project is tagged as internal admin tool per user instruction.">
- <e.g., "Generated files in `dist/` and `*.generated.ts` were excluded from all checks.">
- <e.g., "Code in third-party libraries (`node_modules/`, `vendor/`) was not audited.">

---

## Methodology notes (footer)

- Categories selected based on detected project types: <list>.
- Equal weights applied across selected categories.
- Scoring per `references/scoring-rubric.md`. Deductions capped per finding type to prevent single-issue-type score collapse.
- Findings without a verifiable `file:line` citation were dropped before this report was finalized.
- Style and naming opinions are out of scope by design.
