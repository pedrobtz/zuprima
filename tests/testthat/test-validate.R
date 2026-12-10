# Validation (design sections 4 and 9): everything PRIMA would refuse,
# revise or warn about is refused in R first, as zuprima_invalid_argument,
# before PRIMA runs; src/zpr_validate.c checks the same again.

test_that(
  "fn must be a function",
  quick_expectations({
    expect_refused(prima_minimize("chrosen", c(1, 2), method = "bobyqa"))
    expect_refused(prima_minimize(NULL, c(1, 2), method = "bobyqa"))
  })
)

test_that(
  "method must be NULL or one of the five solvers",
  quick_expectations({
    for (method in list(
      "BOBYQA",
      "nelder-mead",
      NA_character_,
      1,
      c("bobyqa", "bobyqa"),
      character(0),
      TRUE
    )) {
      expect_refused(prima_minimize(never, c(1, 2), method = method))
    }
  })
)

test_that(
  "BOBYQA refuses linear and nonlinear constraints",
  quick_expectations({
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
)

test_that(
  "linear constraints must be finite matrices with one column per variable",
  quick_expectations({
    for (kind in c("ineq", "eq")) {
      A <- paste0("A_", kind)
      b <- paste0("b_", kind)
      refuse <- function(A_value, b_value) {
        args <- list(never, c(0, 0))
        args[A] <- list(A_value)
        args[b] <- list(b_value)
        expect_refused(do.call(prima_minimize, args))
      }
      one <- matrix(1, 1, 2)
      # A without b, b without A.
      refuse(one, NULL)
      refuse(NULL, 1)
      # A: not a numeric matrix, the wrong number of columns, no rows, or
      # not finite.
      for (bad in list(
        c(1, 1),
        matrix("1", 1, 2),
        matrix(TRUE, 1, 2),
        matrix(1, 1, 3),
        matrix(1, 1, 1),
        matrix(0, 0, 2),
        matrix(c(1, NA), 1),
        matrix(c(1, NaN), 1),
        matrix(c(1, Inf), 1),
        matrix(c(-Inf, 1), 1),
        list(1, 1),
        data.frame(a = 1, b = 1)
      )) {
        refuse(bad, 1)
      }
      # b: one number per row of A, finite.
      for (bad in list(
        c(1, 1),
        numeric(0),
        NA,
        NaN,
        Inf,
        -Inf,
        "1",
        TRUE,
        matrix(1, 1, 1),
        list(1)
      )) {
        refuse(one, bad)
      }
    }
  })
)

test_that(
  "an integer matrix and integer right-hand sides are numbers",
  quick_expectations({
    result <- prima_minimize(
      sphere,
      c(0, 0),
      A_ineq = matrix(1L, 1, 2),
      b_ineq = 1L,
      A_eq = matrix(c(1L, -1L), 1),
      b_eq = 0L,
      control = list(maxfun = 30)
    )
    expect_identical(result$method, "lincoa")
    expect_lte(abs(result$x[[1]] - result$x[[2]]), 1e-8)
    # The same run as with doubles.
    doubles <- prima_minimize(
      sphere,
      c(0, 0),
      A_ineq = matrix(1, 1, 2),
      b_ineq = 1,
      A_eq = matrix(c(1, -1), 1),
      b_eq = 0,
      control = list(maxfun = 30)
    )
    expect_identical(result, doubles)
  })
)

test_that(
  "nonlinear must be a function, and m_nonlinear a count to go with it",
  quick_expectations({
    for (bad in list(1, "ball", list(ball), TRUE)) {
      expect_refused(prima_minimize(never, c(0, 0), nonlinear = bad))
    }
    for (bad in list(
      -1,
      1.5,
      NA,
      NA_integer_,
      NaN,
      Inf,
      .Machine$integer.max + 1,
      "1",
      c(1, 2),
      numeric(0),
      TRUE
    )) {
      expect_refused(prima_minimize(
        never,
        c(0, 0),
        nonlinear = ball,
        m_nonlinear = bad
      ))
    }
    # m_nonlinear without nonlinear.
    expect_refused(prima_minimize(never, c(0, 0), m_nonlinear = 1))
    expect_refused(prima_minimize(
      never,
      c(0, 0),
      method = "cobyla",
      m_nonlinear = 0
    ))
  })
)

test_that(
  "m_nonlinear takes every count R can hold, up to .Machine$integer.max",
  quick_expectations({
    # Accepted as an argument; the first evaluation, which would check it
    # against what nonlinear returns, fails first.
    for (m in c(0, 1, .Machine$integer.max - 1, .Machine$integer.max)) {
      err <- expect_error(
        prima_minimize(
          function(x) stop("evaluated"),
          c(0, 0),
          nonlinear = ball,
          m_nonlinear = m
        ),
        "evaluated"
      )
      expect_identical(err$result$evaluations, 1L)
    }
  })
)

test_that(
  "x0 must be finite numbers, as a vector",
  quick_expectations({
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
)

test_that(
  "bounds must be NULL, one number, or one per variable",
  quick_expectations({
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
)

test_that(
  "infeasible bounds are refused",
  quick_expectations({
    expect_refused(prima_minimize(
      never,
      c(0, 0),
      method = "bobyqa",
      lower = c(-1, 1),
      upper = c(1, 0.5)
    ))
  })
)

test_that(
  "bounds closer than 2 * eps are refused, PRIMA's no space",
  quick_expectations({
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
)

test_that(
  "control must come from prima_control() or name its arguments",
  quick_expectations({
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
)

test_that(
  "prima_control() refuses what PRIMA would replace",
  quick_expectations({
    bad <- list(
      rhobeg = list(0, -1, NA, NaN, Inf, "1", c(1, 2), TRUE),
      rhoend = list(-1e-6, NA, NaN, Inf, "1e-6", c(1, 2)),
      maxfun = list(0, -1, 1.5, NA, Inf, 2^31, "100", c(10, 20)),
      ftarget = list(NA, NaN, "0", NULL, c(0, 1)),
      npt = list(0, -1, 2.5, NA, Inf, 2^31, "5", c(5, 6)),
      ctol = list(-1, NA, NaN, "0", c(0, 1)),
      history = list(
        NA,
        "yes",
        c(TRUE, FALSE),
        logical(0),
        1,
        NULL,
        NA_integer_,
        list(TRUE)
      )
    )
    for (name in names(bad)) {
      for (value in bad[[name]]) {
        expect_refused(do.call(
          prima_control,
          stats::setNames(list(value), name)
        ))
      }
    }
  })
)

test_that(
  "prima_control() keeps valid options",
  quick_expectations({
    control <- prima_control(
      rhobeg = 2L,
      rhoend = 0,
      maxfun = 100,
      ftarget = Inf,
      npt = 7,
      ctol = Inf,
      history = TRUE
    )
    expect_s3_class(control, "zuprima_control")
    expect_identical(control$rhobeg, 2)
    expect_identical(control$rhoend, 0)
    expect_identical(control$maxfun, 100L)
    expect_identical(control$ftarget, Inf)
    expect_identical(control$npt, 7L)
    expect_identical(control$ctol, Inf)
    expect_identical(control$history, TRUE)
  })
)

test_that(
  "x0 outside the bounds is refused beyond rounding error",
  quick_expectations({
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
)

test_that(
  "LINCOA and COBYLA refuse x0 outside the bounds too, and take it at rounding error",
  quick_expectations({
    eps <- .Machine$double.eps
    for (method in c("lincoa", "cobyla")) {
      expect_refused(prima_minimize(
        never,
        c(-3e-16, 0.5),
        method = method,
        lower = 0,
        upper = 1
      ))
      first <- NULL
      result <- prima_minimize(
        function(x) {
          if (is.null(first)) {
            first <<- x
          }
          sum(x^2)
        },
        c(-eps, 0.5),
        method = method,
        lower = 0,
        upper = 1,
        control = list(maxfun = 20)
      )
      # Neither moves x0: LINCOA and COBYLA start where they are told.
      expect_identical(first, c(-eps, 0.5), label = method)

      # The tolerance is eps times the bound, or times 1 below 1: at it,
      # taken; one rounding error past it, refused. LINCOA, which takes the
      # bounds as linear constraints, warns that x0 = 1e6 (1 + eps) is
      # outside one by more than 1e-6 rhoend (lincoa.f90:768).
      run <- function(x0, lower, upper) {
        prima_minimize(
          sphere,
          x0,
          method = method,
          lower = lower,
          upper = upper,
          control = list(maxfun = 10)
        ) |>
          suppressWarnings(classes = "zuprima_solver_warning")
      }
      expect_identical(run(c(0.5, 1 + eps), 0, 1)$evaluations, 10L)
      expect_refused(run(c(0.5, 1 + 2 * eps), 0, 1))
      expect_identical(run(c(1e6 * (1 + eps), 0), -1e6, 1e6)$evaluations, 10L)
      expect_refused(run(c(1e6 * (1 + 2 * eps), 0), -1e6, 1e6))
      expect_identical(run(c(-1e6 * (1 + eps), 0), -1e6, 1e6)$evaluations, 10L)
      expect_refused(run(c(-1e6 * (1 + 2 * eps), 0), -1e6, 1e6))
    }
  })
)

test_that(
  "x0 outside the bounds by rounding error is moved in, with a warning",
  quick_expectations({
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
)

test_that(
  "BOBYQA starts where R says, on random problems",
  quick_expectations({
    # The oracle is PRIMA: if R's start (zpr_bobyqa_start()) were not where
    # PRIMA starts, PRIMA would move x0 and warn "X0 is revised", and
    # src/zpr_validate.c would refuse the start as an internal error first.
    withr::local_seed(20261209)
    eps <- .Machine$double.eps
    ran <- 0
    adjusted <- 0
    draws <- cases(40, 300)
    for (i in seq_len(draws)) {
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
    expect_gt(ran, draws / 2)
    expect_gt(adjusted, draws / 6)
  })
)

test_that(
  "random invalid arguments are all refused before PRIMA runs",
  quick_expectations({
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
    for (i in seq_len(cases(100, 300))) {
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
)

test_that(
  "random invalid constraints are all refused before PRIMA runs",
  quick_expectations({
    withr::local_seed(5)
    valid <- list(
      x0 = c(0.5, 0.5),
      lower = 0,
      upper = 1,
      A_ineq = matrix(1, 1, 2),
      b_ineq = 2,
      A_eq = matrix(c(1, -1), 1),
      b_eq = 0,
      nonlinear = function(x) sum(x^2) - 1,
      m_nonlinear = 1,
      maxfun = 100,
      ctol = 1e-8
    )
    invalid <- list(
      lower = list(2, c(0, NA)),
      A_ineq = list(matrix(0, 1, 2), matrix(1, 1, 3), matrix(NA_real_, 1, 2)),
      b_ineq = list(c(1, 2), Inf, "2"),
      A_eq = list(matrix(0, 1, 2), c(1, -1), matrix(Inf, 1, 2)),
      b_eq = list(NA, numeric(0)),
      nonlinear = list("f", 1),
      m_nonlinear = list(-1, 0.5, Inf, .Machine$integer.max + 1),
      maxfun = list(3, 0, 2^31),
      ctol = list(-1, NaN)
    )
    for (i in seq_len(cases(50, 100))) {
      method <- sample(list(NULL, "lincoa", "cobyla"), 1)[[1]]
      args <- valid
      if (!identical(method, "cobyla")) {
        args$nonlinear <- NULL
        args$m_nonlinear <- NULL
      }
      broken <- sample(names(invalid), sample(1:3, 1))
      for (name in broken) {
        args[[name]] <- sample(invalid[[name]], 1)[[1]]
      }
      expect_refused(
        prima_minimize(
          never,
          args$x0,
          method = method,
          lower = args$lower,
          upper = args$upper,
          A_ineq = args$A_ineq,
          b_ineq = args$b_ineq,
          A_eq = args$A_eq,
          b_eq = args$b_eq,
          nonlinear = args$nonlinear,
          m_nonlinear = args$m_nonlinear,
          control = list(maxfun = args$maxfun, ctol = args$ctol)
        )
      )
    }
  })
)

test_that(
  "the C check refuses what R's would, as an internal error",
  quick_expectations({
    # What R/prima.R passes for each solver: A as t(A), npt 0 for UOBYQA and
    # COBYLA, which take none, bounds only for the solvers that take them.
    ok <- list(
      bobyqa = c_args(
        algorithm = 2L,
        lower = c(0, 0),
        upper = c(1, 1),
        rhobeg = 0.25,
        npt = 5L
      ),
      newuoa = c_args(algorithm = 1L, npt = 5L),
      uobyqa = c_args(algorithm = 0L, maxfun = 7L),
      lincoa = c_args(
        algorithm = 3L,
        lower = c(-Inf, 0),
        upper = c(Inf, 1),
        A_ineq = c(1, 1, 1, 0),
        b_ineq = c(2, 1),
        A_eq = c(1, -1),
        b_eq = 0,
        npt = 5L
      ),
      cobyla = c_args(
        algorithm = 4L,
        nonlinear = function(x) sum(x^2) - 1,
        m_nonlinear = 1L,
        lower = c(0, 0),
        upper = c(1, 1),
        A_ineq = c(1, 1),
        b_ineq = 2,
        maxfun = 4L
      )
    )
    for (method in names(ok)) {
      expect_null(call_minimize(ok[[method]])$invalid, label = method)
    }
    # Rows whose squares are just inside the largest double (#43).
    for (row in list(c(1.3e154, 0), c(9e153, 9e153))) {
      args <- ok$lincoa
      args$A_ineq <- c(1, 1, row)
      args$maxfun <- 20L
      expect_null(call_minimize(args)$invalid, label = deparse(row))
    }
    # Each a change that makes the arguments invalid for every solver...
    common <- list(
      list(fn = 1),
      list(nonlinear = 1),
      list(algorithm = 5L),
      list(algorithm = 2),
      list(algorithm = NA_integer_),
      list(x0 = c(0.5, NA)),
      list(x0 = c(1L, 1L)),
      list(x0 = numeric(0)),
      list(x0 = rep(0.5, 46340)),
      list(names = "a"),
      list(names = 1:2),
      list(m_nonlinear = -1L),
      list(m_nonlinear = NA_integer_),
      list(m_nonlinear = 1),
      list(rhobeg = 0),
      list(rhobeg = Inf),
      list(rhobeg = NaN),
      list(rhobeg = c(0.25, 0.25)),
      list(rhoend = 2),
      list(rhoend = -1),
      list(rhoend = NaN),
      list(rhoend = 1L),
      list(maxfun = 3L),
      list(maxfun = NA_integer_),
      list(maxfun = 100),
      list(npt = 5),
      list(ftarget = NaN),
      list(ftarget = 1L),
      list(ctol = -1),
      list(ctol = NaN),
      list(ctol = 1L),
      list(callback = 1),
      list(callback = "f"),
      list(history = NA),
      list(history = logical(0)),
      list(history = 1L),
      list(history = c(TRUE, FALSE)),
      list(history = NULL)
    )
    # ... and the changes that make them invalid for one.
    bounds <- list(
      list(lower = c(0, 2)),
      list(lower = c(NaN, 0)),
      list(lower = c(Inf, 0)),
      list(lower = 0),
      list(lower = c(0L, 0L)),
      list(upper = c(1, NaN)),
      list(upper = 1),
      list(upper = c(-Inf, 1)),
      list(upper = c(0, 1)),
      list(upper = NULL)
    )
    linear <- list(
      list(A_ineq = c(0, 0), b_ineq = 1),
      list(A_ineq = c(1, 1, 1)),
      list(A_ineq = c(1, NA), b_ineq = 1),
      list(A_ineq = c(Inf, 1), b_ineq = 1),
      list(A_ineq = c(1L, 1L), b_ineq = 1),
      list(A_ineq = c(1, 1), b_ineq = NaN),
      list(A_ineq = c(1, 1), b_ineq = -Inf),
      list(A_ineq = c(1, 1), b_ineq = numeric(0)),
      # More rows than an int counts: a compact sequence, never read.
      list(A_ineq = c(1, 1), b_ineq = 1:2^31),
      list(A_ineq = c(1, 1), b_ineq = NULL),
      list(A_eq = c(0, 0), b_eq = 0),
      # Squares past the largest double (#43): one entry, and a sum.
      list(A_ineq = c(1.4e154, 0), b_ineq = 1),
      list(A_eq = c(1e154, 1e154), b_eq = 0),
      list(A_eq = c(1, NaN), b_eq = 0),
      list(A_eq = c(1, 1), b_eq = NA_real_),
      list(A_eq = NULL, b_eq = 0)
    )
    # R_CHECK_CONSTANTS at 4 or more (cran-special's rcnst job runs 5)
    # copies a .Call's arguments to see whether the C code changes them,
    # which expands the sequence to 16 GB: on a runner the job ran out of
    # memory and was shut down (#11). Every other leg passes it.
    if (isTRUE(as.integer(Sys.getenv("R_CHECK_CONSTANTS")) >= 4)) {
      linear <- Filter(function(change) length(change$b_ineq) <= 2, linear)
    }
    unbounded <- list(
      list(lower = c(0, 0), upper = c(1, 1)),
      list(upper = c(1, 1))
    )
    unconstrained <- list(
      list(A_ineq = c(1, 1), b_ineq = 2),
      list(b_ineq = 2),
      list(A_eq = c(1, 1)),
      list(b_eq = 0)
    )
    no_nonlinear <- list(list(nonlinear = function(x) 0))
    npt <- list(
      list(npt = 3L),
      list(npt = 7L),
      list(npt = NA_integer_),
      list(maxfun = 5L)
    )
    broken <- list(
      bobyqa = c(
        bounds,
        unconstrained,
        no_nonlinear,
        npt,
        list(
          list(rhobeg = 0.6),
          list(maxfun = 4L),
          list(x0 = c(0.5, 0.95)),
          list(x0 = c(0.5, 1.5)),
          list(x0 = c(-0.5, 0.5))
        )
      ),
      newuoa = c(
        unbounded,
        unconstrained,
        no_nonlinear,
        npt,
        list(list(maxfun = 4L))
      ),
      uobyqa = c(
        unbounded,
        unconstrained,
        no_nonlinear,
        list(list(npt = 5L), list(maxfun = 6L))
      ),
      lincoa = c(
        bounds,
        linear,
        no_nonlinear,
        npt,
        list(
          list(maxfun = 4L),
          list(x0 = c(0.5, 1 + 1e-15)),
          list(x0 = c(0.5, -1e-15))
        )
      ),
      cobyla = c(
        bounds,
        linear,
        list(
          list(nonlinear = NULL),
          list(npt = 5L),
          list(x0 = c(0.5, 1 + 1e-15)),
          list(x0 = c(0.5, -1e-15))
        )
      )
    )
    # One expectation for all of them (a label made for each of some 200
    # cost half a second): the changes the C check let through are listed,
    # and none is the pass.
    accepted <- character(0)
    for (method in names(ok)) {
      for (change in c(common, broken[[method]])) {
        args <- ok[[method]]
        args[names(change)] <- change
        if (!is.character(call_minimize(args)$invalid)) {
          accepted <- c(accepted, paste(method, deparse(change)))
        }
      }
    }
    expect_identical(accepted, character(0))
    # zpr_finish() turns such an answer into zuprima_internal_error.
    args <- ok$bobyqa
    args$x0 <- c(0.1, 0.5)
    expect_error(
      zpr_finish(call_minimize(args), "bobyqa", NULL),
      class = "zuprima_internal_error"
    )
  })
)

test_that(
  "what PRIMA should never report is zuprima_internal_error, with the result",
  quick_expectations({
    # A real run's answer from C, then each report zuprima's validation
    # makes impossible put into it, as zpr_finish() would receive it.
    out <- call_minimize(c_args(algorithm = 1L, npt = 5L))
    expect_s3_class(zpr_finish(out, "newuoa", NULL), "zuprima_result")
    reports <- list(
      list(rc = 103L, "PRIMA cannot allocate memory for the result."),
      list(rc = 1L, "PRIMA refused to start (code 1)."),
      list(
        errstop = "NEWUOA: VALIDATE: X0 is not finite",
        "PRIMA stopped with an error: NEWUOA: VALIDATE: X0 is not finite"
      ),
      list(status = 100L, "PRIMA returned status 100 (invalid_input): "),
      list(status = 42L, "PRIMA returned status 42 (unknown): ")
    )
    for (report in reports) {
      changed <- out
      changed[names(report)[[1]]] <- report[1]
      err <- tryCatch(
        zpr_finish(changed, "newuoa", NULL),
        zuprima_internal_error = function(e) e
      )
      label <- deparse(report[1])
      expect_s3_class(err, "zuprima_internal_error")
      expect_true(startsWith(conditionMessage(err), report[[2]]), label = label)
      expect_identical(err$result$evaluations, out$evaluations, label = label)
    }
  })
)

test_that(
  "a refused start and an errstop reach the result from a real run (#50)",
  quick_expectations({
    # PRIMA refuses to start: with the C check skipped once, an algorithm
    # that is none of PRIMA's, for which prima.c returns PRIMA_INVALID_INPUT
    # (100) before it evaluates anything. The result's x is x0, not the
    # buffer PRIMA never wrote.
    .Call(zpr_validate_test_skip)
    out <- call_minimize(c_args(algorithm = 7L, x0 = c(0.3, 0.7), npt = 5L))
    expect_identical(out$rc, 100L)
    expect_identical(out$status, 100L)
    expect_identical(out$x, c(0.3, 0.7))
    expect_identical(out$evaluations, 0L)
    expect_null(out$errstop)
    err <- tryCatch(
      zpr_finish(out, "newuoa", NULL),
      zuprima_internal_error = function(e) e
    )
    expect_identical(conditionMessage(err), "PRIMA refused to start (code 100).")
    expect_identical(err$result$x, c(0.3, 0.7))
    # The skip lasts one run: the next is checked again.
    expect_true(is.character(call_minimize(c_args(algorithm = 7L))$invalid))
    # An errstop in the run's record, as PRIMA's validate() makes it: its
    # text reaches the internal error, with the result.
    l <- logged(function(x) {
      if (length(l$log$x) == 3) {
        prima_report(
          "errstop",
          "NEWUOA",
          paste("VALIDATE: report", length(l$log$x))
        )
      }
      sphere(x)
    })
    err <- tryCatch(
      prima_minimize(l$fn, c(1, 1), control = list(maxfun = 10)),
      zuprima_internal_error = function(e) e
    )
    expect_identical(
      conditionMessage(err),
      "PRIMA stopped with an error: NEWUOA: VALIDATE: report 3"
    )
    expect_identical(err$result$evaluations, 10L)
    expect_identical(err$result$value, min(unlist(l$log$f)))
    expect_no_run_left()
  })
)

test_that(
  "control is checked however it was made, and a function is refused (#44)",
  quick_expectations({
    f <- function(x) sum((x - 0.5)^2)
    # Changed after prima_control() made it: checked as a list is.
    ctl <- prima_control()
    ctl$maxfun <- 1e5
    result <- prima_minimize(f, c(0, 0), control = ctl)
    expect_identical(result$status, "small_trust_region")
    ctl <- prima_control()
    ctl$rhoend <- NULL
    expect_identical(
      prima_minimize(f, c(0, 0), control = ctl)$x,
      prima_minimize(f, c(0, 0))$x
    )
    for (change in list(
      list(maxfun = 0.5),
      list(maxfun = 2^31),
      list(rhoend = "a"),
      list(npt = NA),
      list(history = NA),
      list(ftarget = NULL),
      list(unknown = 1)
    )) {
      ctl <- prima_control()
      ctl[names(change)] <- change
      cnd <- invalid_refusal(prima_minimize(f, c(0, 0), control = ctl))
      expect_identical(
        conditionCall(cnd),
        quote(prima_minimize(f, c(0, 0), control = ctl)),
        label = deparse(change)
      )
    }
    # A function is not options: prima_control itself, a natural slip, and
    # anything else.
    cnd <- invalid_refusal(
      prima_minimize(f, c(0.5, 0.5), control = prima_control)
    )
    expect_true(grepl("prima_control()", conditionMessage(cnd), fixed = TRUE))
    expect_refused(prima_minimize(
      f,
      c(0, 0),
      control = function(x0, bounds) prima_control()
    ))
  })
)

test_that(
  "a refusal names the call as written, not prima_control()'s body (#28)",
  quick_expectations({
    f <- function(x) sum((x - 0.5)^2)
    cnd <- invalid_refusal(
      prima_minimize(f, c(0, 0), control = list(maxfun = 0))
    )
    expect_identical(
      conditionCall(cnd),
      quote(prima_minimize(f, c(0, 0), control = list(maxfun = 0)))
    )
    # Through do.call() with the function itself, whose call would deparse
    # as its whole body and every value: its name, and the arguments' names
    # for values that are not one number or string.
    cnd <- invalid_refusal(
      do.call(prima_minimize, list(f, c(0, 0), control = list(maxfun = 0)))
    )
    expect_identical(
      conditionCall(cnd),
      quote(prima_minimize(fn = fn, x0 = x0, control = control))
    )
    cnd <- invalid_refusal(
      do.call(prima_minimize, list(f, 1, method = "nope"))
    )
    expect_identical(
      conditionCall(cnd),
      quote(prima_minimize(fn = fn, x0 = 1, method = "nope"))
    )
    # lme4 calls its optimizer so (optwrap()): a warning names the adapter.
    w <- tryCatch(
      do.call(
        prima_lme4_bobyqa,
        list(
          fn = f,
          par = c(1, 2),
          lower = 0,
          upper = 4,
          control = list(unknown = 1)
        )
      ),
      zuprima_unused_control = function(w) w
    )
    expect_s3_class(w, "zuprima_unused_control")
    expect_identical(
      conditionCall(w),
      quote(prima_lme4_bobyqa(
        par = par,
        fn = fn,
        lower = 0,
        upper = 4,
        control = control
      ))
    )
    cnd <- invalid_refusal(
      do.call(bobyqa, list(c(1, 2), f, control = list(maxfun = "a")))
    )
    expect_identical(
      conditionCall(cnd),
      quote(bobyqa(par = par, fn = fn, control = control))
    )
  })
)

test_that(
  "maxfun and npt are counts up to .Machine$integer.max (#53)",
  quick_expectations({
    # zpr_is_count()'s upper end, straddled for each (m_nonlinear's is in
    # "m_nonlinear takes every count R can hold").
    int_max <- .Machine$integer.max
    for (name in c("maxfun", "npt")) {
      for (value in c(int_max - 1, int_max)) {
        ctl <- do.call(prima_control, stats::setNames(list(value), name))
        expect_identical(ctl[[name]], as.integer(value), label = name)
      }
      expect_refused(
        do.call(prima_control, stats::setNames(list(int_max + 1), name))
      )
      expect_refused(prima_minimize(
        never,
        c(1, 1),
        control = stats::setNames(list(int_max + 1), name)
      ))
    }
    # A run may be given the largest maxfun; it ends long before it.
    for (maxfun in c(int_max - 1, int_max)) {
      result <- prima_minimize(sphere, c(1, 1), control = list(maxfun = maxfun))
      expect_identical(result$status, "small_trust_region")
    }
    expect_identical(
      bobyqa(c(1, 1), sphere, lower = 0, upper = 2, control = list(maxfun = int_max))$ierr,
      0L
    )
  })
)
