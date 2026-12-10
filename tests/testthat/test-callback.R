# The callback (design sections 4 and 5, D3, D17): what PRIMA reports at
# each iteration reaches it, TRUE from it ends the run cleanly, and an
# error, an interrupt or any other exit from it takes fn's paths. PRIMA's
# callback has no user data, so zuprima finds the run through one static
# pointer, saved and restored around every run: a run nested inside fn or
# the callback must leave the outer run exactly as it was.

test_that(
  "the callback gets PRIMA's best point so far, by name",
  quick_expectations({
    for (method in memory_methods()) {
      t <- traced(method)
      calls <- t$log$calls
      expect_gt(length(calls), 2)
      field <- function(name, type) vapply(calls, `[[`, type, name)
      expect_identical(
        unique(lapply(calls, names)),
        list(c(callback_arguments, "seen")),
        label = method
      )
      # Once after the initial evaluations, then at the end of each
      # trust-region iteration.
      expect_identical(
        field("iteration", integer(1)),
        seq_along(calls) - 1L,
        label = method
      )
      # PRIMA's count of evaluations is the number of calls of fn.
      seen <- field("seen", integer(1))
      expect_identical(field("evaluations", integer(1)), seen, label = method)
      # The value is one fn returned, at a point PRIMA rebuilds from its base
      # point and interpolation set.
      value <- field("value", numeric(1))
      at <- match(value, t$log$f)
      expect_true(all(at <= seen), label = method)
      x <- t(vapply(calls, `[[`, numeric(3), "x"))
      expect_identical(colnames(x), c("a", "b", "c"))
      expect_equal(
        x,
        do.call(rbind, t$log$x[at]),
        tolerance = 1e-14,
        label = method
      )
      cstrv <- field("constraint_violation", numeric(1))
      if (method %in% c("newuoa", "uobyqa", "bobyqa")) {
        best <- vapply(seen, function(k) min(t$log$f[seq_len(k)]), numeric(1))
        expect_identical(value, best, label = method)
        expect_identical(cstrv, rep(0, length(calls)), label = method)
      } else {
        expect_equal(
          cstrv,
          vapply(at, function(k) case_cstrv(method, t$log$x[[k]]), numeric(1)),
          tolerance = 1e-14,
          label = method
        )
      }
      expect_identical(
        lapply(calls, `[[`, "nonlinear"),
        if (method == "cobyla") {
          t$log$c[at]
        } else {
          rep(list(numeric(0)), length(calls))
        },
        label = method
      )
    }
  })
)

test_that(
  "a callback returning TRUE ends the run, with no evaluation after it",
  quick_expectations({
    for (method in memory_methods()) {
      for (k in c(1, 3)) {
        label <- paste(method, k)
        t <- traced(method, answer = function(i) i == k)
        result <- t$result
        calls <- t$log$calls
        expect_length(calls, k)
        expect_identical(result$status, "terminated", label = label)
        expect_false(result$success, label = label)
        expect_identical(
          result$message,
          "Callback function requested termination of optimization",
          label = label
        )
        expect_identical(result$evaluations, calls[[k]]$seen, label = label)
        expect_length(t$log$x, calls[[k]]$seen)
        expect_identical(result$value, calls[[k]]$value, label = label)
        expect_identical(result$x, calls[[k]]$x, label = label)
        expect_no_run_left()
      }
    }
  })
)

test_that(
  "only TRUE stops the run; any other value lets it go on",
  quick_expectations({
    plain <- untraced("bobyqa")
    for (value in list(FALSE, NULL, NA, c(TRUE, TRUE), "TRUE", 1, list(TRUE))) {
      t <- traced("bobyqa", answer = function(i) value)
      expect_identical(t$result, plain, label = deparse(value))
    }
    # isTRUE() says a named TRUE is TRUE.
    t <- traced("bobyqa", answer = function(i) c(stop = i == 2))
    expect_identical(t$result$status, "terminated")
    expect_length(t$log$calls, 2)
  })
)

test_that(
  "a callback leaves the run as it would be without one",
  quick_expectations({
    for (method in memory_methods()) {
      expect_identical(traced(method)$result, untraced(method), label = method)
    }
  })
)

test_that(
  "an error in the callback is raised again with the result",
  quick_expectations({
    for (method in memory_methods()) {
      t <- NULL
      err <- expect_error(
        traced(method, answer = function(i) {
          if (i == 3) {
            stop(structure(
              class = c("my_error", "error", "condition"),
              list(message = "third", call = NULL)
            ))
          }
          FALSE
        }),
        class = "my_error"
      )
      expect_identical(conditionMessage(err), "third")
      result <- err$result
      expect_s3_class(result, "zuprima_result")
      expect_identical(result$status, "terminated", label = method)
      expect_false(result$success, label = method)
      expect_match(
        result$message,
        "^`callback` signalled an error after evaluation [0-9]+[.]$"
      )
      expect_no_run_left()
    }
  })
)

test_that(
  "no evaluation follows an error in the callback",
  quick_expectations({
    seen <- 0L
    at_error <- NA_integer_
    fn <- function(x) {
      seen <<- seen + 1L
      chrosen(x)
    }
    err <- expect_error(
      prima_minimize(
        fn,
        c(-1, -1, -1),
        method = "newuoa",
        callback = function(x, value, evaluations, ...) {
          if (evaluations >= 20) {
            at_error <<- seen
            stop("enough")
          }
          FALSE
        }
      ),
      "enough"
    )
    expect_identical(seen, at_error)
    expect_identical(err$result$evaluations, at_error)
    expect_match(
      err$result$message,
      paste0("after evaluation ", at_error, "[.]$")
    )
  })
)

test_that(
  "the callback is not called once fn has failed",
  quick_expectations({
    calls <- list()
    fn <- function(x) {
      if (x[[1]] > -0.9) {
        stop("fn failed")
      }
      chrosen(x)
    }
    err <- expect_error(
      prima_minimize(
        fn,
        c(-1, -1),
        method = "bobyqa",
        lower = -2,
        upper = 2,
        callback = function(...) {
          calls[[length(calls) + 1]] <<- list(...)
          FALSE
        }
      ),
      "fn failed"
    )
    evaluations <- vapply(calls, `[[`, integer(1), "evaluations")
    expect_true(all(evaluations < err$result$evaluations))
    expect_match(err$result$message, "^`fn` signalled an error")
    expect_no_run_left()
  })
)

test_that(
  "an interrupt in the callback ends the run and is signalled",
  quick_expectations({
    seen <- 0L
    fn <- function(x) {
      seen <<- seen + 1L
      chrosen(x)
    }
    at <- NA_integer_
    cnd <- tryCatch(
      prima_minimize(
        fn,
        c(-1, -1, -1),
        method = "newuoa",
        callback = function(iteration, ...) {
          if (iteration == 4) {
            at <<- seen
            signalCondition(interrupt_condition())
          }
          FALSE
        }
      ),
      interrupt = function(cnd) cnd
    )
    expect_s3_class(cnd, "interrupt")
    expect_identical(seen, at)
    expect_identical(cnd$result$status, "terminated")
    expect_identical(cnd$result$evaluations, at)
    expect_no_run_left()
  })
)

test_that(
  "a real SIGINT before the callback is taken at its poll (#49)",
  quick_expectations({
    # BOBYQA makes its npt = 5 initial evaluations before its first
    # callback: a SIGINT during the fifth is taken by the poll at the start
    # of the callback's guard, before the callback runs (design D17).
    skip_on_os("windows")
    calls <- 0L
    l <- logged(function(x) {
      if (length(l$log$x) == 5) {
        tools::pskill(Sys.getpid(), tools::SIGINT)
      }
      sphere(x)
    })
    cnd <- tryCatch(
      prima_minimize(
        l$fn,
        c(1, 1),
        method = "bobyqa",
        lower = -2,
        upper = 2,
        callback = function(...) {
          calls <<- calls + 1L
          FALSE
        }
      ),
      interrupt = function(cnd) cnd
    )
    expect_s3_class(cnd, "interrupt")
    expect_identical(calls, 0L)
    expect_length(l$log$x, 5)
    expect_identical(cnd$result$evaluations, 5L)
    expect_identical(cnd$result$status, "terminated")
    expect_no_run_left()
  })
)

test_that(
  "an interrupt in the callback that no handler takes goes to the top level",
  quick_expectations({
    out <- withRestarts(
      prima_minimize(
        chrosen,
        c(-1, -1),
        method = "bobyqa",
        callback = function(...) {
          signalCondition(interrupt_condition())
          FALSE
        }
      ),
      abort = function() "aborted"
    )
    expect_identical(out, "aborted")
    expect_no_run_left()
  })
)

test_that(
  "a restart invoked in the callback is taken after PRIMA returns",
  quick_expectations({
    seen <- 0L
    fn <- function(x) {
      seen <<- seen + 1L
      chrosen(x)
    }
    out <- withRestarts(
      prima_minimize(
        fn,
        c(-1, -1),
        method = "bobyqa",
        callback = function(iteration, ...) {
          if (iteration == 2) {
            invokeRestart("give_up", seen)
          }
          FALSE
        }
      ),
      give_up = function(at) at
    )
    # No evaluation after the restart was invoked.
    expect_identical(out, seen)
    expect_no_run_left()
    # PRIMA returned normally: the next run is unaffected.
    again <- prima_minimize(chrosen, c(-1, -1), method = "bobyqa")
    expect_identical(again$status, "small_trust_region")
  })
)

test_that(
  "a handler outside prima_minimize() can take a warning from the callback",
  quick_expectations({
    seen <- 0L
    fn <- function(x) {
      seen <<- seen + 1L
      chrosen(x)
    }
    at <- NA_integer_
    out <- tryCatch(
      prima_minimize(
        fn,
        c(-1, -1),
        method = "bobyqa",
        callback = function(iteration, ...) {
          if (iteration == 3) {
            at <<- seen
            warning("from the callback")
          }
          FALSE
        }
      ),
      warning = function(w) conditionMessage(w)
    )
    expect_identical(out, "from the callback")
    expect_identical(seen, at)
    expect_no_run_left()
  })
)

test_that(
  "a warning from the callback that a calling handler takes leaves the run alone",
  quick_expectations({
    quiet <- prima_minimize(chrosen, c(-1, -1), method = "bobyqa")
    warned <- 0L
    calls <- 0L
    loud <- withCallingHandlers(
      prima_minimize(
        chrosen,
        c(-1, -1),
        method = "bobyqa",
        callback = function(...) {
          calls <<- calls + 1L
          warning("noisy")
          FALSE
        }
      ),
      warning = function(w) {
        warned <<- warned + 1L
        invokeRestart("muffleWarning")
      }
    )
    expect_identical(loud, quiet)
    expect_gt(calls, 0L)
    expect_identical(warned, calls)
  })
)

test_that(
  "the callback gets none of the arguments in ...",
  quick_expectations({
    got <- NULL
    result <- prima_minimize(
      function(x, shift) sum((x - shift)^2),
      c(0, 0),
      method = "bobyqa",
      lower = -5,
      upper = 5,
      shift = 1,
      callback = function(...) {
        got <<- names(list(...))
        FALSE
      }
    )
    expect_identical(got, callback_arguments)
    expect_equal(result$x, c(1, 1), tolerance = 1e-6)
  })
)

test_that(
  "a callback that cannot take the arguments fails as an error in it",
  quick_expectations({
    err <- expect_error(
      prima_minimize(
        chrosen,
        c(-1, -1),
        method = "bobyqa",
        callback = function(x) FALSE
      ),
      "unused argument"
    )
    expect_identical(err$result$status, "terminated")
    expect_match(err$result$message, "^`callback` signalled an error")
    expect_no_run_left()
  })
)

test_that(
  "COBYLA's evaluation of x0 is counted before its first callback",
  quick_expectations({
    t <- traced("cobyla")
    # x0 is evaluated by zuprima, then PRIMA evaluates n more points before
    # its first callback.
    expect_identical(t$log$calls[[1]]$evaluations, 4L)
    expect_identical(t$log$x[[1]], c(a = -1.2, b = 1, c = 0.5))
  })
)

test_that(
  "a callback is not called when COBYLA's evaluation of x0 fails",
  quick_expectations({
    called <- FALSE
    expect_error(
      prima_minimize(
        function(x) stop("at x0"),
        c(1, 2),
        nonlinear = function(x) sum(x^2) - 1,
        callback = function(...) {
          called <<- TRUE
          FALSE
        }
      ),
      "at x0"
    )
    expect_false(called)
    expect_no_run_left()
  })
)

# The nesting tests (design D3): with the static pointer not restored after
# a run, the outer run's callback is lost after the inner run returns.

test_that(
  "a run inside fn leaves the outer run and its callbacks as they were",
  quick_expectations({
    for (method in memory_methods()) {
      plain <- nested_runs("none", method)
      nested <- nested_runs("fn", method)
      expect_identical(plain$result$status, "terminated", label = method)
      expect_identical(nested$result, plain$result, label = method)
      expect_identical(nested$log$calls, plain$log$calls, label = method)
      expect_no_run_left()
    }
  })
)

test_that(
  "a run inside the callback leaves the outer run as it was",
  quick_expectations({
    for (method in memory_methods()) {
      plain <- nested_runs("none", method)
      nested <- nested_runs("callback", method)
      expect_identical(nested$result$x, plain$result$x, label = method)
      expect_identical(nested$result$value, plain$result$value, label = method)
      expect_identical(
        nested$result$evaluations,
        plain$result$evaluations,
        label = method
      )
      expect_identical(nested$result, plain$result, label = method)
      expect_identical(nested$log$calls, plain$log$calls, label = method)
      expect_no_run_left()
    }
  })
)

test_that(
  "an error in a run nested in the callback is the inner run's",
  quick_expectations({
    err <- expect_error(
      prima_minimize(
        chrosen,
        c(-1, -1),
        method = "bobyqa",
        callback = function(x, ...) {
          prima_minimize(
            function(y) sum(y^2),
            c(1, 1),
            method = "newuoa",
            callback = function(...) stop("inner callback")
          )
          FALSE
        }
      ),
      "inner callback"
    )
    # The outer run's result replaced the inner one's on the way out.
    expect_identical(err$result$method, "bobyqa")
    expect_match(err$result$message, "^`callback` signalled an error")
    expect_no_run_left()
  })
)

test_that(
  "callback must be NULL or a function",
  quick_expectations({
    values <- list(
      1,
      "f",
      TRUE,
      NA,
      list(),
      character(0),
      list(function(...) FALSE),
      quote(f)
    )
    for (value in values) {
      expect_refused(prima_minimize(
        never,
        c(1, 2),
        method = "bobyqa",
        callback = value
      ))
    }
  })
)
