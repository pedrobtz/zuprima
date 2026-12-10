# skip_heavy() (helper-heavy.R) decides whether the heavy problem sets run.
# A wrong answer either hides them everywhere or runs them on CRAN.

test_that("skip_heavy() skips unless ZUPRIMA_HEAVY_TESTS is true", {
  for (value in list(NA, "", "false", "1", "yes")) {
    withr::local_envvar(ZUPRIMA_HEAVY_TESTS = value)
    expect_condition(skip_heavy(), class = "skip")
  }
})

test_that("skip_heavy() lets the test run when ZUPRIMA_HEAVY_TESTS is true", {
  for (value in c("true", "TRUE", "True")) {
    withr::local_envvar(ZUPRIMA_HEAVY_TESTS = value)
    expect_no_condition(skip_heavy())
  }
})

test_that("cases() draws the cheap number unless the heavy set is asked for", {
  withr::local_envvar(ZUPRIMA_HEAVY_TESTS = NA)
  expect_identical(cases(80, 300), 80)
  withr::local_envvar(ZUPRIMA_HEAVY_TESTS = "false")
  expect_identical(cases(80, 300), 80)
  withr::local_envvar(ZUPRIMA_HEAVY_TESTS = "true")
  expect_identical(cases(80, 300), 300)
})

test_that("fixture_runs() leaves out the long runs unless the heavy set is asked for", {
  withr::local_envvar(ZUPRIMA_HEAVY_TESTS = NA)
  for (solver in c("newuoa", "uobyqa", "bobyqa", "lincoa", "cobyla")) {
    runs <- fixture_runs(solver)
    expect_gt(length(runs), 0)
    expect_true(all(vapply(runs, function(run) as.integer(run$n) <= 6L, TRUE)))
    expect_true(all(vapply(
      runs,
      function(run) as.numeric(run$nf) < 1500,
      TRUE
    )))
  }
  # What is left out is what the file holds: COBYLA's three cut-off runs and
  # every n = 10 run, and nothing else.
  left_out <- function(solver) {
    setdiff(
      vapply(read_fixtures(solver), function(run) run$problem, ""),
      vapply(fixture_runs(solver), function(run) run$problem, "")
    )
  }
  expect_identical(
    left_out("cobyla"),
    c("chrosen6", "chrosen10", "chrosen6_ball")
  )
  expect_identical(left_out("newuoa"), "chrosen10")
  withr::local_envvar(ZUPRIMA_HEAVY_TESTS = "true")
  for (solver in c("newuoa", "cobyla")) {
    expect_identical(
      length(fixture_runs(solver)),
      length(read_fixtures(solver))
    )
  }
})
