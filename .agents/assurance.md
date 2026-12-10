# Assurance

How this package meets the shared `assurance.md` rules. CI checks this
file (r-actions `assurance.yml`), so keep the headings and table
columns as they are.

- **Statuses:** a cell is a fact, `gap #<issue>` or `n/a: <reason>`.
- **Kinds:** `compiled` (PRIMA's Fortran and C, and zuprima's C) and
  `spec` (Powell's five published algorithms, through PRIMA). Not
  `untrusted-input`: the package reads R vectors and functions, no bytes.
  Not `lifecycle`: nothing it returns outlives the call. The history
  buffer's external pointer (design §11, D22) is made and dropped within
  one `prima_minimize()` call and never returned, so no out-of-order use
  can reach it; its unwind guard, the finalizer that frees it after a
  restart or exiting handler, is tested in `test-history.R`. Not `emits`.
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
| R objective called from Fortran   | a wrapper `fn` logging every call: count, best value and point; the condition `fn` raised, raised again unchanged; a real SIGINT sent from `fn`, taken at the next guard's poll, evaluation's or callback's, with the result (#49) | `test-evaluate.R`, `test-callback.R`; `ctest/run-test.c` (stop, nesting) |
| PRIMA's moderation of `fn`        | PRIMA's own `f` for an `fn` that is always `NaN`, `Inf` or `1e300` (exactly `1e30`, its `FUNCMAX`, as a success), against which every solver's capped run is `"nan_inf_f"` and the front ends' `ierr` (`lme4`'s `conv`) 7; `minqa` minimising the same scaled `fn` (#42, D29) | `test-evaluate.R`, `test-minqa.R`; `ctest/run-test.c` (capped) |
| BOBYQA                            | upstream-build fixtures; `minqa::bobyqa()` reaching the same optimum      | `test-bobyqa.R` |
| BOBYQA's arguments and start      | PRIMA itself: its warnings for the same input, and its first evaluated point | `ctest/run-test.c` (sites, start); `test-validate.R`, `test-warnings.R` |
| NEWUOA, UOBYQA                    | upstream-build fixtures; `minqa` reaching the minima upstream PRIMA reaches | `test-solvers.R` |
| COBYLA                            | upstream-build fixtures; `nloptr`'s COBYLA reaching the same published optima (Hock and Schittkowski) and the fixtures' minima | `test-solvers.R`, `test-constraints.R` |
| LINCOA                            | upstream-build fixtures; problems with published constrained optima; the history of evaluations against the documented points outside the constraints (at most `rhobeg`), and the loosened start's feasible success against the constrained minimum (#45, #46) | `test-solvers.R`, `test-constraints.R` |
| constraints and their arguments   | PRIMA itself: its warnings for the same input (LINCOA's zero rows and infeasible start, COBYLA's filter), LINCOA losing a row whose squares overflow with no warning, and COBYLA's own evaluation of `x0` against zuprima's | `ctest/run-test.c` (sites, lincoa overflow, cobyla first); `test-validate.R`, `test-warnings.R`, `test-constraints.R` |
| default options                   | PRIMA itself: each solver's run with `RHOEND` absent is its run with the `rhoend` R passes, bit for bit, for a `rhobeg` above and below `1e-6` (#47) | `ctest/run-test.c` (rhoend default); `test-limits.R` |
| `nonlinear` called from Fortran   | a logging `nonlinear`: the point, the values PRIMA reports at `x`, and the condition it raised | `test-constraints.R` |
| R callback called from Fortran    | a logging `fn` and `nonlinear`: the callback's `evaluations` are the calls so far, its `value` one `fn` returned (the least, without constraints) at its `x`, its `nonlinear` and `constraint_violation` recomputed there; no evaluation after `TRUE`; the condition it raised, raised again unchanged; the outer run of a nested one as without it | `test-callback.R`; `ctest/run-test.c` (progress) |
| history of evaluations            | the logged points and values, and `fn` and the constraint violation recomputed in R at each row's `x`: bounds, inequality and equality rows, `nonlinear`'s doubles, integers and logical `NA`s | `test-history.R` |
| PRIMA's messages and numbers (patches 0001, 0002) | the compiler's own `WRITE` for the same numbers and formats; requests outside PRIMA's ranges compared with the in-range requests they equal; the first errstop and the warnings, each message and count, as PRIMA sent them | `ctest/hooks-test.f90`; `ctest/run-test.c` (record, numbers) |
| PRIMA's arrays off flang's C stack (patch 0004, D31) | flang 23's own LLVM IR of PRIMA: no `alloca` sized at run time but a message's character buffer (438 arrays without the patch); runs past the sizes that overflowed an 8 MB stack before it, with no flag | `ctest/` `make stack-check` (platforms.yaml, flang); `ctest/run-test.c` (the `preproc.f90:236` site, a 300 MB filter, under flang); `test-limits.R` (BOBYQA and LINCOA at `n = 400`, COBYLA with 600 constraints, on the `clang23` leg) |
| what PRIMA should never report    | each report (a refused start, a failed allocation, an errstop, an unknown or `invalid_input` status) put into a real run's answer: `zuprima_internal_error` with the result; a start PRIMA refuses (the C check skipped once) and an errstop sent through PRIMA's own hook from inside `fn`, each through `zpr_result()` from a real run: `x` is `x0`, the status the code, the errstop's text (#50); the C check refusing what R's would | `test-validate.R`; `ctest/run-test.c` (refused start) |
| condition messages and calls      | one snapshot of each condition class's message, with the call it names, reviewed; the call as written, or the function's name under `do.call()` (#28, #52) | `test-conditions.R` (`_snaps/conditions.md`), `test-validate.R` |
| zuprima's own C allocates only through R | `nm` of `src/zpr_*.o` and `src/zuprima.o` (or `libs/symbols.rds`): no C library allocator (#51) | `test-symbols.R` |
| build facts (`zuprima_info()`)    | `src/prima/VERSION` for PRIMA's commit, date, release and patches; the arithmetic probe answering 0 in the build without contraction and one of its two answers in any | `test-info.R`, `test-bobyqa.R`; `ctest/run-test.c --no-fma` (probe, fixtures-check) |
| PRIMA's automatic solver choice   | the rule in upstream `python/prima/__init__.py`, one case per branch      | `test-method.R` |
| the solvers on the standard problem sets | the minima Moré, Garbow and Hillstrom's paper and Powell's NEWUOA and BOBYQA papers publish (the source's printed digits), each function checked at the published point; `minqa` on the same instances with the same settings | `test-problems.R` (the runs are heavy: the coverage workflow's native job; the data checks are CRAN-visible) |
| `minqa` interface                 | `minqa`'s own examples (all of them) against `minqa` and the known minimum: same fields, optimum to `rhoend`, `ierr` (the tight-bounds example against its constrained minimum by `uniroot()`, `minqa` an upper bound there: its FMA build stops with `ierr` 3, #11); `fval` the `f` of a `history` row within a few ulps of `par` (D28); `minqa`'s own `commonArgs()` for the settings, each front end's run identical to `prima_minimize()`'s with them given; the `ierr` table one row per status (normal, `maxfun` and model rows from real runs, the rest from a stand-in run) | `test-minqa.R` |
| `lme4` optimizer interface        | `lmer()` on `sleepstudy` against `minqa::bobyqa` (REML criterion to 1e-8); `glmer()` on `cbpp` against the default optimizer (fixed effects to 1e-4) and `minqa::bobyqa` (deviance to 1e-6, inside the spread of lme4's own optimizers); `refit()`, `summary()`, and lme4's own convergence warning naming `conv` | `test-lme4.R` |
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
| front ends' default `maxfun` | evaluations, `minqa`'s 10000 or the solver's least: UOBYQA's `(n + 1)(n + 2) / 2 + 1`, `npt + 1` | `test-minqa.R` (#55: UOBYQA at `n` 139, 140 and 141; `npt` 9999, 10000 and 10011; a call at `n` 140 reaching the memory check) |
| `maxfun`, `npt` (upper) | counts, `.Machine$integer.max` (`zpr_is_count`) | `test-validate.R` (`INT_MAX - 1` and `INT_MAX` accepted, `maxfun` run at both; `+ 1` refused, each, #53) |
| linear rows (C check) | rows, `INT_MAX`                    | `test-validate.R` ("the C check...": 2^31 rows refused, not under `R_CHECK_CONSTANTS >= 4`; `INT_MAX` rows not run, 16 GB of `b` alone) |
| linear-constraint row, from above | the sum of a row's squares, the largest double (one entry above about `1.34e154`) | `test-constraints.R`, `test-validate.R` (R and the C check: `1.3e154` and two of `9e153` accepted, `1.4e154` and two of `1e154` refused, #43); `ctest/run-test.c` (lincoa overflow) |
| `m_nonlinear` | constraint values, `.Machine$integer.max`  | `test-validate.R` (given: `INT_MAX - 1`, `INT_MAX`, `+ 1`); `test-constraints.R` (counted at `x0`: `INT_MAX + 1` refused, `INT_MAX` refused by the memory check before anything of its size is allocated, #34) |
| `x0` outside bounds | `EPS * max(1, abs(bound))`, LINCOA and COBYLA | `test-validate.R` |
| COBYLA filter | `m + n + 2 = 18750` doubles per point (PRIMA's warning) | `test-warnings.R` (heavy); `ctest/run-test.c` (sites) |
| bound width   | `2 * .Machine$double.eps`                  | `test-validate.R`; `ctest/run-test.c` (sites) |
| no bound      | a bound at or past `BOUNDMAX = 0.25 * .Machine$double.xmax` in magnitude, or `NaN`, is none (PRIMA's `preproc.f90`) | `test-memory.R` (the estimate's count of bounds at `BOUNDMAX`, one rounding inside it, and past it, each side); `ctest/run-test.c` (numbers: `zpr_bobyqa_lower()` and `_upper()` at, past and inside it) |
| PRIMA's warnings kept | warnings per run, 32 (`ZPR_MAX_WARNINGS`); the rest counted | `ctest/run-test.c` (record: 31, 32, 33); `test-warnings.R` (31, 32, 33 and 34 sent through PRIMA's hook in a real run: one more warning naming the rest, "1 more warning", "2 more warnings", #38) |
| PRIMA's messages | characters, 511 (`ZPR_MESSAGE_SIZE - 1`), routine name and message together | `ctest/run-test.c` (record: the message and the name each at 510, 511 and 512) |
| numbers read and written | characters read, 1099 (`ZPR_NUMBER_SIZE - 1`); digits 0 to 64, exponent digits 1 to 9, width 0 to 1099; integers at `int`'s range | `ctest/run-test.c` (numbers: each end, one inside and one past) |
| large `n`     | variables, 2000 (`zuprima_large_problem`)  | `test-limits.R` |
| largest `n`   | variables, 46339 (PRIMA's 32-bit `(n + 1)(n + 2)`) | `test-limits.R` |
| memory estimate, from above | bytes: at most a fixed multiple of the measured peak | gap #35 |
| history buffer | rows of `n + 2` doubles: `min(maxfun, 64)`, then doubling; refused unasked past 2^48 bytes or `PTRDIFF_MAX` (not reached: 2^48 bytes of history) | `test-history.R` (`maxfun` 63, 64, 65, 127, 128, 129; a test-only byte limit at each growth's size - 1, size and + 1) |
| memory        | bytes, `zpr_run_memory()`'s estimate, allocated once before PRIMA starts; refused unasked past 2^48 or `PTRDIFF_MAX` | `test-memory.R` (a test-only limit at the estimate - 1, the estimate and + 1, each solver; problems past 2^48 and `PTRDIFF_MAX`); `ctest/heap-test.c` `make heap-check` (estimate at or above the measured peak heap, nothing left; gfortran, platforms.yaml) |
<!-- markdownlint-enable MD013 -->
