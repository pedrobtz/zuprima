#' Minimise a function without derivatives
#'
#' `prima_minimize()` minimises `fn`, a function of a numeric vector, from
#' its values alone, with one of Powell's five solvers as PRIMA implements
#' them: NEWUOA and UOBYQA for problems without constraints, BOBYQA for
#' bounds on the variables, LINCOA for linear constraints and COBYLA for
#' nonlinear ones.
#'
#' Each evaluation calls `fn(x, ...)` with `x` a double vector, named as
#' `x0` is. `fn` returns one number. `NaN`, `NA` and infinite values are
#' allowed: PRIMA replaces `NaN` and `NA` with \eqn{10^{30}} and caps
#' larger values there, so the run steers away from them (unlike `minqa`,
#' which passes them on). A run in which every value was capped found no
#' point better than another: its status is `"nan_inf_f"`, `success` is
#' `FALSE`, and `value` is the cap, \eqn{10^{30}}, while `history` keeps
#' what `fn` returned. Rescale an `fn` whose values are that large. Any
#' other value stops the run with a `zuprima_invalid_value` error.
#'
#' An error in `fn` stops the run, and the same error is raised again once
#' PRIMA has returned, with the result so far in its `result` field. An
#' interrupt does the same: the run stops with status `"terminated"`, and
#' the interrupt is signalled with the result in its `result` field.
#'
#' @section Callback:
#' A `callback` is called once the solver has made its first evaluations,
#' then at the end of every trust-region iteration, with these arguments,
#' by name:
#' * `x`: the best point so far, named as `x0` is (rebuilt, as the result's
#'   is: see "Value");
#' * `value`: `fn` at that point, as PRIMA keeps it (`NaN` replaced, see
#'   above);
#' * `evaluations`: the calls of `fn` so far;
#' * `iteration`: the trust-region iterations so far, 0 at the first call;
#' * `constraint_violation`: the constraint violation at `x`, 0 for NEWUOA,
#'   UOBYQA and BOBYQA;
#' * `nonlinear`: `nonlinear` at `x`, `numeric(0)` without it.
#'
#' A callback that returns `TRUE` (exactly one `TRUE`, as [isTRUE()] says)
#' ends the run there, with status `"terminated"`, and `fn` is not called
#' again; any other value, `NULL` included, lets the run go on. The
#' arguments in `...` are not passed to it, so a callback that does not
#' use every argument above should take `...`:
#' `function(x, value, ...) value < 1e-4`. An error or an interrupt in the
#' callback stops the run as one in `fn` does, and is raised again with
#' the result. The callback may call `prima_minimize()` itself.
#'
#' @section History:
#' With `prima_control(history = TRUE)`, the result's `history` is a data
#' frame with one row per evaluation, in order: `x`, a matrix with the
#' point `fn` was called at in each row (and `x0`'s names as column names),
#' `f`, what `fn` returned there, as a double (`NA` stays `NA`, `NaN` stays
#' `NaN`), and `cstrv`, the constraint violation there, as
#' `constraint_violation` measures it (0 for NEWUOA, UOBYQA and BOBYQA,
#' `NA` where `nonlinear` returned `NA` or `NaN`). An evaluation stopped by
#' an error, an interrupt or a value that is not a number has no row, so a
#' run that ended that way has one row fewer than `evaluations`. The
#' history takes `(n + 2) * 8` bytes per evaluation, in a buffer that
#' doubles when it is full; a run whose history cannot grow stops before
#' its next evaluation with a `zuprima_cannot_allocate` error, the result
#' in its `result` field. The memory check (see "Memory") does not count
#' the history.
#'
#' @section Choosing a solver:
#' With `method = NULL`, PRIMA's own rule chooses: COBYLA if there are
#' nonlinear constraints, else LINCOA if there are linear ones, else BOBYQA
#' if `lower` or `upper` is given (even if infinite), else NEWUOA. A solver
#' named in `method` must take the constraints given: only COBYLA takes
#' `nonlinear`; LINCOA and COBYLA take linear constraints; BOBYQA, LINCOA
#' and COBYLA take bounds. UOBYQA, which builds full quadratic models from
#' \eqn{(n + 1)(n + 2) / 2} points, is only used when asked for. Its memory
#' grows with the fourth power of the number of variables: about 0.5 GB for
#' 100 of them (see "Memory").
#'
#' @section Constraints:
#' Linear constraints are `A_ineq %*% x <= b_ineq` and `A_eq %*% x == b_eq`:
#' each `A` a numeric matrix with one column per variable and one row per
#' constraint, each `b` one finite number per row. A row of zeros is
#' refused: it is either always or never satisfied. So is a row whose
#' entries are all so small that their squares are 0 (below about
#' `1e-162`), and a row whose squares sum past the largest double (entries
#' above about `1e154`), which LINCOA would lose without a warning; divide
#' such a row and its right-hand side by a common factor. Nonlinear
#' constraints are `nonlinear(x, ...) <= 0`, where
#' `nonlinear` returns `m_nonlinear` numbers; `NaN`, `NA` and infinite
#' values are allowed, as for `fn`.
#'
#' COBYLA evaluates `fn` and `nonlinear` together, at the same points, and
#' first at `x0`: that evaluation tells it how many values `nonlinear`
#' returns, when `m_nonlinear` is not given, and it is the first of the
#' run's evaluations. A run whose `nonlinear` returns another number of
#' values, at `x0` or later, stops with a `zuprima_invalid_value` error;
#' an error in `nonlinear` stops it as one in `fn` does.
#'
#' Only BOBYQA never evaluates `fn` outside the bounds. LINCOA's
#' trust-region steps keep to its linear constraints and bounds, to
#' rounding error, but its first points (up to `rhobeg` from `x0` along
#' each axis, and `rhobeg` is 1 by default, whatever the bounds) and its
#' geometry steps may not; COBYLA's points may be anywhere. So with LINCOA
#' and COBYLA `fn` must be defined outside the constraints, or return
#' `NaN` or `Inf` there.
#'
#' LINCOA and COBYLA start at `x0` as given, which must be inside the
#' bounds (to rounding error), but need not satisfy the other
#' constraints. If it does not, LINCOA loosens the constraints it violates
#' until `x0` satisfies them, says so with a `zuprima_solver_warning`, and
#' minimises over the looser set. Its result may then violate the
#' constraints as given, which `constraint_violation` and `success`
#' report; or it may satisfy them, as a `success`, and yet be far from
#' their minimum, the best of the few feasible points LINCOA evaluated.
#' `success` says the point is feasible, not that it is optimal: start
#' LINCOA from a feasible `x0`, or use COBYLA.
#'
#' @section Where BOBYQA starts:
#' BOBYQA starts at `x0` unless a coordinate is within `rhobeg` of a bound.
#' Such a coordinate is moved onto the bound if it is within `rhobeg / 2`
#' of it, and to `rhobeg` away from it otherwise, with a
#' `zuprima_x0_adjusted` warning. A coordinate of `x0` outside the bounds
#' by rounding error alone (at most `.Machine$double.eps` times the bound,
#' or times 1 if the bound is smaller) is moved onto the bound the same way.
#'
#' @section Memory:
#' Before PRIMA starts, zuprima estimates the most memory the solver's
#' arrays may take at once, from PRIMA's declarations of them, then
#' allocates that much and frees it. A run that cannot have it is refused
#' with a `zuprima_cannot_allocate` error, and PRIMA evaluates nothing
#' (COBYLA with `nonlinear` has evaluated `x0`, to learn how many values
#' `nonlinear` returns). The estimate is an upper bound: on problems taking
#' a megabyte or more, it was 1.1 to 2.5 times what the solvers took, as
#' gfortran compiles them. It grows with the square of the number of
#' interpolation points (`npt` in [prima_control()]; UOBYQA's
#' \eqn{(n + 1)(n + 2) / 2}) and, for LINCOA and COBYLA, with the number of
#' constraints; COBYLA's filter keeps up to 2000 points.
#'
#' The check cannot promise that the run will have its memory. Linux and
#' macOS may grant more memory than they can supply, and supply it only
#' when it is used; other programs may take what was free. The solvers'
#' arrays are allocated by code the Fortran compiler generates, which
#' cannot report that an allocation failed, so R may still end when memory
#' runs out during a run. Built with flang 23, the solvers also keep some
#' memory after every run, more the more evaluations it made: a compiler
#' defect the estimate does not count.
#'
#' @param fn The objective, a function whose first argument is the vector
#'   of variables.
#' @param x0 The starting point: a numeric vector of finite values, at
#'   most 46339 of them.
#' @param method The solver: `NULL` for PRIMA's own choice from the
#'   constraints (see "Choosing a solver"), or one of `"newuoa"`,
#'   `"uobyqa"`, `"bobyqa"`, `"lincoa"` and `"cobyla"`.
#' @param lower,upper Bounds on the variables: `NULL` (none), one number
#'   for every variable, or one per variable. `-Inf` and `Inf` are no bound.
#'   Each `upper` must exceed its `lower` by at least
#'   `2 * .Machine$double.eps`: a variable cannot be fixed this way.
#' @param A_ineq,b_ineq Linear inequality constraints,
#'   `A_ineq %*% x <= b_ineq`: a numeric matrix with one column per
#'   variable and no row of zeros, and one finite number per row; both or
#'   neither.
#' @param A_eq,b_eq Linear equality constraints, `A_eq %*% x == b_eq`, in
#'   the same form.
#' @param nonlinear Nonlinear constraints, `nonlinear(x, ...) <= 0`: a
#'   function returning `m_nonlinear` numbers, or `NULL`.
#' @param m_nonlinear The number of values `nonlinear` returns: `NULL` to
#'   learn it from the first evaluation, at `x0`, or a whole number from 0
#'   to `.Machine$integer.max`.
#' @param control Options, from [prima_control()] or a list of its
#'   arguments, checked again however they were made.
#' @param callback `NULL`, or a function called at every iteration with
#'   the run's progress, which returns `TRUE` to stop the run (see
#'   "Callback").
#' @param ... Further arguments to `fn` and `nonlinear`. They come before
#'   `prima_minimize()`'s other arguments, which must be named in full, so
#'   that an argument for `fn` is never taken for one of them by partial
#'   matching (`up = 3` stays `fn`'s, not `upper`). An argument named
#'   `f` or `x`, or exactly as one of `prima_minimize()`'s own, is still
#'   taken by `prima_minimize()`: wrap `fn` in a function instead, as in
#'   `function(x) fn(x, lower = 1)`.
#'
#' @returns A `zuprima_result`, a list with
#'   * `x`: the best point found, named as `x0` is; for LINCOA and COBYLA,
#'     the best of those within `ctol` of the constraints, if there are any.
#'     NEWUOA, UOBYQA and BOBYQA rebuild it from their own base point, so it
#'     can differ in its last bits from the point `fn` was called at, which
#'     `history` keeps;
#'   * `value`: `fn` at that best point, as PRIMA kept it (see Details:
#'     \eqn{10^{30}} if every value was capped), or `NA` if no evaluation
#'     completed; `fn(x)` can differ from it by rounding, for the reason
#'     above;
#'   * `status`: why the run ended, a name from the table in "Status";
#'   * `success`: `TRUE` when the status is `"small_trust_region"` and `x`
#'     violates the constraints by at most `ctol`, or `"ftarget_reached"`;
#'   * `message`: PRIMA's description of the status;
#'   * `evaluations`: the number of calls of `fn`;
#'   * `constraint_violation`: how far `x` is outside the constraints: the
#'     largest of 0, `lower - x`, `x - upper`, `A_ineq %*% x - b_ineq`,
#'     `abs(A_eq %*% x - b_eq)` and `nonlinear(x)`; 0 for NEWUOA, UOBYQA
#'     and BOBYQA, which keep `x` inside any bounds, and `NA` if no
#'     evaluation completed;
#'   * `nonlinear`: `nonlinear` at `x`, as PRIMA kept it; `numeric(0)`
#'     without `nonlinear`, and `NULL` if no evaluation completed;
#'   * `method`: the solver used;
#'   * `history`: with `prima_control(history = TRUE)`, a data frame of
#'     every evaluation (see "History"); otherwise `NULL`.
#'
#'   It prints as a summary; see [print.zuprima_result()].
#'
#' @section Status:
#' `status` names PRIMA's return code:
#'
#' | `status` | Meaning |
#' | --- | --- |
#' | `"small_trust_region"` | The trust region shrank to `rhoend`: the normal end. |
#' | `"ftarget_reached"` | `fn` reached `ftarget`. |
#' | `"maxfun_reached"` | `maxfun` evaluations were made. |
#' | `"maxtr_reached"` | The most trust-region iterations were made. |
#' | `"trust_region_subproblem_failed"` | A trust-region step failed to reduce the model. |
#' | `"nan_inf_x"` | `x` became `NaN` or infinite. |
#' | `"nan_inf_f"` | Every value of `fn` was `NaN`, `NA`, `+Inf` or at least \eqn{10^{30}}, PRIMA's cap: set by zuprima, see Details. |
#' | `"nan_inf_model"` | The quadratic model became `NaN` or infinite. |
#' | `"damaging_rounding"` | Cancellation in a denominator damaged the run. |
#' | `"terminated"` | A callback returned `TRUE`, or `fn`, `nonlinear` or the callback failed or was interrupted. |
#'
#' PRIMA has three more codes that a run does not end with.
#' `"no_space_between_bounds"` and `"zero_linear_constraint"` are refused
#' before the run, with a `zuprima_invalid_argument` error (a row of zeros
#' in a linear constraint, bounds of one variable closer than
#' `2 * .Machine$double.eps`), and `"invalid_input"` is never returned: zuprima
#' makes PRIMA's checks first, and reaching it would be a
#' `zuprima_internal_error`. `success` is `TRUE` for `"small_trust_region"`
#' when `x` is within `ctol` of the constraints, and for
#' `"ftarget_reached"`. [bobyqa()] maps `status` to `minqa`'s `ierr` (see
#' "The error code" there).
#'
#' @section Conditions:
#' Every error inherits `zuprima_error` and every warning
#' `zuprima_warning`:
#' * `zuprima_invalid_argument`: an argument PRIMA would refuse or change,
#'   detected before the run starts;
#' * `zuprima_invalid_value`: `fn` or `nonlinear` returned something other
#'   than the numbers it should; the condition's `result` field holds the
#'   result so far, and `fun` says which function it was;
#' * `zuprima_cannot_allocate`: the solver's arrays may need more memory
#'   than could be allocated, so the run was not started (see "Memory");
#'   fields `solver` and `bytes`, the estimate. Or the history could not
#'   grow, and the run stopped (see "History"): then `bytes` is what the
#'   history asked for, and `result` the result so far;
#' * `zuprima_internal_error`: PRIMA failed in a way zuprima should have
#'   prevented, or could not allocate memory;
#' * `zuprima_x0_adjusted` (warning): BOBYQA would not start at `x0`, see
#'   "Where BOBYQA starts"; fields `x0` (as given) and `start`;
#' * `zuprima_solver_warning` (warning): a warning from PRIMA itself, after
#'   the run, with fields `solver` and `message`;
#' * `zuprima_large_problem` (warning): more than 2000 variables, beyond
#'   what these methods are designed for.
#'
#' @seealso [prima_control()] for the options; [bobyqa()], [newuoa()] and
#'   [uobyqa()] for `minqa`'s interface; [prima_lme4_bobyqa()] for `lme4`.
#' @export
#' @examples
#' rosenbrock <- function(x) {
#'   100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
#' }
#' # No constraints: NEWUOA.
#' fit <- prima_minimize(rosenbrock, c(-1.2, 1))
#' fit$x
#' fit$method
#'
#' # Bounds: BOBYQA.
#' prima_minimize(
#'   rosenbrock, c(-1.2, 1),
#'   lower = c(-2, -2), upper = c(0.5, 2)
#' )$x
#'
#' # x1 + x2 <= 1: LINCOA.
#' prima_minimize(
#'   rosenbrock, c(-1.2, 1),
#'   A_ineq = matrix(c(1, 1), 1), b_ineq = 1
#' )$x
#'
#' # Inside the unit circle: COBYLA.
#' fit <- prima_minimize(
#'   rosenbrock, c(-1.2, 1),
#'   nonlinear = function(x) sum(x^2) - 1
#' )
#' fit$x
#' fit$nonlinear
#'
#' # Stop as soon as the value is below 1e-4, and keep every evaluation.
#' fit <- prima_minimize(
#'   rosenbrock, c(-1.2, 1),
#'   control = prima_control(history = TRUE),
#'   callback = function(x, value, ...) value < 1e-4
#' )
#' fit
#' tail(fit$history, 3)
prima_minimize <- function(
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
) {
  call <- zpr_user_call(sys.call(), "prima_minimize", sys.function())
  if (!is.function(fn)) {
    zpr_invalid("`fn` must be a function.", call)
  }
  if (!is.null(nonlinear) && !is.function(nonlinear)) {
    zpr_invalid("`nonlinear` must be NULL or a function.", call)
  }
  zpr_solve(
    objective = function(x) fn(x, ...),
    constraints = if (!is.null(nonlinear)) function(x) nonlinear(x, ...),
    x0 = x0,
    method = method,
    lower = lower,
    upper = upper,
    A_ineq = A_ineq,
    b_ineq = b_ineq,
    A_eq = A_eq,
    b_eq = b_eq,
    m_nonlinear = m_nonlinear,
    control = control,
    callback = callback,
    call = call
  )
}

# One run, for prima_minimize() and the minqa front ends (R/minqa.R):
# objective and constraints are functions of x alone, `...` already bound.
# control is a zuprima_control or a list of prima_control()'s arguments,
# checked either way (#44); or, for the front ends, settings is a function
# of x0 and the bounds, called once both are valid, that returns a
# zuprima_control, and control is not used. x0_name names x0 in messages;
# announce_start = FALSE leaves BOBYQA's move of x0 unsignalled.
zpr_solve <- function(
  objective,
  constraints,
  x0,
  method,
  lower = NULL,
  upper = NULL,
  A_ineq = NULL,
  b_ineq = NULL,
  A_eq = NULL,
  b_eq = NULL,
  m_nonlinear = NULL,
  control = prima_control(),
  callback = NULL,
  call = NULL,
  x0_name = "x0",
  announce_start = TRUE,
  settings = NULL
) {
  if (!is.null(m_nonlinear)) {
    if (is.null(constraints)) {
      zpr_invalid("`m_nonlinear` is given without `nonlinear`.", call)
    }
    if (!zpr_is_count(m_nonlinear, from = 0)) {
      zpr_invalid(
        "`m_nonlinear` must be NULL or one whole number from 0 to .Machine$integer.max.",
        call
      )
    }
    m_nonlinear <- as.integer(m_nonlinear)
  }
  method <- zpr_method(
    method,
    nonlinear = !is.null(constraints),
    linear = !is.null(A_ineq) ||
      !is.null(b_ineq) ||
      !is.null(A_eq) ||
      !is.null(b_eq),
    bounds = !is.null(lower) || !is.null(upper),
    call = call
  )
  if (!is.null(callback) && !is.function(callback)) {
    zpr_invalid("`callback` must be NULL or a function.", call)
  }
  if (is.null(settings)) {
    control <- zpr_as_control(control, call)
  }
  x0_names <- names(x0)
  x0 <- zpr_x0(x0, call, x0_name)
  n <- length(x0)
  bounds <- zpr_bounds(lower, upper, n, call)
  zpr_check_inside(x0, bounds, call, x0_name)
  if (!is.null(settings)) {
    control <- settings(x0, bounds)
  }
  ineq <- zpr_linear(A_ineq, b_ineq, "A_ineq", "b_ineq", n, call)
  eq <- zpr_linear(A_eq, b_eq, "A_eq", "b_eq", n, call)
  options <- zpr_options(control, n, bounds, method, call)
  start <- x0
  if (method == "bobyqa") {
    start <- zpr_bobyqa_start(x0, bounds$xl, bounds$xu, options$rhobeg)
  }
  if (announce_start && any(start != x0)) {
    moved <- which(start != x0)
    zpr_warn(
      "zuprima_x0_adjusted",
      paste0(
        "BOBYQA starts at x0 with coordinate",
        if (length(moved) > 1) "s",
        " ",
        paste(utils::head(moved, 5), collapse = ", "),
        if (length(moved) > 5) ", ...",
        " moved onto or ",
        zpr_num(options$rhobeg),
        " (rhobeg) away from a bound."
      ),
      x0 = stats::setNames(x0, x0_names),
      start = stats::setNames(start, x0_names),
      call = call
    )
  }

  bounded <- method %in% c("bobyqa", "lincoa", "cobyla")
  out <- .Call(
    zpr_minimize,
    objective,
    constraints,
    zpr_algorithm[[method]],
    start,
    if (is.null(x0_names)) NULL else as.character(x0_names),
    if (bounded) bounds$lower,
    if (bounded) bounds$upper,
    ineq$A,
    ineq$b,
    eq$A,
    eq$b,
    m_nonlinear,
    options$rhobeg,
    options$rhoend,
    options$maxfun,
    options$npt,
    options$ftarget,
    options$ctol,
    callback,
    control$history
  )
  zpr_finish(out, method, call, m_given = !is.null(m_nonlinear))
}

#' Options for prima_minimize()
#'
#' @param rhobeg The initial trust-region radius: roughly the size of the
#'   first steps. `NULL` takes PRIMA's default: 1, or `10 * rhoend` if
#'   that is larger; for BOBYQA, 1 or a quarter of the smallest distance
#'   between a lower and an upper bound, whichever is smaller. BOBYQA
#'   requires it to be at most half that distance.
#' @param rhoend The final trust-region radius: the run ends when the
#'   radius would shrink below it, so it sets the accuracy of the result.
#'   At least 0 and at most `rhobeg`. `NULL` takes PRIMA's default,
#'   `1e-6 * rhobeg` of the `rhobeg` used, at most `1e-6` and at least
#'   `.Machine$double.eps` (but never above `rhobeg`): `1e-6` for the
#'   default `rhobeg` of 1.
#' @param maxfun The most evaluations of `fn`: `NULL` for PRIMA's default,
#'   500 per variable (UOBYQA: at least \eqn{(n + 1)(n + 2) / 2 + 1}). At
#'   least the number of variables plus 3 (COBYLA: plus 2; UOBYQA:
#'   \eqn{(n + 1)(n + 2) / 2 + 1}).
#' @param ftarget The run ends as soon as `fn` is at most `ftarget` (for
#'   LINCOA and COBYLA, at a point within `ctol` of the constraints).
#' @param npt The number of points in the quadratic models of NEWUOA,
#'   BOBYQA and LINCOA: `NULL` for PRIMA's default, twice the number of
#'   variables plus 1. Between the number of variables plus 2 and
#'   \eqn{(n + 1)(n + 2) / 2}, and less than `maxfun`. UOBYQA and COBYLA do
#'   not use it.
#' @param ctol The largest constraint violation a solution may have, for
#'   LINCOA and COBYLA: `NULL` for PRIMA's default,
#'   `sqrt(.Machine$double.eps)`. It decides which point the run returns
#'   and whether it is a `success`, not the steps it takes. NEWUOA, UOBYQA
#'   and BOBYQA do not use it.
#' @param history `TRUE` to keep every evaluation in the result's
#'   `history`, `FALSE` not to (see "History" in [prima_minimize()]).
#'
#' @returns A `zuprima_control` object, for [prima_minimize()].
#' @export
#' @examples
#' prima_control(rhoend = 1e-8, maxfun = 2000)
prima_control <- function(
  rhobeg = NULL,
  rhoend = NULL,
  maxfun = NULL,
  ftarget = -Inf,
  npt = NULL,
  ctol = NULL,
  history = FALSE
) {
  call <- zpr_user_call(sys.call(), "prima_control", sys.function())
  if (!is.null(rhobeg) && !zpr_is_number(rhobeg, rhobeg > 0)) {
    zpr_invalid("`rhobeg` must be NULL or one positive finite number.", call)
  }
  if (!is.null(rhoend) && !zpr_is_number(rhoend, rhoend >= 0)) {
    zpr_invalid(
      "`rhoend` must be NULL or one non-negative finite number.",
      call
    )
  }
  if (!is.null(maxfun) && !zpr_is_count(maxfun)) {
    zpr_invalid("`maxfun` must be NULL or one positive whole number.", call)
  }
  if (!is.numeric(ftarget) || length(ftarget) != 1 || is.na(ftarget)) {
    zpr_invalid("`ftarget` must be one number, possibly infinite.", call)
  }
  if (!is.null(npt) && !zpr_is_count(npt)) {
    zpr_invalid("`npt` must be NULL or one positive whole number.", call)
  }
  if (
    !is.null(ctol) &&
      !(is.numeric(ctol) && length(ctol) == 1 && !is.na(ctol) && ctol >= 0)
  ) {
    zpr_invalid("`ctol` must be NULL or one non-negative number.", call)
  }
  if (!is.logical(history) || length(history) != 1 || is.na(history)) {
    zpr_invalid("`history` must be TRUE or FALSE.", call)
  }
  structure(
    list(
      rhobeg = if (is.null(rhobeg)) NULL else as.double(rhobeg),
      rhoend = if (is.null(rhoend)) NULL else as.double(rhoend),
      maxfun = if (is.null(maxfun)) NULL else as.integer(maxfun),
      ftarget = as.double(ftarget),
      npt = if (is.null(npt)) NULL else as.integer(npt),
      ctol = if (is.null(ctol)) NULL else as.double(ctol),
      history = isTRUE(history)
    ),
    class = "zuprima_control"
  )
}

# PRIMA's prima_algorithm_t (prima.h).
zpr_algorithm <- c(
  uobyqa = 0L,
  newuoa = 1L,
  bobyqa = 2L,
  lincoa = 3L,
  cobyla = 4L
)

# More variables than this warns (design section 10): Powell's methods
# build quadratic models with O(n^2) storage and work per iteration.
zpr_large_n <- 2000L

# preproc.f90 computes (n + 1)(n + 2) in 32-bit integers.
zpr_max_n <- 46339L

# PRIMA's FUNCMAX (consts.f90, 10^30 in double precision): NaN and every
# value of fn at or above it reach the solver as FUNCMAX (evaluate.f90,
# moderatef()). ctest/run-test.c checks that a run that sees only NaN
# returns exactly this value.
zpr_funcmax <- 1e30

zpr_capped_message <- paste0(
  "Every value of `fn` the solver saw was NaN, NA, +Inf or at least 1e30, ",
  "PRIMA's cap, so it found no point better than another; rescale `fn` if ",
  "its values are that large."
)

zpr_status_names <- c(
  "0" = "small_trust_region",
  "1" = "ftarget_reached",
  "2" = "trust_region_subproblem_failed",
  "3" = "maxfun_reached",
  "20" = "maxtr_reached",
  "-1" = "nan_inf_x",
  "-2" = "nan_inf_f",
  "-3" = "nan_inf_model",
  "6" = "no_space_between_bounds",
  "7" = "damaging_rounding",
  "8" = "zero_linear_constraint",
  "30" = "terminated",
  "100" = "invalid_input"
)

zpr_is_number <- function(x, ok) {
  is.numeric(x) && length(x) == 1 && is.finite(x) && isTRUE(ok)
}

zpr_is_count <- function(x, from = 1) {
  is.numeric(x) &&
    length(x) == 1 &&
    is.finite(x) &&
    x >= from &&
    x <= .Machine$integer.max &&
    x == trunc(x)
}

# The solver: method as given, if it takes the constraints given, or the
# one PRIMA's own rule chooses (python/prima/__init__.py, minimize()).
zpr_method <- function(method, nonlinear, linear, bounds, call) {
  if (is.null(method)) {
    if (nonlinear) {
      return("cobyla")
    }
    if (linear) {
      return("lincoa")
    }
    if (bounds) {
      return("bobyqa")
    }
    return("newuoa")
  }
  if (!is.character(method) || length(method) != 1 || is.na(method)) {
    zpr_invalid("`method` must be NULL or one string.", call)
  }
  if (!method %in% names(zpr_algorithm)) {
    zpr_invalid(
      paste0(
        "`method` must be NULL or one of \"",
        paste(names(zpr_algorithm), collapse = "\", \""),
        "\"."
      ),
      call
    )
  }
  takes <- function(what, solvers) {
    paste0(
      toupper(method),
      " does not take ",
      what,
      "; ",
      solvers,
      " or `method = NULL` would."
    )
  }
  if (nonlinear && method != "cobyla") {
    zpr_invalid(takes("nonlinear constraints", "COBYLA"), call)
  }
  if (linear && !method %in% c("lincoa", "cobyla")) {
    zpr_invalid(takes("linear constraints", "LINCOA or COBYLA"), call)
  }
  if (bounds && !method %in% c("bobyqa", "lincoa", "cobyla")) {
    zpr_invalid(takes("bounds", "BOBYQA, LINCOA or COBYLA"), call)
  }
  method
}

# control as prima_control() makes it, from a zuprima_control or a list of
# prima_control()'s arguments: checked again however it was made, since a
# zuprima_control may have been changed since (#44).
zpr_as_control <- function(control, call) {
  if (is.function(control)) {
    zpr_invalid(
      paste0(
        "`control` must be options, not a function: call prima_control(), ",
        "or give a list of its arguments."
      ),
      call
    )
  }
  if (!is.list(control)) {
    zpr_invalid(
      "`control` must come from prima_control() or be a list of its arguments.",
      call
    )
  }
  control <- unclass(control)
  known <- names(formals(prima_control))
  given <- names(control)
  if (
    length(control) > 0 &&
      (is.null(given) || any(!nzchar(given)) || anyDuplicated(given) > 0)
  ) {
    zpr_invalid("`control` must be a list of named arguments.", call)
  }
  unknown <- setdiff(given, known)
  if (length(unknown) > 0) {
    zpr_invalid(
      paste0("`control` has an unknown option: `", unknown[[1]], "`."),
      call
    )
  }
  zpr_with_call(do.call(prima_control, control), call)
}

zpr_x0 <- function(x0, call, name = "x0") {
  if (!is.numeric(x0) || !is.null(dim(x0)) || length(x0) < 1) {
    zpr_invalid(
      paste0("`", name, "` must be a numeric vector with at least one value."),
      call
    )
  }
  if (length(x0) > zpr_max_n) {
    zpr_invalid(
      paste0(
        "`",
        name,
        "` has ",
        length(x0),
        " values; PRIMA's integer arithmetic ",
        "allows at most ",
        zpr_max_n,
        "."
      ),
      call
    )
  }
  if (!all(is.finite(x0))) {
    zpr_invalid(paste0("`", name, "` must be finite."), call)
  }
  if (length(x0) > zpr_large_n) {
    zpr_warn(
      "zuprima_large_problem",
      paste0(
        length(x0),
        " variables is more than these methods are designed ",
        "for (",
        zpr_large_n,
        "): each iteration needs memory and time ",
        "that grow with the square of the number of variables."
      ),
      n = length(x0),
      call = call
    )
  }
  as.double(x0)
}

# The bounds as given (lower, upper: double vectors of length n) and as
# PRIMA reads them (xl, xu: NaN never, and beyond BOUNDMAX no bound).
zpr_bounds <- function(lower, upper, n, call) {
  lower <- zpr_bound(lower, -Inf, "lower", n, call)
  upper <- zpr_bound(upper, Inf, "upper", n, call)
  if (any(lower == Inf)) {
    zpr_invalid("`lower` must not be Inf.", call)
  }
  if (any(upper == -Inf)) {
    zpr_invalid("`upper` must not be -Inf.", call)
  }
  if (any(lower > upper)) {
    i <- which(lower > upper)[[1]]
    zpr_invalid(
      paste0("`lower` exceeds `upper` for variable ", i, "."),
      call
    )
  }
  boundmax <- 0.25 * .Machine$double.xmax
  xl <- pmax(lower, -boundmax)
  xu <- pmin(upper, boundmax)
  # bobyqa.f90 stops with NO_SPACE_BETWEEN_BOUNDS below 2 * EPS.
  if (any(xu - xl < 2 * .Machine$double.eps)) {
    i <- which(xu - xl < 2 * .Machine$double.eps)[[1]]
    zpr_invalid(
      paste0(
        "The bounds leave no space for variable ",
        i,
        ": `upper` must ",
        "exceed `lower` by at least 2 * .Machine$double.eps."
      ),
      call
    )
  }
  list(lower = lower, upper = upper, xl = xl, xu = xu)
}

zpr_bound <- function(bound, none, name, n, call) {
  if (is.null(bound)) {
    return(rep(none, n))
  }
  if (
    !is.numeric(bound) || !is.null(dim(bound)) || !length(bound) %in% c(1, n)
  ) {
    zpr_invalid(
      paste0(
        "`",
        name,
        "` must be NULL, one number, or one number per ",
        "variable."
      ),
      call
    )
  }
  if (anyNA(bound)) {
    zpr_invalid(paste0("`", name, "` must not be NA."), call)
  }
  rep_len(as.double(bound), n)
}

# x0 may be outside the bounds by rounding error only: PRIMA's own measure
# of "essentially equal" to a bound (preproc.f90).
zpr_check_inside <- function(x0, bounds, call, name = "x0") {
  tol <- function(b) .Machine$double.eps * pmax(1, abs(b))
  below <- x0 < bounds$lower - tol(bounds$lower)
  above <- x0 > bounds$upper + tol(bounds$upper)
  if (any(below | above)) {
    i <- which(below | above)[[1]]
    zpr_invalid(
      paste0("`", name, "` is outside the bounds for variable ", i, "."),
      call
    )
  }
}

# Linear constraints A x <= b or A x = b, as PRIMA's C interface takes
# them: A by rows (t(A) in R's order), b, and their number, m; or NULLs.
zpr_linear <- function(A, b, A_name, b_name, n, call) {
  if (is.null(A) && is.null(b)) {
    return(list(A = NULL, b = NULL))
  }
  if (is.null(A) || is.null(b)) {
    zpr_invalid(
      paste0("`", A_name, "` and `", b_name, "` go together."),
      call
    )
  }
  if (!is.matrix(A) || !is.numeric(A) || ncol(A) != n || nrow(A) < 1) {
    zpr_invalid(
      paste0(
        "`",
        A_name,
        "` must be a numeric matrix with one column per ",
        "variable (",
        n,
        ") and at least one row."
      ),
      call
    )
  }
  if (!all(is.finite(A))) {
    zpr_invalid(paste0("`", A_name, "` must be finite."), call)
  }
  if (!is.numeric(b) || !is.null(dim(b)) || length(b) != nrow(A)) {
    zpr_invalid(
      paste0(
        "`",
        b_name,
        "` must be a numeric vector with one value per row of `",
        A_name,
        "` (",
        nrow(A),
        ")."
      ),
      call
    )
  }
  if (!all(is.finite(b))) {
    zpr_invalid(paste0("`", b_name, "` must be finite."), call)
  }
  # LINCOA ignores a constraint whose gradient has norm 0, with a warning
  # (lincoa.f90): it computes the norm as sqrt(sum(A^2)), which is 0 when
  # every square underflows. Past the largest double the norm is Inf, and
  # LINCOA divides the row and its b by it: the constraint is lost, with no
  # warning (#43).
  squares <- rowSums(A * A)
  zero <- squares == 0
  if (any(!is.finite(squares))) {
    zpr_invalid(
      paste0(
        "Row ",
        which(!is.finite(squares))[[1]],
        " of `",
        A_name,
        "` has entries so large that the sum of their squares overflows ",
        "(above about 1e154); divide the row and its value of `",
        b_name,
        "` by a common factor."
      ),
      call
    )
  }
  if (any(zero)) {
    zpr_invalid(
      paste0(
        "Row ",
        which(zero)[[1]],
        " of `",
        A_name,
        "` is all zeros: the ",
        "constraint is always or never satisfied."
      ),
      call
    )
  }
  list(A = as.double(t(A)), b = as.double(b))
}

# rhobeg, rhoend, maxfun, npt, ftarget and ctol as PRIMA will use them:
# every default made explicit, every value one PRIMA keeps (preproc.f90
# and the solvers' own defaults).
zpr_options <- function(control, n, bounds, method, call) {
  bobyqa <- method == "bobyqa"
  minwidth <- min(bounds$xu - bounds$xl)
  rhoend <- control$rhoend
  rhobeg <- control$rhobeg
  default_rhobeg <- is.null(rhobeg)
  if (default_rhobeg) {
    rhobeg <- if (bobyqa) {
      max(.Machine$double.eps, min(1, minwidth / 4))
    } else if (!is.null(rhoend) && rhoend > 0) {
      max(10 * rhoend, 1)
    } else {
      1
    }
  } else if (bobyqa && rhobeg > minwidth / 2) {
    zpr_invalid(
      paste0(
        "`rhobeg` (",
        zpr_num(rhobeg),
        ") must be at most half the ",
        "smallest distance between the bounds (",
        zpr_num(minwidth / 2),
        ")."
      ),
      call
    )
  }
  if (is.null(rhoend)) {
    # Each solver's own default when RHOEND is absent (bobyqa.f90:340 and
    # the others'), of the rhobeg passed; preproc.f90:293's for BOBYQA's
    # default rhobeg. Never above rhobeg, so that a default is never
    # refused (D16): PRIMA itself would revise it only for a rhobeg below
    # EPS (#47).
    rhoend <- min(rhobeg, max(.Machine$double.eps, min(1e-6 * rhobeg, 1e-6)))
  } else if (rhoend > rhobeg) {
    zpr_invalid(
      paste0(
        "`rhoend` (",
        zpr_num(rhoend),
        ") must be at most `rhobeg` (",
        zpr_num(rhobeg),
        if (default_rhobeg) ", the default for these bounds",
        ")."
      ),
      call
    )
  }
  least <- switch(
    method,
    uobyqa = (n + 1) * (n + 2) / 2 + 1,
    cobyla = n + 2,
    n + 3
  )
  maxfun <- control$maxfun
  if (is.null(maxfun)) {
    maxfun <- as.integer(min(max(500 * n, least), .Machine$integer.max))
  } else if (maxfun < least) {
    zpr_invalid(
      paste0(
        "`maxfun` (",
        maxfun,
        ") must be at least ",
        switch(
          method,
          uobyqa = "(n + 1)(n + 2) / 2 + 1",
          cobyla = "the number of variables plus 2",
          "the number of variables plus 3"
        ),
        " (",
        zpr_num(least),
        ")."
      ),
      call
    )
  }
  npt <- 0L
  if (method %in% c("newuoa", "bobyqa", "lincoa")) {
    npt <- control$npt
    if (is.null(npt)) {
      npt <- as.integer(min(maxfun - 1, 2 * n + 1))
    } else if (
      npt < n + 2 || npt >= maxfun || 2 * as.double(npt) > (n + 1) * (n + 2)
    ) {
      zpr_invalid(
        paste0(
          "`npt` (",
          npt,
          ") must be at least the number of variables plus ",
          "2 (",
          n + 2,
          "), at most (n + 1)(n + 2) / 2 (",
          zpr_num((n + 1) * (n + 2) / 2),
          "), and less than `maxfun` (",
          maxfun,
          ")."
        ),
        call
      )
    }
  }
  list(
    rhobeg = rhobeg,
    rhoend = rhoend,
    maxfun = maxfun,
    npt = npt,
    ftarget = control$ftarget,
    ctol = if (is.null(control$ctol)) {
      sqrt(.Machine$double.eps)
    } else {
      control$ctol
    }
  )
}

# Where BOBYQA starts (src/zpr_run.c, zpr_bobyqa_start(), which says why).
zpr_bobyqa_start <- function(x, xl, xu, rhobeg) {
  x <- pmax(xl, pmin(xu, x))
  low <- x <= xl + 0.5 * rhobeg
  near_low <- !low & x < xl + rhobeg
  x[low] <- xl[low]
  x[near_low] <- xl[near_low] + rhobeg
  up <- x >= xu - 0.5 * rhobeg
  near_up <- !up & x > xu - rhobeg
  x[up] <- xu[up]
  x[near_up] <- xu[near_up] - rhobeg
  eps <- .Machine$double.eps
  snap_low <- x - xl <= eps * pmax(1, abs(xl))
  snap_up <- x - xu >= -eps * pmax(1, abs(xu))
  x[snap_low] <- xl[snap_low]
  x[snap_up] <- xu[snap_up]
  x
}

# The list zpr_minimize() returns (src/zpr_result.c) as a zuprima_result,
# then whatever the run has to signal.
zpr_finish <- function(out, method, call, m_given = FALSE) {
  if (!is.null(out$memory)) {
    zpr_abort(
      "zuprima_cannot_allocate",
      paste0(
        toupper(method),
        "'s work arrays may need ",
        zpr_bytes(out$memory),
        " for this problem, and zuprima cannot allocate that much; the ",
        "run was not started."
      ),
      solver = method,
      bytes = out$memory,
      call = call
    )
  }
  if (!is.null(out$invalid)) {
    zpr_abort(
      "zuprima_internal_error",
      paste0(
        "zuprima's validation let through an argument PRIMA would ",
        "change: ",
        out$invalid,
        "."
      ),
      call = call
    )
  }
  state <- out$state
  usable <- out$completed - (state == "invalid")
  status <- zpr_status_names[as.character(out$status)]
  stopped <- state != "ok"
  # Every value PRIMA saw was capped (design D29): it saw a flat function
  # and reports an end that is not one. A target reached or a callback's
  # stop is what it says.
  capped <- !stopped &&
    usable > 0 &&
    !is.na(status) &&
    !status %in% c("ftarget_reached", "terminated") &&
    isTRUE(out$f >= zpr_funcmax)
  result <- structure(
    list(
      x = out$x,
      value = if (usable > 0) out$f else NA_real_,
      status = if (stopped) {
        "terminated"
      } else if (capped) {
        "nan_inf_f"
      } else {
        unname(status)
      },
      success = if (stopped || capped) FALSE else out$success,
      message = if (stopped) {
        zpr_stop_message(out)
      } else if (capped) {
        zpr_capped_message
      } else {
        out$message
      },
      evaluations = out$evaluations,
      constraint_violation = if (usable > 0) out$cstrv else NA_real_,
      nonlinear = if (usable > 0 || !out$has_nonlinear) out$nlconstr,
      method = method,
      history = if (!is.null(out$history)) zpr_history_frame(out$history)
    ),
    class = "zuprima_result"
  )

  internal <- zpr_internal_message(out, status)
  if (!is.null(internal)) {
    zpr_abort("zuprima_internal_error", internal, result = result, call = call)
  }
  for (text in out$warnings) {
    zpr_warn(
      "zuprima_solver_warning",
      text,
      solver = method,
      call = call
    )
  }
  more <- out$warning_count - length(out$warnings)
  if (more > 0) {
    zpr_warn(
      "zuprima_solver_warning",
      paste0(
        "PRIMA gave ",
        more,
        if (more == 1) " more warning" else " more warnings",
        " than zuprima keeps."
      ),
      solver = method,
      call = call
    )
  }

  if (state == "error") {
    cnd <- out$condition
    cnd$result <- result
    stop(cnd)
  }
  if (state == "interrupt") {
    cnd <- out$condition
    cnd$result <- result
    signalCondition(cnd)
    # As R does with an interrupt no handler took: back to the top level.
    invokeRestart("abort")
  }
  if (state == "memory") {
    zpr_abort(
      "zuprima_cannot_allocate",
      paste0(
        "The history of evaluations needs ",
        zpr_bytes(out$history_bytes),
        ", and zuprima cannot allocate that much; the run stopped after ",
        out$evaluations,
        " evaluations."
      ),
      solver = method,
      bytes = out$history_bytes,
      result = result,
      call = call
    )
  }
  if (state == "invalid") {
    fun <- out$fun
    zpr_abort(
      "zuprima_invalid_value",
      paste0(
        "`",
        fun,
        "` must return ",
        zpr_expected(fun, out$m_nonlinear, m_given),
        "; at evaluation ",
        out$evaluations,
        " it returned ",
        zpr_describe(out$invalid_type, out$invalid_length),
        "."
      ),
      result = result,
      fun = fun,
      type = out$invalid_type,
      length = out$invalid_length,
      call = call
    )
  }
  result
}

# A number of bytes for a message, in SI units: "6.52 GB".
zpr_bytes <- function(x) {
  units <- c("bytes", "kB", "MB", "GB", "TB", "PB", "EB")
  i <- if (x < 1000) 1 else min(floor(log10(x) / 3) + 1, length(units))
  if (i == 1) {
    return(paste(zpr_num(x), "bytes"))
  }
  sprintf("%.3g %s", x / 1000^(i - 1), units[[i]])
}

zpr_expected <- function(fun, m, m_given) {
  if (fun == "fn") {
    "one number"
  } else if (m < 0) {
    "numbers"
  } else {
    paste0(
      zpr_num(m),
      " number",
      if (m != 1) "s",
      if (m_given) " (m_nonlinear)" else ", as it did at x0"
    )
  }
}

zpr_describe <- function(type, length) {
  if (length == 1) {
    paste0("a ", type)
  } else {
    paste0("a ", type, " of length ", zpr_num(length))
  }
}

zpr_stop_message <- function(out) {
  at <- out$evaluations
  switch(
    out$state,
    error = paste0(
      "`",
      out$fun,
      "` signalled an error ",
      if (out$fun == "callback") "after" else "at",
      " evaluation ",
      at,
      "."
    ),
    interrupt = paste0("Interrupted after ", at, " evaluations."),
    invalid = paste0(
      "`",
      out$fun,
      "` returned something other than numbers at evaluation ",
      at,
      "."
    ),
    memory = paste0("The history could not grow after ", at, " evaluations.")
  )
}

# The history zpr_minimize() kept (src/zpr_result.c: x, a matrix of one row
# per evaluation, f and cstrv) as a data frame of three columns, x a matrix.
zpr_history_frame <- function(h) {
  structure(
    list(x = h$x, f = h$f, cstrv = h$cstrv),
    class = "data.frame",
    row.names = .set_row_names(length(h$f))
  )
}

# NULL, or why the run is an internal error: PRIMA refused to start, failed
# to allocate, reached an errstop, or returned a status zuprima's
# validation should have made impossible.
zpr_internal_message <- function(out, status) {
  if (out$rc == 103L) {
    return("PRIMA cannot allocate memory for the result.")
  }
  if (out$rc != 0L) {
    return(paste0("PRIMA refused to start (code ", out$rc, ")."))
  }
  if (!is.null(out$errstop)) {
    return(paste0("PRIMA stopped with an error: ", out$errstop))
  }
  if (is.na(status) || out$status >= 100L) {
    return(paste0(
      "PRIMA returned status ",
      out$status,
      " (",
      if (is.na(status)) "unknown" else status,
      "): ",
      out$message
    ))
  }
  NULL
}
