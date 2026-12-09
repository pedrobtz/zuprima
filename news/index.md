# Changelog

## zuprima 0.0.0.9000

- Initial CRAN submission.
- Bundles PRIMA, Zaikun Zhang’s Fortran implementation of Powell’s
  derivative-free solvers, with its C interface, at upstream commit
  `2e786b4`, patched so that it never stops R, writes to the console or
  needs an executable stack. It builds with gfortran and with LLVM
  `flang-new`.
- `prima_minimize(fn, x0, method = "bobyqa", lower, upper)` minimises a
  function with bounds on its variables through PRIMA’s BOBYQA, with
  options from
  [`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md).
  The other solvers come later.
- An error in `fn` stops the run and is raised again with the result so
  far in its `result` field; so is an interrupt. No R error, interrupt
  or other exit from `fn` unwinds through PRIMA’s Fortran.
- Every argument PRIMA would refuse or change is refused first, as
  `zuprima_invalid_argument`. An `x0` that BOBYQA would move away from
  or onto a bound is moved first, with a `zuprima_x0_adjusted` warning,
  and PRIMA’s remaining warnings reach R as `zuprima_solver_warning`.
