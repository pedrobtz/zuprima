# expect_identical() with a fast path. testthat 3's takes about 5 ms a call
# (waldo builds a comparison it then throws away when the objects are the
# same), and the suite makes thousands of them in its loops over fixtures
# and random arguments; the CRAN suite's budget is 15 s (design section 13,
# the measurement command is in CLAUDE.md). What passes here passes there:
# identical() objects are identical to waldo too. What does not pass is
# handed to testthat's own expect_identical() with the call as written, so
# its failure message is the one testthat gives.
expect_identical <- function(
  object,
  expected,
  ...,
  info = NULL,
  label = NULL,
  expected.label = NULL
) {
  if (identical(object, expected)) {
    succeed()
    return(invisible(object))
  }
  call <- match.call()
  call[[1]] <- quote(testthat::expect_identical)
  eval(call, parent.frame())
}

# expect_true(), expect_false() and expect_null() the same way: testthat 3
# compares with waldo for each, about 3 ms a call in a test.
expect_true <- function(object, info = NULL, label = NULL) {
  if (isTRUE(object)) {
    succeed()
    return(invisible(object))
  }
  call <- match.call()
  call[[1]] <- quote(testthat::expect_true)
  eval(call, parent.frame())
}

expect_false <- function(object, info = NULL, label = NULL) {
  if (isFALSE(object)) {
    succeed()
    return(invisible(object))
  }
  call <- match.call()
  call[[1]] <- quote(testthat::expect_false)
  eval(call, parent.frame())
}

expect_null <- function(object, info = NULL, label = NULL) {
  if (is.null(object)) {
    succeed()
    return(invisible(object))
  }
  call <- match.call()
  call[[1]] <- quote(testthat::expect_null)
  eval(call, parent.frame())
}

# The expectations of a test that pass are registered once, not one by one:
# testthat finds each one's source line when it is registered, about 1 ms
# on Linux and more on Windows, and a test of random cases or of every
# solver makes hundreds. Any expectation that does not pass, a skip, an
# error or a warning goes to the reporter as it is. A test of hundreds of
# expectations is wrapped as
#   test_that("...", quick_expectations({ ... }))
# (the braces are the test's body; its local_*() calls and defers attach to
# the test's own environment as before).
quick_expectations <- function(code) {
  passed <- 0L
  value <- withCallingHandlers(
    code,
    expectation_success = function(e) {
      passed <<- passed + 1L
      invokeRestart("continue_test")
    }
  )
  if (passed > 0L) {
    succeed(paste(passed, "expectations passed"))
  }
  invisible(value)
}
