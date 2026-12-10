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
