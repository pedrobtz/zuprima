# The upstream-build fixtures (design D11, section 13) and the decision
# whether this build of PRIMA can reproduce them bit for bit.

# The runs of fixtures/prima-<solver>.json, each a list. The files are
# written by tools/make-prima-fixtures, one run per line, with flat fields:
# numbers, null, strings, and arrays of strings; doubles are C's %a strings,
# which as.numeric() reads exactly. This reads that shape and no other
# JSON, so the package needs no JSON parser.
read_fixtures <- function(solver) {
  path <- test_path("fixtures", paste0("prima-", solver, ".json"))
  lines <- readLines(path, warn = FALSE)
  runs <- grep('^[[:space:]]*\\{"solver"', lines, value = TRUE)
  if (length(runs) == 0) {
    fail(paste("no runs in", path))
  }
  lapply(runs, parse_fixture_run)
}

parse_fixture_run <- function(line) {
  field <- '"([a-z0-9_]+)": (\\[[^]]*\\]|"[^"]*"|[^,}]+)'
  pairs <- regmatches(line, gregexpr(field, line))[[1]]
  keys <- sub(field, "\\1", pairs)
  values <- lapply(sub(field, "\\2", pairs), parse_fixture_value)
  names(values) <- keys
  run <- values
  for (key in c(
    "x0",
    "x",
    "rhobeg",
    "rhoend",
    "ftarget",
    "ctol",
    "f",
    "cstrv"
  )) {
    if (!is.null(run[[key]])) {
      run[[key]] <- as.numeric(run[[key]])
    }
  }
  run
}

parse_fixture_value <- function(text) {
  text <- trimws(text)
  if (startsWith(text, "[")) {
    return(regmatches(text, gregexpr('(?<=")[^",]*(?=")', text, perl = TRUE))[[
      1
    ]])
  }
  if (startsWith(text, '"')) {
    return(substr(text, 2, nchar(text) - 1))
  }
  if (identical(text, "null")) {
    return(NULL)
  }
  as.numeric(text)
}

# The objective of the fixtures (ctest/problems.h), in the same order of
# operations: the chained Rosenbrock function.
chrosen <- function(x) {
  f <- 0
  for (i in seq_len(length(x) - 1)) {
    a <- x[i + 1] - x[i] * x[i]
    b <- 1 - x[i]
    f <- f + (100 * (a * a) + b * b)
  }
  f
}

# Can this build reproduce the fixtures bit for bit? They were made on
# Linux x86_64 with gfortran and no fused multiply-add; design section 13
# measured that gfortran builds there match, at any -O level, and that
# fused multiply-add, macOS's libm (NEWUOA) and other compilers do not.
# The build's facts come from src/zpr/zpr_probe.f90, compiled with
# PRIMA's own flags.
fixtures_exact <- function() {
  info <- zpr_build()
  fixtures_exact_for(
    sysname = Sys.info()[["sysname"]],
    platform = R.version$platform,
    fortran = info$fortran,
    fma_probe = info$fma_probe
  )
}

# Skips a bit-for-bit test where this build cannot reproduce the fixtures,
# unless ZUPRIMA_FIXTURES_EXACT_ON, a regular expression, matches the
# build's facts (fixtures_facts()): there it fails instead (#57). CI sets it
# on a leg known to reproduce them (native-checks.yaml, the sanitizers'
# gcc-asan container), so that a probe or guard broken everywhere, which
# would skip these tests on every leg, fails there.
skip_unless_fixtures_exact <- function() {
  verdict <- fixtures_guard(
    exact = fixtures_exact(),
    facts = fixtures_facts(),
    required = Sys.getenv("ZUPRIMA_FIXTURES_EXACT_ON")
  )
  if (verdict == "fail") {
    stop(paste0(
      "ZUPRIMA_FIXTURES_EXACT_ON matches this build (",
      fixtures_facts(),
      "), but fixtures_exact() says it cannot reproduce the fixtures"
    ))
  }
  if (verdict == "skip") {
    skip("this build is not Linux x86_64 gfortran without fused multiply-add")
  }
  invisible(TRUE)
}

fixtures_facts <- function() {
  paste(Sys.info()[["sysname"]], R.version$platform, zpr_build()$fortran)
}

fixtures_guard <- function(exact, facts, required) {
  if (exact) {
    "run"
  } else if (nzchar(required) && grepl(required, facts)) {
    "fail"
  } else {
    "skip"
  }
}

fixtures_exact_for <- function(sysname, platform, fortran, fma_probe) {
  identical(sysname, "Linux") &&
    grepl("^x86_64-.*-linux-gnu", platform) &&
    startsWith(fortran, "GCC ") &&
    identical(fma_probe, 0)
}

# The constraint of the fixtures' "ball" problem (ctest/problems.h), in the
# same order of operations: x inside the ball of radius 2, sum(x^2) <= 4.
ball <- function(x) {
  s <- 0
  for (xi in x) {
    s <- s + xi * xi
  }
  s - 4
}

# One fixture run through prima_minimize(), every option and constraint as
# the fixture driver (ctest/fixtures.c) gives it: bounds [-2, 0.5] for
# "_bounds", sum(x) <= 3 for "_ineq", sum(x) = 3 for "_eq" and ball() for
# "_ball". PRIMA's warnings are collected, not signalled, in the result's
# "warnings" attribute: LINCOA's "_eq" run starts infeasible and says so.
run_fixture <- function(run, fn = chrosen, history = FALSE) {
  n <- as.integer(run$n)
  has <- function(suffix) endsWith(run$problem, suffix)
  warnings <- character(0)
  result <- withCallingHandlers(
    prima_minimize(
      fn,
      run$x0,
      method = run$solver,
      lower = if (has("_bounds")) -2,
      upper = if (has("_bounds")) 0.5,
      A_ineq = if (has("_ineq")) matrix(1, 1, n),
      b_ineq = if (has("_ineq")) 3,
      A_eq = if (has("_eq")) matrix(1, 1, n),
      b_eq = if (has("_eq")) 3,
      nonlinear = if (has("_ball")) ball,
      control = prima_control(
        rhobeg = run$rhobeg,
        rhoend = run$rhoend,
        maxfun = run$maxfun,
        ftarget = run$ftarget,
        npt = run$npt,
        ctol = run$ctol,
        history = history
      )
    ),
    zuprima_solver_warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  attr(result, "warnings") <- warnings
  result
}

# The fixture runs that start outside their constraints, and the warning
# PRIMA gives for each (lincoa.f90:768): LINCOA's "_eq" run starts at
# sum(x) = -6, where the constraint is sum(x) = 3. COBYLA starts anywhere
# without a word.
fixture_warnings <- function(run) {
  if (run$solver == "lincoa" && run$problem == "chrosen6_eq") {
    "LINCOA: The starting point is infeasible. LINCOA modified the right-hand sides of the constraints to make it feasible"
  } else {
    character(0)
  }
}

# The constraint violation of x for a fixture run, recomputed as PRIMA
# defines it (lincob.f90, cobyla.f90): the largest of 0, each bound's
# violation, |sum(x) - 3| for "_eq", sum(x) - 3 for "_ineq" and ball(x).
fixture_cstrv <- function(run, x) {
  has <- function(suffix) endsWith(run$problem, suffix)
  max(
    0,
    if (has("_bounds")) c(-2 - x, x - 0.5),
    if (has("_ineq")) sum(x) - 3,
    if (has("_eq")) abs(sum(x) - 3),
    if (has("_ball")) ball(x)
  )
}

# The status name of a fixture's PRIMA code (design section 6).
fixture_status <- function(code) {
  unname(zpr_status_names[as.character(code)])
}

# The evaluation a run's value came from (#11, design D28): the row of
# history = TRUE whose f is the value, nearest x. NEWUOA, UOBYQA and BOBYQA
# return x rebuilt as xbase + xopt, which after a base shift can differ from
# that row's x in the last bits; value is always the f of an evaluation.
expect_value_evaluated <- function(result, label = "") {
  rows <- which(result$history$f == result$value)
  gap <- Inf
  for (row in rows) {
    gap <- min(gap, max(abs(result$history$x[row, ] - result$x)))
  }
  expect_lte(
    gap,
    16 * .Machine$double.eps * max(1, abs(result$x)),
    label = paste(label, "distance from x to an evaluation returning value")
  )
}

# What a run reports is fn at its best evaluation: bit for bit at x for
# LINCOA and COBYLA, which return the filter's copy of an evaluated point;
# for the others, the f of an evaluation within rounding of x (D28). The
# run needs history = TRUE.
expect_reported_value <- function(result, fn, label = "") {
  if (result$method %in% c("lincoa", "cobyla")) {
    expect_identical(result$value, fn(result$x), label = label)
  } else {
    expect_value_evaluated(result, label = label)
  }
}

# A result at a known optimum (x_star, f_star) "to rhoend": its value
# within rhoend of f_star (relative to |f_star| when that exceeds 1), and
# x within sqrt(rhoend) of x_star. Near a minimum f - f_star grows with the
# square of x - x_star, so an accuracy of rhoend in f is one of
# sqrt(rhoend) in x. Measured on the fixture problems (2026-12-09): a
# build with fused multiply-add and minqa::bobyqa() land 2e-5 and 1e-4
# from the fixtures' x, and within 4e-9 of f_star.
expect_optimum <- function(x, value, x_star, f_star, rhoend, label = NULL) {
  expect_lte(
    abs(value - f_star),
    rhoend * max(1, abs(f_star)),
    label = if (!is.null(label)) paste(label, "- |f - f*|")
  )
  expect_lte(
    max(abs(x - x_star)),
    sqrt(rhoend),
    label = if (!is.null(label)) paste(label, "- max|x - x*|")
  )
}

# Where a fixture run's minimum is, for the runs that converged (status 0):
# chrosen's global one is (1, ..., 1), with value 0, and the unconstrained
# runs that reach it stand for it. The others stop at a local minimum: the
# bounded and constrained problems have no closed form, and chained
# Rosenbrock has a second minimum near (-1, 1, ..., 1), where LINCOA's
# "chrosen6" run stops. There the upstream run's x and f stand for it, as
# minqa confirms in test-bobyqa.R.
fixture_optimum <- function(run) {
  unconstrained <- !grepl("_", run$problem)
  if (unconstrained && max(abs(run$x - 1)) <= sqrt(run$rhoend)) {
    list(x = rep(1, run$n), f = 0)
  } else {
    list(x = run$x, f = run$f)
  }
}

# The minima upstream PRIMA converges to on a fixture problem, with any of
# its solvers: x and f of every run of the problem with status 0, in all
# five fixture files. Chained Rosenbrock in 6 variables has two minima,
# (1, ..., 1) and one near (-1, 1, ..., 1), and its bounded and
# constrained variants two each; which one a run reaches depends on how
# its arithmetic rounds. Built with fused multiply-add (gfortran 14,
# -march=haswell, 2026-12-09), LINCOA's "chrosen6", "chrosen6_ineq" and
# "chrosen6_eq" runs reach the minimum NEWUOA's and COBYLA's fixtures
# reach, not their own.
fixture_minima <- function(problem) {
  if (is.null(fixture_minima_read[[problem]])) {
    minima <- list()
    for (solver in names(zpr_algorithm)) {
      for (run in read_fixtures(solver)) {
        if (identical(run$problem, problem) && run$status == 0) {
          minima[[length(minima) + 1]] <- list(x = run$x, f = run$f)
        }
      }
    }
    assign(problem, minima, envir = fixture_minima_read)
  }
  fixture_minima_read[[problem]]
}

# What fixture_minima() has read, by problem: the files do not change
# while the tests run.
fixture_minima_read <- new.env()

# (x, value) at one of a fixture problem's minima, "to rhoend" as
# expect_optimum() measures it.
expect_known_minimum <- function(x, value, problem, rhoend, label = problem) {
  at <- function(m) {
    abs(value - m$f) <= rhoend * max(1, abs(m$f)) &&
      max(abs(x - m$x)) <= sqrt(rhoend)
  }
  minima <- fixture_minima(problem)
  expect_gt(length(minima), 0)
  expect_true(
    any(vapply(minima, at, logical(1))),
    label = paste0(label, ", with value ", format(value, digits = 10), ",")
  )
}

# The runs the tests that are not bit for bit make: each fixture's runs,
# without the long ones unless the heavy set is asked for (design section
# 13, the CRAN budget): n = 10, and any that took 1500 evaluations or more
# upstream (COBYLA's, cut at its maxfun). What they check, the other runs
# check at less cost: the chained Rosenbrock problem at n = 6 has every
# solver and every constraint kind the n = 10 run has, COBYLA's cut-off run
# of "rosen2" is the same kind, and its nonlinear constraint is reached to
# a published optimum by HS43 (test-solvers.R). The bit-for-bit tests, on
# the builds that can make them, keep all of the runs.
fixture_runs <- function(solver) {
  runs <- read_fixtures(solver)
  if (heavy_tests()) {
    return(runs)
  }
  Filter(
    function(run) as.integer(run$n) <= 6L && as.numeric(run$nf) < 1500,
    runs
  )
}

# For test-solvers.R: a fixture run through prima_minimize(), bit for bit.
expect_fixture_exact <- function(run) {
  label <- paste(run$solver, run$problem)
  result <- run_fixture(run)
  expect_identical(result$x, run$x, label = label)
  expect_identical(result$value, run$f, label = label)
  expect_identical(result$constraint_violation, run$cstrv, label = label)
  expect_identical(result$evaluations, as.integer(run$nf), label = label)
  expect_identical(result$status, fixture_status(run$status), label = label)
  expect_identical(attr(result, "warnings"), fixture_warnings(run))
}

# On any build: a run that converged upstream converges here, to a minimum
# upstream PRIMA reaches, "to rhoend". A run that ran out of evaluations
# upstream (COBYLA's linear models on chained Rosenbrock) does so here, or,
# on a build that rounds otherwise, converges first: COBYLA's
# "chrosen6_ball" run, cut at 3000 evaluations upstream within 1e-6 of
# its minimum's value, converges after 2861 on GitHub's Ubuntu runners
# (fused multiply-add). Then it must be where the upstream run was going,
# its value within sqrt(rhoend) of the cut-off run's (relative above 1),
# or at a minimum another upstream run reaches. Either way, what a run
# reports is fn and the constraints at its x.
expect_fixture_reached <- function(run) {
  label <- paste(run$solver, run$problem)
  result <- run_fixture(run, history = TRUE)
  ctol <- if (is.null(run$ctol)) 0 else run$ctol
  expect_identical(result$method, run$solver, label = label)
  expect_reported_value(result, chrosen, label = label)
  expect_equal(
    result$constraint_violation,
    fixture_cstrv(run, result$x),
    tolerance = 1e-12,
    label = label
  )
  expect_identical(attr(result, "warnings"), fixture_warnings(run))
  if (run$status == 0) {
    expect_identical(result$status, fixture_status(run$status), label = label)
    expect_known_minimum(
      result$x,
      result$value,
      run$problem,
      run$rhoend,
      label
    )
    expect_lte(result$constraint_violation, ctol)
    expect_true(result$success, label = label)
  } else if (identical(result$status, fixture_status(run$status))) {
    expect_identical(result$evaluations, as.integer(run$maxfun), label = label)
    expect_false(result$success, label = label)
  } else {
    expect_identical(result$status, "small_trust_region", label = label)
    expect_lt(result$evaluations, as.integer(run$maxfun))
    expect_lte(result$constraint_violation, ctol)
    expect_true(result$success, label = label)
    near_cutoff <- abs(result$value - run$f) <=
      sqrt(run$rhoend) * max(1, abs(run$f))
    if (!near_cutoff) {
      expect_known_minimum(
        result$x,
        result$value,
        run$problem,
        run$rhoend,
        label
      )
    }
  }
}
