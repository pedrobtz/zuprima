# Assurance

How this package meets the shared `assurance.md` rules. CI checks this
file (r-actions `assurance.yml`), so keep the headings and table
columns as they are.

- **Statuses:** a cell is a fact, `gap #<issue>` or `n/a: <reason>`.
- **Kinds:** `compiled` (PRIMA's Fortran and C, and zuprima's C) and
  `spec` (Powell's five published algorithms, through PRIMA). Not
  `untrusted-input`: the package reads R vectors and functions, no bytes.
  Not `lifecycle`: nothing it returns outlives the call. Not `emits`.
- **Gaps:** each points at the roadmap stage issue that fills it.

## Kinds

`compiled` `spec`

## Required checks

`Where` names the workflow file under `.github/workflows/` that runs the
check. Add `(own)` when that workflow is the package's own rather than a
call to r-actions.

| Check         | Status  | Where              |
| ------------- | ------- | ------------------ |
| sanitizers    | done    | native-checks.yaml |
| valgrind      | done    | native-checks.yaml |
| rchk          | done    | native-checks.yaml |
| gctorture     | done    | gctorture.yaml     |
| analyzers     | done    | native-checks.yaml |
| alloc-failure | done    | alloc-failure.yaml |
| mutation      | done    | mutation.yaml      |

## Boundaries

One row per boundary the package crosses. An oracle knows the answer:

- a conformance suite or test vectors;
- a reference implementation;
- a round trip;
- equivalent inputs compared;
- the bytes the other side received.

"No crash" is not an oracle.

<!-- markdownlint-disable MD013 -->
| Boundary                          | Oracle                                                                    | Carried by |
| --------------------------------- | ------------------------------------------------------------------------- | ---------- |
| vendored PRIMA build              | fixtures from upstream PRIMA's own unpatched build at the same commit     | `ctest/` `make fixtures-check` (platforms.yaml) |
| R objective called from Fortran   | a wrapper `fn` logging every call: count, best value and point; the condition `fn` raised, raised again unchanged | `test-evaluate.R`; `ctest/run-test.c` (stop, nesting) |
| BOBYQA                            | upstream-build fixtures; `minqa::bobyqa()` reaching the same optimum      | `test-bobyqa.R` |
| BOBYQA's arguments and start      | PRIMA itself: its warnings for the same input, and its first evaluated point | `ctest/run-test.c` (sites, start); `test-validate.R`, `test-warnings.R` |
| NEWUOA, UOBYQA                    | upstream-build fixtures; `minqa` reaching the minima upstream PRIMA reaches | `test-solvers.R` |
| COBYLA                            | upstream-build fixtures; `nloptr`'s COBYLA reaching the same published optima (Hock and Schittkowski) and the fixtures' minima | `test-solvers.R`, `test-constraints.R` |
| LINCOA                            | upstream-build fixtures; problems with published constrained optima       | `test-solvers.R`, `test-constraints.R` |
| constraints and their arguments   | PRIMA itself: its warnings for the same input (LINCOA's zero rows and infeasible start, COBYLA's filter), and COBYLA's own evaluation of `x0` against zuprima's | `ctest/run-test.c` (sites, cobyla first); `test-validate.R`, `test-warnings.R` |
| `nonlinear` called from Fortran   | a logging `nonlinear`: the point, the values PRIMA reports at `x`, and the condition it raised | `test-constraints.R` |
| PRIMA's automatic solver choice   | the rule in upstream `python/prima/__init__.py`, one case per branch      | `test-method.R` |
| `minqa` interface                 | `minqa`'s own examples, same optimum and fields                           | gap #7     |
| `lme4` optimizer interface        | `lmer`/`glmer` fits matching `minqa::bobyqa` and lme4's default optimizer | gap #7     |
<!-- markdownlint-enable MD013 -->

## Limits

One row per limit the package enforces. "Straddled by" is the test of
`limit - 1`, `limit` and `limit + 1` on every path that reaches it.

<!-- markdownlint-disable MD013 -->
| Limit         | Unit                                       | Straddled by |
| ------------- | ------------------------------------------ | ------------ |
| `npt`         | interpolation points                       | `test-limits.R`; `ctest/run-test.c` (sites) |
| `rhobeg`      | half the smallest bound width              | `test-limits.R`; `ctest/run-test.c` (sites) |
| `rhoend`      | `rhobeg`                                   | `test-limits.R`; `ctest/run-test.c` (sites) |
| `maxfun`      | evaluations, each solver's least           | `test-limits.R`, `test-warnings.R`; `ctest/run-test.c` (sites) |
| `m_nonlinear` | constraint values, `.Machine$integer.max`  | `test-validate.R` |
| `x0` outside bounds | `EPS * max(1, abs(bound))`, LINCOA and COBYLA | `test-validate.R` |
| COBYLA filter | `m + n + 2 = 18750` doubles per point (PRIMA's warning) | `test-warnings.R` (heavy); `ctest/run-test.c` (sites) |
| bound width   | `2 * .Machine$double.eps`                  | `test-validate.R`; `ctest/run-test.c` (sites) |
| large `n`     | variables, 2000 (`zuprima_large_problem`)  | `test-limits.R` |
| largest `n`   | variables, 46339 (PRIMA's 32-bit `(n + 1)(n + 2)`) | `test-limits.R` |
| memory        | bytes, `zpr_run_memory()`'s estimate, allocated once before PRIMA starts; refused unasked past 2^48 or `PTRDIFF_MAX` | `test-memory.R` (a test-only limit at the estimate - 1, the estimate and + 1, each solver; problems past 2^48 and `PTRDIFF_MAX`); `ctest/heap-test.c` `make heap-check` (estimate at or above the measured peak heap, nothing left; gfortran, platforms.yaml) |
<!-- markdownlint-enable MD013 -->
