# Helpers for the tests of prima_minimize(): objectives, logs and
# expectations shared by test-evaluate.R, test-validate.R, test-limits.R
# and test-warnings.R.

# No run's context or record left current (src/zpr_run.c): after a run,
# however it ended, as before it. A non-local exit that unwound through
# PRIMA's frames would skip their restoration and leave both set.
expect_no_run_left <- function() {
  expect_identical(
    .Call(zpr_run_state),
    c(FALSE, FALSE),
    label = "the current run and record"
  )
}

# fn with a log of every call: the points and what was returned.
logged <- function(fn) {
  log <- new.env()
  log$x <- list()
  log$f <- list()
  wrapper <- function(x, ...) {
    log$x[[length(log$x) + 1]] <- x
    value <- fn(x, ...)
    log$f[[length(log$f) + 1]] <- value
    value
  }
  list(fn = wrapper, log = log)
}

# fn that fails the test if PRIMA ever calls it.
never <- function(x) {
  fail("fn was called")
  0
}

# Refused in R, before PRIMA runs: the condition's class is the oracle, and
# the condition is returned for tests that read its message or call. Caught
# by tryCatch() and checked as a class: expect_error(class =) costs about
# 6 ms a call, which the tests of random arguments multiply by hundreds
# (the CRAN suite's budget is 15 s, design section 13). Any other error is
# not caught, so it ends the test as it does under expect_error().
invalid_refusal <- function(expr) {
  cnd <- tryCatch(expr, zuprima_invalid_argument = function(cnd) cnd)
  expect_s3_class(cnd, "zuprima_invalid_argument")
  invisible(cnd)
}

expect_refused <- function(expr) {
  invalid_refusal(expr)
  invisible()
}

# A quadratic with its minimum, 0, at 0.25 in every coordinate.
sphere <- function(x) sum((x - 0.25)^2)

run_npt <- function(npt, n = 3) {
  prima_minimize(
    sphere,
    rep(0.5, n),
    method = "bobyqa",
    lower = -1,
    upper = 1,
    control = prima_control(npt = npt)
  )
}

run_rhobeg <- function(rhobeg) {
  # The smallest width is 1, so half of it is 0.5.
  prima_minimize(
    sphere,
    c(0.5, 0.5),
    method = "bobyqa",
    lower = c(0, -1),
    upper = c(1, 1),
    control = prima_control(rhobeg = rhobeg)
  )
}

# The arguments of .Call(zpr_minimize, ...), in order, as R/prima.R passes
# them for a two-variable problem; any of them replaced by name.
c_args <- function(...) {
  args <- list(
    fn = function(x) sum(x^2),
    nonlinear = NULL,
    algorithm = 2L,
    x0 = c(0.5, 0.5),
    names = NULL,
    lower = NULL,
    upper = NULL,
    A_ineq = NULL,
    b_ineq = NULL,
    A_eq = NULL,
    b_eq = NULL,
    m_nonlinear = NULL,
    rhobeg = 0.25,
    rhoend = 1e-6,
    maxfun = 100L,
    npt = 0L,
    ftarget = -Inf,
    ctol = sqrt(.Machine$double.eps),
    callback = NULL,
    history = FALSE
  )
  given <- list(...)
  args[names(given)] <- given
  args
}

call_minimize <- function(args) {
  do.call(.Call, c(list(zpr_minimize), unname(args)))
}

# The points fn is called at, in order, for a short run.
first_points <- function(method, x0, ..., control = list()) {
  seen <- list()
  prima_minimize(
    function(x) {
      seen[[length(seen) + 1]] <<- x
      sphere(x)
    },
    x0,
    method = method,
    ...,
    control = control
  )
  seen
}

# Each solver's least maxfun for n variables (preproc.f90).
min_maxfun <- function(method, n) {
  switch(
    method,
    uobyqa = (n + 1) * (n + 2) / 2 + 1,
    cobyla = n + 2,
    n + 3
  )
}

# What PRIMA's patched errstop() or warning() records, `count` times, into
# the current run's record when called from inside fn: the same C entry
# points the Fortran calls (src/zpr_prima_hooks.c), for reports no input
# R lets through can make PRIMA give.
prima_report <- function(kind, srname, message, count = 1L) {
  .Call(zpr_prima_test_report, kind, srname, message, as.integer(count))
}
