# The helpers that keep the CRAN suite under its 15 s budget (design section
# 13): expect_identical(), expect_true(), expect_false() and expect_null()
# with fast paths and quick_expectations() (helper-fast.R), and
# invalid_refusal() (helper-runs.R). A fast path that passed what testthat's
# fails would hide every failure of the hundreds of calls; one that failed
# what it passes would be found at once.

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

test_that("expect_true(), expect_false() and expect_null() pass what testthat passes and fail the rest", {
  expect_success(expect_true(TRUE))
  expect_success(expect_false(FALSE))
  expect_success(expect_null(NULL))
  # What each refuses is a failure, as testthat's (one expectation each, so
  # the table is cheap: expect_failure() costs about 10 ms a call).
  fails <- function(code) identical(expectation_outcomes(code), "failure")
  expect_true(fails(expect_true(FALSE)))
  expect_true(fails(expect_true(NA)))
  expect_true(fails(expect_true(1)))
  expect_true(fails(expect_true("TRUE")))
  expect_true(fails(expect_true(c(TRUE, TRUE))))
  expect_true(fails(expect_true(NULL)))
  expect_true(fails(expect_false(TRUE)))
  expect_true(fails(expect_false(NA)))
  expect_true(fails(expect_false(0)))
  expect_true(fails(expect_null(1)))
  expect_true(fails(expect_null(list())))
  # With testthat's own message, label and expressions.
  expect_failure(expect_true(FALSE), "to be TRUE")
  expect_failure(expect_false(TRUE), "to be FALSE")
  expect_failure(expect_null(1), "to be NULL")
  expect_failure(expect_true(FALSE, label = "my label"), "my label")
  one <- FALSE
  expect_failure(expect_true(one), "`one`")
})

test_that("quick_expectations() registers the passes once and reports every failure", {
  # What passes is one expectation, however many; nothing passing, none.
  expect_identical(
    expectation_outcomes(quick_expectations(
      for (i in 1:50) {
        expect_true(TRUE)
      }
    )),
    "success"
  )
  expect_identical(expectation_outcomes(quick_expectations(NULL)), character())
  # What fails is reported as it is, each one, with its own message.
  outcomes <- expectation_outcomes(
    quick_expectations({
      expect_true(TRUE)
      expect_true(FALSE, label = "first")
      expect_identical(1, 2, label = "second")
      expect_true(TRUE)
    })
  )
  expect_identical(sort(outcomes), c("failure", "failure", "success"))
  expect_failure(quick_expectations(expect_true(FALSE)), "to be TRUE")
  expect_failure(quick_expectations(expect_gt(1, 2)), "Expected 1 > 2")
  # A skip, an error and a warning go through.
  expect_condition(
    quick_expectations({
      expect_true(TRUE)
      skip("on purpose")
    }),
    class = "skip"
  )
  expect_error(quick_expectations(stop("boom")), "boom")
  expect_warning(quick_expectations(warning("careful")), "careful")
  # Its value is the code's, and the code runs in the caller's frame.
  here <- 3
  expect_identical(quick_expectations(here + 1), 4)
})

test_that("no test file leaves the random number generator seeded (#48)", {
  # testthat's shuffle draws each file's order from the global generator,
  # so a file that seeds it and leaves it so fixes every later file's order
  # whatever ZUPRIMA_TEST_SEED says. The files that call set.seed() are
  # found by name, and each is run, without the heavy tests, its
  # generator's state compared before and after.
  withr::local_envvar(ZUPRIMA_HEAVY_TESTS = "false")
  files <- list.files(test_path(), pattern = "^test-.*[.]R$")
  seeding <- character(0)
  for (file in files) {
    calls <- all.names(parse(test_path(file), keep.source = FALSE))
    if ("set.seed" %in% calls) {
      seeding <- c(seeding, file)
    }
  }
  expect_true("test-problems.R" %in% seeding)
  withr::local_seed(20261210)
  for (file in seeding) {
    before <- .Random.seed
    testthat::test_file(
      test_path(file),
      reporter = "silent",
      package = "zuprima",
      load_package = "none"
    )
    expect_identical(.Random.seed, before, label = file)
  }
})
