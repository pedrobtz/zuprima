#' Minimise a function without derivatives
#'
#' `prima_minimize()` minimises `fn`, a function of a numeric vector, from
#' its values alone, with one of Powell's solvers as PRIMA implements them.
#' This version offers BOBYQA, for problems with bounds on the variables.
#'
#' Each evaluation calls `fn(x, ...)` with `x` a double vector, named as
#' `x0` is. `fn` returns one number. `NaN`, `NA` and infinite values are
#' allowed: PRIMA replaces `NaN` with \eqn{10^{30}} and caps larger values
#' there, so the run steers away from them. Any other value stops the run
#' with a `zuprima_invalid_value` error.
#'
#' An error in `fn` stops the run, and the same error is raised again once
#' PRIMA has returned, with the result so far in its `result` field. An
#' interrupt does the same: the run stops with status `"terminated"`, and
#' the interrupt is signalled with the result in its `result` field.
#'
#' BOBYQA starts at `x0` unless a coordinate is within `rhobeg` of a bound.
#' Such a coordinate is moved onto the bound if it is within `rhobeg / 2`
#' of it, and to `rhobeg` away from it otherwise, with a
#' `zuprima_x0_adjusted` warning. A coordinate of `x0` outside the bounds
#' by rounding error alone (at most `.Machine$double.eps` times the bound,
#' or times 1 if the bound is smaller) is moved onto the bound the same way.
#'
#' @param fn The objective, a function whose first argument is the vector
#'   of variables.
#' @param x0 The starting point: a numeric vector of finite values, at
#'   most 46339 of them.
#' @param method The solver: `"bobyqa"`. `"newuoa"`, `"uobyqa"`,
#'   `"lincoa"`, `"cobyla"` and `NULL`, PRIMA's own choice from the
#'   constraints, are not available yet.
#' @param lower,upper Bounds on the variables: `NULL` (none), one number
#'   for every variable, or one per variable. `-Inf` and `Inf` are no bound.
#'   Each `upper` must exceed its `lower` by at least
#'   `2 * .Machine$double.eps`: a variable cannot be fixed this way.
#' @param A_ineq,b_ineq,A_eq,b_eq,nonlinear,m_nonlinear Linear and nonlinear
#'   constraints, which BOBYQA does not take; they must be `NULL`.
#' @param control Options, from [prima_control()] or a list of its
#'   arguments.
#' @param callback Not available yet; must be `NULL`.
#' @param ... Further arguments to `fn`.
#'
#' @returns A `zuprima_result`, a list with
#'   * `x`: the best point found, named as `x0` is;
#'   * `value`: `fn` at `x`, as PRIMA kept it (see Details), or `NA` if no
#'     evaluation completed;
#'   * `status`: why the run ended, one of `"small_trust_region"` (the
#'     normal end: the trust region shrank to `rhoend`), `"ftarget_reached"`,
#'     `"maxfun_reached"`, `"maxtr_reached"`,
#'     `"trust_region_subproblem_failed"`, `"nan_inf_x"`, `"nan_inf_f"`,
#'     `"nan_inf_model"`, `"damaging_rounding"` or `"terminated"` (an error
#'     or interrupt in `fn`);
#'   * `success`: `TRUE` when the status is `"small_trust_region"` or
#'     `"ftarget_reached"`;
#'   * `message`: PRIMA's description of the status;
#'   * `evaluations`: the number of calls of `fn`;
#'   * `method`: the solver used.
#'
#' @section Conditions:
#' Every error inherits `zuprima_error` and every warning
#' `zuprima_warning`:
#' * `zuprima_invalid_argument`: an argument PRIMA would refuse or change,
#'   detected before the run starts;
#' * `zuprima_invalid_value`: `fn` returned something other than one
#'   number; the condition's `result` field holds the result so far;
#' * `zuprima_internal_error`: PRIMA failed in a way zuprima should have
#'   prevented, or could not allocate memory;
#' * `zuprima_x0_adjusted` (warning): BOBYQA would not start at `x0`, see
#'   Details; fields `x0` (as given) and `start`;
#' * `zuprima_solver_warning` (warning): a warning from PRIMA itself, after
#'   the run, with fields `solver` and `message`;
#' * `zuprima_large_problem` (warning): more than 2000 variables, beyond
#'   what these methods are designed for.
#'
#' @seealso [prima_control()] for the options.
#' @export
#' @examples
#' rosenbrock <- function(x) {
#'   100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
#' }
#' fit <- prima_minimize(
#'   rosenbrock, c(-1.2, 1),
#'   method = "bobyqa", lower = c(-2, -2), upper = c(2, 2)
#' )
#' fit$x
#' fit$status
prima_minimize <- function(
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
) {
  call <- sys.call()
  if (!is.function(fn)) {
    zpr_invalid("`fn` must be a function.", call)
  }
  method <- zpr_method(method, call)
  constraints <- list(
    A_ineq = A_ineq,
    b_ineq = b_ineq,
    A_eq = A_eq,
    b_eq = b_eq,
    nonlinear = nonlinear,
    m_nonlinear = m_nonlinear
  )
  given <- names(constraints)[!vapply(constraints, is.null, logical(1))]
  if (length(given) > 0) {
    zpr_invalid(
      paste0(
        "BOBYQA takes bounds only, not `",
        given[[1]],
        "`: linear and ",
        "nonlinear constraints need LINCOA or COBYLA."
      ),
      call
    )
  }
  if (!is.null(callback)) {
    zpr_invalid("`callback` is not available yet; it must be NULL.", call)
  }
  control <- zpr_as_control(control, call)
  x0_names <- names(x0)
  x0 <- zpr_x0(x0, call)
  n <- length(x0)
  bounds <- zpr_bounds(lower, upper, n, call)
  zpr_check_inside(x0, bounds, call)
  options <- zpr_options(control, n, bounds, call)
  start <- zpr_bobyqa_start(x0, bounds$xl, bounds$xu, options$rhobeg)
  if (any(start != x0)) {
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

  objective <- function(x) fn(x, ...)
  out <- .Call(
    zpr_minimize,
    objective,
    zpr_algorithm[[method]],
    start,
    if (is.null(x0_names)) NULL else as.character(x0_names),
    bounds$lower,
    bounds$upper,
    options$rhobeg,
    options$rhoend,
    options$maxfun,
    options$npt,
    options$ftarget
  )
  zpr_finish(out, method, call)
}

#' Options for prima_minimize()
#'
#' @param rhobeg The initial trust-region radius: roughly the size of the
#'   first steps. `NULL` takes PRIMA's default: 1, or a quarter of the
#'   smallest distance between a lower and an upper bound if that is
#'   smaller. BOBYQA requires it to be at most half that distance.
#' @param rhoend The final trust-region radius: the run ends when the
#'   radius would shrink below it, so it sets the accuracy of the result.
#'   At least 0 and at most `rhobeg`.
#' @param maxfun The most evaluations of `fn`: `NULL` for PRIMA's default,
#'   500 per variable. At least the number of variables plus 3.
#' @param ftarget The run ends as soon as `fn` is at most `ftarget`.
#' @param npt The number of points in BOBYQA's quadratic models: `NULL` for
#'   PRIMA's default, twice the number of variables plus 1. Between the
#'   number of variables plus 2 and \eqn{(n + 1)(n + 2) / 2}, and less than
#'   `maxfun`.
#' @param ctol The largest constraint violation a solution may have, for
#'   LINCOA and COBYLA; `NULL` for PRIMA's default. BOBYQA does not use it.
#' @param history Not available yet; must be `FALSE`.
#'
#' @returns A `zuprima_control` object, for [prima_minimize()].
#' @export
#' @examples
#' prima_control(rhoend = 1e-8, maxfun = 2000)
prima_control <- function(
  rhobeg = NULL,
  rhoend = 1e-6,
  maxfun = NULL,
  ftarget = -Inf,
  npt = NULL,
  ctol = NULL,
  history = FALSE
) {
  call <- sys.call()
  if (!is.null(rhobeg) && !zpr_is_number(rhobeg, rhobeg > 0)) {
    zpr_invalid("`rhobeg` must be NULL or one positive finite number.", call)
  }
  if (!zpr_is_number(rhoend, rhoend >= 0)) {
    zpr_invalid("`rhoend` must be one non-negative finite number.", call)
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
  if (history) {
    zpr_invalid("`history = TRUE` is not available yet.", call)
  }
  structure(
    list(
      rhobeg = if (is.null(rhobeg)) NULL else as.double(rhobeg),
      rhoend = as.double(rhoend),
      maxfun = if (is.null(maxfun)) NULL else as.integer(maxfun),
      ftarget = as.double(ftarget),
      npt = if (is.null(npt)) NULL else as.integer(npt),
      ctol = if (is.null(ctol)) NULL else as.double(ctol),
      history = FALSE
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

zpr_is_count <- function(x) {
  is.numeric(x) &&
    length(x) == 1 &&
    is.finite(x) &&
    x >= 1 &&
    x <= .Machine$integer.max &&
    x == trunc(x)
}

zpr_method <- function(method, call) {
  if (is.null(method)) {
    zpr_invalid(
      paste0(
        "`method = NULL`, PRIMA's choice of solver, is not available yet; ",
        "use `method = \"bobyqa\"`."
      ),
      call
    )
  }
  if (!is.character(method) || length(method) != 1 || is.na(method)) {
    zpr_invalid("`method` must be one string.", call)
  }
  if (!method %in% names(zpr_algorithm)) {
    zpr_invalid(
      paste0(
        "`method` must be one of \"",
        paste(names(zpr_algorithm), collapse = "\", \""),
        "\"."
      ),
      call
    )
  }
  if (method != "bobyqa") {
    zpr_invalid(
      paste0("`method = \"", method, "\"` is not available yet."),
      call
    )
  }
  method
}

zpr_as_control <- function(control, call) {
  if (inherits(control, "zuprima_control")) {
    return(control)
  }
  if (!is.list(control)) {
    zpr_invalid(
      "`control` must come from prima_control() or be a list of its arguments.",
      call
    )
  }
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
  do.call(prima_control, control)
}

zpr_x0 <- function(x0, call) {
  if (!is.numeric(x0) || !is.null(dim(x0)) || length(x0) < 1) {
    zpr_invalid("`x0` must be a numeric vector with at least one value.", call)
  }
  if (length(x0) > zpr_max_n) {
    zpr_invalid(
      paste0(
        "`x0` has ",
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
    zpr_invalid("`x0` must be finite.", call)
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
# BOBYQA reads them (xl, xu: NaN never, and beyond BOUNDMAX no bound).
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
zpr_check_inside <- function(x0, bounds, call) {
  tol <- function(b) .Machine$double.eps * pmax(1, abs(b))
  below <- x0 < bounds$lower - tol(bounds$lower)
  above <- x0 > bounds$upper + tol(bounds$upper)
  if (any(below | above)) {
    i <- which(below | above)[[1]]
    zpr_invalid(
      paste0("`x0` is outside the bounds for variable ", i, "."),
      call
    )
  }
}

# rhobeg, rhoend, maxfun, npt and ftarget as PRIMA will use them: every
# default made explicit, every value one PRIMA keeps (preproc.f90).
zpr_options <- function(control, n, bounds, call) {
  minwidth <- min(bounds$xu - bounds$xl)
  rhobeg <- control$rhobeg
  default_rhobeg <- is.null(rhobeg)
  if (default_rhobeg) {
    rhobeg <- max(.Machine$double.eps, min(1, minwidth / 4))
  } else if (rhobeg > minwidth / 2) {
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
  rhoend <- control$rhoend
  if (rhoend > rhobeg) {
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
  maxfun <- control$maxfun
  if (is.null(maxfun)) {
    maxfun <- as.integer(min(500 * n, .Machine$integer.max))
  } else if (maxfun < n + 3) {
    zpr_invalid(
      paste0(
        "`maxfun` (",
        maxfun,
        ") must be at least the number of variables ",
        "plus 3 (",
        n + 3,
        ")."
      ),
      call
    )
  }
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
  list(
    rhobeg = rhobeg,
    rhoend = rhoend,
    maxfun = maxfun,
    npt = npt,
    ftarget = control$ftarget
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
zpr_finish <- function(out, method, call) {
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
  result <- structure(
    list(
      x = out$x,
      value = if (usable > 0) out$f else NA_real_,
      status = if (stopped) "terminated" else unname(status),
      success = if (stopped) FALSE else out$success,
      message = if (stopped) zpr_stop_message(out) else out$message,
      evaluations = out$evaluations,
      method = method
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
      paste0("PRIMA gave ", more, " more warnings than zuprima keeps."),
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
  if (state == "invalid") {
    zpr_abort(
      "zuprima_invalid_value",
      paste0(
        "`fn` must return one number; at evaluation ",
        out$evaluations,
        " it returned ",
        zpr_describe(out$invalid_type, out$invalid_length),
        "."
      ),
      result = result,
      type = out$invalid_type,
      length = out$invalid_length,
      call = call
    )
  }
  result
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
    error = paste0("`fn` signalled an error at evaluation ", at, "."),
    interrupt = paste0("Interrupted after ", at, " evaluations."),
    invalid = paste0(
      "`fn` returned something other than one number at evaluation ",
      at,
      "."
    )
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
