# Minimise a function without derivatives

`prima_minimize()` minimises `fn`, a function of a numeric vector, from
its values alone, with one of Powell's solvers as PRIMA implements them.
This version offers BOBYQA, for problems with bounds on the variables.

## Usage

``` r
prima_minimize(
  fn,
  x0,
  method = NULL,
  lower = NULL,
  upper = NULL,
  A_ineq = NULL,
  b_ineq = NULL,
  A_eq = NULL,
  b_eq = NULL,
  nonlinear = NULL,
  m_nonlinear = NULL,
  control = prima_control(),
  callback = NULL,
  ...
)
```

## Arguments

- fn:

  The objective, a function whose first argument is the vector of
  variables.

- x0:

  The starting point: a numeric vector of finite values, at most 46339
  of them.

- method:

  The solver: `"bobyqa"`. `"newuoa"`, `"uobyqa"`, `"lincoa"`, `"cobyla"`
  and `NULL`, PRIMA's own choice from the constraints, are not available
  yet.

- lower, upper:

  Bounds on the variables: `NULL` (none), one number for every variable,
  or one per variable. `-Inf` and `Inf` are no bound. Each `upper` must
  exceed its `lower` by at least `2 * .Machine$double.eps`: a variable
  cannot be fixed this way.

- A_ineq, b_ineq, A_eq, b_eq, nonlinear, m_nonlinear:

  Linear and nonlinear constraints, which BOBYQA does not take; they
  must be `NULL`.

- control:

  Options, from
  [`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md)
  or a list of its arguments.

- callback:

  Not available yet; must be `NULL`.

- ...:

  Further arguments to `fn`.

## Value

A `zuprima_result`, a list with

- `x`: the best point found, named as `x0` is;

- `value`: `fn` at `x`, as PRIMA kept it (see Details), or `NA` if no
  evaluation completed;

- `status`: why the run ended, one of `"small_trust_region"` (the normal
  end: the trust region shrank to `rhoend`), `"ftarget_reached"`,
  `"maxfun_reached"`, `"maxtr_reached"`,
  `"trust_region_subproblem_failed"`, `"nan_inf_x"`, `"nan_inf_f"`,
  `"nan_inf_model"`, `"damaging_rounding"` or `"terminated"` (an error
  or interrupt in `fn`);

- `success`: `TRUE` when the status is `"small_trust_region"` or
  `"ftarget_reached"`;

- `message`: PRIMA's description of the status;

- `evaluations`: the number of calls of `fn`;

- `method`: the solver used.

## Details

Each evaluation calls `fn(x, ...)` with `x` a double vector, named as
`x0` is. `fn` returns one number. `NaN`, `NA` and infinite values are
allowed: PRIMA replaces `NaN` with \\10^{30}\\ and caps larger values
there, so the run steers away from them. Any other value stops the run
with a `zuprima_invalid_value` error.

An error in `fn` stops the run, and the same error is raised again once
PRIMA has returned, with the result so far in its `result` field. An
interrupt does the same: the run stops with status `"terminated"`, and
the interrupt is signalled with the result in its `result` field.

BOBYQA starts at `x0` unless a coordinate is within `rhobeg` of a bound.
Such a coordinate is moved onto the bound if it is within `rhobeg / 2`
of it, and to `rhobeg` away from it otherwise, with a
`zuprima_x0_adjusted` warning. A coordinate of `x0` outside the bounds
by rounding error alone (at most `.Machine$double.eps` times the bound,
or times 1 if the bound is smaller) is moved onto the bound the same
way.

## Conditions

Every error inherits `zuprima_error` and every warning
`zuprima_warning`:

- `zuprima_invalid_argument`: an argument PRIMA would refuse or change,
  detected before the run starts;

- `zuprima_invalid_value`: `fn` returned something other than one
  number; the condition's `result` field holds the result so far;

- `zuprima_internal_error`: PRIMA failed in a way zuprima should have
  prevented, or could not allocate memory;

- `zuprima_x0_adjusted` (warning): BOBYQA would not start at `x0`, see
  Details; fields `x0` (as given) and `start`;

- `zuprima_solver_warning` (warning): a warning from PRIMA itself, after
  the run, with fields `solver` and `message`;

- `zuprima_large_problem` (warning): more than 2000 variables, beyond
  what these methods are designed for.

## See also

[`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md)
for the options.

## Examples

``` r
rosenbrock <- function(x) {
  100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
}
fit <- prima_minimize(
  rosenbrock, c(-1.2, 1),
  method = "bobyqa", lower = c(-2, -2), upper = c(2, 2)
)
#> Warning: BOBYQA starts at x0 with coordinate 1 moved onto or 1 (rhobeg) away from a bound.
fit$x
#> [1] 1 1
fit$status
#> [1] "small_trust_region"
```
