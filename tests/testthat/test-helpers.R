# The two helpers that keep the CRAN suite under its 15 s budget (design
# section 13): expect_identical() with a fast path (helper-fast.R) and
# invalid_refusal() (helper-runs.R). A fast path that passed what testthat's fails
# would hide every failure of the 376 calls; one that failed what it passes
# would be found at once.

test_that("expect_identical() passes what is identical", {
  expect_success(expect_identical(c(a = 1), c(a = 1)))
  expect_success(expect_identical(NA_real_, NA_real_))
  expect_success(expect_identical(list(1, "a"), list(1, "a")))
})

test_that("expect_identical() fails what is not, with testthat's message", {
  expect_failure(expect_identical(1, 1 + 1e-15), "to be identical to")
  expect_failure(expect_identical(1L, 1), "to be identical to")
  expect_failure(expect_identical(c(a = 1), c(b = 1)), "to be identical to")
  expect_failure(expect_identical(NA_real_, NaN), "to be identical to")
  expect_failure(expect_identical(1, 2, label = "my label"), "my label")
  expect_failure(
    expect_identical(1, 2, expected.label = "their label"),
    "their label"
  )
})

test_that("expect_identical() names the expressions it was given", {
  one <- 1
  two <- 2
  expect_failure(expect_identical(one, two), "`one`")
  expect_failure(expect_identical(one, two), "`two`")
})

test_that("invalid_refusal() returns a refusal and fails on anything else", {
  cnd <- invalid_refusal(prima_minimize(never, numeric(0)))
  expect_s3_class(cnd, "zuprima_invalid_argument")
  expect_failure(invalid_refusal(1), "S3 object")
  expect_failure(invalid_refusal(NULL), "S3 object")
  # Another error is not a refusal: it ends the test, as under expect_error().
  expect_error(invalid_refusal(stop("another")), "another")
})
