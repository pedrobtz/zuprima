# NEWUOA, UOBYQA, LINCOA and COBYLA through prima_minimize(), against the
# upstream build's own results (design D11, section 13, section 18 item
# 4), against minqa's NEWUOA and UOBYQA (Powell's Fortran 77) and nloptr's
# COBYLA (NLopt's C translation of Powell's), and on problems with
# published constrained optima (helper-problems.R).

for (solver in c("newuoa", "uobyqa", "lincoa", "cobyla")) {
  test_that(
    paste(solver, "reproduces the upstream fixtures bit for bit"),
    quick_expectations({
      skip_if_not(
        fixtures_exact(),
        "this build is not Linux x86_64 gfortran without fused multiply-add"
      )
      for (run in read_fixtures(solver)) {
        expect_fixture_exact(run)
      }
    })
  )

  test_that(
    paste(solver, "reaches the fixtures' minima on any build"),
    quick_expectations({
      # Where the runs are the fixtures' bit for bit, they reach them.
      skip_if(fixtures_exact(), "this build reproduces the fixtures exactly")
      for (run in fixture_runs(solver)) {
        expect_fixture_reached(run)
      }
    })
  )
}

test_that(
  "the fixtures cover every constraint kind for LINCOA and COBYLA",
  quick_expectations({
    problems <- function(solver) {
      vapply(read_fixtures(solver), function(run) run$problem, "")
    }
    expect_setequal(
      problems("lincoa"),
      c(
        "rosen2",
        "chrosen6",
        "chrosen10",
        "chrosen6_bounds",
        "chrosen6_ineq",
        "chrosen6_eq"
      )
    )
    expect_setequal(
      problems("cobyla"),
      c(
        "rosen2",
        "chrosen6",
        "chrosen10",
        "chrosen6_bounds",
        "chrosen6_ineq",
        "chrosen6_eq",
        "chrosen6_ball"
      )
    )
  })
)

test_that(
  "minqa's NEWUOA reaches the minima upstream PRIMA reaches",
  quick_expectations({
    skip_if_not_installed("minqa")
    for (run in fixture_runs("newuoa")) {
      theirs <- minqa::newuoa(
        run$x0,
        chrosen,
        control = list(
          rhobeg = run$rhobeg,
          rhoend = run$rhoend,
          npt = run$npt,
          maxfun = run$maxfun
        )
      )
      expect_identical(theirs$ierr, 0L, label = run$problem)
      expect_known_minimum(theirs$par, theirs$fval, run$problem, run$rhoend)
    }
  })
)

test_that(
  "minqa's UOBYQA reaches the minima upstream PRIMA reaches",
  quick_expectations({
    skip_if_not_installed("minqa")
    for (run in fixture_runs("uobyqa")) {
      theirs <- minqa::uobyqa(
        run$x0,
        chrosen,
        control = list(
          rhobeg = run$rhobeg,
          rhoend = run$rhoend,
          maxfun = run$maxfun
        )
      )
      expect_identical(theirs$ierr, 0L, label = run$problem)
      expect_known_minimum(theirs$par, theirs$fval, run$problem, run$rhoend)
    }
  })
)

test_that(
  "nloptr's COBYLA reaches the minima upstream PRIMA reaches on the constrained fixtures",
  quick_expectations({
    skip_if_not_installed("nloptr")
    for (run in fixture_runs("cobyla")) {
      if (run$status != 0) {
        next
      }
      n <- as.integer(run$n)
      has <- function(suffix) endsWith(run$problem, suffix)
      theirs <- nloptr_cobyla(
        chrosen,
        run$x0,
        lower = if (has("_bounds")) rep(-2, n),
        upper = if (has("_bounds")) rep(0.5, n),
        ineq = if (has("_ineq")) function(x) sum(x) - 3,
        eq = if (has("_eq")) function(x) sum(x) - 3
      )
      expect_gt(theirs$status, 0)
      expect_lte(fixture_cstrv(run, theirs$solution), 1e-8)
      expect_known_minimum(
        theirs$solution,
        theirs$objective,
        run$problem,
        run$rhoend,
        paste("nloptr", run$problem)
      )
    }
  })
)

test_that(
  "nloptr's COBYLA and zuprima's reach the published optima of the HS problems",
  quick_expectations({
    skip_if_not_installed("nloptr")
    for (problem in c("hs43", hs_linear)) {
      p <- hs_problems[[problem]]
      theirs <- nloptr_hs(problem)
      ours <- run_hs(
        problem,
        method = "cobyla",
        control = prima_control(rhoend = 1e-8, maxfun = 20000)
      )
      expect_gt(theirs$status, 0)
      expect_identical(ours$status, "small_trust_region", label = problem)
      expect_true(ours$success, label = problem)
      expect_optimum(
        theirs$solution,
        theirs$objective,
        p$x_star,
        p$f_star,
        1e-6
      )
      expect_optimum(ours$x, ours$value, p$x_star, p$f_star, 1e-6)
      expect_optimum(
        ours$x,
        ours$value,
        theirs$solution,
        theirs$objective,
        1e-6
      )
    }
  })
)

test_that(
  "zuprima chooses COBYLA for HS43, its one problem with nonlinear constraints",
  quick_expectations({
    expect_identical(
      run_hs("hs43", control = list(maxfun = 50))$method,
      "cobyla"
    )
  })
)

test_that(
  "LINCOA reaches the published optima of linearly constrained problems",
  quick_expectations({
    for (problem in hs_linear) {
      p <- hs_problems[[problem]]
      result <- run_hs(problem, control = prima_control(rhoend = 1e-8))
      expect_identical(result$method, "lincoa", label = problem)
      expect_identical(result$status, "small_trust_region", label = problem)
      expect_true(result$success, label = problem)
      expect_optimum(result$x, result$value, p$x_star, p$f_star, 1e-6)
      expect_lte(result$constraint_violation, sqrt(.Machine$double.eps))
    }
  })
)

test_that(
  "every solver gives the result fields of design section 5",
  quick_expectations({
    fields <- c(
      "x",
      "value",
      "status",
      "success",
      "message",
      "evaluations",
      "constraint_violation",
      "nonlinear",
      "method",
      "history"
    )
    for (method in names(zpr_algorithm)) {
      result <- prima_minimize(
        sphere,
        c(a = 0.5, b = 0.5),
        method = method,
        control = list(maxfun = 50)
      )
      expect_s3_class(result, "zuprima_result")
      expect_named(result, fields)
      expect_named(result$x, c("a", "b"))
      expect_identical(result$method, method)
      expect_type(result$constraint_violation, "double")
      expect_identical(result$nonlinear, numeric(0), label = method)
    }
  })
)

test_that(
  "the solvers without constraints report none violated",
  quick_expectations({
    for (method in c("newuoa", "uobyqa", "bobyqa")) {
      result <- prima_minimize(
        sphere,
        c(0.5, 0.5),
        method = method,
        control = list(maxfun = 50)
      )
      expect_identical(result$constraint_violation, 0, label = method)
    }
  })
)
