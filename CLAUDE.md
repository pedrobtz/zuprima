# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working
with code in this repository.

## Shared conventions

The portfolio’s shared rules (`workflow`, `r-package`, `ci`,
`native-code`, `correctness`, `assurance`) come from the
[r-skills](https://github.com/pedrobtz/r-skills) plugin’s `rules/`,
loaded at session start because of the marker above. Never copy them
here. Where this file and a shared rule disagree, this file wins for
this package. Cloud sessions do not load the plugin and run without
them.

## What this is

`zuprima` minimises a function of several variables from its values
alone, with no gradients, through a vendored copy of
[PRIMA](https://github.com/libprima/prima): Zaikun Zhang’s
modern-Fortran rewrite of Powell’s five solvers (UOBYQA, NEWUOA, BOBYQA,
LINCOA, COBYLA), called through PRIMA’s own C interface. It offers one
entry point, `prima_minimize()`, `minqa`-compatible front ends
(`bobyqa()`, `newuoa()`, `uobyqa()`) and an `lme4` optimizer adapter. It
is a solver package, sibling of `zuqp`, and shares that package’s result
shape and condition conventions. No runtime dependencies beyond R
(`Depends: R (>= 4.1)`); `minqa`, `nloptr` and `lme4` are only in
`Suggests`, as test oracles. It never offers gradient-based or global
methods.

The specification is
[`.agents/design.md`](https://pedrobtz.github.io/zuprima/.agents/design.md),
adopted from RFC 0012. It outranks this file: `CLAUDE.md` orients, the
design decides.

## Current state

Design adopted 2026-12-09. Stage 0 gave the package its identity and CI:
real `DESCRIPTION`, routine registration with `R_init_zuprima` the only
export, the symbol test, the test runner and `skip_heavy()`. No
functionality yet, and PRIMA is not vendored. The roadmap in
`.agents/roadmap.md` takes it to v0.1.0. Stage 1 (vendor, patch, build
CRAN-clean with gfortran and `flang-new`) is a go/no-go for the whole
package.

## Versions and dependents

The current version’s parent issue is
[\#1](https://github.com/pedrobtz/zuprima/issues/1) for `v0.1.0`.
Sibling packages that depend on this one: `zupmxfit` (RFC 0072) uses
`prima_minimize(method = "bobyqa")` when installed and falls back to
[`nlminb()`](https://rdrr.io/r/stats/nlminb.html), so it never waits on
this release.

## Commands

The shared commands, plus:

``` sh
R CMD INSTALL . && Rscript tools/ci-run-tests.R     # the suite as CI runs it
ZUPRIMA_TEST_SEED=<n> Rscript tools/ci-run-tests.R  # replay a shuffled order
ZUPRIMA_HEAVY_TESTS=true Rscript -e 'devtools::test()'  # with the heavy sets
```

`tools/ci-run-tests.R` runs the installed package’s tests in its
namespace, shuffled, with the seed printed. `tools/vendor-prima` and
`tools/run-benchmarks` are planned (design §8.1, §14).

## Architecture

To be written as stages land; see `.agents/design.md` §4.

- `src/zuprima.c`: `R_init_zuprima()`, marked `attribute_visible`, the
  only exported symbol; it registers the `.Call` routines, turns dynamic
  lookup off and forces symbols.
- `src/Makevars`: `PKG_CFLAGS = $(C_VISIBILITY)` (R’s
  `-fvisibility=hidden`). Windows ignores visibility, so
  `src/zuprima-win.def` lists its exports; a new exported entry point
  goes in both places, never anywhere else.
- PRIMA’s Fortran and C interface will sit under `src/prima/`.

## Invariants that are easy to break

These are fixed by the design before any code exists:

- **No R error or interrupt may unwind through Fortran frames.** Every
  call to `fn` or `nonlinear` runs under `R_tryCatchError()`, interrupts
  are polled through `R_ToplevelExec()`, and both become PRIMA’s
  `terminate` flag; the condition is re-raised in R after
  `prima_minimize()` returns. A longjmp across Fortran leaks gfortran’s
  allocatables and leaves PRIMA’s state half-updated (§4, D2).
- **The callback context is one static pointer, saved and restored**
  around each run, because `prima_callback_t` has no user-data argument.
  A nested `prima_minimize()` inside `fn` breaks if it is not restored
  (§4, D3).
- **The shared object holds no `_gfortran_stop_*`, `_gfortran_st_write`,
  `exit` or stdio symbol.** `error stop` would kill R; any Fortran write
  draws a CRAN NOTE. Both are patched out of the vendored code (§8.2,
  D5), and a test checks the symbols.
- **`R_init_zuprima` is the only exported symbol**, with hidden
  visibility from Stage 0. Internal C names use `zpr_` / `ZPR_`.
- **Every check PRIMA’s own `validate()` would make is made first** in R
  and `src/zpr_validate.c`, so status `"invalid_input"` is never
  reached; reaching it is an internal error (§4, §6).
- Messages and documentation are in en-GB.

## Testing

- `test-symbols.R`: the shared object exports only `R_init_zuprima`
  (`nm`, or `objdump -p` on Windows; it skips only where the tool is
  absent), and R’s DLL table shows dynamic lookup off and symbols
  forced. Helpers in `helper-symbols.R`; Stage 1 extends it to the
  object files.
- `skip_heavy()` (`helper-heavy.R`, tested in `test-heavy.R`) skips
  unless `ZUPRIMA_HEAVY_TESTS=true`. The CRAN suite must stay under 15
  s; heavy problem sets go behind it. The coverage workflow’s native job
  sets it.

Planned (design §13): `minqa` and `nloptr` as oracles, fixtures from
upstream PRIMA’s own build, Moré–Garbow–Hillstrom problems and
robustness regressions.

## Continuous integration

Calls the shared `r-cmd-check`, `coverage`, `assurance` and
`cran-release` workflows from `pedrobtz/r-actions` (`@v1`; the
write-token callers, `coverage` and `cran-release`, pinned to the v1
commit), plus a `pkgdown` workflow on `r-lib/actions`. No workflow of
its own yet.

- `R-CMD-check.yaml`: `profile: auto`; the default runner legs plus
  Windows on R-devel (full profile only). Weekly full run Saturday 14:38
  UTC. `pre-install: Rscript tools/ci-binaries.R` takes the Suggests and
  rcmdcheck as cran.r-universe.dev binaries on the R-devel Linux legs,
  and pandoc from GitHub, then skips pak’s apt step if they all load;
  that keeps the quick `clang23` leg under five minutes (roadmap, Stage
  0).
- `coverage.yaml`: `native: true`, running `tools/ci-run-tests.R` with
  `ZUPRIMA_HEAVY_TESTS=true`.
- `assurance.yaml`: `ungated-jobs: fail`. Acceptance requires an
  `R CMD check --as-cran` leg built with `flang-new` as well as gfortran
  (design §18). The `flang-new` leg is the `clang23` container with a
  stanza in the caller’s `container-makevars` that links flang’s runtime
  (design D12); keep the stanza when r-actions changes its default
  lines, and drop it once r-hub or r-actions fix the image.

## Vendored native code

PRIMA (BSD-3-Clause, licence into `inst/COPYRIGHTS`), at `main` commit
`2e786b4` (design D10). What is vendored, the three local patches and
the build order are in design §8. Fill in the pinned tag, commit and
applied patches here once `tools/vendor-prima` has run.
