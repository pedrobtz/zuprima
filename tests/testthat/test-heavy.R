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
