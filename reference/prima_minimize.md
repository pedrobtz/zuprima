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
  or a list of its arguments.

- callback:

  Not available yet; must be `NULL`.

- ...:

  Further arguments to `fn` and `nonlinear`.

## Value

A `zuprima_result`, a list with

- `x`: the best point found, named as `x0` is; for LINCOA and COBYLA,
  the best of those within `ctol` of the constraints, if there are any;

- `value`: `fn` at `x`, as PRIMA kept it (see Details), or `NA` if no
  evaluation completed;

- `status`: why the run ended, one of `"small_trust_region"` (the normal
  end: the trust region shrank to `rhoend`), `"ftarget_reached"`,
  `"maxfun_reached"`, `"maxtr_reached"`,
  `"trust_region_subproblem_failed"`, `"nan_inf_x"`, `"nan_inf_f"`,
  `"nan_inf_model"`, `"damaging_rounding"` or `"terminated"` (an error
  or interrupt in `fn` or `nonlinear`);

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
about `1e-162`). Nonlinear constraints are `nonlinear(x, ...) <= 0`,
where `nonlinear` returns `m_nonlinear` numbers; `NaN`, `NA` and
infinite values are allowed, as for `fn`.

COBYLA evaluates `fn` and `nonlinear` together, at the same points, and
first at `x0`: that evaluation tells it how many values `nonlinear`
returns, when `m_nonlinear` is not given, and it is the first of the
run's evaluations. A run whose `nonlinear` returns another number of
values, at `x0` or later, stops with a `zuprima_invalid_value` error; an
error in `nonlinear` stops it as one in `fn` does.

LINCOA keeps every point it evaluates inside the linear constraints and
bounds; COBYLA may evaluate points outside them. Both start at `x0` as
given, which must be inside the bounds (to rounding error), but need not
satisfy the other constraints. If it does not, LINCOA loosens the
constraints it violates until `x0` satisfies them, and says so with a
`zuprima_solver_warning`; its result may then violate the constraints as
given, which `constraint_violation` and `success` report.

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
  fields `solver` and `bytes`, the estimate;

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
for the options.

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
```
