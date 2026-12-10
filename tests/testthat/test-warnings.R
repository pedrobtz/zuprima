# PRIMA's warning sites that the five solvers can reach (design D16).
# zuprima pre-empts each one it can predict, as an error or as
# zuprima_x0_adjusted, and signals the rest after the run as
# zuprima_solver_warning. Each test gives the input that triggers the site
# in PRIMA itself, which ctest/run-test.c ("site ...") shows PRIMA warning
# about, and what R does with it.
#
# Not reachable through PRIMA's C interface, which zuprima always calls
# with IPRINT 0 and no MAXHIST, history, ETA, GAMMA, MAXFILT or CWEIGHT:
# preproc.f90:147 (IPRINT), 185 (MAXHIST), 231 and 234 (MAXFILT given),
# 250-281 (ETA1, ETA2, GAMMA1, GAMMA2), 408 (CWEIGHT), and the history
# warnings of bobyqa.f90:490, newuoa.f90:399, uobyqa.f90:385,
# lincoa.f90:603 and cobyla.f90:728. LINCOA never tells preproc.f90 that it
# is constrained, so preproc.f90:236 (MAXFILT cut for memory) and 396
# (CTOL) are COBYLA's only. cobyla.f90:435 needs an NLCONSTR0 of another
# size than M_NLCON, which PRIMA's C interface cannot pass. debug.f90:83
# only fires in PRIMA's debugging builds.

test_that(
  "preproc.f90:177, MAXFUN below each solver's least, is refused",
  quick_expectations({
    # n + 3, (n + 1)(n + 2) / 2 + 1 for UOBYQA, n + 2 for COBYLA; just
    # inside, in test-limits.R.
    least <- c(bobyqa = 5, newuoa = 5, lincoa = 5, uobyqa = 7, cobyla = 4)
    for (method in names(least)) {
      expect_error(
        prima_minimize(
          sphere,
          c(0, 0),
          method = method,
          control = prima_control(maxfun = least[[method]] - 1)
        ),
        class = "zuprima_invalid_argument",
        label = method
      )
    }
  })
)

test_that(
  "preproc.f90:200, NPT out of range, is refused",
  quick_expectations({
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
)

test_that(
  "preproc.f90:306, RHOBEG above half the smallest width, is refused",
  quick_expectations({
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
)

test_that(
  "preproc.f90:320, RHOBEG not positive and finite, is refused",
  quick_expectations({
    for (rhobeg in list(0, -0.1, Inf, NaN)) {
      expect_error(
        prima_control(rhobeg = rhobeg),
        class = "zuprima_invalid_argument"
      )
    }
  })
)

test_that(
  "preproc.f90:326, RHOEND outside [0, RHOBEG], is refused",
  quick_expectations({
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
)

test_that(
  "preproc.f90:362, X0 revised, is zuprima_x0_adjusted, and PRIMA is silent",
  quick_expectations({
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
)

test_that(
  "preproc.f90:378, RHOBEG revised for rounding, is zuprima_solver_warning",
  quick_expectations({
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
)

test_that(
  "preproc.f90:396, CTOL negative or NaN, is refused",
  quick_expectations({
    for (ctol in list(-1e-8, NaN)) {
      expect_error(
        prima_control(ctol = ctol),
        class = "zuprima_invalid_argument"
      )
    }
  })
)

test_that(
  "bobyqa.f90:311, no space between the bounds, is refused",
  quick_expectations({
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
)

test_that(
  "a run's PRIMA warnings are its own, not a nested run's",
  quick_expectations({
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
)

test_that(
  "lincoa.f90:718, a constraint with a zero gradient, is refused",
  quick_expectations({
    # Just inside, a row whose squares do not underflow, in test-constraints.R.
    expect_error(
      prima_minimize(
        sphere,
        c(0, 0),
        method = "lincoa",
        A_ineq = matrix(0, 1, 2),
        b_ineq = 1
      ),
      class = "zuprima_invalid_argument"
    )
    expect_error(
      prima_minimize(
        sphere,
        c(0, 0),
        method = "lincoa",
        A_eq = matrix(0, 1, 2),
        b_eq = 0
      ),
      class = "zuprima_invalid_argument"
    )
  })
)

test_that(
  "lincoa.f90:768, an infeasible start, is zuprima_solver_warning",
  quick_expectations({
    # x1 + x2 <= 1 at x0 = (1, 1): LINCOA moves the right-hand side to 2.
    run <- function(x0) {
      warnings <- list()
      result <- withCallingHandlers(
        prima_minimize(
          sphere,
          x0,
          A_ineq = matrix(1, 1, 2),
          b_ineq = 1,
          control = list(maxfun = 20)
        ),
        warning = function(w) {
          warnings[[length(warnings) + 1]] <<- w
          invokeRestart("muffleWarning")
        }
      )
      list(result = result, warnings = warnings)
    }
    out <- run(c(1, 1))
    expect_length(out$warnings, 1)
    w <- out$warnings[[1]]
    expect_s3_class(w, "zuprima_solver_warning")
    expect_s3_class(w, "zuprima_warning")
    expect_identical(w$solver, "lincoa")
    expect_match(
      conditionMessage(w),
      "The starting point is infeasible. LINCOA modified the right-hand sides",
      fixed = TRUE
    )
    # Just inside: x0 on the constraint, (0.5, 0.5), gives none.
    expect_length(run(c(0.5, 0.5))$warnings, 0)
    # So does an equality constraint satisfied at x0 to rounding error.
    expect_no_warning(prima_minimize(
      sphere,
      c(0.1, 0.2),
      A_eq = matrix(1, 1, 2),
      b_eq = 0.3,
      control = list(maxfun = 20)
    ))
  })
)

test_that(
  "preproc.f90:236, COBYLA's filter cut for memory, is zuprima_solver_warning",
  quick_expectations({
    skip_heavy()
    # PRIMA keeps up to 2000 points in COBYLA's filter, each with its m
    # constraint values, n variables and two numbers, in at most 3e8 bytes:
    # past m + n + 2 = 18750 it keeps fewer, and says so when maxfun would
    # have allowed 2000. One evaluation: ftarget = Inf is reached at x0. It
    # is heavy for its memory, not its time: COBYLA allocates its filter,
    # about 300 MB, more than a CRAN check machine should be asked for.
    run <- function(m) {
      warnings <- character(0)
      withCallingHandlers(
        prima_minimize(
          function(x) x^2,
          0,
          nonlinear = function(x) rep(-1, m),
          control = prima_control(maxfun = 2000, ftarget = Inf)
        ),
        zuprima_solver_warning = function(w) {
          warnings <<- c(warnings, conditionMessage(w))
          invokeRestart("muffleWarning")
        }
      )
      warnings
    }
    # n = 1: m = 18747 is m + n + 2 = 18750.
    expect_identical(run(18747), character(0))
    warnings <- run(18748)
    expect_length(warnings, 1)
    expect_match(warnings, "MAXFILT is reduced from 2000 to 1999", fixed = TRUE)
  })
)

test_that(
  "PRIMA's warnings past the 32 zuprima keeps are counted in one more (#38)",
  quick_expectations({
    # No input makes PRIMA warn 32 times (each site fires at most once,
    # design D16): fn sends the warnings through the hook PRIMA's warning()
    # calls, into the run's own record, whose cap ctest/run-test.c
    # straddles ("record"). The count is pluralised.
    seen <- function(count) {
      fn <- function(x) {
        if (identical(x, c(1, 1))) {
          prima_report("warning", "NEWUOA", "warned", count)
        }
        sphere(x)
      }
      messages <- character(0)
      withCallingHandlers(
        prima_minimize(fn, c(1, 1), control = list(maxfun = 10)),
        zuprima_solver_warning = function(w) {
          messages <<- c(messages, conditionMessage(w))
          invokeRestart("muffleWarning")
        }
      )
      messages
    }
    kept <- function(n) rep("NEWUOA: warned", n)
    expect_identical(seen(0), character(0))
    expect_identical(seen(31), kept(31))
    expect_identical(seen(32), kept(32))
    expect_identical(
      seen(33),
      c(kept(32), "PRIMA gave 1 more warning than zuprima keeps.")
    )
    expect_identical(
      seen(34),
      c(kept(32), "PRIMA gave 2 more warnings than zuprima keeps.")
    )
  })
)
