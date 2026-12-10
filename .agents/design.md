# RFC 0012: `zuprima`, Powell's derivative-free solvers in R with PRIMA

Adopted from [RFC 0012](https://github.com/pedrobtz/packages/blob/e3622ba124ac4b7bf640a6f1e1c484f22847d45d/rfcs/not-started/0012-zuprima-derivative-free-optimisation.md)
on 2026-12-09. This file is the single source of truth for the design; the
RFC is now a pointer here.

- **Status:** Proposed. Merging this file adopts the design as the starting
  point for the package's own `.agents/design.md`; each decision in section
  15 stays the maintainer's until the package repository records it.
- **Date:** 2026-10-09.
- **Packages:** `zuprima` (not yet created; name unchecked); vendors
  PRIMA's modern Fortran and its C interface.
- **Source:** the PRIMA repository at `main` commit `43863c6`
  (2026-09-11; the latest tag is `v0.7.2`): `c/include/prima/prima.h`,
  `c/prima.c`, `c/cintrf.f90` and the five `*_c.f90` files,
  `fortran/common/` (including `ppf.h`, `debug.F90`, `fprint.f90`,
  `string.f90`, `ffiles.txt`), each solver's `ffiles.txt`,
  `python/prima/__init__.py` (the automatic solver choice), `LICENCE.txt`
  and `README.md`; the APIs of `minqa` and `nloptr`; the CRAN
  Optimization task view, which lists Powell's methods only through
  `minqa` and `nloptr` and no LINCOA; the alternatives review that
  proposed this package. The reading was of source, not of a running
  build; section 12 says what the first stage measures.

## 1. What zuprima is

`zuprima` minimises a function of several variables using only its
values, no gradients, through PRIMA: Zaikun Zhang's reference
implementation of M. J. D. Powell's five solvers, rewritten in modern
Fortran (finished December 2022), with bugs in Powell's Fortran 77
fixed (infinite loops, uninitialised variables, COBYLA returning a point
that is not the best one evaluated) and, per its README, better
solutions in fewer evaluations. SciPy 1.16 replaced its COBYLA with a
translation of PRIMA.

| Solver | Problem |
| --- | --- |
| UOBYQA | unconstrained |
| NEWUOA | unconstrained, larger `n` |
| BOBYQA | bound-constrained |
| LINCOA | linear constraints (and bounds) |
| COBYLA | nonlinear constraints |

In R today these methods come from Powell's original code: `minqa`
(Fortran 77 for BOBYQA, NEWUOA, UOBYQA) and `nloptr` (NLopt's C
translations of COBYLA, BOBYQA, NEWUOA). LINCOA is not available in R
at all.

It is a *solver* package, the sibling of `zuqp` (RFC 0011), sharing its
result shape.

The one-line statement that governs every decision below:

> **Give R users PRIMA's corrected solvers behind interfaces they already
> know, and never let the R objective function take R down.**

## 2. Scope

**In v0.1.0:**

- `prima_minimize()`: all five solvers through one entry point, with
  PRIMA's automatic choice when `method` is not given.
- Bounds, linear inequalities and equalities (LINCOA, COBYLA), and
  nonlinear inequality constraints `c(x) ≤ 0` (COBYLA).
- `minqa`-compatible front ends: `bobyqa()`, `newuoa()` and
  `uobyqa()` with `minqa`'s arguments and result shape.
- An adapter for `lme4`'s optimizer interface.
- A per-iteration callback from R, and early termination.
- Exact accounting of evaluations; optional evaluation history.

**Later, when asked:**

- An `optimx` method registration and an `nloptr`-style front end for
  COBYLA.
- Parallel evaluation of the initial interpolation points (PRIMA's
  algorithms are sequential afterwards).

**Never:**

- Gradient-based methods; `optim()`, `nloptr` and `lbfgsb3c` exist.
- Global optimisation. These are local methods.

## 3. Position in the `zu*` family

| | zuprima |
| --- | --- |
| Role | solver |
| R prefix | `prima_` |
| Info function | `zuprima_info()` |
| Root condition class | `zuprima_error` |
| Public C prefix | none; internal `zpr_` / `ZPR_` |
| From C | no C API in 0.1.0 |
| Hides symbols | yes, from Stage 0 (R3) |
| Vendored code | PRIMA (BSD-3-Clause) |
| `Depends: R` | 4.1 (R2) |
| Language | en-GB (R2) |

**Relationships.** `zuqp` shares the result shape (`x`, `value`,
`status`, `success`, …) and the condition conventions. No provider
packages are used.

**Consumers.** Model calibration where gradients are unavailable or
noisy: likelihoods with simulation inside, volatility-surface and term-
structure fits, hyperparameter tuning, engineering design; and indirectly
every `lme4` fit that uses BOBYQA, through the adapter, if the user
chooses it.

**`zupmxfit`** (RFC 0072) is a named consumer, added 2026-11-12: it
runs FOCE-I's outer minimisation through `prima_minimize(method =
"bobyqa")` from R when `zuprima` is installed, and through `nlminb()`
otherwise, so it never waits on this package's release. It needs no C
API from `zuprima`; the outer loop is in R. LINCOA has no role there,
since neither theta nor eta carries linear constraints.
The
[`foce.md`](https://github.com/pedrobtz/packages/blob/main/rfcs/plans/foce.md)
plan gives the order of releases.

**What exists elsewhere.**

- `minqa` (CRAN, about 48 reverse dependencies, `lme4` among them):
  Powell's Fortran 77 BOBYQA, NEWUOA, UOBYQA.
- `nloptr` (CRAN): NLopt's C translations of COBYLA, BOBYQA, NEWUOA,
  and the default optimizer path of `lme4` (`nloptwrap`).
- `rminqa`: a C++ port of the same old code.
- `pdfo`, PRIMA's predecessor interface, has no R binding.

The gap: the corrected implementation, LINCOA, and a callback that can
stop a run cleanly.

## 4. Architecture

```text
R: fn, x0, bounds, constraints, control
   |
   v
validate  (R/prima.R, src/zpr_validate.c)
   - shapes, finiteness, x0 inside bounds (moved in, with a warning),
     npt range, rhobeg/rhoend, constraint rows; every check PRIMA's
     own `validate()` would make, so PRIMA's never fires; every default
     made explicit, and x0 moved where BOBYQA would start (D16)
   |
   v
prima_minimize()  (vendored C interface, c/prima.c)
   |  calls back for every evaluation
   v
evaluation trampoline  (src/zpr_eval.c, src/zpr_run.c)
   - copy x into an R vector, call fn (and the constraint function)
     under R_tryCatch for errors and interrupts, inside R_UnwindProtect
     (D17)
   - on an R error, an interrupt or any other exit: record it, return
     NaN, and set terminate at the next callback
   |
   v
PRIMA's Fortran (vendored, fortran/common + one directory per solver)
   |
   v
result  (src/zpr_result.c), then PRIMA's warnings and the recorded
condition, if any, signalled from R
```

Two R-specific problems drive the design:

1. **The objective is R code called from inside Fortran.** An R error or
   an interrupt must never unwind through Fortran frames: gfortran's
   allocatable locals would leak, and PRIMA's state would be left
   half-updated. So every evaluation runs under `R_tryCatch()` for
   errors and interrupts, an interrupt is polled with
   `R_CheckUserInterrupt()` inside it, and any other non-local exit (a
   restart, an exiting handler outside the run for a warning `fn`
   signals) is stopped by `R_UnwindProtect()` (D17). Each turns into an
   orderly termination: PRIMA's own `terminate` flag in the callback,
   status `PRIMA_CALLBACK_TERMINATE`, then the original condition is
   raised again in R, or the exit continued, after `prima_minimize()`
   has returned.
2. **PRIMA's callback has no user-data pointer** (`prima_callback_t` in
   `prima.h`), unlike the objective (`const void *data`). The callback
   reads the run's context from one static pointer set for the duration
   of the call. R is single-threaded and a nested call (a `prima_minimize`
   inside an objective) saves and restores the pointer, so this is safe;
   a test covers the nested case.

## 5. Public R API (complete v0.1.0 surface)

```r
prima_minimize(fn, x0, ..., method = NULL,
               lower = NULL, upper = NULL,
               A_ineq = NULL, b_ineq = NULL,        # A_ineq %*% x <= b_ineq
               A_eq = NULL, b_eq = NULL,
               nonlinear = NULL, m_nonlinear = NULL, # nonlinear(x) <= 0
               control = prima_control(), callback = NULL)

prima_control(rhobeg = NULL, rhoend = NULL, maxfun = NULL,
              ftarget = -Inf, npt = NULL, ctol = NULL, history = FALSE)

# minqa-compatible
bobyqa(par, fn, lower = -Inf, upper = Inf, control = list(), ...)
newuoa(par, fn, control = list(), ...)
uobyqa(par, fn, control = list(), ...)

# lme4's optimizer interface
prima_lme4_bobyqa(par, fn, lower, upper, control = list(), ...)

zuprima_info()
```

Amended 2026-12-10 (#47, D16): `rhoend = NULL` is PRIMA's own default,
`max(EPS, min(1e-6 * rhobeg, 1e-6))` of the `rhobeg` passed, never above
it; the fixed `1e-6` the signature first gave was a refusal for bounds
narrower than `4e-6` over a value nobody gave, and a coarser end than
PRIMA's for any bounds narrower than 4. `control` is checked again
however it was made, a `zuprima_control` changed since `prima_control()`
made it included, and a function is refused (#44); the front ends pass
their settings to the run through an internal argument.

Done 2026-12-10 (#31): `zuprima_info()` is exported and takes no
arguments. It returns a plain named list, in this order: `version`,
`prima_commit`, `prima_commit_date`, `prima_release`, `patches` (the patch
file names), `fortran` (the compiler's version string) and `fma`
(whether the build fuses multiply-adds). A `heap_flag` field, whether
flang got its heap flag, went with the flag (#74, D31). The PRIMA fields
are a constant in `R/prima-version.R`, which `tools/vendor-prima` writes
from the same values as `src/prima/VERSION` and `tools/vendor-verify`
checks; the last three are `zpr_build()`'s, which stays internal.

`method = NULL` follows PRIMA's own rule (`python/prima/__init__.py`):
nonlinear constraints give COBYLA, else linear constraints give LINCOA,
else bounds give BOBYQA, else NEWUOA.
Done 2026-12-09 (Stage 3): a bound is any `lower` or `upper` given, even
an infinite one, as Python's `bounds is not None`; a named `method` must
take every constraint given (nonlinear: COBYLA; linear: LINCOA, COBYLA;
bounds: BOBYQA, LINCOA, COBYLA), as the same function's checks say, or
the call is `zuprima_invalid_argument`. UOBYQA runs only when named.

**Result** (class `zuprima_result`, the shape `zuqp` uses):

| Field | Meaning |
| --- | --- |
| `x` | best point found, as PRIMA returns it: NEWUOA, UOBYQA and BOBYQA rebuild it as `xbase + xopt` (clipped to the bounds for BOBYQA), so it can differ in its last bits from the point evaluated, which `history` keeps (D28) |
| `value` | objective at the best point evaluated (PRIMA's `f`); `fn(x)` can differ from it by rounding (D28); the cap, `1e30`, when every value was capped (D29) |
| `status` | a name for PRIMA's return code (§6), or `"nan_inf_f"` when every value was capped (D29) |
| `success` | PRIMA's `success` flag; `FALSE` when every value was capped (D29) |
| `message` | PRIMA's message string |
| `evaluations` | number of function evaluations |
| `constraint_violation` | `cstrv` (COBYLA, LINCOA); 0 for the others; `NA` if no evaluation completed |
| `nonlinear` | constraint values at `x` (COBYLA); `numeric(0)` without `nonlinear`; `NULL` if no evaluation completed |
| `method` | the solver used |
| `history` | data frame of `x`, `f`, `cstrv` per evaluation, if asked |

The `callback` receives `x`, `value`, `evaluations`, `iteration`,
`constraint_violation` and `nonlinear`, and returns `TRUE` to stop.

Done 2026-12-09 (Stage 4, D8, D21, D22): the result always has all ten
fields, in the table's order, `history` `NULL` when it was not asked
for; its first four are `zuqp`'s first four, with the same types (`x`
double, `value` double, `status` a string, `success` a logical), which
`test-result.R` checks against `zuqp`'s design §5 (`zuqp` has no
release to compare with). `format()` and `print()` methods summarise it
in lines of their own: `zuqp`'s design gives it none to share. The
callback's arguments are passed by name (D21), and `history` is a data
frame of three columns, `x` a matrix (D22).

`prima_lme4_bobyqa()` returns `par`, `fval`, `feval`, `conv` (the
`minqa`-style `ierr` of `bobyqa()`, 0 on success, positive on failure)
and `message`, and takes `minqa`'s control names from lme4's `optCtrl`
(D13). It is used by name with zuprima attached,
`lmerControl(optimizer = "prima_lme4_bobyqa")`: lme4 2.0.6 looks the
name up with `get()`, and its `refit()`, `bootMer()` and `summary()` fail
when the optimizer is a function object. lme4's `verbose` is not passed
to it; bounds may be infinite.

The `minqa` front ends return `minqa`'s shape (`par`, `fval`, `feval`,
`ierr`, `msg`) with `ierr` mapped from PRIMA's codes as closely as their
meanings allow; the mapping is a documented table.

Done 2026-12-10 (Stage 5, D23): the front ends run `prima_minimize()`
with `method` their name, `minqa` 1.2.8's settings and defaults (`npt`
`n + 2`, `rhobeg` `min(0.95, 0.2 * max(abs(par)))`, `rhoend`
`1e-6 * rhobeg`, `maxfun` 10000) and `minqa`'s own adjustments, and
return a plain list, `par` without names. `ierr` (`?bobyqa` has the
table):

| `ierr` | `status` | `minqa`'s meaning |
| --- | --- | --- |
| 0 | `small_trust_region`, `ftarget_reached` | normal exit |
| 1 | `maxfun_reached`, `maxtr_reached` | evaluations exhausted |
| 2 | never (`npt` is kept in range) | `npt` out of range |
| 3 | `trust_region_subproblem_failed` | a step failed to reduce the model |
| 4 | `no_space_between_bounds`, never (refused; `rhobeg` cut to fit) | bounds closer than `2 * rhobeg` |
| 5 | `damaging_rounding` | cancellation in a denominator |
| 6, 7, 8 | `nan_inf_x`, `nan_inf_f` (set by zuprima, D29), `nan_inf_model` | (none) |
| 9 | `terminated` | (none) |

Amended 2026-12-10 (#55): `maxfun`'s default is 10000 or the least the
solver takes, where that is more: UOBYQA's `(n + 1)(n + 2) / 2 + 1` from
`n = 140`, and `npt + 1` for an `npt` of 10000 or more; `minqa` runs with
10000 there, and a refusal naming a `maxfun` nobody gave helped no one.

`msg` is PRIMA's message. Done 2026-12-10 (Stage 5, D24):
`prima_lme4_bobyqa()` is `bobyqa()` with `ierr` returned as `conv` and
`msg` as `message`.

## 6. Return codes

PRIMA's `prima_rc_t` mapped to `status` names: `"small_trust_region"`
(the normal convergence, `PRIMA_SMALL_TR_RADIUS`), `"ftarget_reached"`,
`"maxfun_reached"`, `"maxtr_reached"`, `"trust_region_subproblem_failed"`,
`"nan_inf_x"`, `"nan_inf_f"`, `"nan_inf_model"`,
`"no_space_between_bounds"`, `"damaging_rounding"`, `"zero_linear_constraint"`,
`"terminated"` (callback or R error), and `"invalid_input"` (never
expected, since §4 validates first; reaching it is an internal error).

Amended 2026-12-10 (#42, D29): PRIMA never returns `NAN_INF_F` after its
moderation of `f` (`checkexit.f90`); zuprima sets `"nan_inf_f"` itself
when every value the solver saw was capped.

## 7. Evaluation semantics

- `fn` must return one finite double or `NaN`/`Inf`; PRIMA moderates
  non-finite values itself. A value of the wrong type or length is a
  `zuprima_invalid_value` error raised after termination. Amended
  2026-12-10 (#42, D29): `NaN`, `NA` and every value at or above `1e30`
  reach the solver as `1e30`; a run that saw nothing else is
  `"nan_inf_f"`, not a success.
- `nonlinear(x)` returns `m_nonlinear` values; when `m_nonlinear` is not
  given, it is learned from one evaluation at `x0`, as PRIMA's interfaces
  do, and that evaluation counts.
- `...` is passed to `fn` and `nonlinear`. Amended 2026-12-10 (#54,
  D30): it comes after `x0` in `prima_minimize()`.
- Evaluations are never cached; PRIMA does not re-evaluate points.

Done 2026-12-09 (Stage 3, D18): for COBYLA with `nonlinear`, the first
evaluation, `fn` then `nonlinear` at `x0`, runs in `zpr_minimize()`
before PRIMA does, through the same guards as every other, whether
`m_nonlinear` is given or not; its values reach PRIMA as `f0` and
`nlconstr0`, which COBYLA takes as its evaluation of `x0` and counts.
Every evaluation calls `nonlinear` after `fn`, at the same point, and
only if `fn` returned a value; a value of `nonlinear` that is not
numbers (double, integer or logical `NA`), or not `m` of them, is
`zuprima_invalid_value` with field `fun = "nonlinear"`. An error or
interrupt in it, or any other exit, takes `fn`'s paths.

## 8. The vendored library, as zuprima uses it

### 8.1 What is vendored

At `main` commit `2e786b40d7a3a368352a41ac6c58e5a123804d06` (2026-12-07;
D10):

- `fortran/common/*` and the five solver directories, without `tests`,
  `examples`, `classical` (Powell's original code, kept upstream for
  comparison), `original`, `notes` and the lint scripts;
- `c/prima.c`, `c/cintrf.f90`, the five `c/*_c.f90`, and
  `c/include/prima/prima.h`;
- `LICENCE.txt` into `inst/COPYRIGHTS`.

`tools/vendor-prima` fetches the pinned commit, copies these, applies §8.2's patches,
generates the ordered source list (§8.3) and writes `src/prima/VERSION`
with the tag, commit and SHA-256 per file.
Done 2026-12-09 (Stage 1): 61 Fortran files (about 29,200 lines after
pre-processing), `prima.c` and `prima.h`. `VERSION` records the
repository, commit and date, the newest release the commit contains
(`v0.7.2`, which `vendor-upstream.yaml` compares with upstream's), the
patches, the pre-processor and its command, and the SHA-256 of every
file. `tools/vendor-verify` checks the tree against it and, on CI,
re-vendors from upstream and compares byte for byte.

### 8.2 Patches

1. **`errstop` in `debug.F90`** ends in `error stop`, which would kill the
   R process. It is replaced by a call to a C function that records the
   message and returns; `validate()` failures are prevented by §4's
   checks, and assertions are compiled out (`PRIMA_DEBUGGING=0`, the
   default in `ppf.h`). A test proves no path reaches `error stop` by
   checking the package's own object files for `_gfortran_stop_*` and
   flang's `_FortranAStopStatement*` symbols (flang's runtime is linked
   statically, so the shared object alone is the wrong place to look).
2. **Fortran I/O.** `fprint.f90`, `string.f90` and `debug.F90` hold the
   only `write` statements (three files at `43863c6`). Printing is
   disabled by `iprint = 0`, but CRAN's compiled-code check flags the
   presence of `_gfortran_st_write` even for internal writes; the patch
   replaces the number-to-string routine with a C helper and removes the
   printing routines' bodies. Stage 0 verifies the NOTE is gone.
3. **Symbol export macros** in `prima.h`: built with `PRIMAC_STATIC` so
   no `__declspec` appears on Windows.
4. **Internal procedures as arguments** (added 2026-12-09, Stage 1). Each
   `c/<solver>_c.f90` wraps the C objective and callback in internal
   procedures of `<solver>_c` and passes them to the solver. Passing an
   internal procedure needs a trampoline on the stack, so gfortran and
   flang mark the object as needing an executable stack, and glibc 2.41
   and later refuse to load such a shared object (`cannot enable
   executable stack`; the `clang23` image has glibc 2.43, Fedora and
   Debian testing are there too). The wrappers become module procedures;
   the C function pointers (as `TYPE(C_FUNPTR)`: gfortran gives a module
   procedure pointer with a `BIND(C)` interface a global C name, which
   clashes across the five modules) and the user data become module
   variables, which `<solver>_c` saves before a run and restores after
   it, so a run started inside an objective leaves the outer one intact.
   Not thread-safe, which R does not need.
5. **Automatic arrays** (added 2026-12-10, #74, D31). PRIMA declares most
   work arrays as automatic arrays, with bounds taken from its arguments.
   gfortran puts them on the heap; flang puts them on the C stack, which
   they overflow at moderate sizes (§8.3). Each becomes an allocatable
   array with the same bounds, allocated after its procedure's last
   specification statement: 451 arrays in 42 files at `2e786b4`, the C
   interface's included. Dummy arguments and function results stay as
   they are. `tools/patches/make-0004` writes the patch from upstream
   with patches 1 to 3 applied; it is re-run, never edited. `ctest`'s
   `stack-check` compiles PRIMA with flang and fails on any array left on
   the stack.

Done 2026-12-09 (Stage 1). Items 1, 2 and 4 are `tools/patches/0001` to
`0003`, applied to upstream before pre-processing; item 3 is
`-DPRIMAC_STATIC` in `PKG_CPPFLAGS`, not a patch. Patch 1 also routes
`warning()`, which wrote to `STDERR`, to C. Patch 2 replaces the four
conversions of `string.f90` (`real2str`, `int2str`, `str2real`,
`str2int`) with C helpers and `fprint()`'s body with a call to C that
discards the string. The C side is `src/zpr_prima_hooks.c`, with no R
headers: it counts `errstop` calls and keeps the first one's message and
code, counts warnings and keeps the last, and formats numbers with
`snprintf()` as Fortran's `1PEw.dEe` would, which `ctest/hooks-test.f90`
checks against the compiler's own `WRITE`. `ctest/prima-test.c` checks
patch 4 with a run of each solver nested inside another's objective:
the outer run's `x`, `f`, evaluations and callback calls are identical
to a run without it.

### 8.3 Build

- R's build compiles `.f90` but not the preprocessed `.F90` files
  (`consts.F90`, `debug.F90`, `huge.F90`, `inf.F90`, `infnan.F90`,
  `memory.F90`, which include `ppf.h`). `src/Makevars` carries explicit
  rules running `$(FC) -cpp` for those, or the vendoring script
  pre-processes them into `.f90` once, recorded in `VERSION`.
  Recommended: pre-process at vendoring time, so CRAN's compilers see
  plain `.f90` (§16 question 2).
- Fortran modules must compile in dependency order. The order comes from
  `fortran/common/ffiles.txt` and each solver's `ffiles.txt`, then
  `cintrf.f90` and the `*_c.f90`; the generated `Makevars` lists objects
  in that order and states each module dependency, so parallel `make`
  is safe.
- Compilers: gfortran on every CRAN platform; CRAN also checks with
  LLVM `flang-new` (flang 23 on its debian-clang and fedora-clang
  flavours). The `flang-new` check is r-actions' `clang23` container,
  whose image already sets `FC=flang-new-23`, with a stanza appended to
  the caller's `container-makevars` that links `libflang_rt.runtime.a`
  and sets `FCFLAGS = $(FFLAGS)` (D12). Both compilers build it before
  anything else.
- The generated `Makevars` puts `all: $(SHLIB)` before the module
  dependency rules, or no shared object is built.
- Decided 2026-12-09 (#18, D19), replaced 2026-12-10 (#74, D31): flang
  puts automatic arrays on the C stack. D19 had `configure` give it
  `-mmlir -fdynamic-heap-array`, which puts them on the heap, as
  upstream's CMake does. CRAN's incoming pretest then noted `-mmlir` as
  a non-portable flag, and that NOTE cannot be explained away. Patch 0004
  (§8.2, item 5) makes PRIMA's automatic arrays allocatable instead, so no
  compiler gets a flag: `configure` only chooses the linker's export
  list, and `src/Makevars` has no `PKG_FFLAGS`. flang 23 has no driver
  option for it: `-fdynamic-heap-array` is a hidden MLIR option, reached
  only through `-mmlir`, and `-fmax-stack-var-size=` is refused. R's
  checks report any `-m` flag in the install log, and any `-f` or `-m`
  flag in `PKG_*FLAGS`.

Done 2026-12-09 (Stage 1): pre-processed at vendoring time with
`gfortran -E -cpp -P -undef -U__GFORTRAN__` and `ppf.h`'s defaults made
explicit (no half or quadruple precision), recorded in `VERSION`; gfortran
14 and 15 give the same output. `tools/vendor-prima` writes
`src/Makevars.in` and `src/Makevars.win` from `tools/Makevars.in`. Both
add `$(FLIBS)` to `PKG_LIBS`: R adds the Fortran runtime to the link only
when `src/` itself holds Fortran sources, and PRIMA's are in
subdirectories.

## 9. Errors and warnings

Every error inherits `zuprima_error`: `zuprima_invalid_argument`
(shapes; `x0` outside the bounds by more than rounding error, that is
by more than `EPS * max(1, |bound|)`, PRIMA's own measure of a point
essentially on a bound; infeasible bounds, and bounds closer than
`2 * EPS`; `npt`, `maxfun`, `rhoend` and `ctol` outside PRIMA's
ranges; `rhobeg` larger than half the smallest bound width; a `method`
that does not take the constraints given; linear constraints that are
not a finite numeric matrix of one column per variable and a finite
right-hand side per row, or with a row whose squares are all 0 or sum
past the largest double (#43, D18); `control` that is not
`prima_control()`'s or a list of its arguments, a function included
(#44);
`nonlinear` not a function, `m_nonlinear` not a count or without
`nonlinear`),
`zuprima_invalid_value` (what `fn` or `nonlinear` returned; field
`fun` says which), `zuprima_cannot_allocate` (the memory the solver may
need could not be allocated, so the run was not started, §11; fields
`solver` and `bytes`, D20; or the history could not grow, so the run
stopped, with `result` too, D22), `zuprima_internal_error`
(an `errstop` reached anyway, a status validation should have made
impossible, or PRIMA unable to allocate its result). An R error inside
`fn` is re-raised as itself, with the result so far attached as the
condition's `result` field, so a long run that failed late is not lost;
so is an interrupt, after the run, and `zuprima_invalid_value` carries
the result too.

Every warning inherits `zuprima_warning` (D16):
`zuprima_x0_adjusted` (BOBYQA would not start at `x0`: a coordinate
outside the bounds by rounding error, or within `rhobeg` of a bound,
moved as BOBYQA moves it; fields `x0` and `start`),
`zuprima_solver_warning` (a warning of PRIMA's own that validation
cannot predict, signalled after the run; fields `solver` and
`message`) and `zuprima_large_problem` (§10).
Decided 2026-12-10 (#28): a condition's call is the caller's as written;
when the function was called through `do.call()` with the function
itself, as `lme4` calls its optimizer, it is the function's name with
each argument that is not a name or one number or string replaced by the
argument's name, since the call would otherwise print as the whole
function and every value. Every message's wording is in
`tests/testthat/_snaps/conditions.md` (#52).
Decided 2026-12-10 (Stage 5, D23): the `minqa` front ends add
`zuprima_unused_control` (a `control` name `minqa` does not know,
ignored; field `names`) and `zuprima_control_adjusted` (a `rhobeg`
given wider than the bounds allow, cut as `minqa` cuts it; fields
`option`, `given`, `used`), both `zuprima_warning`s; they refuse what
they cannot run with `zuprima_invalid_argument`, naming `par` where
`prima_minimize()` names `x0`, and leave `zuprima_x0_adjusted` unsignalled.

## 10. Limits

- `maxfun` defaults to PRIMA's (`500 × n`). An interrupt stops the run
  within one evaluation and returns the best point so far with status
  `"terminated"` before signalling the interrupt.
- Dimensions: PRIMA's default integer kind; `n` above a few thousand is
  outside these methods' design and warns (`zuprima_large_problem`).
  Decided 2026-12-09 (Stage 2): it warns above 2000, where BOBYQA's
  quadratic models already take some 64 n² bytes (256 MB), and refuses
  `n` above 46339, where `(n + 1)(n + 2)`, which `preproc.f90` computes
  in default integers, overflows.
- Measured 2026-12-09 (Stage 3): UOBYQA's models take memory growing
  with n⁴, about 0.5 GB at `n = 100` (peak resident size, macOS x86_64);
  well below 2000 variables it asks for more than a machine has, and a
  failed allocation in PRIMA ends the process (#19). The documentation
  says so; no limit is enforced. Decided 2026-12-09 (#19, D20): still no
  limit on `n`; the memory check of §11 refuses a run whose arrays,
  about `16 q²` bytes for UOBYQA's `q = (n + 1)(n + 2) / 2` points, cannot
  be allocated.
- COBYLA keeps a filter of up to 2000 points with `m + n + 2` doubles
  each, in at most 3e8 bytes: past `m + n + 2 = 18750` PRIMA cuts it, with
  a warning zuprima signals (`preproc.f90:236`). `preproc.f90` computes
  `(m + n + 2) * 8` in default integers, which overflows past about
  2.7e8 constraints; not tested, as the constraint values alone would
  take 2 GB per point.

## 11. Memory model

PRIMA allocates its work arrays in Fortran and frees them on every
normal return, including termination. Because R errors never cross
Fortran frames (§4), no frame is abandoned. Results are copied into R
vectors after `prima_minimize()` returns, then `prima_free_result()`
releases PRIMA's copies. The history, when asked, is accumulated in a
growable C buffer owned by an external pointer.

Done 2026-12-09 (Stage 4, D22): the buffer is allocated with
`R_Realloc()`, so zuprima's C still allocates only through R, and grows
inside an evaluation's guards, before `fn` is called, under
`R_tryCatchError()`: a growth that fails stops the run there (no
evaluation is made) and is raised as `zuprima_cannot_allocate` with the
result, its history included, after PRIMA returns. It starts at
`min(maxfun, 64)` rows of `n + 2` doubles and doubles when full; past
2^48 bytes or `PTRDIFF_MAX` no allocator is asked, as for the memory
check. The external pointer, in the `.Call` frame's protected list, is
created before PRIMA starts and is never returned: `zpr_minimize()`
frees the buffer once the result is built, and the pointer's finalizer
frees it when a restart or an exiting handler leaves through
`R_ContinueUnwind()` instead, or the result cannot be built.
`zpr_run_memory()` does not count it: a failed growth stops the run
cleanly, where a failed allocation in PRIMA ends R, and the history
grows with the evaluations made, not with the problem, so counting
`maxfun`'s worth would refuse runs that end long before `maxfun`.

Decided 2026-12-09 (#19, D20): PRIMA cannot survive a failed allocation.
`safealloc()` writes to the array before it looks at the status
(#21, row 1), and gfortran's automatic arrays and array temporaries,
which do not check `malloc()`, call `_gfortran_os_error_at`, which ends
the process; Stage 2's alloc-failure sweeps reached both. So zuprima
checks a run's memory before PRIMA starts:

- `zpr_run_memory()` (`src/zpr_run.c`) estimates the most bytes the
  solver may hold at once, from PRIMA's declarations at the vendored
  commit: the arrays each solver allocates and its automatic arrays
  (allocatable since patch 0004, §8.2 item 5), plus the array
  temporaries gfortran makes in its largest steps (`-Warray-temporaries`: `shiftbase`'s `transpose(zmat)`, UOBYQA's
  `update.f90:87`, `powalg.f90:1252`, `rescue.f90:397`, COBYLA's filter
  copies in `selectx.f90`, `trstlp`'s `reshape([A, g])`), 40 doubles per
  variable and 64 kB. With `q` interpolation points, `k = q - n - 1`,
  NEWUOA's model takes `2qk + 3n(q + n) + 5nq + 2nk + 5n² + 60(q + n)`
  doubles, BOBYQA `30(q + n)` more, UOBYQA (`q = (n + 1)(n + 2) / 2`)
  `2q(q - 1) + 2nq + 4n² + 30(q + n)`; LINCOA adds its constraint matrix
  and its filter (`2n + 5` per point), COBYLA its constraint values and
  filter (`2m + 2n + 5` per point, `m` constraints in all), at most
  `min(maxfun, 2000)` points, fewer past PRIMA's 3e8-byte cut
  (`preproc.f90:225`).
- `zpr_eval.c` allocates that much with `R_Calloc()`, under
  `R_tryCatchError()`, and frees it. If the allocation fails, or the
  estimate passes 2^48 bytes (more than an x86-64 or arm64 process's
  address space) or `PTRDIFF_MAX`, the run is refused with
  `zuprima_cannot_allocate`; past those no allocator is asked, as
  AddressSanitizer's ends the process rather than return `NULL`. It comes after COBYLA's evaluation at `x0`
  (D18), which tells it how many values `nonlinear` returns; nothing of
  PRIMA's has run, so the R error unwinds no Fortran frame.
  Decided 2026-12-10 (#34, Stage 8): nothing whose size the problem
  decides is allocated before the check, COBYLA's copies of those
  values (`nlconstr0`, `nlconstr`) included; a compact `1:(2^31 - 1)`
  had asked R for 32 GB before the check could refuse the run.
- The oracle is `ctest/heap-test.c` (`make heap-check`, glibc): over a
  grid of 102 runs (each solver, 1 to 30 variables, `npt` from `n + 2`
  to `(n + 1)(n + 2) / 2` up to `n = 20`, up to 500 linear and 200,000
  nonlinear constraints, the filter cut included), the peak heap an
  `LD_PRELOAD` interposer measures during the run must not exceed the
  estimate, and the heap must be where it was when the run returns.
  `platforms.yaml` runs it on every pull request. Measured 2026-12-09
  (gfortran 15.2, Linux x86_64): every run within its estimate and
  nothing left; on estimates above 1 MB the estimate is 1.11 to 1.19
  times UOBYQA's peak, 1.77 NEWUOA's, 2.43 BOBYQA's, 1.77 to 1.93
  LINCOA's and 1.75 to 2.10 COBYLA's. `test-memory.R` straddles the
  estimate with a test-only limit (`zpr_memory_test_limit()`).
  Measured 2026-12-10 (#74, gfortran 15.3): patch 0004 leaves the
  estimate as it was, since gfortran already put the automatic arrays on
  the heap. COBYLA's peaks rose by up to 9% where its estimate is about
  1 MB, and by under 1% where it passes 3 MB; the other solvers' moved
  by under 0.5% wherever their estimate passes 100 kB. On estimates above
  1 MB, COBYLA's estimate is now 1.60 to 2.10 times its peak.

What it cannot prevent, documented under `prima_minimize()`'s "Memory":

- Linux (heuristic overcommit) and macOS grant allocations they cannot
  back, and back them only when they are used: macOS 15 granted
  `calloc()` of 4 TB on an 8 GB machine, and refused 1.1e15 bytes. A
  run that passes can still run out, and then gfortran's runtime ends
  R. So can a run whose memory another program took after the check.
- flang 23 leaks the temporaries of a vector subscript on the left of an
  assignment built from function results, `y(trueloc(is_nan(x))) = ZERO`
  (`evaluate.f90:42`), which PRIMA writes at 67 lines (#22; #21, row 7):
  a flang build keeps memory after every run, in proportion to its
  evaluations (61 MB per LINCOA run of 2808 evaluations, `n = 20`, 500
  constraints). The estimate does not count it, and `make heap-check`
  runs with gfortran only.

The alloc-failure sweep (`alloc-failure.yaml`, `exempt-callers`) covers
the trampoline with PRIMA's own
allocations exempt: those called from `zuprima.so`, which holds PRIMA's
Fortran and C, and from `libgfortran`. zuprima's own C allocates only
through R (`nm -u`: `R_chk_calloc` and `R_chk_free` in `zpr_eval.o`, no
`malloc`, `calloc` or `realloc` in any `zpr_*.o` or `zuprima.o`), so the
sweep still fails every allocation of the trampoline, the check's
included. The workload runs with R's JIT off. R 4.6's TRE crashes when
an allocation in a regex compile fails, and the byte compiler compiles
regexes as it compiles fn (#24; fixed in R-devel r91008).
`ctest/run-test --alloc`, the sweep of PRIMA without R, is removed with
its job: PRIMA cannot pass it.

## 12. Build, portability and CRAN

- `DESCRIPTION`: `SystemRequirements` empty (R itself requires a
  Fortran compiler); `Suggests: minqa, nloptr, lme4, testthat, withr`.
- `src/Makevars`: hidden visibility for C; `R_init_zuprima` the only
  export; Fortran objects in the generated order. Decided 2026-12-09
  (Stage 0): `PKG_CFLAGS = $(C_VISIBILITY)`, R's own spelling of
  `-fvisibility=hidden`, with `R_init_zuprima` marked `attribute_visible`;
  and `src/zuprima-win.def` listing the one export, because Windows ignores
  visibility and R otherwise exports every global symbol of the objects
  there.
- Stage 0 measures compile time (about 28,000 lines of Fortran and C at
  `43863c6`, including files not vendored), warnings under CRAN's
  gfortran and `flang-new` flags, and the compiled-code NOTE after §8.2.
- Decided 2026-12-09 (Stage 1): the linker, not visibility, keeps
  PRIMA's Fortran from being exported. gfortran ignores
  `-fvisibility=hidden` for Fortran (module procedures stay global and
  default, checked with gfortran 14 and 15), and flang 23 rejects the
  flag. `configure` links a probe with `-Wl,--version-script` (GNU ld,
  gold, lld; `src/zuprima.map`) or else `-Wl,-exported_symbol` (macOS)
  and writes `src/Makevars` from `src/Makevars.in`; Windows keeps
  `src/zuprima-win.def`. `$(C_VISIBILITY)` stays for C.
- Measured 2026-12-09 (Stage 1), 61 Fortran files (about 29,200 lines)
  and 530 lines of C. Install from the tarball, one job: 50 s with
  gfortran 14.2 on macOS x86_64 (`-Wall -g -O2`), 36 s with `flang-new`
  23 in `clang23`; about 24 s with `make -j4`. Compiler warnings from
  `src/prima/`: none with gfortran 14.2 (`-Wall -g -O2`), gfortran 13.3
  and 15.3 (`-O2 -Wall -pedantic`) or `flang-new` 23 (`-O2 -pedantic`,
  fedora-clang's flags). Ubuntu's `flang-new` 18 warns that two constant
  powers in `linalg.f90` overflow, a constant-folding false positive gone
  by 23, so `ctest/` uses apt.llvm.org's flang 23. `R CMD check
  --as-cran`: "checking compiled code ... OK" on macOS (R 4.6.2, gfortran)
  and in `clang23` (R-devel, `flang-new` 23 with D12's stanza).
- Left for Stage 2 (alloc-failure): the objects still reference the
  gfortran runtime's `_gfortran_os_error_at` (an automatic array or an
  `ALLOCATE` without `STAT=` that fails) and `_gfortran_runtime_error_at`,
  which end the process. R's compiled-code check does not list them.
  Stage 2's sweeps reach both, and a segfault in PRIMA's `safealloc()`
  (#19). Settled 2026-12-09 (#19, D20): they stay, and a run's memory is
  checked before PRIMA starts (§11).
- Decided 2026-12-09 (#18, D19): `R CMD check --as-cran` notes
  `-mmlir` among "non-portable flag(s)" on a flang build. The note was
  accepted, explained in `cran-comments.md`, and known to CI through
  `_R_CHECK_COMPILATION_FLAGS_KNOWN_`. Replaced 2026-12-10 (#74, D31):
  CRAN's incoming pretest reported it, and a pretest reads no
  `cran-comments.md`. Patch 0004 removed the flag, so every build is
  without the NOTE, and R-CMD-check.yaml sets no
  `_R_CHECK_COMPILATION_FLAGS_KNOWN_` of its own: each image keeps its
  list, as CRAN's do. Checked 2026-12-10 in `clang23` (flang 23.1.8):
  "checking compilation flags used ... OK".

## 13. Testing

- **Oracles:** `minqa` and `nloptr` on the same problems. zuprima must
  reach the same optimum (to `rhoend`) and is expected to use no more
  evaluations; evaluation counts are recorded, not asserted.
- **Fixtures from upstream PRIMA** (D11): `tools/make-prima-fixtures`
  builds PRIMA unpatched at the vendored commit with upstream's own
  CMake, runs a C driver over a fixed problem set with every option
  explicit, and commits JSON fixtures (`x`, `f`, `cstrv` as `%a` hex,
  `nf`, status) with their provenance. Tests require bit-identical `x`,
  `f`, evaluation count and status on x86_64 gfortran CI legs, outside
  CRAN; elsewhere the known optimum to `rhoend`, with the count recorded.
  Objectives are scalar loops in the same operation order in C and R.
- **Moré–Garbow–Hillstrom** and Powell's own test problems for each
  solver; LINCOA and COBYLA on problems with known constrained optima.
  Done 2026-12-10 (Stage 6, D25): `tests/testthat/fixtures/problems-mgh.csv`
  holds 40 instances of the paper's 35 functions and
  `problems-powell.csv` 11 of Powell's (ARWHEAD, CHROSEN, PENALTY1 and the
  random trigonometric sums of squares of the NEWUOA and BOBYQA reports),
  each with its starting point, settings, the minimum its source
  publishes and a provenance header. `test-problems.R` runs every solver
  that reaches an instance's minimum on it, to the instance's `rhoend`,
  behind `skip_heavy()`, with `minqa` on the same instances where it does
  not abort R; evaluation counts are recorded. Hock and Schittkowski's
  problems stay in `test-solvers.R` for LINCOA and COBYLA, whose
  Powell-paper problems (1994, 2013) could not be had. Left out, with the
  reason in each header: PENALTY2, PENALTY3, SPHRPTS and "points in
  square" (no published or derivable minimum), Chebyquad at 10 and Watson
  at 12 (the sources disagree on the minimum).
- **Robustness**, each a permanent regression: `fn` that errors on the
  third evaluation; `fn` returning `NA`, `Inf`, a vector, a string; an
  interrupt mid-run (simulated); a callback that stops; a nested
  `prima_minimize()` inside `fn`; `x0` on a bound; zero-width bounds;
  a zero row in `A_ineq`.
- **Symbols:** no `_gfortran_stop_*`, `_gfortran_st_write`, `exit` or
  stdio in the shared object. Done 2026-12-09 (Stage 1): checked in the
  package's own object files (`libs/symbols.rds` under R CMD check, `nm`
  on the built objects otherwise), for gfortran's and flang's STOP, I/O
  and random-number entry points and the C library's.
- Measured 2026-12-09 (Stage 1): the vendored, patched build (gfortran
  13.3 and 15.2, `-O2`) reproduces the upstream fixtures (upstream
  CMake's `-O3 -frecursive`, unpatched) bit for bit in all 23 runs, on
  Ubuntu x86_64 (`ctest/`, `make fixtures-check`). The fixtures are made
  with `-ffp-contract=off`, every product rounded before it is added;
  made so with gfortran 15.2 on Ubuntu 26.04, their runs are byte for
  byte those made with gfortran 13.3 on 24.04. Fused multiply-add
  changes every run of every solver: GitHub's `ubuntu-latest` runners
  (Ubuntu 26.04, APT architecture variant `amd64v3`) have gcc and
  gfortran default to `-march=x86-64-v3`, which contracts `a*b+c`, and
  there all 23 runs differ; with `-ffp-contract=off` or `-march=x86-64`
  all 23 match. So the R CMD check legs on `ubuntu-latest` build PRIMA
  with FMA unless the package turns contraction off, and Stage 2 must
  either compile PRIMA with `-ffp-contract=off` (configure-tested, as
  the flag is compiler-specific) or assert bit-identity only on legs
  built without FMA. On macOS x86_64 (gfortran 14.2) UOBYQA, BOBYQA,
  LINCOA and COBYLA match too, but NEWUOA does not: its trust-region
  step calls `sin` and `cos`, and Apple's libm rounds differently from
  glibc's. So "bit-identical on x86_64 gfortran legs" means Linux
  (glibc) legs without FMA; Stage 2 must not assert it on macOS or
  Windows.
- Decided 2026-12-09 (Stage 2): bit-identity is asserted only where the
  build qualifies, because `-ffp-contract=off` in `Makevars` draws an R
  CMD check warning. `src/zpr/zpr_probe.f90`, compiled with PRIMA's own
  flags, computes `a * b + c` at `a = 1 + 2^-30`, `b = 1 - 2^-30`,
  `c = -1`: 0 when the product is rounded before the sum, `-2^-60` when
  the compiler fuses them, and it reports `compiler_version()`. The
  tests' `fixtures_exact()` says yes on Linux, `x86_64-*-linux-gnu`,
  gfortran (`GCC `) and 0; it has its own test, on synthetic facts.
  Everywhere else the fixtures' optima must be reached "to `rhoend`":
  the value within `rhoend` of the optimum's (relative above 1), `x`
  within `sqrt(rhoend)`, since `f` grows with the square of the
  distance; a build with FMA and `minqa::bobyqa()` land within 1e-4 of
  the fixtures' `x` (measured on macOS x86_64 with `-march=haswell`,
  where the plain build matches the four BOBYQA fixtures bit for bit
  through R too).
- Measured 2026-12-09 (Stage 3): on macOS x86_64 (gfortran 14.2) the
  UOBYQA, LINCOA and COBYLA fixtures match bit for bit through R, their
  warnings and `cstrv` included; NEWUOA's do not, as above. Built with
  FMA (`-march=haswell`), LINCOA's `chrosen6`, `chrosen6_ineq` and
  `chrosen6_eq` runs converge to another local minimum of chained
  Rosenbrock than their fixtures: the global one, and the one COBYLA's
  fixtures reach. Where bit-identity is not asserted, a converged run
  must therefore reach, to `rhoend`, one of the minima any upstream
  fixture run of the same problem converged to (`fixture_minima()`),
  and `minqa`'s NEWUOA and UOBYQA and `nloptr`'s COBYLA must reach one
  too. The same-optimum comparison with `nloptr` is made where the
  minimum is unique: Hock and Schittkowski problems 21, 28, 35, 43, 48
  and 76, with published optima, which LINCOA reaches too. A fixture run
  that ran out of evaluations may converge first elsewhere: COBYLA's
  `chrosen6_ball`, cut at 3000 within 1e-8 of its minimum's value,
  converges after 2861 on GitHub's Ubuntu runners. Such a run must end
  within `sqrt(rhoend)` of the cut-off run's value, or at a minimum
  another fixture run reaches.
- Measured 2026-12-09 (Stage 3, #18): built with flang 23, COBYLA's
  filter, `CONFILT(M, MIN(MAXFILT, MAXFUN))` in `cobylb.f90`, is an
  automatic array on the stack, and overflows an 8 MB stack from about
  510 constraints (bounds, linear and nonlinear together) at `maxfun`
  2000 or more. `ctest/run-test.c` skips the `preproc.f90:236` site
  under flang, where it would need 300 MB of stack. Settled 2026-12-09
  (D19): with `-mmlir -fdynamic-heap-array` the site runs under flang
  too, and `test-limits.R` runs BOBYQA at `n = 400` and COBYLA with 600
  constraints on builds with the flag. Replaced 2026-12-10 (#74, D31):
  with patch 0004 and no flag, every build runs them, and LINCOA at
  `n = 400` with one linear constraint (0.05 s each; NEWUOA, whose arrays
  are BOBYQA's, would add 0.2 s). `ctest`'s flang build runs the site with
  no flag, and its `stack-check` compiles PRIMA to LLVM IR with flang
  and fails on any array whose size is known only at run time, a
  character buffer for a message excepted. Without the patch, flang 23
  puts 438 such arrays on the stack and `run-test` segfaults.
- Measured 2026-12-09 (#19's pull request, its first full run):
  valgrind 3.26 reports `realloc()` of size 0, which gfortran's code for
  an array constructor whose pieces are all empty calls, in PRIMA's
  `get_lincon()` (`lincoa.f90:744-756`, `cobyla.f90:846-847`) when a
  problem has no bounds or equality constraints; glibc frees the block
  and nothing reads it. `tools/valgrind.supp` suppresses that kind from
  `zuprima.so` only, whose own C calls no `realloc()`; the asan legs
  ended at the first test that asked `calloc()` for more than 1 TB, now
  refused without asking (§11).
- CRAN suite under 15 s; heavy problem sets behind `skip_heavy()`.
  Decided 2026-12-09 (Stage 0): it skips unless `ZUPRIMA_HEAVY_TESTS` is
  `true`, so CRAN never runs them; the coverage workflow's native job
  sets it, so CI runs them on every pull request.
  Measured 2026-12-10 (Stage 6, D27): the suite had grown to 19 s on one
  core of an i5-8500B (`Rscript tools/test-times.R`) and `R CMD check`
  reported 13 to 14 s on the quick profile's Linux legs (Windows, which
  only the full profile runs, 19 to 21 s a stage before). After the stage
  it is 9.4 s there, and the test step of `R CMD check` takes 8.3 s on
  Windows (R release and R-devel), 7.3 s on Ubuntu and 6.6 s on macOS arm64
  (the log's time stamps: `R CMD check` prints a time only above 10 s; the
  full profile, run 48459761865 on the stage's branch). Two runs a change
  earlier, with 10.7 s here, gave 14 and 16 s on Windows R release and 13
  and 18 s on R-devel: a Windows runner's speed varies by half, and 5 s
  of its time is before the first test. `tools/test-times.R` lists the
  cost per file and per test; the section "Testing" of `CLAUDE.md` keeps
  the budget and the command.

## 14. Performance targets

Measured by `tools/run-benchmarks`, recorded in the design: on the
Moré–Garbow–Hillstrom set, median evaluations to `rhoend = 1e-6` no worse
than `minqa` for BOBYQA and NEWUOA, and wall time within 1.5× of `minqa`
for cheap objectives (PRIMA's README notes the Fortran 77 code can be
faster when evaluations cost nothing; for expensive objectives,
evaluations dominate and fewer is better).

Measured 2026-12-10 (Stage 6, D26) on an Intel Core i5-8500B at 3.0 GHz,
macOS (Darwin 24.6, x86_64), R 4.6.2, gfortran 14.2, zuprima
0.0.0.9000, `minqa` 1.2.8, `nloptr` 2.2.1, with
`Rscript tools/run-benchmarks --reps 3` (about five minutes; the machine
otherwise idle). The comparison is made through zuprima's `minqa` front
ends, `newuoa()`, `uobyqa()` and `bobyqa()`, called as `minqa` is: the same
function, start, bounds and `control`, which is explicit (the instance's
`rhobeg`, `rhoend = 1e-6`, `npt = 2n + 1` for NEWUOA and BOBYQA, `maxfun`
100000). A problem counts only where both reach the published optimum to
`rhoend` (`expect_published()`, the tests' own check). Wall time is the
median over problems of the ratio of the two packages' times for the same
run, each the best of three batches of runs. 40 instances of the paper's
35 functions (`problems-mgh.csv`; `minqa` is not run on Helical valley,
where it aborts R, nor, for UOBYQA, on Osborne 1, where it does not
return) and 11 of Powell's (`problems-powell.csv`; CHROSEN at 40 is data
only, see D25):

| Set | Solver | Problems | Median evaluations, zuprima / `minqa` | Median ratio | zuprima no more than `minqa` | Median wall-time ratio |
| --- | --- | --- | --- | --- | --- | --- |
| MGH | NEWUOA | 35 | 205 / 209 | 0.94 | 24 of 35 | 9.7 |
| MGH | UOBYQA | 37 | 176 / 196 | 0.89 | 25 of 37 | 8.6 |
| MGH | BOBYQA | 34 | 217 / 215 | 0.89 | 27 of 34 | 17.9 |
| Powell | NEWUOA | 10 | 696 / 772 | 0.99 | 5 of 10 | 9.7 |
| Powell | UOBYQA | 7 | 680 / 590 | 1.14 | 2 of 7 | 5.7 |
| Powell | BOBYQA | 10 | 792 / 779 | 0.96 | 6 of 10 | 15.2 |

- **Evaluations: met.** On the MGH set the median per-problem ratio is
  0.94 for NEWUOA and 0.89 for BOBYQA, and zuprima is no worse on 24 of 35
  and 27 of 34 problems. (The two medians of the counts side by side
  differ by under 2%, BOBYQA's two evaluations the wrong way.) On Powell's
  problems the two packages are even: 0.99 and 0.96; UOBYQA, the
  one solver for which `minqa` wins on them, is on seven problems
  (1.14).
- **Wall time: not met.** On cheap objectives zuprima takes 5.7 to 18
  times `minqa`'s time on the same evaluations (two runs of the script
  gave 5.6 to 14 and 5.7 to 18: the machine's run-to-run spread is about
  a third). The cost of one evaluation decides (NEWUOA, extended
  Rosenbrock at `n = 6`, 836 evaluations to `minqa`'s 761): ratio 3.6 to
  5 for an objective of 20 microseconds a call, 2.6 to 3.2 at 40, 1.4 to
  1.55 at 230 and 1.15 at 2 ms, so the 1.5 holds from about 250
  microseconds a call. A `sample` of a run on five variables puts 41% of
  the time under the guard around each evaluation (`R_tryCatch()` inside
  `R_UnwindProtect()`, D17), about 24 microseconds an evaluation, and 53%
  in PRIMA's Fortran, about 30 microseconds against about 2.5 for Powell's
  Fortran 77; the call to `fn` is 3%. Even a free guard would leave about
  6. Filed as [#29](https://github.com/pedrobtz/zuprima/issues/29); the
  target stays as written, and the documentation (Stage 7) says which
  objectives it is for.
- **Reach.** At `rhoend = 1e-6` and the instance's `rhobeg`, zuprima's
  front ends reach the published optimum on 36 of 38 (NEWUOA), 40 of 40
  (UOBYQA) and 35 of 37 (BOBYQA) MGH instances they are run on and on every
  Powell instance (10, 7, 10); `minqa`'s on 35 of 36, 37 of 37 and 35 of 36
  and 10, 7 and 10. The ones zuprima stops short of are Osborne 1 (NEWUOA),
  Watson at 9 (NEWUOA, BOBYQA) and Penalty II at 4 (BOBYQA); `minqa`'s are
  Watson at 9 (NEWUOA, BOBYQA). The tests ask the published optimum at
  `rhoend = 1e-8` and list only the solvers that get there, with each
  exclusion's evidence in the instance's note. These are macOS x86_64
  results: Ubuntu x86_64 with fused multiply-add sends NEWUOA and BOBYQA on
  Brown badly scaled and NEWUOA on CHROSEN at 40 elsewhere (D25).
- **`prima_minimize()` with PRIMA's own defaults** (`rhobeg` and `npt`
  left to PRIMA, `rhoend = 1e-6`; the "defaults" rows of the script), the
  interface a new user starts with and not a comparison with `minqa`:
  median evaluations on MGH 205 (NEWUOA), 185 (UOBYQA) and 222 (BOBYQA)
  against the front ends' 194, 180 and 209 on the instances each reaches,
  and 582, 874 and 586 on Powell's against 696, 680 and 792; it reaches 35 of
  38, 39 of 40 and 34 of 37 MGH instances and 10, 7 and 10 of Powell's.
- **`nloptr`'s BOBYQA** (`NLOPT_LN_BOBYQA`) on Powell's set only: it takes
  its first step from the bounds and cannot be told otherwise, and reaches
  4 of the 10 instances (not the random trigonometric ones, whose bounds
  are 1e60), median 1676 evaluations. On the MGH set it was not run: its
  first problem, Helical valley, aborts R through a C++ exception, as
  `minqa`'s NEWUOA does.

## 15. Decisions

| # | Question | Decision |
| --- | --- | --- |
| D1 | Implementation | PRIMA's Fortran with its C interface, vendored |
| D2 | R errors in `fn` | caught per evaluation; terminate; re-raise after |
| D3 | Callback context | one saved and restored static pointer |
| D4 | `.F90` files | pre-processed at vendoring time |
| D5 | Fortran I/O and `error stop` | patched out (§8.2) |
| D6 | Default method | PRIMA's automatic rule |
| D7 | Compatibility | `minqa`-shaped front ends and an `lme4` adapter |
| D8 | Result shape | shared with `zuqp` |
| D9 | Info function | `zuprima_info()`, the package name (R1). Kept for v0.1.0: every zu* package exports <pkg>_info(), and a bug report needs the PRIMA commit, patches and the build's compiler, FMA and heap-flag facts, which zpr_build() already computes; the roadmap had missed it (#31). Done 2026-12-10 (#31): `version`, `prima_commit`, `prima_commit_date`, `prima_release`, `patches`, `fortran`, `fma`, `heap_flag`. `heap_flag` dropped 2026-12-10 with the flag (#74, D31). |
| D10 | PRIMA revision | `main` at `2e786b4`, not tag `v0.7.2` |
| D11 | Exact oracle | fixtures from upstream PRIMA's own build (§13) |
| D12 | `flang-new` check | `clang23` plus a `container-makevars` stanza |
| D13 | `lme4` contract | `par`, `fval`, `feval`, `conv`, `message`; by name |
| D14 | Executable stack | patched out: module procedures, not internal (§8.2, 4) |
| D15 | Fortran exports | the linker's export list, chosen by `configure` (§12) |
| D16 | PRIMA's warnings | pre-empted where predictable; the rest signalled after the run (§9) |
| D17 | Evaluation guards | `R_tryCatch()` inside `R_UnwindProtect()`, not `R_ToplevelExec()` (§4) |
| D18 | Constraints | COBYLA's `x0` evaluated first by zuprima; LINCOA's infeasible start signalled, not refused (§7, §9) |
| D19 | flang's automatic arrays | on the heap: `-mmlir -fdynamic-heap-array` from `configure`; the check NOTE accepted (§8.3, §12). Replaced by D31 |
| D20 | Memory | estimated and allocated once before PRIMA starts; refused with `zuprima_cannot_allocate` (§11) |
| D21 | Callback | by name, inside the evaluations' guards; only `TRUE` stops (§5) |
| D22 | History | kept by the trampoline, one row per evaluation that returned; a data frame with a matrix `x` (§5, §11) |
| D23 | `minqa` front ends | `minqa`'s settings, defaults and adjustments; zuprima's refusals and classes; a plain list; `ierr` 6 to 9 for statuses `minqa` lacks (§5, §9) |
| D24 | `lme4` adapter | `bobyqa()` renamed to D13's fields; no `verbose`; the function never passed (§5) |
| D25 | Problem sets | data in CSV with the source's printed digits, the functions in code; zuprima is held to the printed digits, not to ours (§13) |
| D26 | Benchmark interface | the `minqa` front ends with explicit, shared settings against `minqa`; `prima_minimize()`'s defaults as a second table (§14) |
| D27 | The CRAN suite's time | measured per file; costly cases move behind `skip_heavy()` only where another keeps the oracle; wall time is not the budget's only measure (§13) |
| D28 | The returned point | PRIMA's `x` and `f` unchanged; `value` is the objective at the point PRIMA evaluated, and `x` may differ from it by rounding (NEWUOA, UOBYQA, BOBYQA: `xbase + xopt`, clipped to the bounds for BOBYQA); exact for LINCOA and COBYLA; the cap when every value was capped (D29) (§5, §13) |
| D29 | Capped objective | a run whose every value PRIMA saw was capped at `1e30` is `"nan_inf_f"`, `success = FALSE`, with zuprima's message, not PRIMA's convergence (§5, §6, §7) |
| D30 | `...` of `prima_minimize()` | after `x0`, as `optim()`'s, so no argument for `fn` is partially matched to one of its own; the front ends keep `minqa`'s signatures and its partial matching (§5, §7) |
| D31 | flang's automatic arrays, again | allocatable: patch 0004 makes PRIMA's automatic arrays allocatable, and no compiler gets a flag; replaces D19 (§8.2 item 5, §8.3, §12) |

Reasons where they are not in the section cited:

- D1: `pyprima`, the Python translation SciPy adopted, would need porting
  again to C; PRIMA's own C interface calls the reference Fortran, which
  is what the project tests and maintains.
- D7: `minqa` users and `lme4`'s optimizer argument are where Powell's
  methods are used in R; meeting them where they are matters more than
  a new API.
- D10 (2026-12-09): `v0.7.2` (2023-10) is still the newest tag but has
  the old positional C API and lacks three years of fixes, among them
  the BOBYQA `rescue.f90` fix (#317).
- D11 (2026-12-09): the Python `prima` this section first named does not
  exist (PyPI `prima` 0.0 is a placeholder; upstream's bindings are never
  published, and wrap the same C build while rewriting the problem).
  Exactness holds only within one platform: a probe gave bit-identical
  results across `-O0`/`-O2`/`-O3` on x86_64 gfortran, but none with
  `-mfma`, and aarch64 gfortran contracts to FMA by default.
- D12 (2026-12-09): a probe in the `clang23` image failed with
  `undefined symbol: _FortranANorm2_8`, because the image's `FLIBS` omits
  flang's runtime; with the stanza `R CMD check --as-cran` was clean. A
  separate flang job would duplicate the containers job. Drop the
  override once r-hub or r-actions fix it upstream: filed as
  [r-hub/containers#130](https://github.com/r-hub/containers/issues/130)
  (the image's `FLIBS` and `FCFLAGS`) and
  [pedrobtz/r-actions#157](https://github.com/pedrobtz/r-actions/issues/157)
  (adopt the stanza; log `FC`, `FFLAGS`, `FCFLAGS`, `FLIBS`).
- D13 (2026-12-09): from lme4 2.0.6's `optwrap()` and `mkMerMod()`, which
  require `conv` and `fval` and read `feval` and `message`; lme4's
  `bobyqa` special case goes by name, so `minqa`'s field names would not
  be translated.
- D14 (2026-12-09, Stage 1): found when the first flang build would not
  load in `clang23`; gfortran 15's objects carry the same request. Making
  the stack executable at link time (`-Wl,-z,execstack`) would be refused
  by the same glibc, and `-z noexecstack` would crash on the first
  trampoline. The patch keeps upstream's numerics: the fixtures match bit
  for bit (§13).
- D15 (2026-12-09, Stage 1): §12 meant visibility to do it, but neither
  Fortran compiler applies it. A version script is what zulm uses.
- D16 (2026-12-09): option (a) of an expert review: PRIMA's warnings are
  signalled to R users. R pre-empts what it can predict: it passes
  PRIMA's default `rhobeg`, `min(1, min(upper - lower) / 4)` but at
  least `EPS`, when none is given (BOBYQA's own default is 1, which
  `preproc.f90:306` then revises with a warning); it moves an `x0`
  within `rhobeg` of a bound as BOBYQA would (`preproc.f90:362`,
  `bobyqa.f90:407-413`), signalled as `zuprima_x0_adjusted`; and it
  refuses as errors what `preproc.f90` would revise with a warning
  (`MAXFUN` 177, `NPT` 200, `RHOBEG` 306 and 320, `RHOEND` 326, `CTOL`
  396), zero-gradient linear constraints (`lincoa.f90:718`) and bounds
  with no space between them (`bobyqa.f90:311`). The remaining warnings
  (such as `preproc.f90:378`, `RHOBEG` revised for rounding: bounds
  `[1e6, 1e6 + 1]` with `rhobeg = 0.2`; from Stage 3, LINCOA's
  infeasible start, `lincoa.f90:768`, and COBYLA's filter cut for
  memory, `preproc.f90:236`, D18) are collected in C, every
  message and a count, saved and restored around nested runs, and never
  calling R from the hook; after the run R signals each with
  `warning()`, class `c("zuprima_solver_warning", "zuprima_warning",
  "warning", "condition")`, fields `solver` and `message`.
  `zuprima_large_problem` is a `zuprima_warning`. There is no
  `result$warnings` and no class per kind of warning. `cobyla.f90:435`
  and `errstop` stay `zuprima_internal_error`.
  Amended 2026-12-10 (#47): `rhoend`'s default is passed explicitly too,
  as each solver's driver computes it when `RHOEND` is absent
  (`bobyqa.f90:340` and the others: `max(EPS, min(1e-6 * rhobeg, 1e-6))`
  of the `rhobeg` passed, which is `preproc.f90:293`'s for BOBYQA's
  default `rhobeg`), capped at `rhobeg`; a fixed `1e-6` turned a default
  into a refusal for narrow bounds, against this decision's principle.
  `ctest/run-test.c` shows each solver's run with `RHOEND` absent is its
  run with that value given; an explicit `rhoend` above `rhobeg` is still
  refused.
- D17 (2026-12-09, Stage 2): §4 named `R_tryCatchError()` and polling
  interrupts through `R_ToplevelExec()`. `R_ToplevelExec()` runs its
  function with no handlers established outside it, prints the error,
  runs `options(error)`, and returns only `FALSE`: the condition, which
  must be raised again with the result attached, is lost. And neither
  guard stops a non-local exit that is not an error: a restart, or an
  exiting handler outside the run for a warning or message from `fn`,
  would still unwind through Fortran. So each evaluation runs under
  `R_tryCatch()` for `error` and `interrupt`, with
  `R_CheckUserInterrupt()` inside it, all inside `R_UnwindProtect()`,
  whose clean-up function jumps (`longjmp`) back to the trampoline past
  `R_UnwindProtect()`'s own frame only; after PRIMA returns,
  `R_ContinueUnwind()` continues the exit. A test takes each path.
- D18 (2026-12-09, Stage 3): how constraints reach PRIMA, and what of
  them the result reports.
  - COBYLA with `nonlinear` is given `f0` and `nlconstr0` from zuprima's
    own first evaluation at `x0` (§7), as upstream's Python interface
    does: the evaluation that learns `m_nonlinear` is then the
    run's first, counted once, and the guards are the trampoline's.
    `ctest/run-test.c` shows the run is bit for bit the one in which
    COBYLA evaluates `x0` itself, with one call fewer.
  - LINCOA's infeasible start (`lincoa.f90:768`: `x0` outside a linear
    constraint by more than `1e-6 * rhoend` times its norm) is signalled
    as `zuprima_solver_warning`, not refused: refusing would reject
    points feasible to rounding error under any coarser measure, and the
    upstream fixture `chrosen6_eq` starts infeasible (§18 item 4). LINCOA
    then moves the right-hand sides; `constraint_violation` and `success`
    still measure the constraints as given. Amended 2026-12-10 (#46):
    `success` certifies a point within `ctol` of the constraints as given,
    not its optimality, so after loosening, LINCOA can return the best of
    the few feasible points it evaluated, far from the constrained
    minimum, as a success (from `(0, 0)` with `x1 <= -0.5`: `(-1, 0)`,
    value 1, where the minimum is 0.25); `?prima_minimize` says so and
    advises a feasible `x0` or COBYLA. Reporting every loosened run as a
    failure was rejected: `chrosen6_eq` starts infeasible and reaches the
    true optimum, and no cheap rule tells the two apart. Projecting `x0`
    onto the linear constraints before LINCOA starts, as upstream asks of
    interfaces (`lincoa.f90:636-639`), is for after 0.1.0.
  - Which points are evaluated (amended 2026-12-10, #45): only BOBYQA
    keeps every point inside the bounds. LINCOA's trust-region steps
    keep to its constraints, but its first points, `x0 ± rhobeg e_i`
    with `rhobeg` 1 by default whatever the bounds, and its geometry
    steps need not (`lincoa/initialize.f90`, `geometry.f90`); COBYLA's
    points may be anywhere. `?prima_minimize` had said LINCOA keeps every
    point inside; it now says `fn` must be defined, or return `NaN` or
    `Inf`, outside the constraints for LINCOA and COBYLA. A bound-aware
    default `rhobeg` for LINCOA would cover only its first points, and
    only the bounds, and depart from PRIMA's default: for after 0.1.0. `x0` outside the bounds by
    more than rounding error is refused for every solver (§9); LINCOA
    and COBYLA start at `x0` as given, BOBYQA where it would.
  - A row of `A_ineq` or `A_eq` whose squares are all 0 is refused for
    every solver, not only LINCOA (D16): COBYLA would carry it silently,
    a constraint that holds everywhere or nowhere. So
    `"zero_linear_constraint"`, which no solver sets at the vendored
    commit, is never reached. Amended 2026-12-10 (#43): so is a row
    whose squares sum past the largest double (entries above about
    `1.34e154`): LINCOA divides the row and its `b` by the norm, `Inf`,
    and loses the constraint with no warning, ending away from the
    constrained minimum with `success` (`ctest/run-test.c`, "lincoa
    overflow"). Rescaling such a row by a power of two was rejected:
    PRIMA's `cstrv` and `success` would then be in scaled units, against
    the unnormalised `constraint_violation` below, and a small `b` could
    underflow.
  - `constraint_violation` is PRIMA's `cstrv`, unnormalised: the largest
    of 0, the bounds' violations, `A_ineq x - b_ineq`, `|A_eq x - b_eq|`
    and `nonlinear(x)`; PRIMA's C interface reports 0 for the solvers
    without constraints. With no evaluation completed it is `NA`, and
    `nonlinear` is `NULL`, not `m_nonlinear` `NA`s, which for
    `m_nonlinear = .Machine$integer.max` would be 16 GB.
  - `npt` is passed only to NEWUOA, BOBYQA and LINCOA, and `ctol` is
    validated for every solver but used only by LINCOA and COBYLA.
    `maxfun`'s least and default, and `rhobeg`'s default, are each
    solver's own (`preproc.f90`, `uobyqa.f90`): `n + 2` for COBYLA,
    `(n + 1)(n + 2) / 2 + 1` for UOBYQA, whose default is at least that;
    `max(10 * rhoend, 1)` for the solvers other than BOBYQA.
- D19 (2026-12-09, #18): flang puts automatic arrays on the C stack,
  where gfortran puts them on the heap. Built with flang 23 and no flag,
  in R with an 8 MB stack (`clang23`), BOBYQA overflowed from `n = 255`,
  LINCOA from 282 and NEWUOA from 339 (`npt = 2n + 1`, `maxfun` just
  past it), and COBYLA from 513 constraints (`n = 2`, `maxfun` 2000);
  R reported "segfault from C stack overflow" as an R error, which
  unwinds through Fortran. UOBYQA, whose large arrays are allocatable,
  ran at `n = 120`. With `-mmlir -fdynamic-heap-array` each ran at
  twice its limit. Upstream's CMake passes the same flag (#21, row 6).
  `--as-cran` notes `-mmlir` as non-portable (§12); a CRAN NOTE that
  `cran-comments.md` explains is the price, accepted over a patch moving
  every automatic array of every solver to the heap by hand. Replaced by
  D31 (2026-12-10): the pretest reports the NOTE, and a script writes
  the patch.
- D20 (2026-12-09, #19): PRIMA ends R when an allocation fails (§11).
  Among the allocations that do are gfortran's own, for automatic arrays
  and temporaries, which no change to PRIMA's source short of a rewrite
  reaches; so the run is checked before it starts.
  The estimate is in C (`src/zpr_run.c`), not R, because COBYLA's size
  is known only after zuprima's evaluation at `x0` (D18) and because
  `ctest/` checks it against measured peaks without R. It is allocated
  through `R_Calloc()` so that zuprima's own C still allocates only
  through R, which the alloc-failure sweep relies on to exempt
  `zuprima.so`. The sweep of PRIMA without R (`ctest/run-test --alloc`)
  is removed rather than kept red.

- D21 (2026-12-09, Stage 4): PRIMA's callback reaches the run's stop
  function with what it reports (`zpr_progress`: the best point, its
  value and constraint values, `nf`, `tr`), and the stop function calls
  the R callback inside the same `R_tryCatch()` and `R_UnwindProtect()`
  as `fn` (D17): an error, an interrupt or any other exit from it takes
  `fn`'s paths, and is raised again, or continued, after PRIMA returns;
  the message says "`callback` signalled an error after evaluation N".
  It is not called once an evaluation has failed. Its arguments are
  passed by name, `x` with `x0`'s names, and not `...`, which goes to
  `fn` and `nonlinear` (§7); `evaluations` is PRIMA's `nf`, which is the
  number of calls of `fn`, and `iteration` its `tr`, 0 at the call after
  the initial evaluations. It stops the run when it returns `TRUE` as
  `isTRUE()` says; anything else, `NULL` included, lets the run go on,
  so that a callback that only prints, or returns `NULL` when it has
  nothing to say, needs no `FALSE` at its end. PRIMA makes no evaluation after a
  callback asks it to stop: status `"terminated"`, PRIMA's own message.
- D22 (2026-12-09, Stage 4): PRIMA's C interface returns no history
  (`prima_result_t` has none), so zuprima keeps it in the trampoline.
  A row is an evaluation whose `fn`, and `nonlinear` if there is one,
  returned numbers: an evaluation that failed, or returned something
  else, has none, so `nrow(history)` is `evaluations` less the one that
  failed, if any. COBYLA's evaluation of `x0` (D18) is its first row,
  once. `f` is what `fn` returned, as a double, before PRIMA's
  moderation (`NA` stays `NA`), so it can be compared with `fn(x)`
  recomputed; `cstrv` is computed in C at each evaluation, as
  `constraint_violation` measures it (D18), from the bounds, `A`, `b` and
  `nonlinear`'s values, 0 for NEWUOA, UOBYQA and BOBYQA, `NA` where
  `nonlinear` returned `NA` or `NaN`; it can differ from PRIMA's own in
  the last bits, from the order of the sums. The data frame has three
  columns, `x` a matrix of one row per evaluation with `x0`'s names as
  column names, so that no name of `x0` can clash with `f` or `cstrv`.
  The buffer and its growth are §11's.

- D23 (2026-12-10, Stage 5): from `minqa` 1.2.8's `R/minqa.R`
  (`commonArgs()`, `bobyqa()`, `newuoa()`, `uobyqa()`) and its examples,
  which §18 item 5 makes the acceptance test.
  - Settings: `minqa`'s defaults, not PRIMA's, so that a call written
    for `minqa` runs with the same `npt`, `rhobeg`, `rhoend` and
    `maxfun`, and `minqa`'s silent adjustments, because two of its own
    examples depend on them: `npt = 1` runs, raised to `n + 2` (any
    `npt` is kept between `n + 2` and `(n + 1)(n + 2) / 2`, then
    truncated), and bounds `1e-7` apart run with `rhobeg` cut to a fifth
    of the smallest width. `minqa` warns of that cut whether `rhobeg`
    was given or not; zuprima warns only when it was given
    (`zuprima_control_adjusted`), as it passes its own defaults without a
    warning (D16). Two deliberate differences: `rhoend`'s default is
    `1e-6` times the `rhobeg` used, after the cut, where `minqa` takes it
    from the `rhobeg` before it and so can pass a `rhoend` above
    `rhobeg` (in the tight-bounds example 8e-7 above 2e-8), which PRIMA
    would refuse; and an all-zero `par`, whose default `rhobeg` is 0,
    takes 0.95, `minqa`'s cap, where `minqa` stops with an error.
    `minqa`'s advice warnings (`npt > 2n + 1`, `maxfun < 10 n²`) are
    not repeated.
  - Refusals: zuprima's classes and messages, not `minqa`'s. `minqa`'s
    are `stopifnot()` texts no caller can match on, and a value it
    passes to Fortran unchecked has no `minqa` behaviour to keep. What
    PRIMA cannot take after the adjustments (`maxfun` too small, `rhoend`
    above `rhobeg`, a value that is not a number) is
    `zuprima_invalid_argument`, before the run; `par` is named `par`.
    `NA` for `rhobeg` or `rhoend` is the default, as `minqa`'s
    `commonArgs()` takes it.
  - Control names: `minqa` knows `npt`, `rhobeg`, `rhoend`, `iprint`,
    `maxfun`, `obstop` and `force.start`. The last three are accepted and
    ignored: PRIMA's printing is patched out (§8.2) and `prima_minimize()`'s
    `callback` is the way to follow a run; `par` outside the bounds is
    always refused, as with `minqa`'s default `obstop = TRUE`; and
    BOBYQA's move of a start within `rhobeg` of a bound, which
    `force.start` would stop, happens in `minqa`'s Fortran too. Any other
    name is ignored with `zuprima_unused_control`, as `minqa` warns
    "unused control arguments ignored".
  - The start: BOBYQA moves `par` as Powell's original does, which
    `minqa` runs without a warning, so the front ends do not signal
    `zuprima_x0_adjusted`.
  - `...` is bound to `fn` in the front end, not passed through
    `prima_minimize()`, whose arguments would take `f`, `x` or `method`,
    `lower` and the rest by name (D30; before D30, `n`, `m`, `A` or
    `meth` by partial matching).
  - Result: `minqa` returns class `c("bobyqa", "minqa")`, printed by
    `minqa`'s `print.minqa()` when `minqa` is loaded and as a list with
    its class attribute when not; zuprima cannot register that method
    without overwriting `minqa`'s, and a `zuprima_result` method would
    not fit. So a plain list, `par` without names as `minqa` returns it,
    `feval` and `ierr` integers (`minqa`'s `ierr` is a double when it is
    not 0). `msg` is PRIMA's message, which names the solver's reason
    more precisely than `minqa`'s five strings.
  - `ierr`: `minqa`'s codes where PRIMA's status has the same meaning
    (`maxtr_reached`, more iterations than PRIMA allows, is a budget run
    out, as `maxfun_reached`); 6 to 9 for the statuses `minqa` has no
    code for, positive so that `lme4` reports them (its `.prt.warn()`
    shows a code only when it is above 0). An error or interrupt in `fn`
    is raised again as `prima_minimize()` raises it, its `result` a
    `zuprima_result`.
- D24 (2026-12-10, Stage 5): from lme4 2.0.6's `optwrap()`,
  `getOptfun()`, `.optinfo()` and `.prt.warn()`. `getOptfun()` looks a
  name up with `get()` from lme4's namespace, so it finds
  `prima_lme4_bobyqa` on the search path only; `optwrap()` takes the
  name as `optName`, and its `bobyqa` special cases (`iprint` from
  `verbose`, an all-zero `par` moved to 0.001, `ierr` read as
  `convergence`) do not apply, so the adapter returns `conv` itself
  and `lme4` warns "'verbose' not yet passed". Its warnings
  (`zuprima_unused_control`) reach `lme4`'s list of optimizer warnings.
  On `sleepstudy` it reaches `minqa`'s REML criterion to 2e-13 in 82
  evaluations to `minqa`'s 98; on `cbpp` the deviance of `minqa`'s BOBYQA
  to 5e-7 (8.4e-6 on Ubuntu x86_64, where both are about 73.4717), and
  the default optimizer's fixed effects to 1.2e-5 (measured 2026-12-10,
  macOS x86_64).
- D25 (2026-12-10, Stage 6): the published minima are the source's
  digits, which are sometimes rounded and sometimes truncated, so a
  published value is held to one unit in its last printed digit and, where
  it is positive, to a thousandth of itself (`expect_published()`); the
  point only where the source prints it and the minimum is a point
  (`check_x`), and for the kink of TRIGSABS the distance alone. Where
  zuprima's functions are checked, the value at the published point
  reproduces the published value to 1e-12 where the point is exact and
  to a thousandth where four digits of it are all there is. The 1981
  paper could not be read; its numbers are quoted from three places that
  agree and their differences are listed in the header of
  `problems-mgh.csv`. Instances not worth running a solver on (it stops at
  a local minimum, or does not converge to the printed digits) are kept
  out of that solver's list with the evidence in the row, never dropped
  from the data. Powell's random problems are made from a seed and are not
  compared with his published counts, which are means over five instances.
  Hock and Schittkowski's problems stay in `test-solvers.R`, for LINCOA and
  COBYLA, whose problems in Powell's 1994 and 2013 papers could not be had.
  The first run on CI (Ubuntu x86_64, whose gcc fuses multiply-adds) found
  what the macOS runs had not: NEWUOA and BOBYQA on Brown badly scaled end
  1594.5 and 0.0198 above its minimum and NEWUOA on CHROSEN at 40 at the
  local minimum F = 3.628 (the one BOBYQA falls into on macOS), and
  BOBYQA's TRIGSABS at 10 ends 162 `rhoend` from its kink where macOS's 17
  was the worst. Those solver and instance pairs are no longer run (their
  rows say so), so the tests do not depend on the rounding of one build,
  and the kink's tolerance is 1000 `rhoend`, a sixth of the largest
  distance seen; the data, and `minqa` where it reaches them, stay.
- D26 (2026-12-10, Stage 6): the targets compare with `minqa`, so the
  comparison runs both packages with the same settings: with their own
  defaults `minqa` (`npt = n + 2`, `rhobeg` from `x0`) and PRIMA
  (`npt = 2n + 1`, `rhobeg = 1`) would differ in the model, not the
  implementation. The front ends are the interface a `minqa` user changes
  to (D23); `prima_minimize()` with its defaults is what a new user gets,
  so it is a second table and not the target's. `nloptr` is in for
  context, on the problems it can be run on.
- D27 (2026-12-10, Stage 6): `R CMD check` reported 13 to 14 s on the quick
  profile's Linux legs after Stage 5, and the Windows legs, which only the
  full profile runs, 19 to 21 s a stage before, so the budget needed room.
  A test's cost was found per file and per test (`tools/test-times.R`) and
  a profile of the suite: much of it was testthat's bookkeeping, not PRIMA.
  Inside a test, every expectation that passes costs about 1 ms (testthat
  finds its source line when it is registered), `expect_true()`,
  `expect_false()`, `expect_null()` and `expect_identical()` 2 to 3 ms (a
  waldo comparison, with a temporary directory made for the language each
  time) and `expect_equal()` 10 ms, each `test_that()` about 4 ms; on a
  Windows run, a fit over the files gave 11 ms a test and 1 ms an
  expectation, 5.7 of 8.6 s, and the suite makes 3000 expectations in 230
  tests; the 42,000 evaluations it makes (§14) are about 2.5 s on this
  machine. So `helper-fast.R` gives `expect_true()`, `expect_false()`,
  `expect_null()` and `expect_identical()` a fast path (what passes is
  what testthat passes, tested in `test-helpers.R`) and
  `quick_expectations()` registers the passes of a test once, every
  failure, skip and error as it is; loops of hundreds of expectations
  became one where one says what failed; and the rest moved behind
  `skip_heavy()` where a cheaper case has the same oracle: random property
  tests draw fewer cases (`cases()`), and `fixture_runs()` leaves out the
  n = 10 and the cut-off runs from the tests that are not bit for bit,
  whose oracle the n = 6 runs, COBYLA's `rosen2` cut-off run and HS43's
  nonlinear constraint keep. Per file, before and after (seconds, one core
  of an i5-8500B, without `test-symbols.R`, which `R CMD check` reads from
  `libs/symbols.rds`): `test-validate.R` 5.4 to 0.3, `test-minqa.R` 2.6 to
  1.2, `test-solvers.R` 2.4 to 0.9, `test-callback.R` 1.2 to 0.7,
  `test-history.R` 1.3 to 1.0, `test-bobyqa.R` 1.0 to 0.6,
  `test-constraints.R` 0.8 to 0.6, `test-evaluate.R` 0.7 to 0.6,
  `test-result.R` 0.6 to 0.4, `test-limits.R` 0.6 to 0.3, `test-method.R`
  0.5 to 0.2, `test-lme4.R` 1.5 to 1.5; total 19.2 to 9.4 (the two new
  files, `test-problems.R` and `test-helpers.R`, are 0.8 of that).

- D28 (2026-12-10, Stage 9, #11): zuprima returns PRIMA's `x` and `f`
  unchanged: bit for bit with upstream (D11) and with `minqa`'s
  convention; NEWUOA, UOBYQA and BOBYQA rebuild `x` as `xbase + xopt`,
  which after a base shift can differ from the evaluated point in its
  last bits. Found on macOS arm64, whose gfortran fuses multiply-adds:
  `bobyqa()` on `minqa`'s `maxfun = 50` example returned a `par` one ulp
  from the point evaluated, so `fn(par)` was not `fval`; the plain x86_64
  build happens to return the evaluated point there. Returning the
  evaluated point instead would leave the upstream fixtures, `minqa` and
  the callback's `x` (also `xbase + xopt`). LINCOA and COBYLA return the
  filter's copy of an evaluated point, so `fn(x)` is `value` for them.
  The tests take `value` as the `f` of a `history` row within a few ulps
  of `x` (`expect_value_evaluated()`). Same stage: on `minqa`'s
  tight-bounds example (`lower = c(0, 3.9999999)`, `rhobeg` 2e-8),
  `minqa`'s own Fortran built with FMA stops at f = 1.43 with `ierr` 3,
  "a trust region step failed to reduce q", while zuprima reaches the
  constrained minimum (0.99937514532811, at `x2` on its lower bound) on
  every build; the test's oracle is that minimum, found by `uniroot()` on
  the derivative along the bound, and `minqa` only bounds zuprima's value
  from above.
- D29 (2026-12-10, #42): PRIMA replaces `NaN` and every value at or above
  `FUNCMAX = 1e30` with `1e30` (`evaluate.f90`, `moderatef()`). When every
  value it sees is that, it sees a flat function, shrinks the trust
  region and reports `SMALL_TR_RADIUS` with `success`; upstream's
  `checkexit.f90` says `NAN_INF_F` cannot happen after moderation, so §6's
  `"nan_inf_f"` and `ierr` 7 were never returned, and an `fn` that is `NaN`
  everywhere "converged" at `x0`, through `lme4` too, as `conv = 0`, where
  `minqa`, which caps nothing, minimises a large but finite `fn`. §7 never
  considered every value being capped. So `zpr_finish()` sets status
  `"nan_inf_f"`, `success = FALSE` and its own message when the run ended
  on its own (not stopped by an error, an interrupt or the callback, and
  not `"ftarget_reached"`, a target the user set) and PRIMA's `f` is at or
  above `1e30`: `selectx()` prefers any point below the cap, so this
  happens only when nothing usable was found, whatever status PRIMA gave.
  `value` stays PRIMA's `f`, the cap, and `history$f` keeps what `fn`
  returned; the front ends give `ierr` 7 without a change to their table.
  The cap is `zpr_funcmax` in R, which `ctest/run-test.c` ("capped") checks
  against PRIMA's own result for an `fn` that is always `NaN`, `Inf` or
  `1e300`. Decided by an expert review: a design gap and a silent wrong
  success, so blocking.
- D30 (2026-12-10, #54): `prima_minimize()` takes `...` after `x0`, as
  `optim()` does, so an argument meant for `fn` or `nonlinear` is never
  partially matched to one of its own: R matches no formal after `...`
  partially, and `up = 3` had become `upper = 3`, BOBYQA and the wrong
  point, a silent wrong result. Unnamed extras still go to `fn`, as in
  `optim()` and `minqa`. Only `f`, `x` and the exact names of its
  arguments are still taken; `?prima_minimize` says to wrap `fn`. The
  `minqa` front ends and `prima_lme4_bobyqa()` keep `minqa`'s signatures
  and its partial matching (D23): code written for `minqa` passes bounds
  by position, `minqa` itself reads `up =` as `upper`, and `lme4` names
  every argument in full. Their `...` stays bound to `fn` in the front
  end. `format()` and `print()` take `...` last, as their generics do.
  Decided by an expert review.
- D31 (2026-12-10, #74): replaces D19. CRAN's incoming pretest
  (r-devel-linux-x86_64-debian-gcc, which builds Fortran with flang 23)
  noted "Compilation used the following non-portable flag(s): '-mmlir'".
  A pretest reads no `cran-comments.md`, so the NOTE had to go, and hiding
  the flag from the check (in `FC`, a wrapper or a response file) would
  circumvent it. flang 23 has no driver option for automatic arrays on
  the heap: `-fdynamic-heap-array` is a hidden MLIR option, reached only
  through `-mmlir` or `-mllvm`, which R's check reports as `-m` flags;
  `-fno-stack-arrays`, the default, covers temporaries only. So patch 0004
  makes every automatic array of PRIMA's allocatable, written by a script
  from upstream (`tools/patches/make-0004`) rather than by hand. Compiled
  with flang 23, the vendored Fortran then has no array whose size is
  known at run time on the stack, against 438 before (`ctest`'s
  `stack-check`). The fixtures still match bit for bit and
  `make heap-check` passes. The alternative, refusing runs whose stack
  need passes what is left of the C stack (`R_CheckStack2()`), would have
  capped flang builds near `n = 255`, needed a stack estimate per solver
  and per flang version, and kept a crash where the estimate is wrong.
  Decided by an expert review; approved by the maintainer.

## 16. Open questions

1. **The name.** Decided: `zuprima`, the repository's name.
2. **Pre-processing.** Pre-processed `.f90` at vendoring time (one
   configuration, frozen) or `-cpp` rules in `Makevars` (configurable,
   but relies on every CRAN Fortran compiler accepting `-cpp`)?
   Decided: pre-process (D4).
3. **The `lme4` adapter's contract.** `lme4` documents its optimizer
   interface (`fn`, `par`, `lower`, `upper`, `control`; returning `par`,
   `fval`, `conv`, `message`); confirm the field names against the
   current `lme4`. Decided: D13.
4. **Upstream.** PRIMA lists R as a planned interface. Offer zuprima as
   that interface, or keep it independent? Recommended: tell the
   maintainer once 0.1.0 is on CRAN.

## 17. Roadmap

The stages, their order and exit criteria are in [roadmap.md](roadmap.md).

## 18. Acceptance criteria for v0.1.0

1. Builds everywhere from package sources with R's own Fortran compiler;
   `R CMD check --as-cran` clean on every CI leg, including the
   `flang-new` flavour; `R_init_zuprima` the only export. (Amended
   2026-12-09, D19, to accept a NOTE for flang's `-mmlir`; restored
   2026-12-10, D31: no build uses a compiler-specific flag.)
2. No `error stop`, Fortran I/O, `exit` or stdio symbol in the shared
   object.
3. An R error or interrupt in `fn` never crashes or leaks; it returns
   control with the best point found and re-raises the condition.
4. All five solvers agree with the upstream-build fixtures (§13).
5. The `minqa` front ends pass `minqa`'s own examples.
6. `src/prima/VERSION` matches the vendored files' hashes.

## 19. What this RFC does not decide

- Whether `lme4` should use zuprima by default. That is its maintainers'
  call; the adapter makes it a one-argument experiment.
- Whether to follow `pyprima` instead of the Fortran if upstream moves
  its primary implementation. Re-decide at the first re-vendor after
  such a move.

Review prepared with assistance from generative AI.
