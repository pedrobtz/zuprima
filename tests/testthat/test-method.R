# PRIMA's automatic choice of solver (design section 5, D6) and which
# solver takes which constraint. The oracle is upstream PRIMA's own rule,
# minimize() in python/prima/__init__.py at the vendored commit, copied
# here as python_method() and python_refuses():
#
#   if method is None:
#       if nonlinear_constraint_function is not None: method = "cobyla"
#       elif linear_constraint is not None:           method = "lincoa"
#       elif bounds is not None:                      method = "bobyqa"
#       else:                                         method = "newuoa"
#   else:
#       if method != "cobyla" and nonlinear ...:              raise
#       if method not in ("cobyla", "lincoa") and linear ...: raise
#       if method not in ("cobyla", "bobyqa", "lincoa") and bounds ...: raise
#
# "Given" is Python's "is not None": an infinite bound is a bound.
# The rule's copy and the runs are in helper-method.R.

test_that(
  "method = NULL chooses as PRIMA does, for every set of constraints",
  quick_expectations({
    for (i in seq_len(nrow(method_cases))) {
      case <- method_cases[i, ]
      want <- python_method(case$nonlinear, case$linear, case$bounds)
      got <- run_choice(NULL, case$nonlinear, case$linear, case$bounds)$method
      expect_identical(
        got,
        want,
        label = paste(names(case)[unlist(case)], collapse = "+")
      )
    }
  })
)

test_that(
  "method = NULL runs exactly as the solver it chooses, named",
  quick_expectations({
    for (i in seq_len(nrow(method_cases))) {
      case <- method_cases[i, ]
      chosen <- python_method(case$nonlinear, case$linear, case$bounds)
      expect_identical(
        run_choice(NULL, case$nonlinear, case$linear, case$bounds),
        run_choice(chosen, case$nonlinear, case$linear, case$bounds),
        label = paste(names(case)[unlist(case)], collapse = "+")
      )
    }
  })
)

test_that(
  "each branch of the rule is taken alone",
  quick_expectations({
    expect_identical(run_choice(NULL, FALSE, FALSE, FALSE)$method, "newuoa")
    expect_identical(run_choice(NULL, FALSE, FALSE, TRUE)$method, "bobyqa")
    expect_identical(run_choice(NULL, FALSE, TRUE, FALSE)$method, "lincoa")
    expect_identical(
      run_choice(NULL, FALSE, TRUE, FALSE, eq = TRUE)$method,
      "lincoa"
    )
    expect_identical(run_choice(NULL, TRUE, FALSE, FALSE)$method, "cobyla")
  })
)

test_that(
  "nonlinear constraints come before linear ones, and both before bounds",
  quick_expectations({
    expect_identical(run_choice(NULL, TRUE, TRUE, TRUE)$method, "cobyla")
    expect_identical(run_choice(NULL, TRUE, FALSE, TRUE)$method, "cobyla")
    expect_identical(run_choice(NULL, FALSE, TRUE, TRUE)$method, "lincoa")
    expect_identical(
      run_choice(NULL, FALSE, TRUE, TRUE, eq = TRUE)$method,
      "lincoa"
    )
  })
)

test_that(
  "any bound counts, even one bound or an infinite one",
  quick_expectations({
    # x0 more than rhobeg (1) from every bound, where BOBYQA starts at x0.
    run <- function(...) {
      prima_minimize(sphere, c(5, 5), ..., control = list(maxfun = 12))
    }
    expect_identical(run(lower = 0)$method, "bobyqa")
    expect_identical(run(upper = 10)$method, "bobyqa")
    expect_identical(run(lower = -Inf, upper = Inf)$method, "bobyqa")
  })
)

test_that(
  "a solver given a constraint it cannot take is refused, as PRIMA's rule says",
  quick_expectations({
    for (method in names(zpr_algorithm)) {
      for (i in seq_len(nrow(method_cases))) {
        case <- method_cases[i, ]
        label <- paste(
          method,
          paste(names(case)[unlist(case)], collapse = "+")
        )
        if (python_refuses(method, case$nonlinear, case$linear, case$bounds)) {
          expect_error(
            run_choice(method, case$nonlinear, case$linear, case$bounds),
            class = "zuprima_invalid_argument",
            label = label
          )
        } else {
          result <- run_choice(method, case$nonlinear, case$linear, case$bounds)
          expect_identical(result$method, method, label = label)
        }
      }
    }
  })
)

test_that(
  "equality constraints are linear constraints for the rule",
  quick_expectations({
    for (method in c("newuoa", "uobyqa", "bobyqa")) {
      expect_error(
        run_choice(method, FALSE, TRUE, FALSE, eq = TRUE),
        class = "zuprima_invalid_argument",
        label = method
      )
    }
    for (method in c("lincoa", "cobyla")) {
      result <- run_choice(method, FALSE, TRUE, FALSE, eq = TRUE)
      expect_identical(result$method, method)
    }
  })
)
