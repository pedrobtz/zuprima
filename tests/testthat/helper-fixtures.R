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
  for (key in c("x0", "x", "rhobeg", "rhoend", "ftarget", "f", "cstrv")) {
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

fixtures_exact_for <- function(sysname, platform, fortran, fma_probe) {
  identical(sysname, "Linux") &&
    grepl("^x86_64-.*-linux-gnu", platform) &&
    startsWith(fortran, "GCC ") &&
    identical(fma_probe, 0)
}

# One fixture run through prima_minimize(), every option as the fixture
# gives it.
run_fixture <- function(run, fn = chrosen) {
  bounded <- grepl("_bounds$", run$problem)
  prima_minimize(
    fn,
    run$x0,
    method = run$solver,
    lower = if (bounded) -2,
    upper = if (bounded) 0.5,
    control = prima_control(
      rhobeg = run$rhobeg,
      rhoend = run$rhoend,
      maxfun = run$maxfun,
      ftarget = run$ftarget,
      npt = run$npt
    )
  )
}

# The status name of a fixture's PRIMA code (design section 6).
fixture_status <- function(code) {
  unname(zpr_status_names[as.character(code)])
}

# A result at a known optimum (x_star, f_star) "to rhoend": its value
# within rhoend of f_star (relative to |f_star| when that exceeds 1), and
# x within sqrt(rhoend) of x_star. Near a minimum f - f_star grows with the
# square of x - x_star, so an accuracy of rhoend in f is one of
# sqrt(rhoend) in x. Measured on the fixture problems (2026-12-09): a
# build with fused multiply-add and minqa::bobyqa() land 2e-5 and 1e-4
# from the fixtures' x, and within 4e-9 of f_star.
expect_optimum <- function(x, value, x_star, f_star, rhoend) {
  expect_lte(abs(value - f_star), rhoend * max(1, abs(f_star)))
  expect_lte(max(abs(x - x_star)), sqrt(rhoend))
}

# Where the fixture problems' minima are: chrosen's is (1, ..., 1) with
# value 0; with bounds it has no closed form, and the upstream run's x and
# f stand for it, as minqa::bobyqa() confirms in test-bobyqa.R.
fixture_optimum <- function(run) {
  if (grepl("_bounds$", run$problem)) {
    list(x = run$x, f = run$f)
  } else {
    list(x = rep(1, run$n), f = 0)
  }
}
