# Minimise a function without derivatives

`prima_minimize()` minimises `fn`, a function of a numeric vector, from
its values alone, with one of Powell's five solvers as PRIMA implements
them: NEWUOA and UOBYQA for problems without constraints, BOBYQA for
bounds on the variables, LINCOA for linear constraints and COBYLA for
nonlinear ones.

## Usage

``` r
prima_minimize(
  fn,
  x0,
  ...,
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
  callback = NULL
)
```

## Arguments

- fn:

  The objective, a function whose first argument is the vector of
  variables.

- x0:

  The starting point: a numeric vector of finite values, at most 46339
  of them.

- ...:

  Further arguments to `fn` and `nonlinear`. They come before
  `prima_minimize()`'s other arguments, which must be named in full, so
  that an argument for `fn` is never taken for one of them by partial
  matching (`up = 3` stays `fn`'s, not `upper`). An argument named `f`
  or `x`, or exactly as one of `prima_minimize()`'s own, is still taken
  by `prima_minimize()`: wrap `fn` in a function instead, as in
  `function(x) fn(x, lower = 1)`.

- method:

  The solver: `NULL` for PRIMA's own choice from the constraints (see
  "Choosing a solver"), or one of `"newuoa"`, `"uobyqa"`, `"bobyqa"`,
  `"lincoa"` and `"cobyla"`.

- lower, upper:

  Bounds on the variables: `NULL` (none), one number for every variable,
  or one per variable. `-Inf` and `Inf` are no bound. Each `upper` must
  exceed its `lower` by at least `2 * .Machine$double.eps`: a variable
  cannot be fixed this way.

- A_ineq, b_ineq:

  Linear inequality constraints, `A_ineq %*% x <= b_ineq`: a numeric
  matrix with one column per variable and no row of zeros, and one
  finite number per row; both or neither.

- A_eq, b_eq:

  Linear equality constraints, `A_eq %*% x == b_eq`, in the same form.

- nonlinear:

  Nonlinear constraints, `nonlinear(x, ...) <= 0`: a function returning
  `m_nonlinear` numbers, or `NULL`.

- m_nonlinear:

  The number of values `nonlinear` returns: `NULL` to learn it from the
  first evaluation, at `x0`, or a whole number from 0 to
  `.Machine$integer.max`.

- control:

  Options, from
  [`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md)
  or a list of its arguments, checked again however they were made.

- callback:

  `NULL`, or a function called at every iteration with the run's
  progress, which returns `TRUE` to stop the run (see "Callback").

## Value

A `zuprima_result`, a list with

- `x`: the best point found, named as `x0` is; for LINCOA and COBYLA,
  the best of those within `ctol` of the constraints, if there are any.
  NEWUOA, UOBYQA and BOBYQA rebuild it from their own base point, so it
  can differ in its last bits from the point `fn` was called at, which
  `history` keeps;

- `value`: `fn` at that best point, as PRIMA kept it (see Details:
  \\10^{30}\\ if every value was capped), or `NA` if no evaluation
  completed; `fn(x)` can differ from it by rounding, for the reason
  above;

- `status`: why the run ended, a name from the table in "Status";

- `success`: `TRUE` when the status is `"small_trust_region"` and `x`
  violates the constraints by at most `ctol`, or `"ftarget_reached"`;

- `message`: PRIMA's description of the status;

- `evaluations`: the number of calls of `fn`;

- `constraint_violation`: how far `x` is outside the constraints: the
  largest of 0, `lower - x`, `x - upper`, `A_ineq %*% x - b_ineq`,
  `abs(A_eq %*% x - b_eq)` and `nonlinear(x)`; 0 for NEWUOA, UOBYQA and
  BOBYQA, which keep `x` inside any bounds, and `NA` if no evaluation
  completed;

- `nonlinear`: `nonlinear` at `x`, as PRIMA kept it; `numeric(0)`
  without `nonlinear`, and `NULL` if no evaluation completed;

- `method`: the solver used;

- `history`: with `prima_control(history = TRUE)`, a data frame of every
  evaluation (see "History"); otherwise `NULL`.

It prints as a summary; see
[`print.zuprima_result()`](https://pedrobtz.github.io/zuprima/reference/format.zuprima_result.md).

## Details

Each evaluation calls `fn(x, ...)` with `x` a double vector, named as
`x0` is. `fn` returns one number. `NaN`, `NA` and infinite values are
allowed: PRIMA replaces `NaN` and `NA` with \\10^{30}\\ and caps larger
values there, so the run steers away from them (unlike `minqa`, which
passes them on). A run in which every value was capped found no point
better than another: its status is `"nan_inf_f"`, `success` is `FALSE`,
and `value` is the cap, \\10^{30}\\, while `history` keeps what `fn`
returned. Rescale an `fn` whose values are that large. Any other value
stops the run with a `zuprima_invalid_value` error.

An error in `fn` stops the run, and the same error is raised again once
PRIMA has returned, with the result so far in its `result` field. An
interrupt does the same: the run stops with status `"terminated"`, and
the interrupt is signalled with the result in its `result` field.

## Callback

A `callback` is called once the solver has made its first evaluations,
then at the end of every trust-region iteration, with these arguments,
by name:

- `x`: the best point so far, named as `x0` is (rebuilt, as the result's
  is: see "Value");

- `value`: `fn` at that point, as PRIMA keeps it (`NaN` replaced, see
  above);

- `evaluations`: the calls of `fn` so far;

- `iteration`: the trust-region iterations so far, 0 at the first call;

- `constraint_violation`: the constraint violation at `x`, 0 for NEWUOA,
  UOBYQA and BOBYQA;

- `nonlinear`: `nonlinear` at `x`, `numeric(0)` without it.

A callback that returns `TRUE` (exactly one `TRUE`, as
[`isTRUE()`](https://rdrr.io/r/base/Logic.html) says) ends the run
there, with status `"terminated"`, and `fn` is not called again; any
other value, `NULL` included, lets the run go on. The arguments in `...`
are not passed to it, so a callback that does not use every argument
above should take `...`: `function(x, value, ...) value < 1e-4`. An
error or an interrupt in the callback stops the run as one in `fn` does,
and is raised again with the result. The callback may call
`prima_minimize()` itself.

## History

With `prima_control(history = TRUE)`, the result's `history` is a data
frame with one row per evaluation, in order: `x`, a matrix with the
point `fn` was called at in each row (and `x0`'s names as column names),
`f`, what `fn` returned there, as a double (`NA` stays `NA`, `NaN` stays
`NaN`), and `cstrv`, the constraint violation there, as
`constraint_violation` measures it (0 for NEWUOA, UOBYQA and BOBYQA,
`NA` where `nonlinear` returned `NA` or `NaN`). An evaluation stopped by
an error, an interrupt or a value that is not a number has no row, so a
run that ended that way has one row fewer than `evaluations`. The
history takes `(n + 2) * 8` bytes per evaluation, in a buffer that
doubles when it is full; a run whose history cannot grow stops before
its next evaluation with a `zuprima_cannot_allocate` error, the result
in its `result` field. The memory check (see "Memory") does not count
the history.

## Choosing a solver

With `method = NULL`, PRIMA's own rule chooses: COBYLA if there are
nonlinear constraints, else LINCOA if there are linear ones, else BOBYQA
if `lower` or `upper` is given (even if infinite), else NEWUOA. A solver
named in `method` must take the constraints given: only COBYLA takes
`nonlinear`; LINCOA and COBYLA take linear constraints; BOBYQA, LINCOA
and COBYLA take bounds. UOBYQA, which builds full quadratic models from
\\(n + 1)(n + 2) / 2\\ points, is only used when asked for. Its memory
grows with the fourth power of the number of variables: about 0.5 GB for
100 of them (see "Memory").

## Constraints

Linear constraints are `A_ineq %*% x <= b_ineq` and
`A_eq %*% x == b_eq`: each `A` a numeric matrix with one column per
variable and one row per constraint, each `b` one finite number per row.
A row of zeros is refused: it is either always or never satisfied. So is
a row whose entries are all so small that their squares are 0 (below
about `1e-162`), and a row whose squares sum past the largest double
(entries above about `1e154`), which LINCOA would lose without a
warning; divide such a row and its right-hand side by a common factor.
Nonlinear constraints are `nonlinear(x, ...) <= 0`, where `nonlinear`
returns `m_nonlinear` numbers; `NaN`, `NA` and infinite values are
allowed, as for `fn`.

COBYLA evaluates `fn` and `nonlinear` together, at the same points, and
first at `x0`: that evaluation tells it how many values `nonlinear`
returns, when `m_nonlinear` is not given, and it is the first of the
run's evaluations. A run whose `nonlinear` returns another number of
values, at `x0` or later, stops with a `zuprima_invalid_value` error; an
error in `nonlinear` stops it as one in `fn` does.

Only BOBYQA never evaluates `fn` outside the bounds. LINCOA's
trust-region steps keep to its linear constraints and bounds, to
rounding error, but its first points (up to `rhobeg` from `x0` along
each axis, and `rhobeg` is 1 by default, whatever the bounds) and its
geometry steps may not; COBYLA's points may be anywhere. So with LINCOA
and COBYLA `fn` must be defined outside the constraints, or return `NaN`
or `Inf` there.

LINCOA and COBYLA start at `x0` as given, which must be inside the
bounds (to rounding error), but need not satisfy the other constraints.
If it does not, LINCOA loosens the constraints it violates until `x0`
satisfies them, says so with a `zuprima_solver_warning`, and minimises
over the looser set. Its result may then violate the constraints as
given, which `constraint_violation` and `success` report; or it may
satisfy them, as a `success`, and yet be far from their minimum, the
best of the few feasible points LINCOA evaluated. `success` says the
point is feasible, not that it is optimal: start LINCOA from a feasible
`x0`, or use COBYLA.

## Where BOBYQA starts

BOBYQA starts at `x0` unless a coordinate is within `rhobeg` of a bound.
Such a coordinate is moved onto the bound if it is within `rhobeg / 2`
of it, and to `rhobeg` away from it otherwise, with a
`zuprima_x0_adjusted` warning. A coordinate of `x0` outside the bounds
by rounding error alone (at most `.Machine$double.eps` times the bound,
or times 1 if the bound is smaller) is moved onto the bound the same
way.

## Memory

Before PRIMA starts, zuprima estimates the most memory the solver's
arrays may take at once, from PRIMA's declarations of them, then
allocates that much and frees it. A run that cannot have it is refused
with a `zuprima_cannot_allocate` error, and PRIMA evaluates nothing
(COBYLA with `nonlinear` has evaluated `x0`, to learn how many values
`nonlinear` returns). The estimate is an upper bound: on problems taking
a megabyte or more, it was 1.1 to 2.5 times what the solvers took, as
gfortran compiles them. It grows with the square of the number of
interpolation points (`npt` in
[`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md);
UOBYQA's \\(n + 1)(n + 2) / 2\\) and, for LINCOA and COBYLA, with the
number of constraints; COBYLA's filter keeps up to 2000 points.

The check cannot promise that the run will have its memory. Linux and
macOS may grant more memory than they can supply, and supply it only
when it is used; other programs may take what was free. The solvers'
arrays are allocated by code the Fortran compiler generates, which
cannot report that an allocation failed, so R may still end when memory
runs out during a run. Built with flang 23, the solvers also keep some
memory after every run, more the more evaluations it made: a compiler
defect the estimate does not count.

## Status

`status` names PRIMA's return code:

|  |  |
|----|----|
| `status` | Meaning |
| `"small_trust_region"` | The trust region shrank to `rhoend`: the normal end. |
| `"ftarget_reached"` | `fn` reached `ftarget`. |
| `"maxfun_reached"` | `maxfun` evaluations were made. |
| `"maxtr_reached"` | The most trust-region iterations were made. |
| `"trust_region_subproblem_failed"` | A trust-region step failed to reduce the model. |
| `"nan_inf_x"` | `x` became `NaN` or infinite. |
| `"nan_inf_f"` | Every value of `fn` was `NaN`, `NA`, `+Inf` or at least \\10^{30}\\, PRIMA's cap: set by zuprima, see Details. |
| `"nan_inf_model"` | The quadratic model became `NaN` or infinite. |
| `"damaging_rounding"` | Cancellation in a denominator damaged the run. |
| `"terminated"` | A callback returned `TRUE`, or `fn`, `nonlinear` or the callback failed or was interrupted. |

PRIMA has three more codes that a run does not end with.
`"no_space_between_bounds"` and `"zero_linear_constraint"` are refused
before the run, with a `zuprima_invalid_argument` error (a row of zeros
in a linear constraint, bounds of one variable closer than
`2 * .Machine$double.eps`), and `"invalid_input"` is never returned:
zuprima makes PRIMA's checks first, and reaching it would be a
`zuprima_internal_error`. `success` is `TRUE` for `"small_trust_region"`
when `x` is within `ctol` of the constraints, and for
`"ftarget_reached"`.
[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
maps `status` to `minqa`'s `ierr` (see "The error code" there).

## Conditions

Every error inherits `zuprima_error` and every warning
`zuprima_warning`:

- `zuprima_invalid_argument`: an argument PRIMA would refuse or change,
  detected before the run starts;

- `zuprima_invalid_value`: `fn` or `nonlinear` returned something other
  than the numbers it should; the condition's `result` field holds the
  result so far, and `fun` says which function it was;

- `zuprima_cannot_allocate`: the solver's arrays may need more memory
  than could be allocated, so the run was not started (see "Memory");
  fields `solver` and `bytes`, the estimate. Or the history could not
  grow, and the run stopped (see "History"): then `bytes` is what the
  history asked for, and `result` the result so far;

- `zuprima_internal_error`: PRIMA failed in a way zuprima should have
  prevented, or could not allocate memory;

- `zuprima_x0_adjusted` (warning): BOBYQA would not start at `x0`, see
  "Where BOBYQA starts"; fields `x0` (as given) and `start`;

- `zuprima_solver_warning` (warning): a warning from PRIMA itself, after
  the run, with fields `solver` and `message`;

- `zuprima_large_problem` (warning): more than 2000 variables, beyond
  what these methods are designed for.

## See also

[`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md)
for the options;
[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
[`newuoa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md) and
[`uobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md) for
`minqa`'s interface;
[`prima_lme4_bobyqa()`](https://pedrobtz.github.io/zuprima/reference/prima_lme4_bobyqa.md)
for `lme4`.

## Examples

``` r
rosenbrock <- function(x) {
  100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
}
# No constraints: NEWUOA.
fit <- prima_minimize(rosenbrock, c(-1.2, 1))
fit$x
#> [1] 1.000001 1.000001
fit$method
#> [1] "newuoa"

# Bounds: BOBYQA.
prima_minimize(
  rosenbrock, c(-1.2, 1),
  lower = c(-2, -2), upper = c(0.5, 2)
)$x
#> [1] 0.50 0.25

# x1 + x2 <= 1: LINCOA.
prima_minimize(
  rosenbrock, c(-1.2, 1),
  A_ineq = matrix(c(1, 1), 1), b_ineq = 1
)$x
#> [1] 0.6187956 0.3812044

# Inside the unit circle: COBYLA.
fit <- prima_minimize(
  rosenbrock, c(-1.2, 1),
  nonlinear = function(x) sum(x^2) - 1
)
fit$x
#> [1] 0.7864155 0.6176979
fit$nonlinear
#> [1] 2.000107e-10

# Stop as soon as the value is below 1e-4, and keep every evaluation.
fit <- prima_minimize(
  rosenbrock, c(-1.2, 1),
  control = prima_control(history = TRUE),
  callback = function(x, value, ...) value < 1e-4
)
fit
#> <zuprima_result> NEWUOA: terminated
#>   x            0.9951 0.9904
#>   value        2.547e-05
#>   evaluations  125
#>   history      125 rows
#>   message      Callback function requested termination of optimization
tail(fit$history, 3)
#>           x.1       x.2            f cstrv
#> 123 0.9862927 0.9726614 1.891421e-04     0
#> 124 0.9893443 0.9789240 1.150289e-04     0
#> 125 0.9951172 0.9903856 2.546588e-05     0
```
