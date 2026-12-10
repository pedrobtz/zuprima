# Limits (design section 10, assurance.md): each one at, just inside and
# just outside its threshold. PRIMA's own limits are in preproc.f90; past
# them PRIMA would replace the value with a warning, zuprima refuses it.

test_that(
  "npt runs from n + 2 to (n + 1)(n + 2) / 2",
  quick_expectations({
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
)

test_that(
  "npt must be less than maxfun",
  quick_expectations({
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
)

test_that(
  "rhobeg runs up to half the smallest distance between bounds",
  quick_expectations({
    for (rhobeg in c(0.5, 0.5 - 2^-54)) {
      result <- expect_no_warning(run_rhobeg(rhobeg))
      expect_identical(result$status, "small_trust_region")
    }
    # 0.5 + 2^-53 is the next double above 0.5.
    expect_error(run_rhobeg(0.5 + 2^-53), class = "zuprima_invalid_argument")
  })
)

test_that(
  "the default rhobeg is a quarter of the smallest width, at most 1",
  quick_expectations({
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
)

test_that(
  "the default rhoend is PRIMA's, relative to the rhobeg passed (#47)",
  quick_expectations({
    # bobyqa.f90:340 and the other solvers' drivers, with RHOEND absent:
    # MAX(EPS, MIN(1e-6 * RHOBEG, 1e-6)), of the RHOBEG given or defaulted;
    # preproc.f90:293's default for BOBYQA's. ctest/run-test.c runs PRIMA
    # with RHOEND absent and with this, and finds the same runs.
    prima_rhoend <- function(rhobeg) {
      max(.Machine$double.eps, min(1e-6 * rhobeg, 1e-6))
    }
    expect_null(prima_control()$rhoend)
    expect_null(prima_control(rhoend = NULL)$rhoend)
    for (width in c(1e-6, 0.01, 2, 10)) {
      bounds <- zpr_bounds(0, width, 2, NULL)
      options <- zpr_options(prima_control(), 2, bounds, "bobyqa", NULL)
      expect_identical(options$rhobeg, min(1, width / 4))
      expect_identical(options$rhoend, prima_rhoend(min(1, width / 4)))
    }
    bounds <- zpr_bounds(NULL, NULL, 2, NULL)
    for (method in c("newuoa", "uobyqa", "lincoa", "cobyla")) {
      options <- zpr_options(prima_control(), 2, bounds, method, NULL)
      expect_identical(options$rhoend, 1e-6, label = method)
      for (rhobeg in c(1e-7, 0.1, 5)) {
        options <- zpr_options(
          prima_control(rhobeg = rhobeg),
          2,
          bounds,
          method,
          NULL
        )
        expect_identical(options$rhoend, prima_rhoend(rhobeg), label = method)
      }
    }
    # Never above rhobeg, which a default cannot be refused for (D16).
    options <- zpr_options(prima_control(rhobeg = 1e-20), 2, bounds, "newuoa")
    expect_identical(options$rhoend, 1e-20)
    # The review's case: bounds narrower than 4e-6, every option defaulted,
    # was refused over a rhoend nobody gave; it runs, and reaches 5e-7.
    result <- prima_minimize(function(x) (x - 5e-7)^2, 0, lower = 0, upper = 1e-6)
    expect_identical(result$status, "small_trust_region")
    expect_true(abs(result$x - 5e-7) <= 1e-12)
    # An explicit rhoend is passed as it is, and still refused above rhobeg.
    options <- zpr_options(
      prima_control(rhoend = 1e-3),
      2,
      zpr_bounds(0, 0.01, 2, NULL),
      "bobyqa",
      NULL
    )
    expect_identical(options$rhoend, 1e-3)
    expect_refused(prima_minimize(
      never,
      0,
      lower = 0,
      upper = 1e-6,
      control = prima_control(rhoend = 1e-6)
    ))
  })
)

test_that(
  "rhoend runs from 0 to rhobeg",
  quick_expectations({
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
)

test_that(
  "maxfun runs from n + 3, and the run stops exactly there",
  quick_expectations({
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
)

test_that(
  "the defaults are PRIMA's: maxfun 500 n, npt 2 n + 1",
  quick_expectations({
    # preproc.f90 and bobyqa.f90: MAXFUN_DIM_DFT * N, and NPT = 2N + 1 or
    # MAXFUN - 1 if that is smaller.
    bounds <- zpr_bounds(NULL, NULL, 3, NULL)
    for (method in c("bobyqa", "newuoa", "lincoa")) {
      options <- zpr_options(prima_control(), 3, bounds, method, NULL)
      expect_identical(options$maxfun, 1500L)
      expect_identical(options$npt, 7L)
      expect_identical(options$rhobeg, 1)
      expect_identical(options$rhoend, 1e-6)
      expect_identical(options$ftarget, -Inf)
      expect_identical(options$ctol, sqrt(.Machine$double.eps))
      options <- zpr_options(prima_control(maxfun = 6), 3, bounds, method, NULL)
      expect_identical(options$npt, 5L)
    }
    # UOBYQA and COBYLA take no npt; zuprima passes 0, PRIMA's "absent".
    for (method in c("uobyqa", "cobyla")) {
      options <- zpr_options(prima_control(npt = 7), 3, bounds, method, NULL)
      expect_identical(options$npt, 0L)
    }
  })
)

test_that(
  "ftarget ends the run once fn is at most ftarget",
  quick_expectations({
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
)

test_that(
  "more than 2000 variables warns, 2000 does not",
  quick_expectations({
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
)

test_that(
  "more than 46339 variables is refused",
  quick_expectations({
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
)

# flang puts automatic arrays on the C stack unless given -mmlir
# -fdynamic-heap-array, which configure adds when the compiler takes it
# (design D19, #18). Without it, BOBYQA overflowed an 8 MB stack from about
# n = 350, and COBYLA's filter from about 510 constraints with maxfun 2000.
test_that(
  "a flang build keeps PRIMA's automatic arrays off the stack",
  quick_expectations({
    build <- zpr_build()
    expect_type(build$heap_flag, "logical")
    if (!grepl("flang", build$fortran, ignore.case = TRUE)) {
      expect_false(build$heap_flag)
      skip(paste("not built with flang:", build$fortran))
    }
    expect_true(build$heap_flag)
  })
)

test_that(
  "BOBYQA runs at n = 400 and COBYLA with 600 constraints (#18)",
  quick_expectations({
    skip_if_not(
      zpr_build()$heap_flag,
      "built without -mmlir -fdynamic-heap-array"
    )
    n <- 400L
    r <- prima_minimize(
      sphere,
      rep(1, n),
      method = "bobyqa",
      lower = -2,
      upper = 2,
      control = prima_control(maxfun = 2 * n + 2)
    )
    expect_identical(r$evaluations, 2L * n + 2L)
    expect_lt(r$value, sphere(rep(1, n)))
    # The filter, 600 by min(2000, maxfun) doubles, is allocated when COBYLA
    # starts; ftarget = Inf ends the run at x0.
    r <- prima_minimize(
      sphere,
      c(0, 0),
      nonlinear = function(x) rep(-1, 600),
      control = prima_control(maxfun = 2000, ftarget = Inf)
    )
    expect_identical(r$status, "ftarget_reached")
    expect_length(r$nonlinear, 600)
  })
)

# The least maxfun each solver takes (preproc.f90): n + 3 for NEWUOA, BOBYQA
# and LINCOA, n + 2 for COBYLA, (n + 1)(n + 2) / 2 + 1 for UOBYQA, whose
# first model interpolates that many points.
test_that(
  "maxfun runs from each solver's least, and the run stops exactly there",
  quick_expectations({
    n <- 3
    for (method in c("newuoa", "uobyqa", "lincoa", "cobyla")) {
      least <- min_maxfun(method, n)
      run <- function(maxfun) {
        calls <- 0L
        result <- prima_minimize(
          function(x) {
            calls <<- calls + 1L
            chrosen(x)
          },
          rep(-1, n),
          method = method,
          control = prima_control(maxfun = maxfun)
        )
        list(result = result, calls = calls)
      }
      expect_error(
        run(least - 1),
        class = "zuprima_invalid_argument",
        label = method
      )
      for (maxfun in c(least, least + 1)) {
        out <- run(maxfun)
        label <- paste(method, maxfun)
        expect_identical(out$result$status, "maxfun_reached", label = label)
        expect_identical(
          out$result$evaluations,
          as.integer(maxfun),
          label = label
        )
        expect_identical(out$calls, as.integer(maxfun), label = label)
      }
    }
  })
)

test_that(
  "UOBYQA's default maxfun is 500 n, or enough for its first model",
  quick_expectations({
    # uobyqa.f90: MAX(MAXFUN_DIM_DFT * N, NPT + 1), NPT = (N + 1)(N + 2) / 2;
    # the second wins from n = 997.
    bounds <- function(n) zpr_bounds(NULL, NULL, n, NULL)
    maxfun <- function(n) {
      zpr_options(prima_control(), n, bounds(n), "uobyqa", NULL)$maxfun
    }
    expect_identical(maxfun(996), 498000L)
    expect_identical(maxfun(997), 498502L)
    expect_identical(maxfun(1000), 501502L)
    expect_identical(maxfun(3), 1500L)
  })
)

test_that(
  "npt runs from n + 2 to (n + 1)(n + 2) / 2 for NEWUOA and LINCOA",
  quick_expectations({
    n <- 3
    for (method in c("newuoa", "lincoa")) {
      run <- function(npt) {
        prima_minimize(
          sphere,
          rep(0.5, n),
          method = method,
          control = prima_control(npt = npt)
        )
      }
      expect_error(
        run(n + 1),
        class = "zuprima_invalid_argument",
        label = method
      )
      for (npt in c(n + 2, (n + 1) * (n + 2) / 2)) {
        result <- expect_no_warning(run(npt))
        expect_identical(result$status, "small_trust_region", label = method)
        expect_lte(max(abs(result$x - 0.25)), 1e-3)
      }
      expect_error(
        run((n + 1) * (n + 2) / 2 + 1),
        class = "zuprima_invalid_argument",
        label = method
      )
    }
  })
)

test_that(
  "UOBYQA and COBYLA ignore npt, as PRIMA does",
  quick_expectations({
    for (method in c("uobyqa", "cobyla")) {
      plain <- prima_minimize(sphere, c(0.5, 0.5), method = method)
      for (npt in c(1, 4, 100)) {
        given <- prima_minimize(
          sphere,
          c(0.5, 0.5),
          method = method,
          control = prima_control(npt = npt)
        )
        expect_identical(given, plain, label = paste(method, npt))
      }
    }
  })
)

test_that(
  "the default rhobeg without BOBYQA is 1, or 10 rhoend if larger",
  quick_expectations({
    # newuoa.f90, uobyqa.f90, lincoa.f90 and cobyla.f90: RHOBEG_DFT, or
    # MAX(TEN * RHOEND, RHOBEG_DFT) when RHOEND is positive. Each solver's
    # second point is x0 + rhobeg along the first coordinate. Bounds do not
    # change it, as they do BOBYQA's.
    step <- function(method, rhoend, ...) {
      seen <- first_points(
        method,
        c(0.5, 0.5),
        ...,
        control = list(rhoend = rhoend, maxfun = 7)
      )
      seen[[2]][[1]] - seen[[1]][[1]]
    }
    for (method in c("newuoa", "uobyqa", "lincoa", "cobyla")) {
      expect_identical(step(method, 1e-6), 1, label = method)
      expect_identical(step(method, 0), 1, label = method)
      expect_identical(step(method, 0.1), 1, label = method)
      expect_identical(step(method, 0.5), 5, label = method)
    }
    for (method in c("lincoa", "cobyla")) {
      expect_identical(
        step(method, 1e-6, lower = c(0, 0), upper = c(10, 10)),
        1,
        label = method
      )
    }
  })
)

test_that(
  "rhoend runs from 0 to rhobeg for every solver",
  quick_expectations({
    for (method in c("newuoa", "uobyqa", "lincoa", "cobyla")) {
      for (rhoend in c(0, 0.25)) {
        result <- prima_minimize(
          sphere,
          c(0.5, 0.5),
          method = method,
          control = prima_control(rhobeg = 0.25, rhoend = rhoend, maxfun = 50)
        )
        expect_true(
          result$status %in% c("small_trust_region", "maxfun_reached"),
          label = method
        )
      }
      expect_error(
        prima_minimize(
          never,
          c(0.5, 0.5),
          method = method,
          control = prima_control(rhobeg = 0.25, rhoend = 0.25 + 2^-54)
        ),
        class = "zuprima_invalid_argument",
        label = method
      )
      # With the default rhobeg, 10 rhoend: never less than rhoend.
      result <- prima_minimize(
        sphere,
        c(0.5, 0.5),
        method = method,
        control = prima_control(rhoend = 2, maxfun = 50)
      )
      expect_true(
        result$status %in% c("small_trust_region", "maxfun_reached"),
        label = method
      )
    }
  })
)
