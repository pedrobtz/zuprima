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

# Refused in R, before PRIMA runs.
expect_refused <- function(expr) {
  expect_error(expr, class = "zuprima_invalid_argument")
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
