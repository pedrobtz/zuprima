# Changelog

## zuprima 0.0.0.9000

- Initial CRAN submission.
- Bundles PRIMA, Zaikun Zhang’s Fortran implementation of Powell’s
  derivative-free solvers, with its C interface, at upstream commit
  `2e786b4`, patched so that it never stops R, writes to the console or
  needs an executable stack. It builds with gfortran and with LLVM
  `flang-new`.
- `prima_minimize(fn, x0)` minimises a function through one of PRIMA’s
  five solvers, with options from
  [`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md):
  NEWUOA and UOBYQA without constraints, BOBYQA with bounds (`lower`,
  `upper`), LINCOA with linear constraints (`A_ineq`, `b_ineq`, `A_eq`,
  `b_eq`) and COBYLA with nonlinear ones (`nonlinear`, `m_nonlinear`).
  With `method = NULL`, the default, it chooses as PRIMA does. The
  result reports `constraint_violation` and the `nonlinear` constraint
  values at `x`.
- `value` is `fn` at the best point PRIMA evaluated. NEWUOA, UOBYQA and
  BOBYQA rebuild `x` from their own base point, so `fn(x)` can differ
  from `value` in the last bits on some builds; `history` keeps the
  point evaluated
  ([`?prima_minimize`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)).
- [`zuprima_info()`](https://pedrobtz.github.io/zuprima/reference/zuprima_info.md)
  reports the zuprima version, the PRIMA commit, release and local
  patches inside it, and the Fortran compiler, fused multiply-add and
  heap-flag facts of the build.
- An error in `fn` or `nonlinear` stops the run and is raised again with
  the result so far in its `result` field; so is an interrupt. No R
  error, interrupt or other exit from them unwinds through PRIMA’s
  Fortran.
- `prima_minimize(callback = )` takes a function that is called at every
  iteration with the best point so far, its value, the evaluations and
  iterations so far, and the constraint violation and nonlinear
  constraint values there; returning `TRUE` stops the run cleanly, with
  status `"terminated"`. An error, an interrupt or any other exit from
  it stops the run as one in `fn` does. Runs may be nested inside `fn`
  or the callback.
- `prima_control(history = TRUE)` keeps every evaluation: the result’s
  `history` is a data frame of the points (`x`, a matrix), what `fn`
  returned (`f`) and the constraint violation there (`cstrv`), also in
  the result attached to an error.
- [`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
  [`newuoa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
  and
  [`uobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
  take `minqa`’s arguments, control names and defaults and return its
  result (`par`, `fval`, `feval`, `ierr`, `msg`), so code written for
  `minqa` runs PRIMA’s solvers unchanged;
  [`?bobyqa`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
  maps each status to an `ierr`. A `control` name `minqa` does not know
  is ignored with a `zuprima_unused_control` warning, and a `rhobeg` too
  wide for the bounds is cut as `minqa` cuts it, with a
  `zuprima_control_adjusted` warning.
- [`prima_lme4_bobyqa()`](https://pedrobtz.github.io/zuprima/reference/prima_lme4_bobyqa.md)
  is an optimizer for `lme4`:
  `lmerControl(optimizer = "prima_lme4_bobyqa")`, with zuprima attached,
  fits with PRIMA’s BOBYQA, and `refit()` and
  [`summary()`](https://rdrr.io/r/base/summary.html) work on the fit.
- The result always has a `history` field (`NULL` unless asked for), and
  prints as a short summary
  ([`format()`](https://rdrr.io/r/base/format.html) and
  [`print()`](https://rdrr.io/r/base/print.html) methods).
- Every argument PRIMA would refuse or change is refused first, as
  `zuprima_invalid_argument`. An `x0` that BOBYQA would move away from
  or onto a bound is moved first, with a `zuprima_x0_adjusted` warning,
  and PRIMA’s remaining warnings reach R as `zuprima_solver_warning`.
- Before PRIMA starts,
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
  checks that the memory the solver may need can be allocated, and
  refuses a run that cannot have it with a `zuprima_cannot_allocate`
  error (fields `solver` and `bytes`), where PRIMA would have ended R
  ([\#19](https://github.com/pedrobtz/zuprima/issues/19)). For COBYLA it
  comes before zuprima allocates anything of the size `nonlinear`’s
  values decide ([\#34](https://github.com/pedrobtz/zuprima/issues/34)).
  The check cannot promise the memory: see “Memory” in
  [`?prima_minimize`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md).
- Built with LLVM `flang-new`, PRIMA’s automatic arrays are on the heap:
  `configure` gives flang `-mmlir -fdynamic-heap-array`, without which
  BOBYQA overflowed the C stack from about 255 variables
  ([\#18](https://github.com/pedrobtz/zuprima/issues/18)).
- Every export is documented, with examples.
  [`?prima_minimize`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
  has a table of the `status` names,
  [`?zuprima`](https://pedrobtz.github.io/zuprima/reference/zuprima-package.md)
  says which objectives the solvers are for (evaluations decide where
  each costs more than about 250 microseconds) and how the `minqa` front
  ends’ defaults differ from
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)’s.
  The README and the Get started vignette are written, the vignette
  runs, and the pkgdown site has a reference index.
