# Scoring Rubric

Goal: two runs of this audit on the same codebase at the same commit must produce the same score (±2 points tolerance for non-deterministic tooling output, e.g., `npm audit` advisory database updates).

## Rules

1. Each category starts at **100 points**.
2. Findings deduct points per the table below.
3. Each category has a **floor of 0** — cannot go negative.
4. Each category has a **per-finding-type cap** to prevent one issue type from tanking a category.
5. Final score = **arithmetic mean** of all selected categories, rounded to nearest integer (round half to even).
6. Categories not selected (per project type matrix) are excluded from the mean entirely — not scored as 0, not scored as 100.

## Deduction table

| Severity | Deduction per finding | Cap per finding type per category |
|---|---|---|
| P0 | 25 points | 50 (max 2 unique P0 types fully count) |
| P1 | 10 points | 30 (max 3 unique P1 types fully count) |
| P2 | 3 points | 15 (max 5 unique P2 types fully count) |

**"Finding type"** = the check ID (e.g., `S1`, `R3`, `M1`). Multiple instances of the same check ID accumulate up to the cap.

### Example deduction

Security category audit produces:
- 1× S1 (hardcoded secret) = P0 = 25 points deducted
- 4× S4 (insecure deserialization) = P0 = capped at 50 points (4 × 25 = 100 → capped at 50)
- 2× S6 (CORS) = P1 = 20 points deducted
- 3× S7 (logging sensitive data) = P1 = 30 points deducted

Total deduction: 25 + 50 + 20 + 30 = 125 → floored at 100 → Security score = **0**.

### Another example

Reliability category audit produces:
- 2× R2 (missing timeouts) = P1 = 20 points
- 1× R4 (silent error swallow) = P1 = 10 points

Total deduction: 30 → Reliability score = **70**.

## Score interpretation (for the report header)

| Score range | Label | Meaning |
|---|---|---|
| 90-100 | Healthy | No P0s, minimal P1s. Production-ready posture. |
| 75-89 | Solid | Some P1 issues, no critical security gaps. Address P1s next sprint. |
| 60-74 | Needs work | Multiple P1s OR scattered tech debt. Plan a hardening sprint. |
| 40-59 | At risk | Likely P0s OR systemic P1s. Prioritize before adding features. |
| 0-39 | Critical | Multiple P0s. Stop new feature work until top P0s are fixed. |

## What does NOT affect the score

These are explicitly excluded to keep scoring grounded and project-independent:

- Code style (formatting, naming, indentation)
- Comment density
- Documentation completeness (unless the project IS a docs site)
- Choice of language/framework
- Whether the codebase uses a "modern" pattern
- Test coverage percentage as a number (only critical-path coverage matters)
- Repo cleanliness (commit message style, branch naming)
- Lint warnings unless they map to a security or correctness check above

## Determinism checklist

When running this audit, every score component must be derivable from these inputs:
- The set of files in scope (post-exclusion)
- The set of findings, each with a check ID and severity
- The category list selected per project type matrix

If a number in the score depends on something outside that list, the rule is wrong — fix the rule, don't fudge the score.

## Edge cases

### Zero findings in a category
Score = 100. Report section says "No findings."

### Tooling unavailable for a check
If a tool needed for a check (e.g., `pip-audit`) is not available in the environment, skip that check and note it in the "What was NOT audited" section. Do NOT lower the score for unaudited items — that would be non-deterministic.

### User-disabled categories
If the user explicitly says "skip security, this is internal-only" — drop the category from the mean, just like the project-type matrix would. Note it in the report.
