# Helpers for test-minqa.R and test-lme4.R: the minqa front ends and the lme4
# adapter (design section 5, D23, D24).

# minqa's own examples (its help pages for bobyqa, newuoa and uobyqa, 1.2.8),
# Rosenbrock's function, whose minimum is 0 at (1, 1).
fr <- function(x) {
  100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
}

# The fields minqa returns, in its order, with their types. minqa's own ierr
# is an integer 0 or a double; zuprima's is always an integer.
minqa_fields <- c(
  par = "double",
  fval = "double",
  feval = "integer",
  ierr = "integer",
  msg = "character"
)

expect_minqa_shape <- function(result, n) {
  expect_named(result, names(minqa_fields))
  for (field in names(minqa_fields)) {
    expect_type(result[[field]], minqa_fields[[field]])
  }
  for (field in c("fval", "feval", "ierr", "msg")) {
    expect_length(result[[field]], 1)
  }
  expect_length(result$par, n)
  # minqa's par has no names, whatever par's were.
  expect_null(names(result$par))
}

# The settings minqa itself takes from par and control before it calls its
# Fortran: minqa's own commonArgs() (minqa 1.2.8, R/minqa.R), then, for
# bobyqa(), its cut of rhobeg to a fifth of the smallest bound width.
# Skipped without minqa; with minqa but no commonArgs(), an error, so that a
# minqa that renamed its internal fails the oracle rather than skipping it
# (#57).
minqa_settings <- function(par, control = list(), width = Inf, ns = NULL) {
  if (is.null(ns)) {
    skip_if_not_installed("minqa")
    ns <- asNamespace("minqa")
  }
  common <- get0("commonArgs", ns, inherits = FALSE)
  if (!is.function(common)) {
    stop(
      "minqa has no commonArgs(), the settings oracle: update minqa_settings()"
    )
  }
  ctrl <- suppressWarnings(common(par, fr, control, new.env()))
  rhobeg <- ctrl$rhobeg
  if (width < 2 * rhobeg) {
    rhobeg <- 0.2 * width
  }
  list(
    npt = ctrl$npt,
    rhobeg = rhobeg,
    rhoend = ctrl$rhoend,
    maxfun = ctrl$maxfun
  )
}

# The same run through prima_minimize(), with every setting explicit: a front
# end that passes them as said runs it step for step.
explicit_run <- function(
  method,
  par,
  fn,
  settings,
  lower = NULL,
  upper = NULL,
  history = FALSE
) {
  prima_minimize(
    fn,
    par,
    method = method,
    lower = lower,
    upper = upper,
    control = prima_control(
      rhobeg = settings$rhobeg,
      rhoend = settings$rhoend,
      maxfun = settings$maxfun,
      npt = settings$npt,
      history = history
    )
  )
}

expect_same_run <- function(ours, explicit, label = "") {
  expect_identical(ours$par, unname(explicit$x), label = label)
  expect_identical(ours$fval, explicit$value, label = label)
  expect_identical(ours$feval, explicit$evaluations, label = label)
}

# A front end by name, with bounds only where it takes them.
front_end <- function(method, par, fn, ..., lower = 0, upper = 4) {
  switch(
    method,
    bobyqa = bobyqa(par, fn, lower = lower, upper = upper, ...),
    newuoa = newuoa(par, fn, ...),
    uobyqa = uobyqa(par, fn, ...)
  )
}

minqa_methods <- c("bobyqa", "newuoa", "uobyqa")

# The ierr each status becomes: the table in ?bobyqa and design D23,
# transcribed. minqa's own codes (its R/minqa.R): 0 a normal exit, 1 the
# evaluations exhausted, 2 npt out of range, 3 a trust-region step that
# failed to reduce the model, 4 bounds closer than 2 * rhobeg, 5 too much
# cancellation in a denominator.
ierr_table <- c(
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
