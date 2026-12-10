# The history of evaluations (design sections 5 and 11): with
# prima_control(history = TRUE), one row per evaluation that returned, the
# point fn got and what it returned, kept by the trampoline in a C buffer
# that grows inside the evaluation's guards and that an external pointer
# owns, so that it is freed however the run ends.

test_that(
  "history has one row per evaluation: the point fn got, and its value",
  quick_expectations({
    for (method in memory_methods()) {
      t <- traced(method, control = with_history(list(maxfun = 60)))
      result <- t$result
      h <- result$history
      expect_s3_class(h, "data.frame")
      expect_named(h, c("x", "f", "cstrv"))
      expect_identical(nrow(h), result$evaluations, label = method)
      expect_identical(nrow(h), length(t$log$x), label = method)
      points <- do.call(rbind, t$log$x)
      expect_identical(h$x, points, label = method)
      expect_identical(colnames(h$x), c("a", "b", "c"))
      expect_identical(h$f, t$log$f, label = method)
      # The oracle: fn and the constraints recomputed at each row's x.
      expect_identical(h$f, apply(h$x, 1, chrosen) |> unname(), label = method)
      expect_equal(
        h$cstrv,
        apply(h$x, 1, function(x) case_cstrv(method, x)) |> unname(),
        tolerance = 1e-14,
        label = method
      )
      # The result is one of the rows.
      at <- match(result$value, h$f)
      expect_false(is.na(at), label = method)
      expect_equal(h$x[at, ], result$x, tolerance = 1e-14, label = method)
      expect_equal(
        h$cstrv[at],
        result$constraint_violation,
        tolerance = 1e-14,
        label = method
      )
    }
  })
)

test_that(
  "every solver's history has every evaluation to convergence",
  quick_expectations({
    for (method in memory_methods()) {
      run <- function(history) {
        case <- memory_case(method)
        do.call(
          prima_minimize,
          c(
            list(chrosen, case$x0, method = method),
            case$args,
            list(control = list(rhoend = 1e-4, history = history))
          )
        )
      }
      without <- run(FALSE)
      with <- run(TRUE)
      expect_null(without$history)
      h <- with$history
      with["history"] <- list(NULL)
      # Keeping a history changes nothing else.
      expect_identical(with, without, label = method)
      expect_identical(nrow(h), with$evaluations, label = method)
      expect_identical(h$f, apply(h$x, 1, chrosen) |> unname(), label = method)
    }
  })
)

test_that(
  "COBYLA's evaluation of x0 is the history's first row, and only once",
  quick_expectations({
    t <- traced("cobyla", control = with_history(list(maxfun = 60)))
    h <- t$result$history
    x0 <- c(a = -1.2, b = 1, c = 0.5)
    expect_identical(h$x[1, ], x0)
    expect_identical(sum(apply(h$x, 1, identical, x0)), 1L)
    expect_identical(nrow(h), t$result$evaluations)
  })
)

test_that(
  "history = FALSE leaves the field, NULL",
  quick_expectations({
    for (method in memory_methods()) {
      result <- untraced(method)
      expect_true("history" %in% names(result))
      expect_null(result$history)
    }
  })
)

test_that(
  "an unnamed x0 gives history$x no column names",
  quick_expectations({
    result <- prima_minimize(
      sphere,
      c(0.5, 0.5),
      method = "newuoa",
      control = list(history = TRUE)
    )
    expect_null(colnames(result$history$x))
    expect_identical(dim(result$history$x), c(result$evaluations, 2L))
  })
)

test_that(
  "after an error mid-run, the history holds every evaluation that returned",
  quick_expectations({
    l <- logged(function(x) {
      if (length(l$log$x) == 5) {
        stop("fifth")
      }
      chrosen(x)
    })
    err <- expect_error(
      prima_minimize(
        l$fn,
        c(-1, -1),
        method = "bobyqa",
        control = with_history()
      ),
      "fifth"
    )
    h <- err$result$history
    expect_identical(err$result$evaluations, 5L)
    expect_identical(nrow(h), 4L)
    expect_identical(h$x, do.call(rbind, l$log$x[1:4]))
    expect_identical(h$f, unlist(l$log$f))
    expect_identical(h$f, apply(h$x, 1, chrosen))
    expect_no_run_left()
  })
)

test_that(
  "an evaluation that returned no number has no row",
  quick_expectations({
    l <- logged(function(x) if (length(l$log$x) == 4) "a" else chrosen(x))
    err <- expect_error(
      prima_minimize(
        l$fn,
        c(-1, -1),
        method = "newuoa",
        control = with_history()
      ),
      class = "zuprima_invalid_value"
    )
    expect_identical(nrow(err$result$history), 3L)
    expect_identical(err$result$history$f, unlist(l$log$f[1:3]))
  })
)

test_that(
  "an interrupt leaves the history of the evaluations before it",
  quick_expectations({
    l <- logged(function(x) {
      if (length(l$log$x) == 7) {
        signalCondition(interrupt_condition())
      }
      chrosen(x)
    })
    cnd <- tryCatch(
      prima_minimize(
        l$fn,
        c(-1, -1, -1),
        method = "uobyqa",
        control = with_history()
      ),
      interrupt = identity
    )
    h <- cnd$result$history
    expect_identical(nrow(h), 6L)
    expect_identical(h$f, unlist(l$log$f))
  })
)

test_that(
  "an evaluation whose nonlinear failed has no row",
  quick_expectations({
    calls <- 0L
    fn <- function(x) {
      calls <<- calls + 1L
      chrosen(x)
    }
    err <- expect_error(
      prima_minimize(
        fn,
        c(-1, -1),
        nonlinear = function(x) {
          if (calls == 6) {
            stop("nonlinear failed")
          }
          sum(x^2) - 4
        },
        control = with_history()
      ),
      "nonlinear failed"
    )
    h <- err$result$history
    expect_identical(err$result$evaluations, 6L)
    expect_identical(nrow(h), 5L)
    expect_identical(h$f, apply(h$x, 1, chrosen))
    expect_equal(h$cstrv, pmax(0, rowSums(h$x^2) - 4), tolerance = 1e-14)
  })
)

test_that(
  "a callback's stop or error leaves every evaluation in the history",
  quick_expectations({
    stopped <- traced(
      "lincoa",
      answer = function(k) k == 4,
      control = with_history()
    )
    expect_identical(stopped$result$status, "terminated")
    expect_identical(nrow(stopped$result$history), stopped$result$evaluations)
    err <- expect_error(
      traced(
        "newuoa",
        answer = function(k) if (k == 4) stop("callback failed") else FALSE,
        control = with_history()
      ),
      "callback failed"
    )
    expect_identical(nrow(err$result$history), err$result$evaluations)
  })
)

test_that(
  "history keeps what fn returned, NA and NaN apart",
  quick_expectations({
    values <- list(NaN, NA_real_, NA, NA_integer_, Inf, -Inf, 7L)
    for (value in values) {
      l <- logged(function(x) if (length(l$log$x) == 3) value else chrosen(x))
      result <- prima_minimize(
        l$fn,
        c(-1, -1),
        method = "newuoa",
        control = with_history(list(maxfun = 10))
      )
      h <- result$history
      label <- deparse(value)
      expect_identical(h$f[[3]], as.double(value), label = label)
      expect_identical(h$f[-3], unlist(l$log$f[-3]), label = label)
    }
  })
)

test_that(
  "cstrv is NA where nonlinear returned NA or NaN, as it returned them",
  quick_expectations({
    # Doubles, integers and logical NAs, each read as its own type.
    for (bad in list(c(NA, 0), c(NaN, 0), c(NA_integer_, 0L), c(NA, NA))) {
      calls <- 0L
      result <- prima_minimize(
        function(x) {
          calls <<- calls + 1L
          chrosen(x)
        },
        c(-1, -1),
        nonlinear = function(x) {
          if (calls == 3) bad else c(sum(x^2) - 4, -1)
        },
        control = with_history(list(maxfun = 20))
      )
      h <- result$history
      expect_identical(h$cstrv[[3]], NA_real_, label = deparse(bad))
      expect_false(anyNA(h$cstrv[-3]))
    }
  })
)

test_that(
  "cstrv counts the bounds, both kinds of linear row and integer constraints",
  quick_expectations({
    lower <- c(-2, -0.5)
    upper <- c(1.5, 2)
    A_ineq <- matrix(c(1, 1), 1)
    A_eq <- matrix(c(1, -2), 1)
    # Integers, which the trampoline reads as they are.
    nonlinear <- function(x) c(as.integer(sum(x^2) > 3), -1L)
    # The oracle: the result's constraint_violation as ?prima_minimize
    # documents it, recomputed in R at each row's x.
    cstrv <- function(x, nonlinear) {
      max(
        0,
        lower - x,
        x - upper,
        A_ineq %*% x - 1.8,
        abs(A_eq %*% x + 0.5),
        if (!is.null(nonlinear)) nonlinear(x)
      )
    }
    for (method in c("lincoa", "cobyla")) {
      nl <- if (method == "cobyla") nonlinear
      result <- prima_minimize(
        chrosen,
        c(0, 0.25),
        method = method,
        lower = lower,
        upper = upper,
        A_ineq = A_ineq,
        b_ineq = 1.8,
        A_eq = A_eq,
        b_eq = -0.5,
        nonlinear = nl,
        control = with_history(list(maxfun = 40))
      )
      h <- result$history
      expect_equal(
        h$cstrv,
        apply(h$x, 1, cstrv, nonlinear = nl),
        tolerance = 1e-14,
        label = method
      )
      # The equality row is violated along the way, so the comparison
      # sees it.
      expect_true(any(h$cstrv > 1e-3), label = method)
    }
  })
)

test_that(
  "history grows past its first size and each doubling",
  quick_expectations({
    # NEWUOA on the chained Rosenbrock function in 10 variables needs far more
    # than 129 evaluations: each run ends at maxfun.
    for (maxfun in c(
      13,
      history_rows + c(-1, 0, 1),
      2 * history_rows + c(-1, 0, 1)
    )) {
      result <- prima_minimize(
        chrosen,
        rep(-1, 10),
        method = "newuoa",
        control = list(maxfun = maxfun, history = TRUE)
      )
      label <- paste("maxfun", maxfun)
      expect_identical(result$status, "maxfun_reached", label = label)
      expect_identical(nrow(result$history), as.integer(maxfun), label = label)
      expect_identical(
        result$history$f,
        apply(result$history$x, 1, chrosen),
        label = label
      )
    }
  })
)

test_that(
  "a history that cannot grow stops the run, with what it holds",
  quick_expectations({
    # Two variables: each row is n + 2 = 4 doubles, 32 bytes. The first
    # buffer holds 64 rows, 2048 bytes; the next 128, 4096 bytes.
    row <- 32
    first <- history_rows * row
    run <- function() {
      seen <- 0L
      result <- prima_minimize(
        function(x) {
          seen <<- seen + 1L
          chrosen(x)
        },
        c(-1.2, 1),
        method = "newuoa",
        control = list(rhoend = 0, maxfun = 500, history = TRUE)
      )
      list(result = result, seen = seen)
    }
    cases <- list(
      list(limit = first - 1, rows = 0L, bytes = first),
      list(limit = first, rows = history_rows, bytes = 2 * first),
      list(limit = first + 1, rows = history_rows, bytes = 2 * first),
      list(limit = 2 * first - 1, rows = history_rows, bytes = 2 * first),
      list(limit = 2 * first, rows = 2L * history_rows, bytes = 4 * first),
      list(limit = 2 * first + 1, rows = 2L * history_rows, bytes = 4 * first)
    )
    for (case in cases) {
      local({
        local_history_limit(case$limit)
        label <- paste("limit", case$limit)
        e <- tryCatch(run(), zuprima_cannot_allocate = identity)
        expect_s3_class(e, c("zuprima_cannot_allocate", "zuprima_error"))
        expect_identical(e$solver, "newuoa", label = label)
        expect_identical(e$bytes, case$bytes, label = label)
        expect_match(
          conditionMessage(e),
          paste0(
            "^The history of evaluations needs [0-9.]+ k?B, and zuprima ",
            "cannot allocate that much; the run stopped after ",
            case$rows,
            " evaluations[.]$"
          ),
          label = label
        )
        result <- e$result
        expect_identical(result$status, "terminated", label = label)
        expect_identical(result$evaluations, case$rows, label = label)
        expect_identical(nrow(result$history), case$rows, label = label)
        expect_identical(
          result$history$f,
          apply(result$history$x, 1, chrosen) |> unname() |> as.double(),
          label = label
        )
        expect_no_run_left()
      })
    }
    # Without the limit the same run goes past 128 evaluations.
    expect_gt(run()$result$evaluations, 2 * history_rows)
  })
)

test_that(
  "the history is not counted by the memory pre-check",
  quick_expectations({
    bytes <- function(history) {
      local_memory_limit(0)
      refusal(prima_minimize(
        chrosen,
        rep(-1, 5),
        method = "newuoa",
        control = list(history = history)
      ))$bytes
    }
    expect_identical(bytes(TRUE), bytes(FALSE))
  })
)

test_that(
  "a run with history frees its buffer, however it ends",
  quick_expectations({
    gc()
    expect_identical(history_buffers(), 0L)
    prima_minimize(chrosen, c(-1, -1), control = with_history())
    expect_identical(history_buffers(), 0L)
    expect_error(
      prima_minimize(
        function(x) stop("no"),
        c(-1, -1),
        control = with_history()
      ),
      "no"
    )
    expect_identical(history_buffers(), 0L)
    # A restart leaves through R_ContinueUnwind(), past zpr_minimize()'s end:
    # the external pointer's finalizer frees the buffer once it is collected.
    calls <- 0L
    out <- withRestarts(
      prima_minimize(
        function(x) {
          calls <<- calls + 1L
          if (calls == 100) {
            invokeRestart("give_up")
          }
          chrosen(x)
        },
        c(-1.2, 1),
        method = "newuoa",
        control = list(rhoend = 0, history = TRUE)
      ),
      give_up = function() "gave up"
    )
    expect_identical(out, "gave up")
    gc()
    expect_identical(history_buffers(), 0L)
    expect_no_run_left()
  })
)

test_that(
  "a run with history inside fn leaves the outer history as it was",
  quick_expectations({
    run <- function(nest) {
      prima_minimize(
        function(x) {
          if (nest) {
            prima_minimize(
              function(y) sum((y - x)^2),
              c(0, 0),
              method = "newuoa",
              control = list(maxfun = 20, history = TRUE)
            )
          }
          chrosen(x)
        },
        c(-1, -1),
        method = "bobyqa",
        control = list(maxfun = 80, history = TRUE)
      )
    }
    expect_identical(run(TRUE), run(FALSE))
  })
)

test_that(
  "prima_control() takes history = TRUE",
  quick_expectations({
    expect_true(prima_control(history = TRUE)$history)
    expect_false(prima_control()$history)
  })
)
