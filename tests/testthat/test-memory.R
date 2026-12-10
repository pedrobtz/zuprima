# The memory pre-check (design section 11, D20): before PRIMA starts,
# zuprima estimates the bytes the solver may need at once (zpr_run_memory()
# in src/zpr_run.c; ctest/heap-test.c is its oracle) and allocates that
# much once; a run that cannot have it is refused with
# zuprima_cannot_allocate, before any evaluation PRIMA would make.

test_that(
  "a run that cannot have its memory is refused before PRIMA starts",
  quick_expectations({
    local_memory_limit(0)
    for (method in memory_methods()) {
      calls <- 0L
      fn <- function(x) {
        calls <<- calls + 1L
        chrosen(x)
      }
      e <- tryCatch(memory_run(method, fn), error = identity)
      expect_s3_class(e, c("zuprima_cannot_allocate", "zuprima_error"))
      expect_identical(e$solver, method)
      expect_true(is.finite(e$bytes) && e$bytes > 0)
      expect_match(
        conditionMessage(e),
        paste0(
          "^",
          toupper(method),
          "'s work arrays may need [0-9.]+ [kMGTPE]?B for this problem, and ",
          "zuprima cannot allocate that much; the run was not started[.]$"
        )
      )
      # COBYLA evaluates x0 first, to learn how many values nonlinear
      # returns; PRIMA itself evaluates nothing.
      expect_identical(calls, if (method == "cobyla") 1L else 0L)
      expect_no_run_left()
    }
  })
)

test_that(
  "the pre-check grants exactly the estimate, and no less",
  quick_expectations({
    for (method in memory_methods()) {
      estimate <- local({
        local_memory_limit(0)
        refusal(memory_run(method))$bytes
      })
      for (limit in c(estimate - 1, estimate, estimate + 1)) {
        local({
          local_memory_limit(limit)
          e <- refusal(memory_run(method))
          if (limit < estimate) {
            expect_s3_class(e, "zuprima_cannot_allocate")
            expect_identical(e$bytes, estimate)
          } else {
            expect_null(e)
          }
        })
      }
    }
  })
)

test_that(
  "the estimate grows with what the solver keeps",
  quick_expectations({
    bytes <- function(...) {
      local_memory_limit(0)
      refusal(prima_minimize(chrosen, ...))$bytes
    }
    x5 <- rep(0.5, 5)
    x10 <- rep(0.5, 10)
    # Variables, and NEWUOA's, BOBYQA's and LINCOA's interpolation points.
    expect_gt(bytes(x10, method = "uobyqa"), bytes(x5, method = "uobyqa"))
    expect_gt(
      bytes(x10, method = "newuoa", control = list(npt = 66)),
      bytes(x10, method = "newuoa", control = list(npt = 21))
    )
    expect_gt(
      bytes(x10, method = "bobyqa", lower = -1, upper = 1),
      bytes(x10, method = "newuoa")
    )
    # Linear constraints, and COBYLA's filter, which keeps up to 2000 points
    # but never more than maxfun.
    a <- matrix(1, 1, 5)
    expect_gt(
      bytes(x5, A_ineq = rbind(a, a, a), b_ineq = c(9, 9, 9)),
      bytes(x5, A_ineq = a, b_ineq = 9)
    )
    ball <- function(x) sum(x^2) - 9
    expect_gt(
      bytes(x5, nonlinear = ball, control = list(maxfun = 2000)),
      bytes(x5, nonlinear = ball, control = list(maxfun = 500))
    )
    expect_identical(
      bytes(x5, nonlinear = ball, control = list(maxfun = 3000)),
      bytes(x5, nonlinear = ball, control = list(maxfun = 2000))
    )
  })
)

test_that(
  "the estimate counts a bound only inside PRIMA's BOUNDMAX",
  quick_expectations({
    # preproc.f90: a bound at or beyond 0.25 * huge in magnitude is none, and
    # LINCOA and COBYLA keep one linear constraint per bound there is.
    bytes <- function(lower, upper) {
      local_memory_limit(0)
      refusal(prima_minimize(
        chrosen,
        c(0.5, 0.5),
        method = "lincoa",
        lower = lower,
        upper = upper,
        A_ineq = matrix(1, 1, 2),
        b_ineq = 9
      ))$bytes
    }
    boundmax <- 0.25 * .Machine$double.xmax
    inside <- boundmax * (1 - .Machine$double.eps)
    none <- bytes(-Inf, Inf)
    expect_identical(bytes(-boundmax, Inf), none)
    expect_identical(bytes(-Inf, boundmax), none)
    expect_identical(bytes(-2 * boundmax, 2 * boundmax), none)
    expect_gt(bytes(-inside, Inf), none)
    expect_identical(bytes(-inside, Inf), bytes(-Inf, inside))
    expect_identical(bytes(-inside, inside), bytes(-1, 1))
  })
)

test_that(
  "COBYLA's estimate counts the values nonlinear returns",
  quick_expectations({
    local_memory_limit(0)
    calls <- 0L
    constraints <- function(m) {
      function(x) {
        calls <<- calls + 1L
        rep(sum(x^2) - 9, m)
      }
    }
    x0 <- rep(0.5, 3)
    few <- refusal(prima_minimize(chrosen, x0, nonlinear = constraints(2)))
    many <- refusal(prima_minimize(chrosen, x0, nonlinear = constraints(200)))
    given <- refusal(prima_minimize(
      chrosen,
      x0,
      nonlinear = constraints(200),
      m_nonlinear = 200
    ))
    expect_gt(many$bytes, few$bytes)
    expect_identical(given$bytes, many$bytes)
    # One evaluation at x0 each, whether m_nonlinear is given or not.
    expect_identical(calls, 3L)
  })
)

test_that(
  "a problem no machine can hold is refused, whatever the machine",
  quick_expectations({
    # UOBYQA's models take 16 q^2 bytes for q = (n + 1)(n + 2) / 2 points:
    # 6.4e17 bytes at n = 20000, past the 2^48 bytes any process's address
    # space holds; at n = 46339, past PTRDIFF_MAX. Past either, zuprima asks
    # no allocator, as AddressSanitizer's would end R (the asan legs of
    # native-checks.yaml).
    for (n in c(20000L, 46339L)) {
      q <- (n + 1) * (n + 2) / 2
      e <- refusal(prima_minimize(sum, rep(0, n), method = "uobyqa")) |>
        suppressWarnings(classes = "zuprima_large_problem")
      expect_s3_class(e, "zuprima_cannot_allocate")
      expect_gte(e$bytes, 16 * q * (q - 1))
    }
    # NEWUOA's, BOBYQA's and LINCOA's take about 16 npt^2 bytes, at most.
    n <- 20000L
    npt <- (n + 1L) * (n + 2L) %/% 2L
    control <- prima_control(npt = npt, maxfun = npt + 1L)
    for (args in list(
      list(method = "newuoa"),
      list(method = "bobyqa", lower = -1, upper = 1),
      list(A_ineq = matrix(1, 1, n), b_ineq = 1)
    )) {
      e <- refusal(do.call(
        prima_minimize,
        c(list(sum, rep(0, n), control = control), args)
      )) |>
        suppressWarnings(classes = "zuprima_large_problem")
      expect_s3_class(e, "zuprima_cannot_allocate")
      expect_gte(e$bytes, 16 * npt * (npt - n - 1))
    }
  })
)

test_that(
  "sizes in messages are SI bytes",
  quick_expectations({
    expect_identical(zpr_bytes(0), "0 bytes")
    expect_identical(zpr_bytes(999), "999 bytes")
    expect_identical(zpr_bytes(1000), "1 kB")
    expect_identical(zpr_bytes(6.523e9), "6.52 GB")
    expect_identical(zpr_bytes(1.8446e19), "18.4 EB")
    expect_identical(zpr_bytes(2e21), "2e+03 EB")
  })
)
