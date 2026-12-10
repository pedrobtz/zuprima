# zuprima: roadmap

Status: draft 2026-12-09. Implements [design.md](design.md); replaces the
stage table that was its §17.
Target: v0.1.0, the first release (r-universe, then CRAN when decided).
Tracking: [v0.1.0 (#1)](https://github.com/pedrobtz/zuprima/issues/1), with
one sub-issue per stage.

## Stages

| Stage | Title | CI | Issue | Pull request | Done |
| --- | --- | --- | --- | --- | --- |
| 0 | [Package identity](#stage-0--package-identity) | quick | [#2](https://github.com/pedrobtz/zuprima/issues/2) | [#15](https://github.com/pedrobtz/zuprima/pull/15) | 2026-12-09 |
| 1 | [Vendor PRIMA](#stage-1--vendor-prima) | full | [#3](https://github.com/pedrobtz/zuprima/issues/3) | [#16](https://github.com/pedrobtz/zuprima/pull/16) | 2026-12-09 |
| 2 | [Trampoline and BOBYQA](#stage-2--trampoline-and-bobyqa) | full | [#4](https://github.com/pedrobtz/zuprima/issues/4) | [#17](https://github.com/pedrobtz/zuprima/pull/17) | 2026-12-09 |
| 3 | [All five solvers](#stage-3--all-five-solvers) | quick | [#5](https://github.com/pedrobtz/zuprima/issues/5) | [#20](https://github.com/pedrobtz/zuprima/pull/20) | 2026-12-09 |
| 4 | [Callback and history](#stage-4--callback-and-history) | full | [#6](https://github.com/pedrobtz/zuprima/issues/6) | [#26](https://github.com/pedrobtz/zuprima/pull/26) | 2026-12-09 |
| 5 | [minqa front ends and lme4 adapter](#stage-5--minqa-front-ends-and-lme4-adapter) | quick | [#7](https://github.com/pedrobtz/zuprima/issues/7) | [#27](https://github.com/pedrobtz/zuprima/pull/27) | 2026-12-10 |
| 6 | [Problem sets and benchmarks](#stage-6--problem-sets-and-benchmarks) | quick | [#8](https://github.com/pedrobtz/zuprima/issues/8) | [#30](https://github.com/pedrobtz/zuprima/pull/30) | 2026-12-10 |
| 7 | [Documentation](#stage-7--documentation) | quick | [#9](https://github.com/pedrobtz/zuprima/issues/9) | [#32](https://github.com/pedrobtz/zuprima/pull/32) | 2026-12-10 |
| 8 | [Assurance](#stage-8--assurance) | quick | [#10](https://github.com/pedrobtz/zuprima/issues/10) | [#36](https://github.com/pedrobtz/zuprima/pull/36) | 2026-12-10 |
| 9 | [Full CI](#stage-9--full-ci) | full | [#11](https://github.com/pedrobtz/zuprima/issues/11) | [#39](https://github.com/pedrobtz/zuprima/pull/39) | 2026-12-10 |
| 10 | [v0.1.0 readiness](#stage-10--v010-readiness) | full | [#12](https://github.com/pedrobtz/zuprima/issues/12) | [#40](https://github.com/pedrobtz/zuprima/pull/40) | 2026-12-10 |
| 11 | [Review](#stage-11--review) | full | [#13](https://github.com/pedrobtz/zuprima/issues/13) | [#68](https://github.com/pedrobtz/zuprima/pull/68) | |

Stage 1 is a go/no-go: if the patched Fortran cannot be made clean under
both gfortran and `flang-new`, work stops and the design returns to the
maintainer (design §17 note, now here).

## Stage 0 — Package identity

**Issue.** [#2](https://github.com/pedrobtz/zuprima/issues/2), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `quick`.

**Goal.** The package has its real identity and the CI it will be built
under, before any solver code exists.

**Work.**

- `DESCRIPTION`: real Title and Description, `Authors@R` (`aut`, `cre`,
  `cph`), `Depends: R (>= 4.1)`, `Language: en-GB`, `Suggests: minqa,
  nloptr, lme4, testthat, withr` (design §12). PRIMA's authors are added
  as `cph`/`ctb` in Stage 1, with the code.
- `src/Makevars` with hidden visibility for C; `src/zuprima.c` registers
  routines so `R_init_zuprima` is the only exported symbol (design §3, §12).
- `tests/testthat/test-symbols.R`: the exported-symbol check, written now
  so every later stage runs under it.
- Test runner: `tools/ci-run-tests.R`, shuffled with its seed printed,
  coverage on; `skip_heavy()` helper (design §13).
- CI: the `R-CMD-check` caller with the Windows R-devel runner row;
  `assurance.yml` with `ungated-jobs: fail`; the weekly schedule slot.
- `.agents/assurance.md` from the template, kinds `compiled` and `spec`;
  every row a `gap` pointing at the stage that fills it.
- Record in the roadmap anything tuned to keep the quick profile under five
  minutes.

**Tests.**

- Exported symbols: `nm` on the built shared object lists only
  `R_init_zuprima`, in `tests/testthat/test-symbols.R`.

**Exit criteria.**

- A quick-profile pull request run is green and every check finishes in
  under five minutes.
- `assurance.yml` passes on the new `.agents/assurance.md`.
- `test-symbols.R` exists and was seen to fail with a deliberately exported
  function.

**Design.** [§3](design.md#3-position-in-the-zu-family),
[§12](design.md#12-build-portability-and-cran).

**Tuned (2026-12-09).** The first quick run's `clang23` leg took 5m45s,
4m50s of it building every Suggests from source on R-devel (the Rcpp,
RcppEigen, lme4 chain about 2.5 minutes). With binaries, two of the next
three runs still took about 6 minutes: pak installed 57 MB of build-time
system packages and pandoc from a slow Ubuntu mirror. `tools/ci-binaries.R`,
the R-CMD-check caller's `pre-install`, now installs the Suggests and
rcmdcheck as cran.r-universe.dev binaries on the R-devel Linux legs, takes
pandoc from its GitHub release, and turns pak's system-package step off
only when every one of those packages loads. The full profile and the
`quick-containers` list are untouched.

## Stage 1 — Vendor PRIMA

**Issue.** [#3](https://github.com/pedrobtz/zuprima/issues/3), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `full — a vendored library added, and the go/no-go on both Fortran
compilers`.

**Goal.** PRIMA's Fortran and C interface build from package sources,
patched, with no forbidden symbol, under gfortran and `flang-new`.

**Work.**

- `tools/vendor-prima`: fetch the pinned tag, copy the §8.1 file set, apply
  the §8.2 patches, pre-process the `.F90` files (D4), generate the ordered
  object list and module dependencies, write `src/prima/VERSION` (tag,
  commit, SHA-256 per file).
- `src/prima/` as the script leaves it; `LICENCE.txt` into
  `inst/COPYRIGHTS`; PRIMA's authors in `Authors@R`.
- The `flang-new` leg: the `R-CMD-check` caller's `container-makevars`
  keeps r-actions' default lines and adds the flang stanza (link
  `libflang_rt.runtime.a`, `FCFLAGS = $(FFLAGS)`), so the `clang23`
  container, which already uses `flang-new-23`, links. Issues filed at
  r-hub/containers (the image's `FLIBS`) and r-actions (adopt the stanza;
  log `FC`, `FFLAGS`, `FCFLAGS`, `FLIBS`).
- The generated `src/Makevars` puts `all: $(SHLIB)` before the module
  dependency rules.
- `ctest/`: a C driver that calls `prima_minimize()` for each solver on
  Rosenbrock through `prima.h`, built without R headers. It is the harness
  later stages use for `alloc-failure` and `mutation`.
- `tools/make-prima-fixtures`: builds upstream PRIMA, unpatched, at the
  vendored commit with upstream's own CMake, runs a C driver over a fixed
  problem set with every option explicit, and writes
  `tests/testthat/fixtures/prima-*.json` (`x`, `f`, `cstrv` as `%a` hex,
  `nf`, status) with provenance: commit, compiler, flags, OS, arch. Its
  objectives are scalar loops written in the same operation order in C and
  R. No Python anywhere.
- `native-checks.yaml` (sanitizers, valgrind, rchk with the Fortran objects
  excluded, analyzers) and `gctorture.yaml` callers; `vendor.yml` and
  `vendor-upstream.yml` callers.
- Compile time, compiler warnings under CRAN's gfortran and `flang-new`
  flags, and the compiled-code NOTE, recorded in the design (§12).
- `.agents/assurance.md`: the required-check rows these callers back.

**Tests.**

- No `_gfortran_stop_*`, `_gfortran_st_write`, flang's
  `_FortranAStopStatement*` or `_FortranAio*`, `exit` or stdio symbol in
  the package's own object files (the flang runtime is linked statically,
  so the `.so` alone is the wrong place to look): `nm`, in
  `test-symbols.R`.
- The fixtures' commit equals `src/prima/VERSION`'s, in
  `test-vendor.R`.
- Vendored files match `src/prima/VERSION`: recomputed hashes, in
  `vendor.yml` and `tests/testthat/test-vendor.R`.
- PRIMA builds and solves under both compilers: `ctest/` reaches
  Rosenbrock's known optimum `(1, 1)` with each solver, run by
  `tools/ci/platform.sh` on Ubuntu.

**Exit criteria.**

- A full-profile run is green on the pull request, including the
  `flang-new` leg, with no compiler warning from `src/prima/`.
- `R CMD check --as-cran` shows no compiled-code NOTE.
- Each test above exists and was seen to fail: the symbol test with the
  `errstop` patch reverted, the hash test with one vendored byte changed.
- If either compiler cannot be made clean, the stage stops and reports to
  the maintainer instead of merging.

**Done (2026-12-09): go.** Clean under gfortran 13.3, 14.2 and 15.3 and
`flang-new` 23: no compiler warning from `src/prima/`, "checking compiled
code ... OK", loads, and `ctest/` solves with both. Additions and
deviations, each recorded in the design:

- A third patch, `0003-no-trampolines` (design §8.2 item 4, D14): PRIMA's
  C interface passed internal procedures, whose trampolines make the
  object ask for an executable stack, which glibc 2.41 and later refuse
  to load. Without it neither compiler's build loads in `clang23`.
- Exports by the linker, through a new `configure`, not visibility
  (design §12, D15): gfortran ignores `-fvisibility=hidden` for Fortran
  and flang 23 rejects it. `src/Makevars` is now generated.
- `$(FLIBS)` in `PKG_LIBS` (design §8.3): R links the Fortran runtime
  only when `src/` itself has Fortran sources.
- `ctest/` also tests the hooks (`hooks-test.f90`, number formatting
  against the compiler's own `WRITE`) and a run nested in another's
  objective, and compares the vendored build with the fixtures bit for
  bit (`make fixtures-check`, all 23 runs equal on Ubuntu x86_64 with
  gfortran 13.3 and 15.2).
- The fixtures and `fixtures-check` are built with `-ffp-contract=off`
  (design §13): on `ubuntu-latest`, now Ubuntu 26.04, gcc and gfortran
  default to `-march=x86-64-v3`, whose fused multiply-adds change all 23
  runs. `make test` keeps the compiler's default. Stage 2 inherits the
  question for the R CMD check legs.
- The Get started vignette's chunks that call the API say `eval = FALSE`
  themselves: the sanitizer jobs, new here, run the tangled code, and
  `knitr::purl()` ignores the global option the vignette set.
- `platforms.yaml` installs flang 23 from apt.llvm.org: Ubuntu's own
  `flang-new` 18 warns falsely on two constant powers in `linalg.f90`.
  It runs on Ubuntu only; macOS and Windows build PRIMA in the R CMD
  check legs.
- Measured on #16's full run: of the jobs the quick profile runs, the
  slowest is R CMD check on `ubuntu-latest` R-release, 2 min 44 s with
  PRIMA's compile (`clang23` 2 min 22 s, `platforms` 1 min 57 s), under
  the 5-minute target.

**Design.** [§8](design.md#8-the-vendored-library-as-zuprima-uses-it),
[§12](design.md#12-build-portability-and-cran),
[§18](design.md#18-acceptance-criteria-for-v010) items 1, 2 and 6.

## Stage 2 — Trampoline and BOBYQA

**Issue.** [#4](https://github.com/pedrobtz/zuprima/issues/4), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `full — first C that calls R from inside Fortran, under
R_tryCatchError and R_ToplevelExec`.

**Goal.** `prima_minimize(method = "bobyqa")` works end to end, and an R
error or interrupt in `fn` never unwinds through Fortran.

**Work.**

- `src/zpr_eval.c` (the trampoline), `src/zpr_validate.c`,
  `src/zpr_result.c`; `R/prima.R` with `prima_minimize()` for BOBYQA and
  bounds, and `prima_control()`.
- Validation of every input PRIMA's own `validate()` checks (§4), the
  conditions of §9, the status names of §6, the result class of §5.
- Interrupt handling (§10).
- `alloc-failure.yaml` and `mutation.yaml` callers, run against `ctest/`
  and the trampoline.
- `.agents/assurance.md`: the R-to-Fortran evaluation boundary, the BOBYQA
  boundary, and the `npt`, `rhobeg` and `maxfun` limits.

**Tests.**

- BOBYQA's result: the upstream-build fixtures (bit-identical `x`, `f`,
  evaluations and status on x86_64 gfortran legs built without fused
  multiply-add, design §13; the known optimum to `rhoend` elsewhere), and `minqa::bobyqa()` reaching the same optimum to
  `rhoend`, in `test-bobyqa.R`.
- Evaluation accounting: a wrapper `fn` logs every call; `evaluations`
  equals the log's length and `value` equals the log's minimum at `x`, in
  `test-evaluate.R`.
- `fn` erroring on the third evaluation: the same condition is re-raised,
  with `result` holding the best of the two logged evaluations, in
  `test-evaluate.R`.
- `fn` returning `NA`, `Inf`, a vector, a string: `NaN` and `Inf` passed to
  PRIMA's moderation; the others `zuprima_invalid_value`, in
  `test-evaluate.R`.
- A simulated interrupt mid-run: status `"terminated"`, best point kept,
  interrupt signalled, in `test-evaluate.R`.
- Each refusal of §9 (`zuprima_invalid_argument`): shapes, infeasible and
  zero-width bounds, `x0` outside bounds (moved in, with a warning), in
  `test-validate.R`.
- Limits: `npt` at `n + 1`, `n + 2`, `(n + 1)(n + 2)/2` and one above;
  `rhobeg` at, just under and just over half the smallest bound width;
  `maxfun` reached exactly, in `test-limits.R`.
- `"invalid_input"` never reached: random invalid argument sets are all
  refused in R before PRIMA runs, in `test-validate.R`.

**Exit criteria.**

- A full-profile run (valgrind, ASan) and a dispatched step-100 gctorture
  run are green on the pull request's last commit.
- Every test above exists, compares against its named oracle, and was seen
  to fail.

**Deviations.** 2026-12-09: the guards are `R_tryCatch()` (errors and
interrupts, with `R_CheckUserInterrupt()` inside it) within
`R_UnwindProtect()`, not `R_tryCatchError()` and `R_ToplevelExec()`
(design D17). PRIMA's warnings are pre-empted or signalled after the run
(design D16), with a test per warning site BOBYQA can reach in
`test-warnings.R` and PRIMA's side in `ctest/run-test.c`. The fixtures
are compared bit for bit only where the build's own probe shows no fused
multiply-add (design §13). `alloc-failure.yaml` and `mutation.yaml` run
on a schedule and on dispatch, as r-actions' examples do, not on pull
requests; GitHub dispatches a workflow only once it is on the default
branch, so this stage's sweeps ran locally in a Linux container, and
their findings are an issue: PRIMA cannot survive a failed allocation
(#19). Large `n`, measured locally, overflows the C stack from about
`n = 350` in a flang build (#18). Mutation covers the C that `ctest/` links
(`zpr_run.c`, `zpr_prima_hooks.c`); `zpr_eval.c`, `zpr_validate.c` and
`zpr_result.c` call R and are the R suite's.

**Design.** [§4](design.md#4-architecture), [§5](design.md#5-public-r-api-complete-v010-surface),
[§6](design.md#6-return-codes), [§7](design.md#7-evaluation-semantics),
[§9](design.md#9-errors-and-warnings), [§10](design.md#10-limits),
[§11](design.md#11-memory-model).

## Stage 3 — All five solvers

**Issue.** [#5](https://github.com/pedrobtz/zuprima/issues/5), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `quick`. The constraint function goes through Stage 2's
trampoline; if this stage changes how `zpr_eval.c` protects or unwinds, it
becomes `full` for that reason.

**Goal.** NEWUOA, UOBYQA, LINCOA and COBYLA run through `prima_minimize()`,
with PRIMA's automatic choice and every constraint kind.

**Work.**

- `method` for the other four solvers and `method = NULL` (§5's rule).
- `A_ineq`/`b_ineq`, `A_eq`/`b_eq`, `nonlinear`/`m_nonlinear` (§7); the
  `constraint_violation` and `nonlinear` result fields.
- `.agents/assurance.md`: a boundary row per solver.

**Tests.**

- The automatic choice: one case per branch of the rule and their
  precedence, against the rule in `python/prima/__init__.py`, in
  `test-method.R`.
- NEWUOA and UOBYQA: the upstream-build fixtures and `minqa`, in
  `test-solvers.R`.
- COBYLA: the upstream-build fixtures and `nloptr`'s COBYLA reaching the same
  constrained optimum, in `test-solvers.R`.
- LINCOA: the upstream-build fixtures and problems with published constrained
  optima (no R implementation exists), in `test-solvers.R`.
- `constraint_violation` and `nonlinear` at `x`: recomputed in R from `A`,
  `b` and `nonlinear(x)`, in `test-constraints.R`.
- `m_nonlinear` learned from one evaluation at `x0`, counted in
  `evaluations`: the call log, in `test-constraints.R`.
- A zero row in `A_ineq`: status `"zero_linear_constraint"` or refusal, as
  §6 and §9 say, in `test-constraints.R`.

**Exit criteria.**

- The quick profile is green; every test above exists and was seen to
  fail.

**Design.** [§5](design.md#5-public-r-api-complete-v010-surface),
[§6](design.md#6-return-codes), [§7](design.md#7-evaluation-semantics),
[§18](design.md#18-acceptance-criteria-for-v010) item 4.

**Deviations (2026-12-09).**

- "The same optimum" as `minqa` and `nloptr` is asserted only where the
  problem has one. Chained Rosenbrock in 6 variables has two local
  minima, and so do its bounded and constrained variants; built with
  fused multiply-add, LINCOA reaches the other one on three fixture
  problems (design §13). On the fixture problems, a converged run, and
  `minqa`'s and `nloptr`'s, must reach one of the minima upstream PRIMA's
  runs of the problem converge to; `nloptr`'s COBYLA and zuprima's are
  compared on the Hock and Schittkowski problems, whose minima are
  unique and published.
- A zero row in `A_ineq` or `A_eq` is refused for every solver (D18), so
  `"zero_linear_constraint"` is never reached.
- `zpr_eval.c` gained the call of `nonlinear` and an evaluation at `x0`
  before PRIMA, both inside Stage 2's guards, which are unchanged: the
  stage stays `quick`.

## Stage 4 — Callback and history

**Issue.** [#6](https://github.com/pedrobtz/zuprima/issues/6), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `full — the history buffer is an external pointer, and the
callback's static context pointer must survive nesting and unwinding`.

**Goal.** A per-iteration callback can stop a run cleanly; the evaluation
history is recorded when asked; the result has its final shape.

**Work.**

- `callback` (§5) through the saved and restored static pointer (D3).
- `history = TRUE`: the growable C buffer owned by an external pointer
  (§11), returned as a data frame.
- The result's print and format methods; field set aligned with `zuqp`
  (D8).

**Tests.**

- A callback returning `TRUE`: status `"terminated"`, no evaluation after
  it, in `test-callback.R`.
- A callback that errors: re-raised like an error in `fn`, with `result`,
  in `test-callback.R`.
- A nested `prima_minimize()` inside `fn` and inside `callback`: the outer
  run's `x`, `value` and `evaluations` are identical to the same run
  without the nested call, in `test-callback.R`.
- History: one row per logged evaluation, each `f` equal to `fn(x)`
  recomputed, also after an error mid-run, in `test-history.R`.
- Result fields: the names and types of `zuqp`'s shared fields (design §5
  table), in `test-result.R`.

**Exit criteria.**

- A full-profile run and a dispatched step-100 gctorture run are green on
  the pull request's last commit.
- Every test above exists and was seen to fail: the nesting test with the
  pointer restore removed.

**Design.** [§4](design.md#4-architecture),
[§5](design.md#5-public-r-api-complete-v010-surface),
[§11](design.md#11-memory-model).

## Stage 5 — minqa front ends and lme4 adapter

**Issue.** [#7](https://github.com/pedrobtz/zuprima/issues/7), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `quick`.

**Goal.** Code written for `minqa`, and `lme4`'s optimizer argument, can use
zuprima unchanged.

**Work.**

- `bobyqa()`, `newuoa()`, `uobyqa()` with `minqa`'s arguments and result,
  and the documented `ierr` mapping table (§5).
- `prima_lme4_bobyqa()` returning `par`, `fval`, `feval`, `conv` (the
  `minqa`-style `ierr`, 0 on success) and `message`, taking `minqa`'s
  control names from lme4's `optCtrl`; documented as passed by name with
  zuprima attached (lme4 2.0.6's `refit()`, `bootMer()` and `summary()`
  fail with a function object), and `verbose` not passed through.
- `.agents/assurance.md`: boundary rows for the `minqa` and `lme4`
  interfaces.

**Tests.**

- `minqa`'s own examples: the same optimum to `rhoend` and the same result
  fields, in `test-minqa.R`.
- The `ierr` mapping: one case per row of the table, in `test-minqa.R`.
- `minqa`'s `control` names (`npt`, `rhobeg`, `rhoend`, `maxfun`, `iprint`)
  mapped to `prima_control()`, in `test-minqa.R`.
- `lmer()` on `sleepstudy` with
  `lmerControl(optimizer = "prima_lme4_bobyqa")`: the REML criterion of
  `minqa::bobyqa` to a stated tolerance, `feval` and `message` recorded,
  and `refit()` and `summary()` working, in `test-lme4.R`.
- `glmer()` on `cbpp` (infinite bounds on fixed effects): the default
  optimizer's fixed effects to a stated tolerance, in `test-lme4.R`.
- A non-zero `conv`: lme4's convergence warning names it, in
  `test-lme4.R`.

**Exit criteria.**

- The quick profile is green; every test above exists and was seen to
  fail.

**Design.** [§5](design.md#5-public-r-api-complete-v010-surface),
[§18](design.md#18-acceptance-criteria-for-v010) item 5.

Done 2026-12-10: the settings, refusals, warnings, result shape and `ierr`
codes the design left open are D23; the adapter's details D24. The
CRAN-visible suite took about 19 s on macOS x86_64 before this stage and
23 s after it (`test-minqa.R` 2.4 s, `test-lme4.R` 1.7 s); `R CMD check`
reported 10 to 11 s on the Linux and macOS legs and 19 to 21 s on Windows
before it. Stage 6 records it and brings it under 15 s.

## Stage 6 — Problem sets and benchmarks

**Issue.** [#8](https://github.com/pedrobtz/zuprima/issues/8), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `quick`.

**Goal.** The solvers are checked across the standard problem sets, and the
performance targets are measured.

**Work.**

- Moré–Garbow–Hillstrom and Powell's test problems as data under
  `tests/testthat/fixtures/`, with their published optima.
- `tools/run-benchmarks`; results written into design §14.

**Tests.**

- Each MGH and Powell problem per solver: the published optimum to
  `rhoend`, and `minqa`/`nloptr` where they apply (evaluation counts
  recorded, not asserted), behind `skip_heavy()`, in `test-problems.R`.
- The CRAN-visible suite: its runtime under 15 s, recorded.

**Exit criteria.**

- The quick profile is green; the suite without `skip_heavy()` runs under
  15 s; benchmark results are in design §14.

**Design.** [§13](design.md#13-testing),
[§14](design.md#14-performance-targets).

Done 2026-12-10: the problem sets are D25, the benchmark's interface D26,
the suite's time D27 (all in design §15). 40 instances of the 35 MGH
functions and 11 of Powell's, from their sources, with the minimum each
publishes; the results against design §14's targets are in §14: the
evaluations target is met, the wall-time target is not (5.7 to 18 times
`minqa` on objectives of 20 microseconds, 1.4 to 1.55 at 230;
[#29](https://github.com/pedrobtz/zuprima/issues/29)). Deviations from the
work list: `nloptr` is in `tools/run-benchmarks` but not in
`test-problems.R`, where it applies to no instance of the MGH set (its
first problem aborts R) and to four of Powell's; Powell's COBYLA and
LINCOA problems (1994, 2013) were not available, so the Hock and
Schittkowski problems of `test-solvers.R` stay their oracle; and the
PENALTY2, PENALTY3, SPHRPTS and "points in square" problems, Chebyquad at
10 and Watson at 12 have no agreed published minimum and are left out. The
CRAN-visible suite went from 19.2 s to 9.4 s (`test-symbols.R`, whose
`nm` runs are not in `R CMD check`, not counted): `test-validate.R` 5.4 to
0.3, `test-minqa.R` 2.6 to 1.2, `test-solvers.R` 2.4 to 0.9,
`test-callback.R` 1.2 to 0.7, `test-history.R` 1.3 to 1.0,
`test-bobyqa.R` 1.0 to 0.6, `test-constraints.R` 0.8 to 0.6,
`test-evaluate.R` 0.7 to 0.6, `test-result.R` 0.6 to 0.4, `test-limits.R`
0.6 to 0.3, `test-method.R` 0.5 to 0.2, `test-lme4.R` 1.5 to 1.5, the new
`test-problems.R` and `test-helpers.R` 0.8. `R CMD check`'s test step, on
the branch's full profile (run 48459761865): 8.3 s on Windows R release and
R-devel, 7.3 s on Ubuntu, 6.6 s on macOS arm64 (14 and 16 s on Windows R
release, 13 and 18 s on R-devel, before the last change: a Windows runner's
speed varies by half). `tools/test-times.R` stays the guard.

## Stage 7 — Documentation

**Issue.** [#9](https://github.com/pedrobtz/zuprima/issues/9), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `quick`.

**Goal.** Every export is documented, and the Get started vignette runs.

**Work.**

- roxygen for every export, with examples that run in under a second.
- `vignettes/zuprima.Rmd` with `eval` on and its output checked
  (`pkg-docs`); README.
- The `ierr` and status tables in the reference.

**Tests.**

- Examples and vignette: run by `R CMD check`.
- Spelling: `spelling::spell_check_package()` in en-GB.

**Exit criteria.**

- The quick profile is green; the pkgdown site builds.

**Design.** [§5](design.md#5-public-r-api-complete-v010-surface),
[§6](design.md#6-return-codes).

**After Stage 7 (2026-12-10).** `zuprima_info()`, in design §5 and D9 but
in no stage, landed as #31.

## Stage 8 — Assurance

**Issue.** [#10](https://github.com/pedrobtz/zuprima/issues/10), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `quick`.

**Goal.** The shared assurance rules hold for `compiled` and `spec`.

**Work.**

- Every required-check row `done` or `n/a` with a reason; every boundary
  and limit row filled.
- Read the mutation survivors and the native-coverage gap list; file the
  ones missing an oracle as issues.

**Tests.**

- None new; this stage reads what earlier stages wired.

**Exit criteria.**

- `assurance.yml` green; every remaining `gap #<issue>` closed or moved
  under "After 0.1.0" with a reason.

**Design.** [§13](design.md#13-testing).

**Deviation (2026-12-10).** "None new" did not hold: the coverage gap
lists and the mutation survivors named oracles small enough to write in
the stage (the history's violation with bounds and equality rows, the C
check's missing refusals, the record's and the number hooks' limits,
`zpr_finish()`'s internal errors), and straddling the count `nonlinear`
returns found #34, fixed here with its test. The rest is #35, under
"After 0.1.0".

## Stage 9 — Full CI

**Issue.** [#11](https://github.com/pedrobtz/zuprima/issues/11), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `full`.

**Goal.** The full r-actions profile is green on the default branch's code.

**Work.**

- Run the full profile (`full-ci`) and fix what it finds: valgrind, ASan,
  every platform leg, the `flang-new` leg, `nosuggests`, `nold`,
  cran-special.
- Dispatch gctorture at step 100 and fix what it finds.

**Tests.**

- A regression test for each failure fixed, in the file of the code it
  covers.

**Exit criteria.**

- A full-profile run green on the pull request, a dispatched one green on
  the merge commit, and a dispatched step-100 gctorture run green on the
  pull request's last commit.

**Design.** [§18](design.md#18-acceptance-criteria-for-v010).

## Stage 10 — v0.1.0 readiness

**Issue.** [#12](https://github.com/pedrobtz/zuprima/issues/12), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `full`.

**Goal.** The package is versioned and checked as the release candidate.

**Work.**

- `Version: 0.1.0` and the matching `NEWS.md` heading.
- `cran-comments.md` listing the r-actions CI legs as test environments,
  and explaining the NOTE a flang build draws for the non-portable flag
  `-mmlir`: `configure` gives flang `-mmlir -fdynamic-heap-array`, which
  keeps PRIMA's automatic arrays off the C stack, as upstream's own
  build does; without it BOBYQA overflows an 8 MB stack from about 255
  variables (design D19, #18). Replaced 2026-12-10 (#74, design D31):
  CRAN's incoming pretest reported the NOTE, and a pretest reads no
  `cran-comments.md`. `tools/patches/0004` makes PRIMA's automatic arrays
  allocatable, the flag is gone, and `cran-comments.md` lists one NOTE.
- `urlchecker::url_check()` and `spelling::spell_check_package()` clean.

**Done 2026-12-10.** `devtools::check(args = "--as-cran")` with
`_R_CHECK_CRAN_INCOMING_=TRUE` showed one NOTE beyond "New submission",
which CI's runs (incoming off) cannot show: the Title was not in title
case ("through" for "Through"). Fixed. `url_check()` and
`spell_check_package()` were clean; every pkgdown link resolves. The
README's coverage badge is a 404 until a coverage run on `main` writes
`badges/coverage.svg` to `gh-pages` (the weekly run, or a dispatch).

**Tests.**

- None new.

**Exit criteria.**

- A full-profile run green on the merge commit.

**Design.** [§18](design.md#18-acceptance-criteria-for-v010).

## Stage 11 — Review

**Issue.** [#13](https://github.com/pedrobtz/zuprima/issues/13), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuprima/issues/1).

**CI.** `full`.

**Goal.** The release candidate has passed a critical review and a CRAN
review.

**Work.**

1. `pkg-critical-review`: blocking and required findings become
   sub-issues of this stage's issue, fixed together in one pull request.
2. `pkg-cran-review`, after those fixes, with every FAIL and WARN
   resolved.

**Tests.**

- A regression test for each finding fixed.

**Exit criteria.**

- Every blocking and required review issue closed; the `pkg-cran-review`
  table clean; `NEWS.md` reflects any user-visible fix; a full-profile run
  green on the default branch, whose head becomes the release commit.

**Design.** [§18](design.md#18-acceptance-criteria-for-v010).

## After 0.1.0

- [§2](design.md#2-scope) "Later, when asked": the `optimx` registration,
  the `nloptr`-style COBYLA front end, and parallel initial evaluations.
- [§16](design.md#16-open-questions) question 4: offering zuprima upstream
  as PRIMA's R interface, once 0.1.0 is on CRAN.
- [#35](https://github.com/pedrobtz/zuprima/issues/35), the
  `gap #35` row of `.agents/assurance.md` (moved here 2026-12-10, Stage
  8): the memory estimate's mutants survive, because `heap-check` is not
  among `mutation.yaml`'s tests and bounds the estimate from below only.
  Not before 0.1.0: the lower bound, the one that keeps PRIMA from an
  allocation it cannot survive, is checked on every `platforms.yaml` run;
  an estimate too high only refuses a run that would have fit.

## Blocking open questions

None. The four found while planning were decided on 2026-12-09 and are
recorded in the design as D10–D13: the PRIMA commit, the upstream-build
fixtures replacing the Python ones, the `flang-new` leg, and the `lme4`
contract.
