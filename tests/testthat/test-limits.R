# Limits (design section 10, assurance.md): each one at, just inside and
# just outside its threshold. PRIMA's own limits are in preproc.f90; past
# them PRIMA would replace the value with a warning, zuprima refuses it.

test_that("npt runs from n + 2 to (n + 1)(n + 2) / 2", {
  n <- 3
  expect_error(run_npt(n + 1), class = "zuprima_invalid_argument")
  for (npt in c(n + 2, (n + 1) * (n + 2) / 2)) {
    result <- expect_no_warning(run_npt(npt))
    expect_identical(result$status, "small_trust_region", label = npt)
    expect_lte(max(abs(result$x - 0.25)), 1e-3)
  }
  expect_error(
    run_npt((n + 1) * (n + 2) / 2 + 1),
    class = "zuprima_invalid_argument"
  )
})

test_that("npt must be less than maxfun", {
  expect_error(
    prima_minimize(
      sphere,
      c(0.5, 0.5),
      method = "bobyqa",
      control = prima_control(maxfun = 6, npt = 6)
    ),
    class = "zuprima_invalid_argument"
  )
  result <- prima_minimize(
    sphere,
    c(0.5, 0.5),
    method = "bobyqa",
    control = prima_control(maxfun = 6, npt = 5)
  )
  expect_identical(result$evaluations, 6L)
})

test_that("rhobeg runs up to half the smallest distance between bounds", {
  for (rhobeg in c(0.5, 0.5 - 2^-54)) {
    result <- expect_no_warning(run_rhobeg(rhobeg))
    expect_identical(result$status, "small_trust_region")
  }
  # 0.5 + 2^-53 is the next double above 0.5.
  expect_error(run_rhobeg(0.5 + 2^-53), class = "zuprima_invalid_argument")
})

test_that("the default rhobeg is a quarter of the smallest width, at most 1", {
  first <- function(lower, upper) {
    seen <- list()
    prima_minimize(
      function(x) {
        seen[[length(seen) + 1]] <<- x
        sphere(x)
      },
      c(0.5, 0.5),
      method = "bobyqa",
      lower = lower,
      upper = upper,
      control = prima_control(maxfun = 5)
    )
    # BOBYQA's second point is x0 + rhobeg along the first coordinate.
    seen[[2]][[1]] - seen[[1]][[1]]
  }
  expect_identical(first(c(0, -10), c(1, 10)), 0.25)
  expect_identical(first(-10, 10), 1)
})

test_that("rhoend runs from 0 to rhobeg", {
  for (rhoend in c(0, 0.25)) {
    result <- prima_minimize(
      sphere,
      c(0.5, 0.5),
      method = "bobyqa",
      control = prima_control(rhobeg = 0.25, rhoend = rhoend)
    )
    expect_true(result$status %in% c("small_trust_region"), label = rhoend)
  }
  expect_error(
    prima_minimize(
      sphere,
      c(0.5, 0.5),
      method = "bobyqa",
      control = prima_control(rhobeg = 0.25, rhoend = 0.25 + 2^-54)
    ),
    class = "zuprima_invalid_argument"
  )
})

test_that("maxfun runs from n + 3, and the run stops exactly there", {
  n <- 4
  expect_error(
    prima_minimize(
      chrosen,
      rep(-1, n),
      method = "bobyqa",
      control = prima_control(maxfun = n + 2)
    ),
    class = "zuprima_invalid_argument"
  )
  for (maxfun in c(n + 3, 50)) {
    calls <- 0L
    result <- prima_minimize(
      function(x) {
        calls <<- calls + 1L
        chrosen(x)
      },
      rep(-1, n),
      method = "bobyqa",
      control = prima_control(maxfun = maxfun)
    )
    expect_identical(result$status, "maxfun_reached", label = maxfun)
    expect_identical(result$evaluations, as.integer(maxfun))
    expect_identical(calls, as.integer(maxfun))
    expect_false(result$success)
  }
})

test_that("the defaults are PRIMA's: maxfun 500 n, npt 2 n + 1", {
  # preproc.f90 and bobyqa.f90: MAXFUN_DIM_DFT * N, and NPT = 2N + 1 or
  # MAXFUN - 1 if that is smaller.
  bounds <- zpr_bounds(NULL, NULL, 3, NULL)
  options <- zpr_options(prima_control(), 3, bounds, NULL)
  expect_identical(options$maxfun, 1500L)
  expect_identical(options$npt, 7L)
  expect_identical(options$rhobeg, 1)
  expect_identical(options$rhoend, 1e-6)
  expect_identical(options$ftarget, -Inf)
  options <- zpr_options(prima_control(maxfun = 6), 3, bounds, NULL)
  expect_identical(options$npt, 5L)
})

test_that("ftarget ends the run once fn is at most ftarget", {
  result <- prima_minimize(
    sphere,
    c(0.5, 0.5),
    method = "bobyqa",
    control = prima_control(ftarget = 0.01)
  )
  expect_identical(result$status, "ftarget_reached")
  expect_lte(result$value, 0.01)
  expect_true(result$success)
})

test_that("more than 2000 variables warns, 2000 does not", {
  # An npt of 1 is refused after the size is checked, so nothing runs.
  expect_no_warning(
    expect_error(
      prima_minimize(
        sphere,
        rep(0, 2000),
        method = "bobyqa",
        control = list(npt = 1)
      ),
      class = "zuprima_invalid_argument"
    )
  )
  w <- expect_warning(
    expect_error(
      prima_minimize(
        sphere,
        rep(0, 2001),
        method = "bobyqa",
        control = list(npt = 1)
      ),
      class = "zuprima_invalid_argument"
    ),
    class = "zuprima_large_problem"
  )
  expect_s3_class(w, "zuprima_warning")
  expect_identical(w$n, 2001L)
})

test_that("more than 46339 variables is refused", {
  # (n + 1)(n + 2) overflows PRIMA's 32-bit integers from n = 46340.
  expect_lte((46339 + 1) * (46339 + 2), .Machine$integer.max)
  expect_gt((46340 + 1) * (46340 + 2), .Machine$integer.max)
  # Refused for its size, before the large-problem warning.
  expect_no_warning(
    expect_error(
      prima_minimize(sphere, rep(0, 46340), method = "bobyqa"),
      class = "zuprima_invalid_argument"
    )
  )
  # Past the size check, to the warning; an npt of 1 stops it there.
  expect_warning(
    expect_error(
      prima_minimize(
        sphere,
        rep(0, 46339),
        method = "bobyqa",
        control = list(npt = 1)
      ),
      class = "zuprima_invalid_argument"
    ),
    class = "zuprima_large_problem"
  )
})
