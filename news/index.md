# Changelog

## zuprima 0.1.0

First release.

- `prima_minimize(fn, x0)` minimises a function of several variables
  from its values alone, through PRIMA, Zaikun Zhang’s modern-Fortran
  rewrite of Powell’s five solvers (UOBYQA, NEWUOA, BOBYQA, LINCOA,
  COBYLA), vendored at upstream commit `2e786b4` and patched so that it
  never stops R, writes to the console or needs an executable stack.
  With `method = NULL`, the default, it chooses the solver as PRIMA
  does: NEWUOA or UOBYQA without constraints, BOBYQA with bounds
  (`lower`, `upper`), LINCOA with linear constraints (`A_ineq`,
  `b_ineq`, `A_eq`, `b_eq`) and COBYLA with nonlinear ones (`nonlinear`,
  `m_nonlinear`). Options come from
  [`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md).
- Arguments for `fn` and `nonlinear` follow `x0`, before
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)’s
  own, which must be named in full, as in
  [`optim()`](https://rdrr.io/r/stats/optim.html): an argument for `fn`
  such as `up = 3` is no longer taken for `upper` by partial matching,
  which silently ran BOBYQA to the wrong point
  ([\#54](https://github.com/pedrobtz/zuprima/issues/54)). The `minqa`
  front ends keep `minqa`’s signatures, and its partial matching.
- The result reports the best point, its value, the `status` of the run,
  the `constraint_violation` and the `nonlinear` constraint values
  there, and prints as a short summary. `value` is `fn` at the best
  point PRIMA evaluated; NEWUOA, UOBYQA and BOBYQA rebuild `x` from
  their own base point, so `fn(x)` can differ from `value` in the last
  bits on some builds, and `history` keeps the point evaluated
  ([`?prima_minimize`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)).
- An error or interrupt in `fn`, `nonlinear` or `callback` stops the run
  cleanly and is raised again with the result so far in its `result`
  field. No R error, interrupt or other exit unwinds through PRIMA’s
  Fortran. Runs may be nested inside `fn` or the callback.
- `prima_minimize(callback = )` is called at every iteration with the
  best point so far, its value, the evaluations and iterations so far,
  and the constraint violation and nonlinear constraint values there;
  returning `TRUE` stops the run, with status `"terminated"`.
- `prima_control(history = TRUE)` keeps every evaluation: the result’s
  `history` is a data frame of the points (`x`, a matrix), what `fn`
  returned (`f`) and the constraint violation there (`cstrv`).
- Every argument PRIMA would refuse or change is refused first, as
  `zuprima_invalid_argument`. An `x0` that BOBYQA would move away from
  or onto a bound is moved first, with a `zuprima_x0_adjusted` warning,
  and PRIMA’s own warnings reach R as `zuprima_solver_warning`.
- `fn` may return `NaN`, `NA` or `Inf`: PRIMA takes them, and any value
  at or above `1e30`, as `1e30`, its cap. A run that saw nothing else
  found no point better than another, and reports status `"nan_inf_f"`
  and `success = FALSE` (`ierr` 7 in the `minqa` front ends, `conv` 7
  for `lme4`) rather than convergence at `x0`
  ([\#42](https://github.com/pedrobtz/zuprima/issues/42)).
- `prima_control(rhoend = NULL)`, the default, is PRIMA’s own:
  `1e-6 * rhobeg` of the `rhobeg` used, at most `1e-6`. BOBYQA with
  bounds narrower than 4 therefore runs to a finer end than a fixed
  `1e-6`, and bounds narrower than `4e-6` no longer refuse a call that
  sets no option
  ([\#47](https://github.com/pedrobtz/zuprima/issues/47)).
- `control` is checked however it was made, a
  [`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md)
  object changed since included, and a linear-constraint row whose
  squares overflow (entries above about `1e154`), which LINCOA would
  silently lose, is refused
  ([\#43](https://github.com/pedrobtz/zuprima/issues/43),
  [\#44](https://github.com/pedrobtz/zuprima/issues/44)). A refusal or
  warning names the call as written, or the function’s name when it was
  called through [`do.call()`](https://rdrr.io/r/base/do.call.html), as
  `lme4` calls its optimiser
  ([\#28](https://github.com/pedrobtz/zuprima/issues/28)).
- Before PRIMA starts,
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
  checks that the memory the solver may need can be allocated, and
  refuses a run that cannot have it with a `zuprima_cannot_allocate`
  error (fields `solver` and `bytes`), where PRIMA would have ended R
  ([\#19](https://github.com/pedrobtz/zuprima/issues/19),
  [\#34](https://github.com/pedrobtz/zuprima/issues/34)). The check
  cannot promise the memory: see “Memory” in
  [`?prima_minimize`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md).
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
  `zuprima_control_adjusted` warning. The default `maxfun`, `minqa`’s
  10000, is raised to the least the solver takes where that is more, so
  [`uobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
  runs from 140 variables instead of refusing a `maxfun` nobody gave
  ([\#55](https://github.com/pedrobtz/zuprima/issues/55)).
- [`prima_lme4_bobyqa()`](https://pedrobtz.github.io/zuprima/reference/prima_lme4_bobyqa.md)
  is an optimiser for `lme4`:
  `lmerControl(optimizer = "prima_lme4_bobyqa")`, with zuprima attached,
  fits with PRIMA’s BOBYQA, and `refit()` and
  [`summary()`](https://rdrr.io/r/base/summary.html) work on the fit.
- [`zuprima_info()`](https://pedrobtz.github.io/zuprima/reference/zuprima_info.md)
  reports the zuprima version, the PRIMA commit, release and local
  patches inside it, and the Fortran compiler and fused multiply-add
  facts of the build.
- The package builds with gfortran and with LLVM `flang-new`, with no
  compiler-specific flag. flang puts automatic arrays on the C stack,
  where BOBYQA overflowed from about 255 variables
  ([\#18](https://github.com/pedrobtz/zuprima/issues/18)), so a local
  patch makes PRIMA’s work arrays allocatable, on the heap with every
  compiler ([\#74](https://github.com/pedrobtz/zuprima/issues/74)).
- Every export is documented, with examples.
  [`?prima_minimize`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
  has a table of the `status` names, says which solvers may evaluate
  `fn` outside the constraints (LINCOA’s first points may; only BOBYQA’s
  never do) and that LINCOA’s success after loosening an infeasible
  start’s constraints can be a poor feasible point
  ([\#45](https://github.com/pedrobtz/zuprima/issues/45),
  [\#46](https://github.com/pedrobtz/zuprima/issues/46)),
  [`?zuprima`](https://pedrobtz.github.io/zuprima/reference/zuprima-package.md)
  says which objectives the solvers are for (evaluations decide where
  each costs more than about 250 microseconds) and how the `minqa` front
  ends’ defaults differ from
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)’s.
  The Get started vignette runs, and the pkgdown site has a reference
  index.
