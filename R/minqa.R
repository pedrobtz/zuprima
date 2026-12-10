#' minqa's interface to BOBYQA, NEWUOA and UOBYQA
#'
#' `bobyqa()`, `newuoa()` and `uobyqa()` take the arguments of the functions
#' of the same names in the `minqa` package and return their result, so that
#' code written for `minqa` runs PRIMA's solvers by loading zuprima instead.
#' They call [prima_minimize()] with `method` set to their name.
#'
#' `fn` is called as `fn(x, ...)`, with `x` named as `par` is.
#'
#' @section Settings:
#' `control` takes `minqa`'s names, with `minqa`'s defaults (`minqa`
#' 1.2.8):
#' * `npt`: the number of points in the quadratic models, `length(par) + 2`
#'   by default. Like `minqa`, a value below `length(par) + 2` or above
#'   \eqn{(n + 1)(n + 2) / 2} is raised or lowered to that limit, without a
#'   warning, and a fraction is truncated. `uobyqa()` does not use it.
#' * `rhobeg`: the initial trust-region radius,
#'   `min(0.95, 0.2 * max(abs(par)))` by default; 0.95 if `par` is all
#'   zero, where `minqa` stops with an error. In `bobyqa()`, if the bounds
#'   of a variable are closer than `2 * rhobeg`, `rhobeg` becomes a fifth
#'   of the smallest distance between them, as in `minqa`; with a
#'   `zuprima_control_adjusted` warning if `rhobeg` was given.
#' * `rhoend`: the final trust-region radius, `1e-6 * rhobeg` by default,
#'   of the `rhobeg` used.
#' * `maxfun`: the most evaluations of `fn`, 10000 by default, or the
#'   least the solver takes where that is more: \eqn{(n + 1)(n + 2) / 2 + 1}
#'   for `uobyqa()`, from 140 variables, and `npt + 1` for the others.
#'   `minqa` runs with 10000 there.
#' * `iprint`, `obstop` and `force.start` are accepted and ignored. Nothing
#'   is printed during a run (see [prima_minimize()]'s `callback` to follow
#'   one); `par` outside the bounds is always an error, as with `minqa`'s
#'   default `obstop = TRUE`; and BOBYQA moves a start within `rhobeg` of a
#'   bound as `minqa`'s does, without a warning.
#'
#' `NA` for `rhobeg` or `rhoend`, or `NULL` for any of them, takes the
#' default. Any other name is ignored with a `zuprima_unused_control`
#' warning, as `minqa` warns of it. A value PRIMA cannot take (a `maxfun`
#' too small for `npt`, a `rhoend` above `rhobeg`, a value that is not a
#' number) is refused with a `zuprima_invalid_argument` error before the
#' run, and so are `par`, `fn`, `lower` and `upper` where
#' [prima_minimize()] would refuse them as `x0`, `fn`, `lower` and `upper`.
#'
#' @section The error code:
#' `ierr` says why the run ended, from [prima_minimize()]'s `status`:
#'
#' | `ierr` | `status` | `minqa`'s meaning |
#' | --- | --- | --- |
#' | 0 | `"small_trust_region"`, `"ftarget_reached"` | a normal exit |
#' | 1 | `"maxfun_reached"`, `"maxtr_reached"` | the evaluations (or iterations) ran out |
#' | 2 | never | `npt` out of range: it is kept in range |
#' | 3 | `"trust_region_subproblem_failed"` | a trust-region step failed to reduce the model |
#' | 4 | `"no_space_between_bounds"`, never | bounds closer than `2 * rhobeg`: `rhobeg` is cut to fit |
#' | 5 | `"damaging_rounding"` | too much cancellation in a denominator |
#' | 6 | `"nan_inf_x"` | (none) `x` became `NaN` or infinite |
#' | 7 | `"nan_inf_f"` | (none) every value of `fn` was `NaN`, `NA`, `+Inf` or at least \eqn{10^{30}}, PRIMA's cap; `minqa`, which caps nothing, minimises such an `fn` |
#' | 8 | `"nan_inf_model"` | (none) the quadratic model became `NaN` or infinite |
#' | 9 | `"terminated"` | (none) the run was stopped |
#'
#' PRIMA caps `fn`'s values at \eqn{10^{30}} and takes `NaN` and `NA` as
#' that cap (see [prima_minimize()]): `fval` is then the cap, and an `fn`
#' that is never below it gives `ierr` 7.
#'
#' `"ftarget_reached"` and `"terminated"` are not returned by these
#' functions, which set no target and take no callback; and an error or
#' interrupt in `fn` is raised again as [prima_minimize()] raises it, with
#' its result in the condition's `result` field. `msg` is PRIMA's message,
#' not `minqa`'s.
#'
#' @param par The starting point: a numeric vector of finite values. In
#'   `bobyqa()`, inside the bounds.
#' @param fn The objective, a function whose first argument is the vector of
#'   variables, returning one number.
#' @param lower,upper Bounds on the variables, for `bobyqa()`: one number
#'   for every variable, or one per variable; `-Inf` and `Inf` are no bound.
#' @param control A list of options by `minqa`'s names (see "Settings").
#' @param ... Further arguments to `fn`. As in `minqa`, an argument whose
#'   name begins one of the front end's own (`up` for `upper`, `con` for
#'   `control`) is taken by the front end: name it in full, or set
#'   `options(warnPartialMatchArgs = TRUE)` to be warned. The names of
#'   [prima_minimize()]'s arguments reach `fn`.
#'
#' @returns A list, as `minqa` returns (but without its class):
#'   * `par`: the best point found, without names;
#'   * `fval`: `fn` at `par`, to rounding (see `x` in [prima_minimize()]);
#'   * `feval`: the number of calls of `fn`, an integer;
#'   * `ierr`: why the run ended, an integer (see "The error code");
#'   * `msg`: PRIMA's description of why the run ended.
#'
#' @seealso [prima_minimize()], which they call; [prima_lme4_bobyqa()] for
#'   `lme4`.
#' @export
#' @examples
#' fr <- function(x) {   ## Rosenbrock Banana function
#'   100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
#' }
#' (x1 <- bobyqa(c(1, 2), fr, lower = c(0, 0), upper = c(4, 4)))
#' (x2 <- newuoa(c(1, 2), fr))
#' (x3 <- uobyqa(c(1, 2), fr))
#'
#' # Too few evaluations: ierr 1.
#' str(newuoa(c(1, 2), fr, control = list(maxfun = 50)))
bobyqa <- function(par, fn, lower = -Inf, upper = Inf, control = list(), ...) {
  zpr_minqa(
    method = "bobyqa",
    par = par,
    fn = fn,
    lower = lower,
    upper = upper,
    control = control,
    objective = function(x) fn(x, ...),
    call = zpr_user_call(sys.call(), "bobyqa", sys.function())
  )
}

#' @rdname bobyqa
#' @export
newuoa <- function(par, fn, control = list(), ...) {
  zpr_minqa(
    method = "newuoa",
    par = par,
    fn = fn,
    lower = NULL,
    upper = NULL,
    control = control,
    objective = function(x) fn(x, ...),
    call = zpr_user_call(sys.call(), "newuoa", sys.function())
  )
}

#' @rdname bobyqa
#' @export
uobyqa <- function(par, fn, control = list(), ...) {
  zpr_minqa(
    method = "uobyqa",
    par = par,
    fn = fn,
    lower = NULL,
    upper = NULL,
    control = control,
    objective = function(x) fn(x, ...),
    call = zpr_user_call(sys.call(), "uobyqa", sys.function())
  )
}

#' BOBYQA as an optimizer for lme4
#'
#' `prima_lme4_bobyqa()` lets `lme4` fit a mixed model with PRIMA's BOBYQA:
#' name it in `lmerControl()` or `glmerControl()`, with zuprima attached.
#'
#' ```
#' library(zuprima)
#' lme4::lmer(
#'   Reaction ~ Days + (Days | Subject), lme4::sleepstudy,
#'   control = lme4::lmerControl(optimizer = "prima_lme4_bobyqa")
#' )
#' ```
#'
#' Give the name, as a string, not the function: `lme4` looks it up with
#' [get()] from its own namespace, so zuprima must be attached
#' ([library()]), not only loaded. Given the function itself,
#' `lmer()` fits, but `refit()`, `bootMer()` and `summary()` of the fit
#' fail (`lme4` 2.0.6).
#'
#' It runs [bobyqa()], with `minqa`'s settings and defaults: `lme4`'s
#' `optCtrl` takes `npt`, `rhobeg`, `rhoend` and `maxfun` (see "Settings"
#' in [bobyqa()]). `lme4`'s `verbose` is not passed to it, as `lme4` warns;
#' nothing is printed during a fit. Bounds may be infinite, as they are on
#' the fixed effects in `glmer()`'s second stage.
#'
#' `conv` is [bobyqa()]'s `ierr`: 0 when the run ended normally, positive
#' otherwise, when `lme4` warns with "convergence code `conv` from
#' prima_lme4_bobyqa" and PRIMA's message.
#'
#' @inheritParams bobyqa
#' @param lower,upper Bounds on the variables, as `lme4` gives them: one
#'   number for every variable, or one per variable, possibly infinite.
#' @param control A list of options by `minqa`'s names, `lme4`'s `optCtrl`.
#'
#' @returns A list with the fields `lme4` reads:
#'   * `par`: the best point found;
#'   * `fval`: `fn` at `par`;
#'   * `feval`: the number of calls of `fn`;
#'   * `conv`: [bobyqa()]'s `ierr`, an integer, 0 on success;
#'   * `message`: PRIMA's description of why the run ended.
#'
#' @seealso [bobyqa()], which it runs.
#' @export
#' @examples
#' # As lme4 calls it:
#' fr <- function(x) 100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
#' str(prima_lme4_bobyqa(c(1, 2), fr, lower = c(0, -Inf), upper = Inf))
prima_lme4_bobyqa <- function(par, fn, lower, upper, control = list(), ...) {
  result <- zpr_minqa(
    method = "bobyqa",
    par = par,
    fn = fn,
    lower = lower,
    upper = upper,
    control = control,
    objective = function(x) fn(x, ...),
    call = zpr_user_call(sys.call(), "prima_lme4_bobyqa", sys.function()),
    name = "prima_lme4_bobyqa"
  )
  list(
    par = result$par,
    fval = result$fval,
    feval = result$feval,
    conv = result$ierr,
    message = result$msg
  )
}

# ierr from status: the table in ?bobyqa (design D23). minqa's own codes are
# 0 to 5; 6 to 9 are statuses minqa has no code for.
zpr_minqa_ierr <- c(
  small_trust_region = 0L,
  ftarget_reached = 0L,
  maxfun_reached = 1L,
  maxtr_reached = 1L,
  trust_region_subproblem_failed = 3L,
  no_space_between_bounds = 4L,
  damaging_rounding = 5L,
  nan_inf_x = 6L,
  nan_inf_f = 7L,
  nan_inf_model = 8L,
  terminated = 9L
)

# minqa's control names (minqa 1.2.8, commonArgs()); those zuprima uses
# first.
zpr_minqa_names <- c(
  "npt",
  "rhobeg",
  "rhoend",
  "maxfun",
  "iprint",
  "obstop",
  "force.start"
)

# One run of a front end: control checked, then prima_minimize()'s run with
# minqa's settings once par and the bounds are valid, then minqa's shape.
zpr_minqa <- function(
  method,
  par,
  fn,
  lower,
  upper,
  control,
  objective,
  call,
  name = method
) {
  if (!is.function(fn)) {
    zpr_invalid("`fn` must be a function.", call)
  }
  given <- zpr_minqa_control(control, name, call)
  result <- zpr_solve(
    objective = objective,
    constraints = NULL,
    x0 = par,
    method = method,
    lower = lower,
    upper = upper,
    settings = function(x0, bounds) {
      zpr_minqa_settings(given, x0, bounds, method, call)
    },
    call = call,
    x0_name = "par",
    announce_start = FALSE
  )
  list(
    par = unname(result$x),
    fval = result$value,
    feval = result$evaluations,
    ierr = zpr_minqa_ierr[[result$status]],
    msg = result$message
  )
}

# The options control gives, by minqa's names: npt, rhobeg, rhoend and
# maxfun, each NULL for its default, each checked as prima_control() checks
# it (npt once minqa's limits are applied, in zpr_minqa_settings()).
zpr_minqa_control <- function(control, name, call) {
  if (is.null(control)) {
    control <- list()
  }
  if (!is.list(control)) {
    zpr_invalid("`control` must be a list of named options.", call)
  }
  option_names <- names(control)
  if (
    length(control) > 0 &&
      (is.null(option_names) ||
        any(!nzchar(option_names)) ||
        anyDuplicated(option_names) > 0)
  ) {
    zpr_invalid("`control` must be a list of named options.", call)
  }
  unused <- setdiff(option_names, zpr_minqa_names)
  if (length(unused) > 0) {
    zpr_warn(
      "zuprima_unused_control",
      sprintf(
        "`control` has %s %s() does not use, ignored: %s.",
        if (length(unused) == 1) "an option" else "options",
        name,
        paste0("`", unused, "`", collapse = ", ")
      ),
      names = unused,
      call = call
    )
  }
  given <- control[intersect(
    option_names,
    c("npt", "rhobeg", "rhoend", "maxfun")
  )]
  # minqa takes NA as rhobeg's and rhoend's default.
  for (option in c("rhobeg", "rhoend")) {
    value <- given[[option]]
    if (length(value) == 1 && is.atomic(value) && is.na(value)) {
      given[option] <- list(NULL)
    }
  }
  given <- given[!vapply(given, is.null, logical(1))]
  npt <- given$npt
  zpr_with_call(
    {
      if (
        !is.null(npt) && !(is.numeric(npt) && length(npt) == 1 && !is.na(npt))
      ) {
        prima_control(npt = npt)
      }
      do.call(prima_control, given[setdiff(names(given), "npt")])
    },
    call
  )
  given
}

# prima_control() with minqa's settings for this par and these bounds
# (minqa 1.2.8: commonArgs(), and bobyqa()'s cut of rhobeg).
zpr_minqa_settings <- function(given, x0, bounds, method, call) {
  n <- length(x0)
  npt <- given$npt
  npt <- if (is.null(npt)) {
    n + 2
  } else {
    trunc(max(n + 2, min(npt, (n + 1) * (n + 2) / 2)))
  }
  rhobeg <- given$rhobeg
  chosen <- !is.null(rhobeg)
  if (!chosen) {
    rhobeg <- min(0.95, 0.2 * max(abs(x0)))
    if (rhobeg == 0) {
      rhobeg <- 0.95
    }
  }
  if (method == "bobyqa") {
    width <- min(bounds$upper - bounds$lower)
    if (width < 2 * rhobeg) {
      if (chosen) {
        zpr_warn(
          "zuprima_control_adjusted",
          sprintf(
            "`rhobeg` (%s) is more than half the smallest distance between the bounds; it is cut to a fifth of that (%s), as minqa cuts it.",
            zpr_num(rhobeg),
            zpr_num(0.2 * width)
          ),
          option = "rhobeg",
          given = rhobeg,
          used = 0.2 * width,
          call = call
        )
      }
      rhobeg <- 0.2 * width
    }
  }
  rhoend <- given$rhoend
  if (is.null(rhoend)) {
    rhoend <- 1e-6 * rhobeg
  }
  maxfun <- given$maxfun
  if (is.null(maxfun)) {
    # minqa's 10000, or the least the solver takes where that is more
    # (#55): UOBYQA's from n = 140, and npt + 1 for an npt of 10000 or more.
    least <- if (method == "uobyqa") (n + 1) * (n + 2) / 2 + 1 else npt + 1
    maxfun <- as.integer(min(max(10000, least), .Machine$integer.max))
  }
  zpr_with_call(
    prima_control(rhobeg = rhobeg, rhoend = rhoend, maxfun = maxfun, npt = npt),
    call
  )
}
