# One message of each of zuprima's condition classes (design section 9),
# with the call it names (#52, #28, #38): the wording is reviewed in
# _snaps/conditions.md. cran = TRUE: the CI legs do not set NOT_CRAN, and
# the messages are the same on every platform (numbers through sprintf(),
# byte counts from the estimate's arithmetic).

test_that("zuprima_invalid_argument names the call as written", {
  f <- function(x) sum((x - 0.5)^2)
  expect_snapshot(cran = TRUE, error = TRUE, {
    prima_minimize(f, c(0, 0), control = list(maxfun = 0))
    prima_minimize(f, c(0.5, 0.5), control = prima_control)
    prima_minimize(f, c(0, 0), lower = c(1, 0), upper = c(0, 1))
    prima_minimize(f, "a")
    prima_minimize(f, c(0, 0), method = "simplex")
    prima_minimize(f, c(0, 0), A_ineq = matrix(1e154, 1, 2), b_ineq = 1)
    do.call(prima_minimize, list(f, c(0, 0), control = list(maxfun = 0)))
    bobyqa(c(1, 2), f, control = list(maxfun = "many"))
  })
})

test_that("zuprima_invalid_value says what fn and nonlinear returned", {
  expect_snapshot(cran = TRUE, error = TRUE, {
    prima_minimize(function(x) "a", c(0, 0))
    prima_minimize(
      function(x) sum(x^2),
      c(0, 0),
      nonlinear = function(x) if (all(x == 0)) 1 else c(1, 2)
    )
  })
})

test_that("zuprima_cannot_allocate gives the bytes asked for", {
  local_memory_limit(1000)
  expect_snapshot(cran = TRUE, error = TRUE, {
    prima_minimize(function(x) sum(x^2), c(1, 1))
  })
  .Call(zpr_memory_test_limit, Inf)
  # Less than the first 64 rows of n + 2 doubles.
  local_history_limit(64 * 4 * 8 - 1)
  expect_snapshot(cran = TRUE, error = TRUE, {
    prima_minimize(
      function(x) sum(x^2),
      c(1, 1),
      control = prima_control(history = TRUE)
    )
  })
})

test_that("zuprima_internal_error says what PRIMA reported", {
  fn <- function(x) {
    if (identical(x, c(1, 1))) {
      prima_report("errstop", "NEWUOA", "VALIDATE: X is finite")
    }
    sum(x^2)
  }
  expect_snapshot(cran = TRUE, error = TRUE, {
    prima_minimize(fn, c(1, 1), control = list(maxfun = 10))
  })
})

test_that("each warning reads as it should", {
  fr <- function(x) 100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
  warned <- function(count) {
    function(x) {
      if (identical(x, c(1, 1))) {
        prima_report("warning", "NEWUOA", "warned", count)
      }
      sum(x^2)
    }
  }
  # Only the warning after the 32 PRIMA's record keeps (#38).
  overflow <- function(count) {
    withCallingHandlers(
      invisible(prima_minimize(warned(count), c(1, 1), control = list(maxfun = 10))),
      zuprima_solver_warning = function(w) {
        if (!startsWith(conditionMessage(w), "PRIMA gave")) {
          invokeRestart("muffleWarning")
        }
      }
    )
  }
  expect_snapshot(cran = TRUE, {
    x <- prima_minimize(
      function(x) sum((x - 1e6)^2),
      1e6 + 0.2,
      lower = 1e6,
      upper = 1e6 + 1,
      control = prima_control(rhobeg = 0.2)
    )
    overflow(33)
    overflow(34)
    x <- prima_minimize(fr, c(0.1, 1), lower = c(0, 0), upper = c(4, 4))
    x <- bobyqa(c(1, 1), fr, lower = 0, upper = 2, control = list(rhobeg = 1.5))
    x <- bobyqa(c(1, 2), fr, lower = 0, upper = 4, control = list(trace = 1))
    x <- do.call(
      prima_lme4_bobyqa,
      list(fn = fr, par = c(1, 2), lower = 0, upper = 4, control = list(trace = 1))
    )
  })
  expect_snapshot(cran = TRUE, error = TRUE, {
    prima_minimize(fr, rep(0, 2001), lower = 1, upper = 0)
  })
})
