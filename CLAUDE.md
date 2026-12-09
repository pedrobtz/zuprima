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

Scaffolded with `create-pkg.sh`; design adopted 2026-12-09. No functionality
yet: `src/zuprima.c` is the empty `use_c()` stub and PRIMA is not vendored.
The roadmap in `.agents/roadmap.md` takes it to v0.1.0. Stage 0 (vendor,
patch, build CRAN-clean with gfortran and `flang-new`) is a go/no-go for the
whole package.

## Versions and dependents

The current version's parent issue is
[#1](https://github.com/pedrobtz/zuprima/issues/1) for `v0.1.0`. Sibling
packages that depend on this one: `zupmxfit` (RFC 0072) uses
`prima_minimize(method = "bobyqa")` when installed and falls back to
`nlminb()`, so it never waits on this release.

## Commands

Only the shared commands so far. `tools/vendor-prima` and
`tools/run-benchmarks` are planned (design §8.1, §14).

## Architecture

To be written as stages land; see `.agents/design.md` §4. The scaffold set
up C via `usethis::use_c()` (`src/zuprima.c`, `@useDynLib` in
`R/zuprima-package.R`); PRIMA's Fortran and C interface will sit under
`src/prima/`.

## Invariants that are easy to break

These are fixed by the design before any code exists:

- **No R error or interrupt may unwind through Fortran frames.** Every call
  to `fn` or `nonlinear` runs under `R_tryCatchError()`, interrupts are
  polled through `R_ToplevelExec()`, and both become PRIMA's `terminate`
  flag; the condition is re-raised in R after `prima_minimize()` returns.
  A longjmp across Fortran leaks gfortran's allocatables and leaves PRIMA's
  state half-updated (§4, D2).
- **The callback context is one static pointer, saved and restored** around
  each run, because `prima_callback_t` has no user-data argument. A nested
  `prima_minimize()` inside `fn` breaks if it is not restored (§4, D3).
- **The shared object holds no `_gfortran_stop_*`, `_gfortran_st_write`,
  `exit` or stdio symbol.** `error stop` would kill R; any Fortran write
  draws a CRAN NOTE. Both are patched out of the vendored code (§8.2, D5),
  and a test checks the symbols.
- **`R_init_zuprima` is the only exported symbol**, with hidden visibility
  from Stage 0. Internal C names use `zpr_` / `ZPR_`.
- **Every check PRIMA's own `validate()` would make is made first** in R and
  `src/zpr_validate.c`, so status `"invalid_input"` is never reached;
  reaching it is an internal error (§4, §6).
- Messages and documentation are in en-GB.

## Testing

None yet. Planned (design §13): `minqa` and `nloptr` as oracles, fixtures
from Python's `prima`, Moré–Garbow–Hillstrom problems, robustness
regressions, and the symbol check. The CRAN suite must stay under 15 s;
heavy problem sets go behind `skip_heavy()`.

## Continuous integration

Calls the shared `r-cmd-check`, `coverage` and `cran-release` workflows
from `pedrobtz/r-actions@v1`, plus a `pkgdown` workflow on `r-lib/actions`.
Acceptance requires an `R CMD check --as-cran` leg built with `flang-new`
as well as gfortran (design §18). The `flang-new` leg is the `clang23`
container with a stanza in the caller's `container-makevars` that links
flang's runtime (design D12); keep the stanza when r-actions changes its
default lines, and drop it once r-hub or r-actions fix the image.

## Vendored native code

PRIMA (BSD-3-Clause, licence into `inst/COPYRIGHTS`), at `main` commit
`2e786b4` (design D10). What is vendored, the three local patches and the build
order are in design §8. Fill in the pinned tag, commit and applied patches
here once `tools/vendor-prima` has run.
