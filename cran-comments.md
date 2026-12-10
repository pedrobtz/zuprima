## Submission

This is a first submission of zuprima.

zuprima minimises a function of several variables from its values alone,
through a vendored copy of PRIMA (BSD-3-Clause; Zaikun Zhang, listed as
`ctb` and `cph`, licence in `inst/COPYRIGHTS`). PRIMA's Fortran and its C
interface are under `src/prima/`, patched so that no object file
references `error stop`, Fortran I/O, `exit` or stdio symbols or asks for
an executable stack. `R_init_zuprima` is the only exported symbol. The
package has no runtime dependencies; `minqa`, `nloptr` and `lme4` are in
`Suggests`, as test oracles and for the `lme4` optimizer.

## Test environments

`R CMD check --as-cran` on every leg of the full R-CMD-check profile, green
on the release candidate (GitHub Actions; the shared workflows of
pedrobtz/r-actions):

* macOS (Apple silicon), R 4.6.2 release, Apple clang 21, gfortran 14.2
* Windows (ucrt), R 4.6.2 release, gcc 14.3.0 with gfortran
* Windows (ucrt), R-devel (4.7.0, r91045), gcc 14.3.0 with gfortran
* Ubuntu 26.04, R 4.6.2 release, gcc 15.2.0 with gfortran 15.2.0
* Ubuntu 26.04, R 4.5.3 (oldrel), gcc 15.2.0 with gfortran 15.2.0
* r-hub container `ubuntu-gcc16`, R-devel, gcc 16
* r-hub container `ubuntu-clang`, R-devel, clang 23.1.8
* r-hub container `clang23`, R-devel, clang 23.1.8 with `flang-new` 23 as
  the Fortran compiler
* r-hub container `nosuggests`, R-devel, gcc 16.2.1: no Suggests installed
* r-hub container `nold`, R-devel, gcc 15.2.0: R built without long doubles

Also on Ubuntu: the C test programs of `ctest/` (PRIMA's solvers without
R) with gfortran and with `flang-new` 23, and the checks of the native
workflows, all green:

* AddressSanitizer (gcc and clang) and UndefinedBehaviorSanitizer (gcc and
  clang), with the whole test suite
* valgrind
* rchk
* link-time optimisation (`-flto`)
* `-fanalyzer` (gcc 16)
* the cran-special checks (`vnu`, `rlibro`, `rcnst`)
* `gctorture` (step 100, daily)

## R CMD check results

0 errors | 0 warnings | 1 note on a first submission, and a second one only
where the Fortran compiler is `flang`.

* checking CRAN incoming feasibility ... NOTE: "New submission". This is
  the first release of the package.

* checking compilation flags used ... NOTE, with `flang-new` as the
  Fortran compiler only (the `clang23` flavour; not with gfortran):
  "Non-portable flags in variable 'PKG_FFLAGS': -mmlir". `configure`
  gives `flang` `-mmlir -fdynamic-heap-array`, and only when the compiler
  accepts it silently (gfortran refuses `-mmlir`, so no other build gets
  it). The flag keeps PRIMA's automatic arrays, which flang puts on the C
  stack, on the heap, as upstream PRIMA's own build does. Without it
  BOBYQA overflows an 8 MB stack from about 255 variables, and the
  package would crash R on a call that is valid. No other flag is
  non-portable, and `-mmlir` is the only one flang needs.

The tests run in under 15 seconds on the slowest leg; the larger problem
sets are skipped unless `ZUPRIMA_HEAVY_TESTS=true`.
