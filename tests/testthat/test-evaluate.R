# The evaluation trampoline (design sections 4 and 7, D2, D17): every call
# of fn, what it may return, and how an error, an interrupt or any other
# exit from fn ends the run without unwinding through PRIMA's Fortran.

test_that(
  "evaluations counts every call, and value is the log's minimum at x",
  quick_expectations({
    l <- logged(chrosen)
    result <- prima_minimize(
      l$fn,
      c(-1, -1, -1),
      method = "bobyqa",
      lower = -2,
      upper = 2,
      control = prima_control(rhoend = 1e-4)
    )
    f <- unlist(l$log$f)
    best <- which.min(f)
    expect_identical(result$evaluations, length(l$log$x))
    expect_identical(result$value, min(f))
    expect_identical(result$x, l$log$x[[best]])
  })
)

test_that(
  "fn gets x0's names and the arguments in ...",
  quick_expectations({
    seen <- NULL
    fn <- function(x, shift, scale) {
      seen <<- x
      scale * sum((x - shift)^2)
    }
    result <- prima_minimize(
      fn,
      c(p = 0, q = 0),
      method = "bobyqa",
      shift = c(1, 2),
      scale = 3,
      lower = -5,
      upper = 5
    )
    expect_named(seen, c("p", "q"))
    expect_identical(result$x, c(p = 1, q = 2))
  })
)

test_that(
  "arguments for fn and nonlinear are not partially matched to prima_minimize()'s (#54)",
  quick_expectations({
    # Each name begins one of prima_minimize()'s arguments after x0: up
    # (upper), low (lower), meth (method), non (nonlinear), m_n
    # (m_nonlinear), con (control), cal (callback), A_i (A_ineq), b_e (b_eq).
    # Before #54, up = 3 became upper = 3: BOBYQA, and x at (0, 0).
    extras <- list(
      up = 3,
      low = -1,
      meth = "m",
      non = "n",
      m_n = 4L,
      con = "c",
      cal = "k",
      A_i = 5,
      b_e = 6
    )
    seen <- list()
    fn <- function(x, up = 0, low, meth, non, m_n, con, cal, A_i, b_e) {
      seen[[length(seen) + 1]] <<- list(
        up = up,
        low = low,
        meth = meth,
        non = non,
        m_n = m_n,
        con = con,
        cal = cal,
        A_i = A_i,
        b_e = b_e
      )
      sum((x - up)^2)
    }
    result <- do.call(prima_minimize, c(list(fn, c(1, 1)), extras))
    expect_identical(result$method, "newuoa")
    expect_equal(result$x, c(3, 3), tolerance = 1e-5)
    expect_true(all(vapply(seen, identical, logical(1), extras)))
    # The same names reach nonlinear, as given, at every evaluation.
    seen_nl <- list()
    nl <- function(x, up = 0, low, meth, non, m_n, con, cal, A_i, b_e) {
      seen_nl[[length(seen_nl) + 1]] <<- list(
        up = up,
        low = low,
        meth = meth,
        non = non,
        m_n = m_n,
        con = con,
        cal = cal,
        A_i = A_i,
        b_e = b_e
      )
      sum(x) - 10
    }
    seen <- list()
    result <- do.call(
      prima_minimize,
      c(list(fn, c(1, 1), nonlinear = nl, control = list(maxfun = 30)), extras)
    )
    expect_identical(result$method, "cobyla")
    expect_length(seen_nl, result$evaluations)
    expect_true(all(vapply(seen_nl, identical, logical(1), extras)))
    expect_true(all(vapply(seen, identical, logical(1), extras)))
  })
)

test_that(
  "an error at the third evaluation is raised again with the result",
  quick_expectations({
    l <- logged(function(x) {
      if (length(l$log$x) == 3) {
        stop(structure(
          class = c("my_error", "error", "condition"),
          list(message = "third", call = NULL)
        ))
      }
      chrosen(x)
    })
    err <- expect_error(
      prima_minimize(l$fn, c(-1, -1), method = "bobyqa"),
      class = "my_error"
    )
    expect_identical(conditionMessage(err), "third")
    # No evaluation after the error.
    expect_length(l$log$x, 3)
    f <- unlist(l$log$f)
    expect_length(f, 2)
    result <- err$result
    expect_s3_class(result, "zuprima_result")
    expect_identical(result$status, "terminated")
    expect_false(result$success)
    expect_identical(result$evaluations, 3L)
    expect_identical(result$value, min(f))
    expect_identical(result$x, l$log$x[[which.min(f)]])
    expect_no_run_left()
  })
)

test_that(
  "an error at the first evaluation leaves no value",
  quick_expectations({
    err <- expect_error(
      prima_minimize(function(x) stop("first"), c(1, 2), method = "bobyqa"),
      "first"
    )
    expect_identical(err$result$evaluations, 1L)
    expect_identical(err$result$value, NA_real_)
    expect_identical(err$result$x, c(1, 2))
  })
)

test_that(
  "NaN, NA and Inf go to PRIMA's moderation and the run goes on",
  quick_expectations({
    for (bad in list(NaN, NA_real_, NA, NA_integer_, Inf)) {
      l <- logged(function(x) if (x[[1]] > 0.5) bad else chrosen(x))
      result <- prima_minimize(
        l$fn,
        c(-1, -1),
        method = "bobyqa",
        lower = -2,
        upper = 2,
        control = prima_control(rhoend = 1e-4, history = TRUE)
      )
      label <- deparse(bad)
      expect_true(
        any(vapply(l$log$f, identical, logical(1), bad)),
        label = label
      )
      expect_identical(result$evaluations, length(l$log$x), label = label)
      expect_true(
        result$status %in% c("small_trust_region", "maxfun_reached"),
        label = label
      )
      expect_lte(result$x[[1]], 0.5, label = label)
      expect_value_evaluated(result, label = label)
    }
  })
)

test_that(
  "a run that saw only capped values is nan_inf_f, not a success (#42)",
  quick_expectations({
    # PRIMA replaces NaN and any value at or above 1e30 with 1e30 (FUNCMAX,
    # evaluate.f90's moderatef()), so a run that saw nothing else sees a
    # flat function and ends as if it had converged.
    h <- function(x) 1e29 * (1 + sum((x - 1)^2))
    capped <- list(
      nan = function(x) NaN,
      na = function(x) NA,
      inf = function(x) Inf,
      huge = function(x) 1e300,
      scaled = h
    )
    args <- list(
      newuoa = list(),
      uobyqa = list(),
      bobyqa = list(lower = -10, upper = 10),
      lincoa = list(A_ineq = matrix(c(1, 1), 1), b_ineq = 30),
      cobyla = list(nonlinear = function(x) sum(x) - 30)
    )
    for (method in names(args)) {
      for (name in names(capped)) {
        label <- paste(method, name)
        result <- do.call(
          prima_minimize,
          c(
            list(capped[[name]], c(5, 5), method = method),
            args[[method]],
            list(control = prima_control(history = TRUE))
          )
        )
        expect_identical(result$status, "nan_inf_f", label = label)
        expect_false(result$success, label = label)
        # value is the cap, PRIMA's; the history keeps what fn returned.
        expect_identical(result$value, 1e30, label = label)
        expect_true(all(result$history$f >= 1e30 | is.na(result$history$f)))
        expect_true(grepl("1e30", result$message, fixed = TRUE), label = label)
      }
    }
    # One value below the cap is a value: the run is PRIMA's as it was.
    below <- function(x) if (identical(x, c(5, 5))) 1e29 else NaN
    result <- prima_minimize(below, c(5, 5), method = "newuoa")
    expect_identical(result$value, 1e29)
    expect_identical(result$status, "small_trust_region")
    expect_true(result$success)
    # A target at or above the cap is reached, and a callback's stop is a
    # stop: neither is changed.
    result <- prima_minimize(
      function(x) NaN,
      c(5, 5),
      control = prima_control(ftarget = Inf)
    )
    expect_identical(result$status, "ftarget_reached")
    expect_true(result$success)
    result <- prima_minimize(
      function(x) NaN,
      c(5, 5),
      callback = function(...) TRUE
    )
    expect_identical(result$status, "terminated")
    expect_false(result$success)
    # minqa's front ends and lme4's adapter report it as ierr (conv) 7.
    expect_identical(zuprima::bobyqa(c(5, 5), h)$ierr, 7L)
    expect_identical(zuprima::newuoa(c(5, 5), function(x) NaN)$ierr, 7L)
    expect_identical(zuprima::uobyqa(c(5, 5), function(x) Inf)$ierr, 7L)
    fit <- prima_lme4_bobyqa(c(5, 5), function(x) NaN, -Inf, Inf)
    expect_identical(fit$conv, 7L)
    expect_identical(fit$fval, 1e30)
  })
)

test_that(
  "an integer value is accepted as a number",
  quick_expectations({
    result <- prima_minimize(
      function(x) as.integer(round(sum((x - 3)^2))),
      c(0, 0),
      method = "bobyqa",
      lower = -5,
      upper = 5
    )
    expect_type(result$value, "double")
    expect_identical(result$value, 0)
  })
)

test_that(
  "a value that is not one number is zuprima_invalid_value",
  quick_expectations({
    values <- list(
      c(1, 2),
      "1",
      numeric(0),
      NULL,
      list(1),
      TRUE,
      1i,
      sum
    )
    for (value in values) {
      l <- logged(function(x) if (length(l$log$x) == 4) value else chrosen(x))
      err <- expect_error(
        prima_minimize(l$fn, c(-1, -1), method = "bobyqa"),
        class = "zuprima_invalid_value"
      )
      label <- deparse(value)
      expect_length(l$log$x, 4)
      f <- unlist(l$log$f[1:3])
      expect_identical(err$result$status, "terminated", label = label)
      expect_identical(err$result$evaluations, 4L, label = label)
      expect_identical(err$result$value, min(f), label = label)
      expect_identical(err$type, typeof(value), label = label)
      expect_identical(err$length, as.double(length(value)), label = label)
    }
    expect_no_run_left()
  })
)

test_that(
  "an interrupt ends the run, keeps the best point and is signalled",
  quick_expectations({
    l <- logged(function(x) {
      if (length(l$log$x) == 7) {
        # What R_CheckUserInterrupt() signals.
        signalCondition(structure(
          class = c("interrupt", "condition"),
          list(message = character(0), call = NULL)
        ))
      }
      chrosen(x)
    })
    cnd <- tryCatch(
      prima_minimize(l$fn, c(-1, -1, -1), method = "bobyqa"),
      interrupt = function(cnd) cnd
    )
    expect_s3_class(cnd, "interrupt")
    expect_length(l$log$x, 7)
    f <- unlist(l$log$f)
    expect_length(f, 6)
    result <- cnd$result
    expect_identical(result$status, "terminated")
    expect_identical(result$evaluations, 7L)
    expect_identical(result$value, min(f))
    expect_identical(result$x, l$log$x[[which.min(f)]])
    expect_no_run_left()
  })
)

test_that(
  "a real SIGINT is taken at the next evaluation's poll (#49)",
  quick_expectations({
    # Not signalCondition(): a signal, which R only records, and which
    # R_CheckUserInterrupt() at the start of the next evaluation's guard
    # turns into the interrupt (design D17). Without that poll PRIMA would
    # go on, and the interrupt be lost or taken evaluations later.
    skip_on_os("windows")
    l <- logged(function(x) {
      if (length(l$log$x) == 5) {
        tools::pskill(Sys.getpid(), tools::SIGINT)
      }
      sphere(x)
    })
    cnd <- tryCatch(
      prima_minimize(l$fn, c(1, 1), method = "bobyqa", lower = -2, upper = 2),
      interrupt = function(cnd) cnd
    )
    expect_s3_class(cnd, "interrupt")
    expect_s3_class(cnd$result, "zuprima_result")
    expect_length(l$log$x, 5)
    expect_identical(cnd$result$evaluations, 5L)
    expect_identical(cnd$result$status, "terminated")
    expect_no_run_left()
  })
)

test_that(
  "an interrupt no handler takes goes to the top level, not an error",
  quick_expectations({
    # R aborts to the top level after an interrupt; prima_minimize() does
    # the same once the interrupt has been signalled, through the "abort"
    # restart, which this test establishes in place of the top level's.
    fn <- function(x) {
      signalCondition(structure(
        class = c("interrupt", "condition"),
        list(message = character(0), call = NULL)
      ))
      chrosen(x)
    }
    out <- withRestarts(
      prima_minimize(fn, c(-1, -1), method = "bobyqa"),
      abort = function() "aborted"
    )
    expect_identical(out, "aborted")
    expect_no_run_left()
  })
)

test_that(
  "a handler outside prima_minimize() can take a warning from fn",
  quick_expectations({
    l <- logged(function(x) {
      if (length(l$log$x) == 5) {
        warning("from fn")
      }
      chrosen(x)
    })
    out <- tryCatch(
      prima_minimize(l$fn, c(-1, -1), method = "bobyqa"),
      warning = function(w) conditionMessage(w)
    )
    expect_identical(out, "from fn")
    expect_length(l$log$x, 5)
    expect_no_run_left()
    # PRIMA returned normally: the next run is unaffected.
    again <- prima_minimize(chrosen, c(-1, -1), method = "bobyqa")
    expect_identical(again$status, "small_trust_region")
  })
)

test_that(
  "a restart invoked in fn is taken after PRIMA returns",
  quick_expectations({
    l <- logged(function(x) {
      if (length(l$log$x) == 4) {
        invokeRestart("give_up", length(l$log$x))
      }
      chrosen(x)
    })
    out <- withRestarts(
      prima_minimize(l$fn, c(-1, -1), method = "bobyqa"),
      give_up = function(at) paste("gave up at", at)
    )
    expect_identical(out, "gave up at 4")
    expect_length(l$log$x, 4)
    expect_no_run_left()
  })
)

test_that(
  "a warning from fn that no handler takes leaves the run alone",
  quick_expectations({
    quiet <- prima_minimize(chrosen, c(-1, -1), method = "bobyqa")
    warned <- 0L
    loud <- withCallingHandlers(
      prima_minimize(
        function(x) {
          warning("noisy")
          chrosen(x)
        },
        c(-1, -1),
        method = "bobyqa"
      ),
      warning = function(w) {
        warned <<- warned + 1L
        invokeRestart("muffleWarning")
      }
    )
    expect_identical(loud, quiet)
    expect_identical(warned, quiet$evaluations)
  })
)

test_that(
  "a run inside fn leaves the outer run as it would have been",
  quick_expectations({
    plain <- prima_minimize(chrosen, c(-1, -1), method = "bobyqa")
    nested <- prima_minimize(
      function(x) {
        inner <- prima_minimize(
          function(y) sum((y - x)^2),
          c(0, 0),
          method = "bobyqa"
        )
        chrosen(x) + 0 * inner$value
      },
      c(-1, -1),
      method = "bobyqa"
    )
    expect_identical(nested, plain)
  })
)

test_that(
  "an error inside a nested run is the inner run's",
  quick_expectations({
    err <- expect_error(
      prima_minimize(
        function(x) {
          prima_minimize(function(y) stop("inner"), x, method = "bobyqa")
        },
        c(-1, -1),
        method = "bobyqa"
      ),
      "inner"
    )
    # The outer run's result replaced the inner one's on the way out.
    expect_identical(err$result$evaluations, 1L)
    expect_identical(err$result$x, c(-1, -1))
    expect_no_run_left()
  })
)
