# Helpers for test-result.R: the result's fields and results made by hand.

# zuqp's result fields that zuprima shares, in zuqp's order, with their types
# (zuqp's design section 5: x, the solution; value, the objective at x;
# status, a string; success, a logical). zuqp is not on CRAN, so the
# designs' tables are the oracle.
zuqp_shared <- c(
  x = "double",
  value = "double",
  status = "character",
  success = "logical"
)

# Design section 5's table, in order, with each field's type.
result_fields <- c(
  zuqp_shared,
  message = "character",
  evaluations = "integer",
  constraint_violation = "double",
  nonlinear = "double",
  method = "character",
  history = "NULL"
)

expect_result_shape <- function(result, n, history = FALSE, label = "") {
  expect_s3_class(result, "zuprima_result")
  expect_named(result, names(result_fields))
  types <- result_fields
  if (history) {
    types[["history"]] <- "list"
  }
  for (field in names(types)) {
    expect_type(result[[field]], types[[field]])
  }
  for (field in c("value", "status", "success", "message", "evaluations")) {
    expect_length(result[[field]], 1)
  }
  expect_length(result$x, n)
  expect_true(result$status %in% zpr_status_names, label = label)
  expect_length(result$constraint_violation, 1)
  expect_length(result$method, 1)
  if (history) {
    expect_s3_class(result$history, "data.frame")
  }
}

# Results made by hand, so that what prints does not depend on the
# platform's arithmetic.
hand_result <- function(...) {
  fields <- list(
    x = c(1, 1),
    value = 2.0109e-14,
    status = "small_trust_region",
    success = TRUE,
    message = "Return from NEWUOA because the trust region radius reaches its lower bound",
    evaluations = 186L,
    constraint_violation = 0,
    nonlinear = numeric(0),
    method = "newuoa",
    history = NULL
  )
  given <- list(...)
  fields[names(given)] <- given
  structure(fields, class = "zuprima_result")
}
