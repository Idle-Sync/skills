# Category Checks

For each category, the exact checks to run. Each check produces 0 or more findings. A finding is recorded only if the check matches AND the file:line is verifiable.

Use ripgrep (`rg`) for searches. Use AST parsers (e.g., `tree-sitter`, language-specific parsers) when grep produces too many false positives.

---

## Security

### S1: Hardcoded secrets in source
Search patterns: `password\s*=\s*["']`, `api[_-]?key\s*=\s*["']`, `secret\s*=\s*["']`, `token\s*=\s*["'][A-Za-z0-9+/=]{20,}`, AWS key prefix `AKIA[0-9A-Z]{16}`, private key headers `-----BEGIN`.
**Finding when:** match exists in committed source (not in `.env.example`, not in test fixtures clearly marked, not in `.gitignore`'d files).
**Severity:** P0.

### S2: SQL/NoSQL/command injection
Look for string concatenation or f-strings building queries: `f"SELECT.*{`, `"SELECT " +`, `query = ` followed by string interpolation with user input.
For shell: `os.system(`, `subprocess.*shell=True` with variable, `exec(` with non-literal.
**Finding when:** the interpolated value originates from a request, CLI arg, env var, or file read.
**Severity:** P0 if user input reaches it; P1 if only internal config reaches it.

### S3: Missing authn/authz on privileged routes
For each route handler, check whether it calls an auth middleware/decorator before performing privileged action (DB writes, admin actions, PII reads).
**Finding when:** route handler does mutation or sensitive read with no auth check upstream.
**Severity:** P0.

### S4: Insecure deserialization
`pickle.loads`, `yaml.load` without `SafeLoader`, `eval(`, `Function(` constructor, `JSON.parse` on untrusted source without validation.
**Severity:** P0 if input is external; P1 otherwise.

### S5: Dependency CVEs
Check lockfile against known vulnerability sources. If `npm audit`, `pip-audit`, `cargo audit`, or `govulncheck` is available, run it and capture HIGH/CRITICAL only.
**Severity:** P0 for CRITICAL with known exploit; P1 for HIGH; ignore MEDIUM/LOW.

### S6: Permissive CORS / disabled CSRF
`Access-Control-Allow-Origin: *` with credentials, CSRF middleware explicitly disabled in production paths.
**Severity:** P1 (P0 if combined with cookie-based auth).

### S7: Plaintext sensitive data
Search for fields like `password`, `ssn`, `card_number`, `api_key` being written to logs, returned in API responses without redaction.
**Severity:** P1.

---

## Reliability

### R1: Unhandled errors in critical paths
For each function in a request/job handler, check if it has `try/except` or equivalent. Specifically look for:
- DB calls without error handling
- HTTP requests without timeout AND without error handling
- File I/O without error handling
**Finding when:** the call is in a path that handles external requests/jobs.
**Severity:** P1.

### R2: Missing timeouts on network calls
`fetch(`, `requests.get/post`, `http.Client{}` without `Timeout`, `axios` without timeout config.
**Severity:** P1.

### R3: Race conditions on shared state
Module-level mutable state being written from multiple request handlers / goroutines / async tasks without locks.
Look for: global dicts/lists/sets being mutated, class-level mutable defaults, unsynchronized counters.
**Severity:** P1.

### R4: Silent error swallowing
`except: pass`, `except Exception: pass`, empty `catch` blocks, errors logged at debug level for failures that should escalate.
**Severity:** P1.

### R5: Non-idempotent mutations on retryable endpoints
POST/PUT endpoints that perform side effects without idempotency keys, in systems where retry logic exists upstream.
**Severity:** P1 if retry logic is detectable; P2 otherwise.

### R6: Infinite retry / no backoff
`while True` retry loops, retry counts >10 without exponential backoff, polling loops with no max attempts.
**Severity:** P1.

---

## Maintainability

### M1: Files exceeding size threshold
Source files >800 LOC (excluding generated/vendored).
**Finding format:** "X files exceed 800 LOC: file_a.py (1240 lines), file_b.py (920 lines)..."
**Severity:** P2.

### M2: Functions exceeding complexity
Cyclomatic complexity >15 OR function body >150 LOC. Use `radon` for Python, `eslint complexity` rule for JS/TS, `gocyclo` for Go.
**Severity:** P2.

### M3: Duplicate code blocks
Use `jscpd` or similar. Threshold: 50+ token duplications appearing 3+ times.
**Severity:** P2.

### M4: Dead code
Functions/classes/exports never imported or called within the codebase. Use language-specific tools (`unimport` for Python, `ts-prune` for TS, `deadcode` for Go).
**Finding when:** the symbol is not exported as public API of a library AND is not a test fixture AND has no internal references.
**Severity:** P2.

### M5: Circular imports
Run import graph analysis. Any cycle is a finding.
**Severity:** P2 (P1 if it causes runtime errors documented in comments).

### M6: God modules
Modules importing >25 other modules from the same project. Indicates architectural debt.
**Severity:** P2.

---

## Performance

### P1_perf: N+1 query patterns
Loops that call DB queries inside the loop body. Search for `for ... in ...` blocks containing `.query(`, `.find(`, `.get()`, ORM calls.
**Severity:** P1 if in a request path; P2 otherwise.

### P2_perf: Synchronous I/O in async contexts
Blocking calls (file read, `time.sleep`, sync HTTP) inside async functions or event loops.
**Severity:** P1.

### P3_perf: Quadratic algorithms on user-sized inputs
Nested loops over collections that come from user input or DB results, where the outer collection size is unbounded.
**Severity:** P2 unless input is unbounded and exposed (then P1).

### P4_perf: Missing indexes (database-driven projects)
Foreign keys without indexes, columns used in WHERE clauses without indexes, in migration files or schema definitions.
**Severity:** P2.

### P5_perf: Loading entire datasets when paginated would suffice
`.all()`, `SELECT *` without LIMIT in paths that return data to clients.
**Severity:** P2.

---

## Testing

### T1: Critical paths untested
Identify "critical paths" as: payment/billing logic, authentication flows, data migration scripts, public API endpoints.
For each critical path, check if any test imports/references it.
**Finding format:** "Critical path X has no test coverage: [list of files]"
**Severity:** P1.

### T2: Tests that don't assert
Search test files for test functions with zero assertions (no `assert`, `expect`, `should`).
**Severity:** P2.

### T3: Skipped tests
`@pytest.mark.skip`, `it.skip(`, `xdescribe`, `t.Skip(` without an explanation comment AND without a tracked issue reference.
**Severity:** P2.

### T4: No CI test execution
Tests exist but no CI config runs them, OR CI config exists but `test` step is commented out.
**Severity:** P1.

**Do NOT report:**
- Line coverage percentage (it's a vanity metric)
- Missing tests for trivial getters/setters
- Missing tests for code marked experimental in comments

---

## Tech debt

### TD1: Old TODO/FIXME/HACK markers
Search for `TODO`, `FIXME`, `HACK`, `XXX` markers. For each, check git blame age.
**Finding when:** marker is >180 days old AND not behind a feature flag.
**Severity:** P2.

### TD2: Deprecated API usage
Language- and framework-specific deprecated APIs (e.g., Python `datetime.utcnow()` deprecated in 3.12, React class lifecycle methods that have rewrites available, Node `Buffer()` constructor).
**Severity:** P2.

### TD3: Major version drift on critical deps
For each dependency in security-critical, framework, or DB-driver categories: check if current version is >2 majors behind latest stable.
**Severity:** P1 for security-critical libs (auth, crypto, http server); P2 otherwise.

### TD4: Abandoned/incomplete migrations
Code with `# old version, remove after migration` style comments where the migration date has passed.
Feature flags that have been on `true` (or `false`) for >180 days with no toggle activity.
**Severity:** P2.

### TD5: Conflicting tooling/configs
Multiple linters configured but not all running, multiple package managers' lockfiles present (`package-lock.json` AND `yarn.lock`), conflicting tsconfig settings.
**Severity:** P2.

---

## Conditional categories

### API contracts (backend projects)

- **AC1:** Endpoints without input validation (raw `req.body` used without schema check). P1.
- **AC2:** Inconsistent error response shapes across endpoints. P2.
- **AC3:** No API versioning strategy in place when public-facing. P2.
- **AC4:** Endpoints returning different shapes based on conditions without documentation. P2.

### DB migrations (database-driven projects)

- **DB1:** Migrations that drop columns without a deprecation period. P1.
- **DB2:** Migrations with destructive operations and no `down`/rollback. P2.
- **DB3:** Long-running migrations (full table rewrites) without batching for tables likely >1M rows. P1.
- **DB4:** Migrations that mix schema and data changes in one transaction. P2.

### Accessibility (frontend with UI)

- **A1:** Interactive elements without accessible names (buttons with only icons, no `aria-label`). P2.
- **A2:** Forms without `<label>` associations. P2.
- **A3:** Color-only state indication detectable via CSS analysis. P2.
- **A4:** Missing `alt` on `<img>` tags. P2.
- **A5:** `tabindex` values >0 (breaks tab order). P2.

### Bundle size & client perf (frontend)

- **B1:** Imports of full libraries when tree-shaken alternatives exist (`import _ from 'lodash'` vs `import debounce from 'lodash/debounce'`). P2.
- **B2:** Synchronous imports of heavy libraries in critical render paths. P2.
- **B3:** Images served without modern formats (no `.webp`/`.avif` referenced). P2.
- **B4:** Inline base64 images >10KB. P2.

### CLI ergonomics

- **CLI1:** Errors written to stdout instead of stderr. P2.
- **CLI2:** No `--help` output OR `--help` doesn't list all flags. P2.
- **CLI3:** Exit code always 0 even on failure. P1.
- **CLI4:** No support for piping (reads from interactive prompt only). P2.
- **CLI5:** Required flags without clear error message when missing. P2.

### Container/infra hygiene

- **C1:** Dockerfile running as root. P1.
- **C2:** `latest` tag used for base images. P2.
- **C3:** Secrets baked into image layers (`ENV` with credentials). P0.
- **C4:** No `.dockerignore` OR `.dockerignore` missing common exclusions. P2.
- **C5:** Multi-stage build absent for compiled languages. P2.

### Reproducibility (ML pipelines)

- **REP1:** Random seeds not set in training scripts. P1.
- **REP2:** Data preprocessing not versioned (no DVC, no checksums). P2.
- **REP3:** Model artifacts saved without version metadata. P2.
- **REP4:** Environment not pinned (no `requirements.txt` with hashes, no `conda env export`). P2.

### Mobile lifecycle

- **MOB1:** Permissions requested on app launch without context. P2.
- **MOB2:** Background tasks without proper lifecycle handling. P1.
- **MOB3:** Deep links without validation. P1.
- **MOB4:** Sensitive data in app logs accessible to other apps. P0.

### Observability (backend / infra-heavy)

- **O1:** No structured logging (raw `print` / `console.log` only). P2.
- **O2:** Log levels not used consistently. P2.
- **O3:** No request ID / trace ID propagation. P2.
- **O4:** Errors logged without stack traces. P2.

### Concurrency

- **CC1:** Shared mutable state without synchronization (already covered in R3 — only add here if concurrency is the project's core concern, e.g., a worker pool).
- **CC2:** `WaitGroup` / `Promise.all` patterns where one failure doesn't cancel siblings (resource waste). P2.
- **CC3:** Goroutine/task leaks (spawned without bounded lifecycle). P1.
- **CC4:** Channel/queue operations without timeout/select. P2.
