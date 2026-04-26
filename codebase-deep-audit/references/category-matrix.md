# Category Matrix

Maps detected project types to the audit categories that apply. Equal weights across all selected categories — final score is the arithmetic mean.

## Base categories (apply to ALL projects)

These six always apply, regardless of project type:

1. **Security** — secrets, injection, authn/authz, deserialization, dependency CVEs
2. **Reliability** — error handling, race conditions, data integrity, retry/timeout logic
3. **Maintainability** — coupling, dead code, duplication, module boundaries
4. **Performance** — algorithmic issues, N+1 queries, obvious bottlenecks
5. **Testing** — coverage of critical paths only (not line coverage targets)
6. **Tech debt** — TODOs/FIXMEs with age, deprecated APIs, version drift, abandoned migrations

## Conditional categories (apply when project type matches)

Add these to the base six when the corresponding project type is detected:

| Category | Applies when project type includes |
|---|---|
| **API contracts** | `backend-*` (any backend tag) |
| **DB migrations** | `database-driven` modifier present |
| **Accessibility (a11y)** | `frontend` with user-facing UI (skip for internal admin tools if explicitly stated) |
| **Bundle size & client perf** | `frontend` |
| **CLI ergonomics** | `cli` (covers arg parsing, exit codes, --help, stderr vs stdout, piping) |
| **Container/infra hygiene** | `infra-heavy` OR Dockerfile present |
| **Reproducibility** | `ml-pipeline` (seeds, data versioning, env pinning) |
| **Mobile lifecycle** | `mobile` (background handling, permissions, deep links) |
| **Observability** | `backend-*` OR `infra-heavy` (logs, metrics, tracing presence) |
| **Concurrency** | Project uses goroutines, async/await heavily, threads, or workers |

## Special cases

### Threat surface = zero
If reconnaissance phase 0.4 finds zero attack surface (no network I/O, no untrusted input, no subprocess, no deserialization of external data — e.g., a pure offline data analysis script), drop the **Security** category entirely. Recompute the mean over remaining categories.

### Tests directory absent
If no tests exist at all:
- Testing category score = 0 automatically
- Add a single P1 finding: "No tests present — critical paths unverified"
- Do not list 50 untested files; one finding is enough.

### Generated/vendored code
Skip these directories during evidence gathering:
- `node_modules/`, `.venv/`, `venv/`, `vendor/`
- `dist/`, `build/`, `out/`, `.next/`, `target/`
- `*.min.js`, `*.bundle.js`, `*.generated.*`
- Lockfiles (`package-lock.json`, `yarn.lock`, `poetry.lock`, `go.sum`, `Cargo.lock`)
- Migration files UNLESS they contain custom logic (raw SQL with conditionals, data backfills)

## Worked example

**Detected:** `frontend` + `backend-node` + `database-driven` (a typical fullstack Next.js + Prisma app)

**Category set (10 categories):**
1. Security
2. Reliability
3. Maintainability
4. Performance
5. Testing
6. Tech debt
7. API contracts
8. DB migrations
9. Accessibility
10. Bundle size & client perf

**Weight per category:** 10% (equal)

**Final score:** `mean(score_1, score_2, ..., score_10)` rounded to integer.

---

**Detected:** `cli` only (single Python script that takes flags and exits)

**Category set (6 categories — Security stays because subprocess/file I/O exposes some surface):**
1. Security
2. Reliability
3. Maintainability
4. Performance
5. Testing
6. Tech debt
7. CLI ergonomics

If the script has zero file I/O AND zero subprocess AND zero network — drop Security. Score over 6.
