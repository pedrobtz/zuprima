# PRIMA's warning sites that BOBYQA can reach (design D16). zuprima pre-empts
# each one it can predict, as an error or as zuprima_x0_adjusted, and
# signals the rest after the run as zuprima_solver_warning. Each test gives
# the input that triggers the site in PRIMA itself, which ctest/prima-test.c
# ("warning sites") shows PRIMA warning about, and what R does with it.
#
# Not reachable through BOBYQA's C interface, which zuprima always calls
# with IPRINT 0 and no MAXHIST, history, ETA, GAMMA, MAXFILT, CTOL or
# CWEIGHT: preproc.f90:147 (IPRINT), 185 (MAXHIST), 231-236 (MAXFILT),
# 250-281 (ETA1, ETA2, GAMMA1, GAMMA2), 408 (CWEIGHT) and bobyqa.f90:490
# (history); debug.f90:83 only fires in PRIMA's debugging builds.

test_that("preproc.f90:177, MAXFUN below n + 3, is refused", {
  expect_error(
    prima_minimize(
      sphere,
      c(0, 0),
      method = "bobyqa",
      control = prima_control(maxfun = 4)
    ),
    class = "zuprima_invalid_argument"
  )
})

test_that("preproc.f90:200, NPT out of range, is refused", {
  expect_error(
    prima_minimize(
      sphere,
      c(0, 0),
      method = "bobyqa",
      control = prima_control(npt = 3)
    ),
    class = "zuprima_invalid_argument"
  )
})

test_that("preproc.f90:306, RHOBEG above half the smallest width, is refused", {
  expect_error(
    prima_minimize(
      sphere,
      c(0.5, 0.5),
      method = "bobyqa",
      lower = 0,
      upper = 1,
      control = prima_control(rhobeg = 0.75)
    ),
    class = "zuprima_invalid_argument"
  )
})

test_that("preproc.f90:320, RHOBEG not positive and finite, is refused", {
  for (rhobeg in list(0, -0.1, Inf, NaN)) {
    expect_error(
      prima_control(rhobeg = rhobeg),
      class = "zuprima_invalid_argument"
    )
  }
})

test_that("preproc.f90:326, RHOEND outside [0, RHOBEG], is refused", {
  for (rhoend in list(-1e-6, Inf, NaN)) {
    expect_error(
      prima_control(rhoend = rhoend),
      class = "zuprima_invalid_argument"
    )
  }
  expect_error(
    prima_minimize(
      sphere,
      c(0, 0),
      method = "bobyqa",
      control = prima_control(rhobeg = 0.1, rhoend = 0.2)
    ),
    class = "zuprima_invalid_argument"
  )
})

test_that("preproc.f90:362, X0 revised, is zuprima_x0_adjusted, and PRIMA is silent", {
  seen <- NULL
  fn <- function(x) {
    if (is.null(seen)) {
      seen <<- x
    }
    sphere(x)
  }
  # 0.1 is within rhobeg / 2 of 0 and goes onto it; 0.8 is within rhobeg
  # of 1 and goes to 1 - rhobeg.
  w <- expect_warning(
    prima_minimize(
      fn,
      c(0.1, 0.8),
      method = "bobyqa",
      lower = 0,
      upper = 1,
      control = prima_control(rhobeg = 0.25)
    ),
    class = "zuprima_x0_adjusted"
  )
  expect_identical(w$x0, c(0.1, 0.8))
  expect_identical(w$start, c(0, 0.75))
  expect_identical(seen, c(0, 0.75))
  # The only warning: PRIMA had nothing to revise.
  expect_no_warning(
    prima_minimize(
      fn,
      c(0.1, 0.8),
      method = "bobyqa",
      lower = 0,
      upper = 1,
      control = prima_control(rhobeg = 0.25)
    ) |>
      suppressWarnings(classes = "zuprima_x0_adjusted")
  )
})

test_that("preproc.f90:378, RHOBEG revised for rounding, is zuprima_solver_warning", {
  # 1e6 + 0.2 rounds to 0.19999999995343387 above 1e6: PRIMA shrinks RHOBEG
  # to that distance, and says so.
  warnings <- list()
  result <- withCallingHandlers(
    prima_minimize(
      sphere,
      1e6 + 0.2,
      method = "bobyqa",
      lower = 1e6,
      upper = 1e6 + 1,
      control = prima_control(rhobeg = 0.2)
    ),
    warning = function(w) {
      warnings[[length(warnings) + 1]] <<- w
      invokeRestart("muffleWarning")
    }
  )
  expect_length(warnings, 1)
  w <- warnings[[1]]
  expect_s3_class(w, "zuprima_solver_warning")
  expect_s3_class(w, "zuprima_warning")
  expect_identical(w$solver, "bobyqa")
  expect_match(w$message, "RHOBEG is revised", fixed = TRUE)
  expect_identical(w$message, conditionMessage(w))
  # The run itself is not affected.
  expect_identical(result$status, "small_trust_region")
})

test_that("preproc.f90:396, CTOL negative or NaN, is refused", {
  for (ctol in list(-1e-8, NaN)) {
    expect_error(
      prima_control(ctol = ctol),
      class = "zuprima_invalid_argument"
    )
  }
})

test_that("bobyqa.f90:311, no space between the bounds, is refused", {
  expect_error(
    prima_minimize(
      sphere,
      c(0, 1),
      method = "bobyqa",
      lower = c(-1, 1),
      upper = c(1, 1)
    ),
    class = "zuprima_invalid_argument"
  )
})

test_that("a run's PRIMA warnings are its own, not a nested run's", {
  inner_warnings <- 0L
  outer_warnings <- 0L
  withCallingHandlers(
    prima_minimize(
      function(x) {
        withCallingHandlers(
          prima_minimize(
            sphere,
            1e6 + 0.2,
            method = "bobyqa",
            lower = 1e6,
            upper = 1e6 + 1,
            control = prima_control(rhobeg = 0.2, maxfun = 10)
          ),
          zuprima_solver_warning = function(w) {
            inner_warnings <<- inner_warnings + 1L
            invokeRestart("muffleWarning")
          }
        )
        sphere(x)
      },
      c(0, 0),
      method = "bobyqa",
      control = prima_control(maxfun = 8)
    ),
    zuprima_solver_warning = function(w) {
      outer_warnings <<- outer_warnings + 1L
      invokeRestart("muffleWarning")
    }
  )
  expect_identical(inner_warnings, 8L)
  expect_identical(outer_warnings, 0L)
})
