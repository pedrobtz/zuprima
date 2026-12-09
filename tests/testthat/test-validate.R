# Validation (design sections 4 and 9): everything PRIMA would refuse,
# revise or warn about is refused in R first, as zuprima_invalid_argument,
# before PRIMA runs; src/zpr_validate.c checks the same again.

test_that("fn must be a function", {
  expect_refused(prima_minimize("chrosen", c(1, 2), method = "bobyqa"))
  expect_refused(prima_minimize(NULL, c(1, 2), method = "bobyqa"))
})

test_that("method must be a solver this version has", {
  expect_refused(prima_minimize(never, c(1, 2)))
  expect_refused(prima_minimize(never, c(1, 2), method = NULL))
  for (method in c("newuoa", "uobyqa", "lincoa", "cobyla")) {
    expect_refused(prima_minimize(never, c(1, 2), method = method))
  }
  for (method in list(
    "BOBYQA",
    "nelder-mead",
    NA_character_,
    1,
    c("bobyqa", "bobyqa")
  )) {
    expect_refused(prima_minimize(never, c(1, 2), method = method))
  }
})

test_that("BOBYQA refuses linear and nonlinear constraints", {
  args <- list(
    A_ineq = matrix(1, 1, 2),
    b_ineq = 1,
    A_eq = matrix(1, 1, 2),
    b_eq = 1,
    nonlinear = function(x) x[[1]],
    m_nonlinear = 1
  )
  for (name in names(args)) {
    call <- c(list(never, c(1, 2), method = "bobyqa"), args[name])
    expect_refused(do.call(prima_minimize, call))
  }
})

test_that("callback is not available yet", {
  expect_refused(prima_minimize(
    never,
    c(1, 2),
    method = "bobyqa",
    callback = function(...) FALSE
  ))
})

test_that("x0 must be finite numbers, as a vector", {
  bad <- list(
    "1",
    factor(1:2),
    numeric(0),
    NULL,
    c(1, NA),
    c(1, NaN),
    c(1, Inf),
    c(-Inf, 1),
    matrix(1, 2, 1),
    list(1, 2),
    TRUE,
    1i,
    as.Date("2026-12-09")
  )
  for (x0 in bad) {
    expect_refused(prima_minimize(never, x0, method = "bobyqa"))
  }
})

test_that("bounds must be NULL, one number, or one per variable", {
  bad <- list(
    c(-1, -1),
    "-1",
    NA,
    NaN,
    c(-1, NA, -1),
    matrix(-1, 3, 1),
    list(-1),
    numeric(0),
    factor(-1)
  )
  for (lower in bad) {
    expect_refused(prima_minimize(
      never,
      c(0, 0, 0),
      method = "bobyqa",
      lower = lower
    ))
    upper <- if (is.numeric(lower)) -lower else lower
    expect_refused(prima_minimize(
      never,
      c(0, 0, 0),
      method = "bobyqa",
      upper = upper
    ))
  }
  expect_refused(prima_minimize(never, 0, method = "bobyqa", lower = Inf))
  expect_refused(prima_minimize(never, 0, method = "bobyqa", upper = -Inf))
})

test_that("infeasible bounds are refused", {
  expect_refused(prima_minimize(
    never,
    c(0, 0),
    method = "bobyqa",
    lower = c(-1, 1),
    upper = c(1, 0.5)
  ))
})

test_that("bounds closer than 2 * eps are refused, PRIMA's no space", {
  eps <- .Machine$double.eps
  expect_refused(prima_minimize(
    never,
    c(0, 1),
    method = "bobyqa",
    lower = c(-1, 1),
    upper = c(1, 1)
  ))
  # 1 + eps is 1 + 2^-52, the next double: one ulp of space.
  expect_refused(prima_minimize(
    never,
    c(0, 1),
    method = "bobyqa",
    lower = c(-1, 1),
    upper = c(1, 1 + eps)
  ))
  # 2 * eps of space is enough for PRIMA, and for zuprima.
  # The default rhobeg is then eps, so rhoend must be smaller.
  result <- prima_minimize(
    function(x) sum(x^2),
    c(0, 1),
    method = "bobyqa",
    lower = c(-1, 1),
    upper = c(1, 1 + 2 * eps),
    control = prima_control(rhoend = 0)
  ) |>
    suppressWarnings(classes = "zuprima_x0_adjusted")
  expect_identical(result$status, "small_trust_region")
})

test_that("control must come from prima_control() or name its arguments", {
  for (control in list(
    "rhoend",
    1e-6,
    list(1e-6),
    list(rhoend = 1e-6, 1),
    list(rho = 1e-6),
    list(rhoend = 1e-6, rhoend = 1e-6)
  )) {
    expect_refused(prima_minimize(
      never,
      c(0, 0),
      method = "bobyqa",
      control = control
    ))
  }
  result <- prima_minimize(
    function(x) sum(x^2),
    c(1, 1),
    method = "bobyqa",
    control = list(maxfun = 10)
  )
  expect_identical(result$evaluations, 10L)
})

test_that("prima_control() refuses what PRIMA would replace", {
  bad <- list(
    rhobeg = list(0, -1, NA, NaN, Inf, "1", c(1, 2), TRUE),
    rhoend = list(-1e-6, NA, NaN, Inf, "1e-6", NULL, c(1, 2)),
    maxfun = list(0, -1, 1.5, NA, Inf, 2^31, "100", c(10, 20)),
    ftarget = list(NA, NaN, "0", NULL, c(0, 1)),
    npt = list(0, -1, 2.5, NA, Inf, 2^31, "5", c(5, 6)),
    ctol = list(-1, NA, NaN, "0", c(0, 1)),
    history = list(NA, "yes", c(TRUE, FALSE), 1, TRUE)
  )
  for (name in names(bad)) {
    for (value in bad[[name]]) {
      expect_refused(do.call(prima_control, stats::setNames(list(value), name)))
    }
  }
})

test_that("prima_control() keeps valid options", {
  control <- prima_control(
    rhobeg = 2L,
    rhoend = 0,
    maxfun = 100,
    ftarget = Inf,
    npt = 7,
    ctol = Inf
  )
  expect_s3_class(control, "zuprima_control")
  expect_identical(control$rhobeg, 2)
  expect_identical(control$rhoend, 0)
  expect_identical(control$maxfun, 100L)
  expect_identical(control$ftarget, Inf)
  expect_identical(control$npt, 7L)
  expect_identical(control$ctol, Inf)
})

test_that("x0 outside the bounds is refused beyond rounding error", {
  eps <- .Machine$double.eps
  expect_refused(prima_minimize(
    never,
    c(0, 2.1),
    method = "bobyqa",
    lower = -2,
    upper = 2
  ))
  expect_refused(prima_minimize(
    never,
    c(-3e-16, 0),
    method = "bobyqa",
    lower = 0,
    upper = 1
  ))
  expect_refused(prima_minimize(
    never,
    c(0, 1e6 * (1 + 2 * eps)),
    method = "bobyqa",
    lower = -1e6,
    upper = 1e6
  ))
})

test_that("x0 outside the bounds by rounding error is moved in, with a warning", {
  eps <- .Machine$double.eps
  x0 <- c(a = -eps, b = 1e6 * (1 + eps), c = 0.5)
  seen <- NULL
  fn <- function(x) {
    if (is.null(seen)) {
      seen <<- x
    }
    sum(x^2)
  }
  w <- expect_warning(
    result <- prima_minimize(
      fn,
      x0,
      method = "bobyqa",
      lower = c(0, -1e6, 0),
      upper = c(1, 1e6, 1)
    ),
    class = "zuprima_x0_adjusted"
  )
  expect_s3_class(w, "zuprima_warning")
  expect_identical(w$x0, x0)
  expect_identical(w$start, c(a = 0, b = 1e6, c = 0.5))
  # PRIMA starts where the warning says.
  expect_identical(seen, w$start)
})

test_that("BOBYQA starts where R says, on random problems", {
  # The oracle is PRIMA: if R's start (zpr_bobyqa_start()) were not where
  # PRIMA starts, PRIMA would move x0 and warn "X0 is revised", and
  # src/zpr_validate.c would refuse the start as an internal error first.
  withr::local_seed(20261209)
  eps <- .Machine$double.eps
  ran <- 0
  adjusted <- 0
  for (i in seq_len(300)) {
    n <- sample(1:4, 1)
    scale <- 10^sample(-3:6, 1)
    lower <- stats::runif(n, -2, 1) * scale
    upper <- lower + stats::runif(n, 0.01, 3) * scale
    # Sometimes a rhobeg of a few rounding errors of the bounds, where
    # PRIMA's last step, onto a bound x0 "essentially equals", matters.
    rhobeg <- if (stats::runif(1) < 0.25) {
      max(1, abs(c(lower, upper))) * eps * sample(c(0.5, 1, 2, 4), 1)
    } else {
      min(upper - lower) / 2 * stats::runif(1)
    }
    # On a bound, or rhobeg / 2 or rhobeg from it, give or take a rounding
    # error or two.
    offset <- sample(c(0, 0.5, 1), n, replace = TRUE) * rhobeg
    wiggle <- sample(-2:2, n, replace = TRUE) * eps
    x0 <- ifelse(
      stats::runif(n) < 0.5,
      (upper - offset) * (1 + wiggle) + wiggle,
      (lower + offset) * (1 + wiggle) + wiggle
    )
    lower[stats::runif(n) < 0.2] <- -Inf
    control <- list(
      rhobeg = if (stats::runif(1) < 0.7) rhobeg,
      rhoend = 0,
      maxfun = n + 3
    )
    solver <- character(0)
    out <- tryCatch(
      withCallingHandlers(
        prima_minimize(
          function(x) sum(x^2),
          x0,
          method = "bobyqa",
          lower = lower,
          upper = upper,
          control = control
        ),
        zuprima_x0_adjusted = function(w) {
          adjusted <<- adjusted + 1
          invokeRestart("muffleWarning")
        },
        zuprima_solver_warning = function(w) {
          solver <<- c(solver, conditionMessage(w))
          invokeRestart("muffleWarning")
        }
      ),
      zuprima_invalid_argument = function(cnd) NULL
    )
    if (!is.null(out)) {
      ran <- ran + 1
      expect_false(any(grepl("X0 is revised", solver)))
      expect_true(all(out$x >= lower & out$x <= upper))
    }
  }
  # Not vacuous: most problems ran, and many started away from x0.
  expect_gt(ran, 150)
  expect_gt(adjusted, 50)
})

test_that("random invalid arguments are all refused before PRIMA runs", {
  withr::local_seed(4)
  valid <- list(
    x0 = c(0.5, 0.5, 0.5),
    lower = c(0, 0, 0),
    upper = c(1, 1, 1),
    rhobeg = 0.25,
    rhoend = 1e-6,
    maxfun = 100,
    npt = 7,
    ftarget = -Inf
  )
  invalid <- list(
    x0 = list(c(0.5, NA, 0.5), c(2, 0.5, 0.5), "0.5", numeric(0)),
    lower = list(c(0, 2, 0), c(0, 1, 0), c(0, 0), NA, Inf),
    upper = list(c(1, -1, 1), c(1, 0, 1), c(1, 1), NA, -Inf),
    rhobeg = list(0.6, 0.5 + 1e-15, -1, Inf),
    rhoend = list(0.3, -1, Inf),
    maxfun = list(5, 0, 2^31),
    npt = list(4, 11, 100, 0),
    ftarget = list(NA, "x")
  )
  for (i in seq_len(300)) {
    args <- valid
    broken <- sample(names(invalid), sample(1:3, 1))
    for (name in broken) {
      args[[name]] <- sample(invalid[[name]], 1)[[1]]
    }
    expect_refused(
      prima_minimize(
        never,
        args$x0,
        method = "bobyqa",
        lower = args$lower,
        upper = args$upper,
        control = list(
          rhobeg = args$rhobeg,
          rhoend = args$rhoend,
          maxfun = args$maxfun,
          npt = args$npt,
          ftarget = args$ftarget
        )
      )
    )
  }
})

test_that("the C check refuses what R's would, as an internal error", {
  ok <- list(
    fn = function(x) sum(x^2),
    algorithm = 2L,
    x0 = c(0.5, 0.5),
    names = NULL,
    lower = c(0, 0),
    upper = c(1, 1),
    rhobeg = 0.25,
    rhoend = 1e-6,
    maxfun = 100L,
    npt = 5L,
    ftarget = -Inf
  )
  call <- function(args) {
    do.call(.Call, c(list(zpr_minimize), unname(args)))
  }
  expect_null(call(ok)$invalid)
  broken <- list(
    fn = 1,
    algorithm = 1L,
    x0 = c(0.5, NA),
    names = "a",
    lower = c(0, 2),
    upper = c(1, NaN),
    rhobeg = 0.6,
    rhoend = 0.3,
    maxfun = 4L,
    npt = 3L,
    ftarget = NaN
  )
  for (name in names(broken)) {
    args <- ok
    args[name] <- list(broken[[name]])
    expect_type(call(args)$invalid, "character")
  }
  # x0 where BOBYQA would not start: closer to a bound than rhobeg.
  args <- ok
  args$x0 <- c(0.1, 0.5)
  expect_type(call(args)$invalid, "character")
  # zpr_finish() turns that answer into zuprima_internal_error.
  expect_error(
    zpr_finish(call(args), "bobyqa", NULL),
    class = "zuprima_internal_error"
  )
})
