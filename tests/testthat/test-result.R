# The result (design section 5, D8): the fields zuprima shares with zuqp,
# every field of section 5's table with its type, and how a result prints.
# The snapshots say `cran = TRUE`: R CMD check on CI (r-lib's
# check-r-package) does not set NOT_CRAN, and without it they would run on
# no leg. What they show depends only on R's own format().

test_that(
  "a result starts with zuqp's shared fields, of zuqp's types",
  quick_expectations({
    for (method in memory_methods()) {
      result <- untraced(method)
      expect_identical(
        names(result)[seq_along(zuqp_shared)],
        names(zuqp_shared),
        label = method
      )
      for (field in names(zuqp_shared)) {
        expect_type(result[[field]], zuqp_shared[[field]])
      }
    }
  })
)

test_that(
  "every result has section 5's fields, in order, with their types",
  quick_expectations({
    for (method in memory_methods()) {
      expect_result_shape(untraced(method), 3, label = method)
      expect_result_shape(
        traced(method, control = list(maxfun = 40, history = TRUE))$result,
        3,
        history = TRUE,
        label = method
      )
    }
    # A result attached to an error has the same shape.
    err <- expect_error(prima_minimize(
      function(x) stop("no"),
      c(1, 2),
      control = list(history = TRUE)
    ))
    expect_result_shape(err$result, 2, history = TRUE)
    stopped <- traced("cobyla", answer = function(k) TRUE)$result
    expect_result_shape(stopped, 3)
  })
)

test_that("a result prints its solver, status, point and counts", {
  expect_snapshot(print(hand_result()), cran = TRUE)
  expect_snapshot(
    print(hand_result(
      x = c(alpha = 0.123456789, beta = -12345.6789),
      status = "maxfun_reached",
      success = FALSE,
      message = "Return from BOBYQA because the objective function has been evaluated MAXFUN times",
      method = "bobyqa"
    )),
    cran = TRUE
  )
})

test_that("a constrained result prints its violation and constraint values", {
  history <- structure(
    list(
      x = matrix(c(-1.2, 1, 0.5, 0.6), 2, 2),
      f = c(24.2, 3.1),
      cstrv = c(0, 0.25)
    ),
    class = "data.frame",
    row.names = c(NA, -2L)
  )
  expect_snapshot(
    print(hand_result(
      x = c(0.5, 0.6),
      value = 3.1,
      status = "small_trust_region",
      success = FALSE,
      constraint_violation = 0.25,
      nonlinear = c(0.25, -1e-12),
      method = "cobyla",
      message = "Return from COBYLA because the trust region radius reaches its lower bound",
      evaluations = 2L,
      history = history
    )),
    cran = TRUE
  )
})

test_that("a result with no evaluation prints NA, and long vectors are cut", {
  expect_snapshot(
    print(hand_result(
      x = c(1, 2),
      value = NA_real_,
      status = "terminated",
      success = FALSE,
      message = "`fn` signalled an error at evaluation 1.",
      evaluations = 1L,
      constraint_violation = NA_real_,
      nonlinear = NULL,
      method = "cobyla"
    )),
    cran = TRUE
  )
  expect_snapshot(print(hand_result(x = seq(0.5, 6, by = 0.5))), cran = TRUE)
})

test_that("a result prints with R's options for numbers", {
  withr::local_options(OutDec = ",", digits = 3, scipen = -5)
  expect_snapshot(print(hand_result(x = c(a = 1.5, b = 1e-3))), cran = TRUE)
})

test_that(
  "print() returns the result invisibly, and format() its lines",
  quick_expectations({
    result <- hand_result()
    out <- utils::capture.output(printed <- withVisible(print(result)))
    expect_false(printed$visible)
    expect_identical(printed$value, result)
    expect_identical(out, format(result))
    expect_type(format(result), "character")
    expect_identical(
      format(result)[[1]],
      "<zuprima_result> NEWUOA: small_trust_region (success)"
    )
    expect_true(any(startsWith(format(result), "  evaluations")))
  })
)

test_that(
  "format() takes the digits to show, and print() passes them on",
  quick_expectations({
    result <- hand_result(x = c(pi, exp(1)), value = 1 / 3)
    expect_identical(
      grep("^  (x|value) ", format(result, digits = 3), value = TRUE),
      c("  x            3.14 2.72", "  value        0.333")
    )
    expect_identical(
      grep("^  value ", format(result, digits = 9), value = TRUE),
      "  value        0.333333333"
    )
    expect_identical(
      utils::capture.output(print(result, digits = 3)),
      format(result, digits = 3)
    )
    # Any other argument in ... is ignored by format(), through print() too
    # (#63): nsmall would add decimals to every number.
    expect_identical(format(result, nsmall = 5), format(result))
    expect_identical(
      utils::capture.output(print(result, nsmall = 5)),
      format(result)
    )
    # The default is R's digits option less 3, as print.lm() shows numbers.
    withr::local_options(digits = 10)
    expect_identical(
      grep("^  value ", format(result), value = TRUE),
      "  value        0.3333333"
    )
  })
)

test_that(
  "names of x print as given, repeated or not ASCII",
  quick_expectations({
    result <- hand_result(x = stats::setNames(c(1, 2, 3), c("a", "a", "β")))
    line <- grep("^  x ", format(result), value = TRUE)
    expect_identical(line, "  x            a = 1, a = 2, β = 3")
  })
)

test_that(
  "a real run prints",
  quick_expectations({
    result <- prima_minimize(sphere, c(1, 1), method = "newuoa")
    out <- format(result)
    expect_identical(
      out[[1]],
      "<zuprima_result> NEWUOA: small_trust_region (success)"
    )
    expect_identical(
      grep("^  evaluations", out, value = TRUE),
      paste0("  evaluations  ", result$evaluations)
    )
  })
)
