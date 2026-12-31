# CLAUDE.md

<!-- markdownlint-disable-next-line MD013 -->
This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Shared conventions

<!-- r-skills: shared-rules -->

The portfolio's shared rules (`workflow`, `r-package`, `ci`, `native-code`,
`correctness`, `assurance`) come from the
[r-skills](https://github.com/pedrobtz/r-skills) plugin's `rules/`, loaded at
session start because of the marker above. Never copy them here. Where this
file and a shared rule disagree, this file wins for this package. Cloud
sessions do not load the plugin and run without them.

## What this is

`zuprima` minimises a function of several variables from its values alone,
with no gradients, through a vendored copy of
[PRIMA](https://github.com/libprima/prima): Zaikun Zhang's modern-Fortran
rewrite of Powell's five solvers (UOBYQA, NEWUOA, BOBYQA, LINCOA, COBYLA),
called through PRIMA's own C interface. It offers one entry point,
`prima_minimize()`, `minqa`-compatible front ends (`bobyqa()`, `newuoa()`,
`uobyqa()`) and an `lme4` optimizer adapter. It is a solver package, sibling
of `zuqp`, and shares that package's result shape and condition
conventions. No runtime dependencies beyond R (`Depends: R (>= 4.1)`);
`minqa`, `nloptr` and `lme4` are only in `Suggests`, as test oracles.
It never offers gradient-based or global methods.

The specification is [`.agents/design.md`](.agents/design.md), adopted from
RFC 0012. It outranks this file: `CLAUDE.md` orients, the design decides.

## Current state

Design adopted 2026-12-09. Stage 0 gave the package its identity and CI:
real `DESCRIPTION`, routine registration with `R_init_zuprima` the only
export, the symbol test, the test runner and `skip_heavy()`. Stage 1
vendored PRIMA under `src/prima/`, patched, and builds it CRAN-clean with
gfortran and `flang-new` 23; `ctest/` drives it from C, and upstream's
own build gave the fixtures. Stage 2 added the evaluation trampoline and
`prima_minimize(method = "bobyqa")` with `prima_control()`. Stage 3 added
the other four solvers, `method = NULL` and every constraint kind.
#18 and #19 (2026-12-09) kept flang's automatic arrays off the C stack
(D19, since replaced by D31) and gave every run a memory check before
PRIMA starts (D20). Stage 4 added `callback` (D21),
`prima_control(history = TRUE)` (D22) and the result's `format()` and
`print()` methods. Stage 5 added the `minqa` front ends (`bobyqa()`,
`newuoa()`, `uobyqa()`, D23) and `prima_lme4_bobyqa()` for `lme4` (D24).
Stage 6 added the standard problem sets (More-Garbow-Hillstrom, Powell's
own; D25), `tools/run-benchmarks` (D26) and the CRAN suite's time budget
(D27). Stage 9 (full CI) turned on the `nosuggests` and `nold` legs and
took the result's `value` as the `f` of an evaluation within rounding of
`x` (D28). Stage 10 (2026-12-10) set `Version: 0.1.0`, wrote `NEWS.md`'s
first-release entry and `cran-comments.md` (its test environments are the
full profile's legs), and found the Title not in title case, the one
extra NOTE `_R_CHECK_CRAN_INCOMING_=TRUE` shows that CI's runs leave off.
0.1.0 was submitted on 2026-12-10 (`CRAN-SUBMISSION`). CRAN's incoming
pretest reported flang's non-portable `-mmlir`, so #74 made PRIMA's
automatic arrays allocatable (patch 0004, D31) and removed the flag;
`cran-comments.md` lists one NOTE, "New submission", for the
resubmission. Nothing is tagged or released.
The roadmap in `.agents/roadmap.md` takes it to v0.1.0.

## Versions and dependents

The current version's parent issue is
[#1](https://github.com/pedrobtz/zuprima/issues/1) for `v0.1.0`. Sibling
packages that depend on this one: `zupmxfit` (RFC 0072) uses
`prima_minimize(method = "bobyqa")` when installed and falls back to
`nlminb()`, so it never waits on this release.

## Commands

The shared commands, plus:

```sh
R CMD INSTALL . && Rscript tools/ci-run-tests.R     # the suite as CI runs it
ZUPRIMA_TEST_SEED=<n> Rscript tools/ci-run-tests.R  # replay a shuffled order
ZUPRIMA_HEAVY_TESTS=true Rscript -e 'devtools::test()'  # with the heavy sets
Rscript tools/test-times.R [tests]                  # seconds per test file (the 15 s budget)
Rscript tools/run-benchmarks [--set mgh|powell|all] [--reps N] [--out f.csv]
```

`tools/ci-run-tests.R` runs the installed package's tests in its namespace,
shuffled, with the seed printed. `tools/test-times.R` times the CRAN-visible
suite per file (and per test with `tests`). `tools/run-benchmarks` runs the
problem sets for zuprima's `minqa` front ends, `minqa`, `prima_minimize()`'s
defaults and `nloptr`, and prints design §14's measures; its results are
recorded in §14.

```sh
(cd ctest && make)                  # PRIMA without R: Rosenbrock, nesting, hooks, run layer
(cd ctest && make FC=flang-new-23)  # the same with flang
(cd ctest && make fixtures-check)   # bit for bit against the fixtures (x86_64 gfortran)
(cd ctest && make heap-check)       # memory estimate against peak heap (Linux, gfortran)
(cd ctest && make FC=flang-new-23 stack-check)  # no array of PRIMA's on flang's stack
tools/vendor-verify                 # src/prima/ against VERSION; --upstream re-vendors
tools/patches/make-0004             # rewrite patch 0004 (pin or patches 1 to 3 changed)
FC_PP=gfortran tools/vendor-prima   # re-vendor (see "Vendored native code")
tools/make-prima-fixtures           # rewrite the fixtures (x86_64 Linux gfortran)
```

`configure` writes `src/Makevars` from `src/Makevars.in`; `cleanup`
removes it with the objects and `.mod` files. Run `./cleanup` before
switching between an in-place build and `R CMD build`.

## Architecture

To be written as stages land; see `.agents/design.md` §4.

- `src/zuprima.c`: `R_init_zuprima()`, marked `attribute_visible`, the only
  exported symbol; it registers the `.Call` routines, turns dynamic lookup
  off and forces symbols.
- `src/prima/`: PRIMA's Fortran (pre-processed `.f90`) and C interface,
  generated by `tools/vendor-prima`; never edited by hand. Its `.mod` files
  are written to `src/`.
- `src/zpr_prima_hooks.c`: the C end of the patches, no R headers.
  PRIMA's `errstop()` and `warning()` land in the current
  `zpr_prima_record` (first errstop, the first 32 warnings and a count);
  a run pushes its own record and pops it after (`zpr_prima_hooks_push()`,
  `_pop()`), so nested runs keep theirs apart; `fprint()` is discarded,
  and numbers are formatted with `snprintf()`.
- `src/zpr_run.c`: one run of a PRIMA solver, no R headers, so `ctest/`
  drives it too. `zpr_run_minimize()` sets PRIMA's callback to zuprima's,
  which asks the run's stop function whether to end the run, giving it
  what PRIMA reports (`zpr_progress`: the best point, its value and
  constraint values, `nf`, `tr`), through one saved and restored static
  pointer (D3), and pushes the run's record.
  Also `zpr_bobyqa_start()`, where BOBYQA starts from `x0`, the
  constants R's validation shares with PRIMA, and `zpr_run_memory()`,
  the most bytes the solver may hold at once, from PRIMA's declarations
  and gfortran's array temporaries (D20; each term names its arrays).
- `src/zpr_eval.c`: the trampoline and the `.Call` entries
  (`zpr_minimize`, `zpr_build_info`, `zpr_run_state` and the history's
  hooks for tests). Each
  evaluation calls `fn`, then `nonlinear` if there is one, under
  `R_tryCatch()` (errors, interrupts) inside `R_UnwindProtect()`, whose
  clean-up `longjmp`s back past its own frame only (D17). For COBYLA with
  `nonlinear`, the first evaluation, at `x0`, runs before PRIMA, learns
  `m`, and reaches PRIMA as `f0` and `nlconstr0` (D18). The stop
  function, `zpr_eval_stop()`, calls the user's callback inside the same
  guards (`zpr_eval_guard()`), by name, unless an evaluation has failed;
  `isTRUE()` of its value stops the run (D21). With `history = TRUE`,
  each evaluation first makes room for its row (`zpr_history_reserve()`:
  `min(maxfun, 64)` rows of `n + 2` doubles, then doubling, through
  `R_Realloc()` under `R_tryCatchError()`; a failure is state `memory`,
  `zuprima_cannot_allocate` with `result`), then appends `x`, `f` as
  `fn` returned it and the constraint violation computed in C. The
  buffer is owned by an external pointer in the protected `keep` list,
  freed once the result is built, or by its finalizer after
  `R_ContinueUnwind()` (D22; `zpr_history_test_limit` and
  `zpr_history_live` for tests; `zpr_validate_test_skip` skips the C
  check once and `zpr_prima_test_report` calls PRIMA's errstop and
  warning hooks, for #38 and #50). Before PRIMA
  starts, the memory check allocates `zpr_run_memory()`'s bytes once
  with `R_Calloc()` under `R_tryCatchError()` and frees them; failing
  that, or past 2^48 bytes or `PTRDIFF_MAX` (asked of no allocator), the
  result is `list(memory = bytes)` and R raises
  `zuprima_cannot_allocate` (D20; `zpr_memory_test_limit` for tests).
  `src/zpr_validate.c` repeats R's checks (a failure is
  `zuprima_internal_error`); `src/zpr_result.c` returns the run as a
  list that `R/prima.R`'s `zpr_finish()` turns into the result and the
  conditions.
- `src/zpr/zpr_probe.f90`: zuprima's own Fortran, compiled with PRIMA's
  flags: whether this build fuses multiply-adds, and the compiler's
  version, for the tests' `fixtures_exact()`. In a subdirectory so R
  still links the package as one without top-level Fortran.
- `R/build.R`: `zpr_build()` (internal) and `zuprima_info()`, the one
  export that reports the build: the PRIMA commit, release and patches from
  `R/prima-version.R` (written by `tools/vendor-prima`, checked against
  `VERSION` by `tools/vendor-verify`), then `zpr_build()`'s compiler and
  FMA facts (#31).
- `R/result.R`: `format()` and `print()` for `zuprima_result`: the solver
  and status, then one labelled line per field (numbers through
  `format()`, one at a time, at most 8 of them).
- `R/minqa.R`: the `minqa` front ends and the `lme4` adapter, all through
  `zpr_minqa()`: `minqa`'s control names and defaults
  (`zpr_minqa_control()`, `zpr_minqa_settings()`, run once `par` and the
  bounds are valid), `...` bound to `fn` there (never passed through
  `prima_minimize()`'s arguments), then `zpr_solve()` with `x0_name =
  "par"` and `zuprima_x0_adjusted` unsignalled, and `ierr` from
  `zpr_minqa_ierr`, the table in `?bobyqa`. A plain list, no class.
- `R/prima.R`: `prima_minimize()` checks `fn` and `nonlinear`, binds
  `...` and calls `zpr_solve()`, which does the run for it and the front
  ends; `prima_control()`, the solver choice
  (`zpr_method()`, PRIMA's Python rule), validation (every default made
  explicit, per solver; linear constraints passed as `t(A)`, row-major;
  `x0` moved where BOBYQA would start, with `zuprima_x0_adjusted`;
  `control` checked again however it was made, #44; the front ends'
  settings through `zpr_solve(settings = )`), and
  `zpr_finish()`: status names, `"nan_inf_f"` when every value was
  capped at `zpr_funcmax` (D29), PRIMA's warnings as
  `zuprima_solver_warning`, then the condition from `fn`, `nonlinear` or
  the callback raised again with `result`, and the history as a data
  frame (`zpr_history_frame()`). `R/conditions.R`: the condition helpers, and `zpr_user_call()`: the
  call as written, or the function's name under `do.call()` (#28).
- Exports: `configure` probes the linker and writes `src/Makevars` from
  `src/Makevars.in`, with `-Wl,--version-script=zuprima.map` or
  `-Wl,-exported_symbol,_R_init_zuprima`; `PKG_CFLAGS = $(C_VISIBILITY)`
  for C. No Fortran flag: patch 0004 keeps flang's arrays off the stack
  (D31). Windows has `src/Makevars.win` and `src/zuprima-win.def`. A new
  exported entry point goes in `src/zuprima.map`, `configure`'s macOS
  flag and the `.def`; there should never be one.
- `src/Makevars.in` and `src/Makevars.win` are generated from
  `tools/Makevars.in`: objects in PRIMA's build order, module
  dependencies, `all: $(SHLIB)` first, `$(FLIBS)` in `PKG_LIBS` (R adds
  it only when `src/` itself holds Fortran). Edit the template, then
  re-run `tools/vendor-prima`.
- `ctest/`: `prima-test.c` (each solver on Rosenbrock, a run nested in
  another's objective, a warning through the hooks), `hooks-test.f90`
  (number formatting against the compiler's own `WRITE`; `validate()`
  returns), `fixtures.c` (the fixture driver, shared with
  `tools/make-prima-fixtures`), `heap-test.c` with `heap-peak.c` (an
  `LD_PRELOAD` interposer: `zpr_run_memory()` at or above each run's peak
  heap, nothing left after it, over 102 runs). Builds with any `FC`, in
  `ctest/build/<compiler>/`, with no flag, and fails on any compiler
  message about the vendored code. `fixtures-check` builds again in
  `ctest/build/<compiler>-fixtures/` with `-ffp-contract=off`.
  `stack-check` (flang only) compiles PRIMA to LLVM IR in
  `ctest/build/<compiler>-ir/` and fails on any `alloca` sized at run time
  but a character buffer's (D31).

## Invariants that are easy to break

These are fixed by the design before any code exists:

- **No R error, interrupt or other non-local exit may unwind through
  Fortran frames.** Every call to `fn`, `nonlinear` or `callback` runs
  under `R_tryCatch()` for errors and interrupts (polled with
  `R_CheckUserInterrupt()` inside it), within `R_UnwindProtect()` for
  anything else, and all become PRIMA's `terminate` flag; the condition
  is re-raised in R, or the exit continued, after `prima_minimize()`
  returns. Nothing that can fail to allocate may run between PRIMA's
  call and the guards: the history grows inside them. A longjmp across
  Fortran leaks gfortran's allocatables and leaves PRIMA's state
  half-updated (§4, D2, D17).
- **The callback context is one static pointer, saved and restored** around
  each run, because `prima_callback_t` has no user-data argument. A nested
  `prima_minimize()` inside `fn` breaks if it is not restored (§4, D3).
- **zuprima's object files reference no `_gfortran_stop_*`,
  `_gfortran_st_*`, flang `_FortranAio*` or `_FortranAStopStatement*`,
  `exit` or stdio symbol.** `error stop` would kill R; any Fortran write
  draws a CRAN NOTE. Both are patched out of the vendored code (§8.2, D5),
  and `test-symbols.R` checks the objects, not the shared object, which
  holds flang's statically linked runtime whoever calls it.
- **No object may ask for an executable stack.** glibc 2.41 and later
  refuse to load it. An internal procedure passed as an argument does it
  (trampolines); patch 0003 removed PRIMA's (§8.2 item 4, D14). Check
  with `readelf -SW <obj> | grep GNU-stack` (flags `X`) on Linux.
- **`R_init_zuprima` is the only exported symbol**: hidden visibility for
  C, the linker's export list for Fortran (D15). Internal C names use
  `zpr_` / `ZPR_`.
- **zuprima's own C allocates only through R** (`R_alloc()`,
  `R_Calloc()`, R's vectors), never `malloc()`, `calloc()` or
  `realloc()`. `alloc-failure.yaml` exempts every allocation called from
  `zuprima.so` (PRIMA's), so a direct call would be neither counted nor
  failed; check with `nm -u` on `src/zpr_*.o` and `src/zuprima.o`.
- **`zpr_run_memory()` follows PRIMA's arrays at the vendored commit.**
  A re-vendor or patch that changes a solver's arrays changes the
  estimate: `make heap-check` with gfortran must still pass (D20).
- **No automatic array in `src/prima/`, and no compiler-specific flag.**
  flang puts automatic arrays on the C stack, where PRIMA's overflow it
  from `n = 255`, and its only way to move them, `-mmlir
  -fdynamic-heap-array`, draws a NOTE at CRAN's incoming pretest (#74).
  Patch 0004 makes them allocatable; a re-vendor re-runs
  `tools/patches/make-0004`, and `make FC=flang-new-23 stack-check` must
  pass (D31). Never add a flag `--as-cran` reports instead.
- **Every check PRIMA's own `validate()` would make is made first** in R and
  `src/zpr_validate.c`, so status `"invalid_input"` is never reached;
  reaching it is an internal error (§4, §6). The same goes for every
  value PRIMA would revise with a warning (D16): change a default or a
  check in R, and `zpr_validate.c`, `zpr_bobyqa_start()` and
  `ctest/run-test.c`'s warning sites with it.
- Messages and documentation are in en-GB.

## Testing

- `test-symbols.R`: the shared object exports only `R_init_zuprima` (`nm`,
  or `objdump -p` on Windows; it skips only where the tool is absent), and
  R's DLL table shows dynamic lookup off and symbols forced. Helpers in
  `helper-symbols.R`. The object files reference no forbidden symbol
  (`object_symbols()` and `forbidden_symbol()` in `helper-vendor.R`):
  `libs/symbols.rds` under R CMD check, `nm` on `src/` objects under
  `devtools::test()`; it skips only when neither exists.
- `test-vendor.R`: every file under `src/prima/` has the SHA-256
  `VERSION` records, both directions (needs R 4.5's `tools::sha256sum()`);
  the fixtures' commit is `VERSION`'s. `zuprima_source_dir()` finds the
  sources beside the tests or in `00_pkg_src`.
- `tests/testthat/fixtures/prima-<solver>.json`: upstream PRIMA's results
  (design D11), one JSON object per run and line, doubles as C `%a`
  strings that `as.numeric()` reads exactly, made with
  `-ffp-contract=off`. Fused multiply-add changes every run, and gcc on
  `ubuntu-latest` (Ubuntu 26.04) defaults to `-march=x86-64-v3`, which
  has it (design §13). Stage 2 compares with them.
- `skip_heavy()` (`helper-heavy.R`, tested in `test-heavy.R`) skips unless
  `ZUPRIMA_HEAVY_TESTS=true`. The CRAN suite must stay under 15 s; heavy
  problem sets go behind it. The coverage workflow's native job sets it.

- `test-bobyqa.R`: the BOBYQA fixtures bit for bit where
  `fixtures_exact()` (`helper-fixtures.R`, its own test there) says the
  build can, their optima to `rhoend` everywhere (`expect_optimum()`),
  and `minqa::bobyqa()` reaching them. `test-evaluate.R`: the trampoline
  (a logging `fn`; errors, interrupts, invalid values, non-local exits,
  nesting; `expect_no_run_left()`). `test-validate.R`, `test-limits.R`
  (with BOBYQA and LINCOA at `n = 400` and COBYLA with 600 constraints
  on every build, #18, #74), `test-warnings.R` (one test per PRIMA warning
  site the solvers can reach, with `ctest/run-test.c` showing PRIMA's
  side). `test-memory.R`: the memory check, straddled with a test-only
  limit (`local_memory_limit()` in `helper-memory.R`), and problems past
  any address space refused; a bound at `BOUNDMAX` counted as none.
- `test-solvers.R`: NEWUOA, UOBYQA, LINCOA and COBYLA fixtures bit for bit
  where `fixtures_exact()` says so; elsewhere a converged run reaches one
  of the minima upstream's runs of the problem reach (`fixture_minima()`,
  `expect_known_minimum()`; chained Rosenbrock has two). `minqa` and
  `nloptr` as second oracles; Hock and Schittkowski problems with
  published optima (`helper-problems.R`). `test-constraints.R`:
  `constraint_violation` and `nonlinear` recomputed in R, `nonlinear`
  through the trampoline, refused rows. `test-method.R`: `method = NULL`
  against PRIMA's Python rule (`helper-method.R`).
- `test-callback.R`: the callback's arguments against a logging `fn`
  (`traced()` in `helper-callback.R`), `TRUE` and only `TRUE` stopping
  with no evaluation after it, errors, interrupts, restarts and exiting
  handlers from it, and runs nested in `fn` and in the callback leaving
  the outer run and its callbacks identical (`nested_runs()`; fails with
  the D3 restore removed). `test-history.R`: one row per evaluation that
  returned, `f` and `cstrv` recomputed, after every kind of stop, growth
  straddled at 64 and 128 rows and refused with a test-only byte limit
  (`local_history_limit()`), the finalizer after a restart
  (`history_buffers()`). `test-result.R`: `zuqp`'s shared fields and
  section 5's (`helper-result.R`), and print snapshots
  (`_snaps/result.md`) of results made by hand.
- `test-conditions.R`: one snapshot per condition class, message and
  call (`_snaps/conditions.md`, `cran = TRUE`: CI does not set
  `NOT_CRAN`). `test-symbols.R` also checks zuprima's own objects for C
  allocators (`c_allocator()`). `test-helpers.R` runs each test file that
  calls `set.seed()` and checks it leaves the generator as it found it
  (#48). The interrupt polls are tested with a real SIGINT (Unix, #49).
- `test-minqa.R`: `minqa`'s own examples against `minqa` and the known
  minimum; the settings against `minqa`'s own `commonArgs()`
  (`minqa_settings()`) through runs identical to `prima_minimize()`'s
  (`explicit_run()`, `helper-minqa.R`); the `ierr` table one row per
  status (`ierr_table`, transcribed; rows no run reaches through a mocked
  `zpr_solve()`); refusals, `...`, names. A run's `value` is the `f` of
  a `history` row within a few ulps of `x` (`expect_value_evaluated()`,
  `expect_reported_value()` in `helper-fixtures.R`; `fn(x)` bit for bit
  only for LINCOA and COBYLA, D28), and `minqa` is no oracle where its
  own run fails: on the tight-bounds example its FMA build stops with
  `ierr` 3. `test-lme4.R`: `lmer()` on
  `sleepstudy` and `glmer()` on `cbpp` (`helper-lme4.R`) against
  `minqa::bobyqa` and lme4's default optimizer, `refit()`, `summary()`,
  lme4's convergence warning. It relies on zuprima being attached, as
  every test runner attaches it.
- `ctest/run-test.c`: the run layer without R (stop, progress, nesting, records),
  PRIMA's warning sites and the inputs just inside them (each solver's
  `MAXFUN`, LINCOA's zero rows and infeasible start, COBYLA's filter;
  LINCOA losing an overflowing row, the capped run's `f`, each solver's
  default `RHOEND`, a refused start),
  COBYLA given `f0` and `nlconstr0` against COBYLA evaluating `x0`
  itself, `zpr_bobyqa_start()` against PRIMA's first evaluated point, the
  record's limits (32 warnings, 511-character messages) and the number
  hooks' (clamps, `int` saturation, 1099 characters read) straddled,
  the probe. `ctest/heap-test.c`: the memory estimate's oracle (gfortran
  only: flang 23 leaks, #22).

- `test-problems.R`: the standard problem sets, `fixtures/problems-mgh.csv`
  (the 35 More-Garbow-Hillstrom functions, 40 instances) and
  `fixtures/problems-powell.csv` (Powell's ARWHEAD, CHROSEN, PENALTY1, the
  random trigonometric problems of his NEWUOA and BOBYQA papers), each with
  its published optimum, starting point and the settings it is run with; the
  headers give every source and what was cross-checked. The functions are
  `helper-mgh.R`'s. Cheap and CRAN-visible: the data checked (every published
  minimum is where its function says; `expect_published()` accepts the
  published optimum and refuses one beyond `rhoend`). Heavy
  (`skip_heavy()`): each solver on each instance to the published optimum
  (`expect_published()`: `expect_optimum()` with the paper's printed digits
  allowed, and a thousandth of a small minimum), `minqa` on the instances
  it can run, evaluation counts recorded in the log, not asserted. `minqa`
  aborts R (a C++ exception) or does not return on some of them (the
  fixtures' `minqa` column leaves them out); `nloptr`'s Powell-derived
  solvers are in `tools/run-benchmarks` only (D25).
- The CRAN suite's budget is 15 s of R CMD check's time on the slowest leg
  (Windows, run by the full profile only: 8.3 s at Stage 6, with 9.4 s as
  `Rscript tools/test-times.R` totals here without `test-symbols.R`, 9.8 s
  after Stage 11's review fixes, from 8.6 on the same machine; a
  runner's speed varies by half and 5 s are before the first test, so keep
  that total under about 10 s). Measure before and after adding tests, and
  use `Rscript tools/test-times.R tests` to find the cost. testthat charges
  about 1 ms for every expectation that passes (3 ms for `expect_true()`,
  `expect_false()`, `expect_null()` and `expect_identical()` without
  `helper-fast.R`, 10 ms for `expect_equal()`, `expect_error(class =)` 6 ms)
  and 4 to 11 ms for every `test_that()`. So a test of many cases is written
  `test_that("...", quick_expectations({ ... }))` (`helper-fast.R`: the
  passes registered once, every failure, skip and error as they are; tested
  in `test-helpers.R`), `invalid_refusal()`/`expect_refused()`
  (`helper-runs.R`) catch a refusal's class with `tryCatch()`, and a loop of
  hundreds of checks makes one expectation of a list of misses.
  A property test over random cases draws `cases(cran, heavy)` of them, and
  the tests that are not bit for bit take `fixture_runs()`, not
  `read_fixtures()`: the n = 10 and the cut-off runs wait for the heavy set.

## Continuous integration

Calls the shared `r-cmd-check`, `coverage`, `assurance`, `cran-release`,
`native-checks` (sanitizers, valgrind, lto, rchk, analyzers,
cran-special), `gctorture`, `platforms`, `alloc-failure`, `mutation`,
`vendor` and `vendor-upstream` workflows from `pedrobtz/r-actions` (`@v1`; the write-token callers,
`coverage` and `cran-release`, pinned to the v1 commit), plus a `pkgdown`
workflow on `r-lib/actions`. No workflow of its own.

- `R-CMD-check.yaml`: `profile: auto`; the default runner legs plus Windows
  on R-devel, and `nosuggests` and `nold` (full profile only);
  `tests/testthat.R` runs nothing without testthat, which `nosuggests`
  lacks. Weekly full run Saturday 14:38 UTC.
  `pre-install: Rscript tools/ci-binaries.R` takes the Suggests and
  rcmdcheck as cran.r-universe.dev binaries on the R-devel Linux legs, and
  pandoc from GitHub, then skips pak's apt step if they all load; that
  keeps the quick `clang23` leg under five minutes (roadmap, Stage 0).
  No `env`: each image keeps its own `_R_CHECK_COMPILATION_FLAGS_KNOWN_`,
  as CRAN's checks do, so a non-portable flag fails the leg (D31; the
  line that listed `-mmlir` went with the flag, #74).
- `coverage.yaml`: `native: true`, running `tools/ci-run-tests.R` with
  `ZUPRIMA_HEAVY_TESTS=true`.
- `assurance.yaml`: `ungated-jobs: fail`.
- `native-checks.yaml`: rchk leaves out `prima/*` and `zpr/*` objects
  (no R API there); analyzers report `src/prima` without gating on it;
  valgrind reads `tools/valgrind.supp` (gfortran's `realloc(p, 0)` for
  PRIMA's empty array constructors, from `zuprima.so` only). Weekly
  Saturday 14:47 UTC.
- `gctorture.yaml`: quick step on pull requests (`quick-step: 1000`,
  widened in Stage 5 when loading lme4 took the run past its 10-minute
  budget), step 100 weekly (Saturday 15:07 UTC) and on dispatch; a scheduled
  failure keeps one `gctorture` issue.
- `platforms.yaml`: Ubuntu only, `tools/ci/platform.sh ubuntu`: `ctest/`
  with gfortran (`-Wall -pedantic`) and apt.llvm.org's `flang-new-23`
  (`-pedantic`), `heap-check` with gfortran, `fixtures-check` on x86_64,
  and `stack-check` with flang (D31). Weekly Saturday 14:52.
- `alloc-failure.yaml`: weekly Saturday 14:57 UTC and on dispatch; one
  sweep, `tools/alloc-exercise.R` (the trampoline), from a baseline that
  stops before the first run, with `exempt-callers:
  "zuprima.so|libgfortran"` (PRIMA cannot survive a failed allocation;
  the memory check stands before it, D20) and `max-allocations: 5000`,
  the whole workload; `target-pattern` counts the runs the check
  refused. The exercise runs with R's JIT off: R 4.6's TRE crashes when
  an allocation in a regex compile fails, and the byte compiler compiles
  regexes (#24; fixed in R-devel r91008, so turn the JIT back on once
  the runners' R has it). The `ctest/run-test --alloc` sweep was removed
  (#19).
- `mutation.yaml`: weekly Saturday 15:02 UTC and on dispatch; mutants in
  the C `ctest/` links (`zpr_run.c`, `zpr_prima_hooks.c`), killed by its
  three programs. Reported, never gated.
- `vendor.yaml`: `tools/vendor-verify` (on CI it also re-vendors from
  upstream); a pull request touching `src/prima/` must change
  `src/prima/VERSION`.
- `vendor-upstream.yaml`: weekly, an issue when PRIMA releases past
  `VERSION`'s `release:` (`v0.7.2`).
Acceptance requires an `R CMD check --as-cran` leg built with `flang-new`
as well as gfortran (design §18). The `flang-new` leg is the `clang23`
container with a stanza in the caller's `container-makevars` that links
flang's runtime (design D12); keep the stanza when r-actions changes its
default lines, and drop it once r-hub or r-actions fix the image.

## Vendored native code

PRIMA, BSD-3-Clause, Zaikun Zhang (`ctb`, `cph` in `Authors@R`; licence
in `inst/COPYRIGHTS`). Pinned to `main` commit
`2e786b40d7a3a368352a41ac6c58e5a123804d06` (2026-12-07), no tag: the
newest release it contains is `v0.7.2` (design D10). `src/prima/VERSION`
records the commit, the patches, the pre-processor and the SHA-256 of
every file.

Local patches, `tools/patches/`, applied in order to upstream before
pre-processing (design §8.2):

1. `0001-errstop-returns.patch`: `errstop()` and `warning()` call C
   (`zpr_prima_errstop()`, `zpr_prima_warning()`) instead of writing to
   `STDERR` and `ERROR STOP`; `errstop()` returns.
2. `0002-no-fortran-io.patch`: `string.f90`'s number conversions call C;
   `fprint()` hands its string to C, which discards it.
3. `0003-no-trampolines.patch`: the C interface's objective and callback
   wrappers are module procedures, with the C pointers and user data in
   saved-and-restored module variables, so no object asks for an
   executable stack.
4. `0004-allocatable-work-arrays.patch`: every automatic array becomes an
   allocatable array with the same bounds, allocated after its
   procedure's specification statements (451 in 42 files), so flang
   keeps them off the C stack with no flag (D31, #74). Written by
   `tools/patches/make-0004` from upstream with patches 1 to 3; re-run
   it, never edit the patch.

Not a patch: `-DPRIMAC_STATIC` in `PKG_CPPFLAGS` keeps `__declspec` out of
`prima.h` on Windows.

To move the pin or change a patch: edit `PRIMA_COMMIT`,
`PRIMA_COMMIT_DATE` and `PRIMA_RELEASE` in `tools/vendor-prima`, or the
patch (regenerate it as a `git diff` against upstream, keeping its
header); re-run `tools/patches/make-0004` (it reads the pin and applies
patches 1 to 3); run `FC_PP=gfortran tools/vendor-prima`, then
`tools/vendor-verify --upstream`; rewrite the fixtures with
`tools/make-prima-fixtures` on x86_64 Linux (its header shows a podman
line); run `ctest/` with gfortran and flang, `make heap-check` with
gfortran (the memory estimate, D20), `make stack-check` with flang
(D31), and the R tests. The
pre-processor must be gfortran's (`-E -cpp -P -undef`); `vendor.yaml`
re-vendors on CI and compares byte for byte, ignoring only the
pre-processor's version line.

Known upstream issues, collected in #21 (which to report upstream is
decided before v0.1.0; nothing is filed on libprima/prima meanwhile):
`<solver>_c` deallocates `xl_loc` when `xu_loc` is allocated (`if
(allocated(xu_loc)) deallocate (xl_loc)`), so pass both bounds or
neither. flang puts automatic arrays on the stack, where BOBYQA
overflowed R's 8 MB stack from `n = 255` (#18); upstream's CMake passes
`-mmlir -fdynamic-heap-array`, which R CMD check reports as non-portable,
so patch 0004 makes them allocatable (D31, #74). flang 23 also leaks the
temporaries of PRIMA's left-hand vector subscripts, `y(trueloc(...)) =`,
on every evaluation (#22, undecided; `heap-check` runs with gfortran
only). `safealloc()` assigns to the array before `validate()` sees a
failed allocation (writing through an unallocated array), and
`validate()` now returns; and the gfortran runtime's
`_gfortran_os_error_at` still ends the process when an automatic array
cannot be allocated. Stage 2's alloc-failure sweeps found both; the
memory check refuses a run before PRIMA starts instead (D20, #19), and
overcommitted memory can still end R mid-run. And
`prima_init_result()` frees `result->x`
without setting it to `NULL` when its second `malloc()` fails, so
`zpr_run_minimize()` frees nothing after `PRIMA_MEMORY_ALLOCATION_FAILS`.
That second `malloc()` is of `m_nlcon` doubles, 0 for every run without
nonlinear constraints: where `malloc(0)` returns `NULL` (not glibc,
macOS or Windows), every such run would be an internal error. Found in
Stage 3; and LINCOA never sets `ZERO_LINEAR_CONSTRAINT` at this commit.
