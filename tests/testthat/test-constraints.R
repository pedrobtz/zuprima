# Linear and nonlinear constraints (design sections 5 to 7): what the
# result says about them, recomputed in R from A, b, the bounds and
# nonlinear(x); how nonlinear is called, through the same trampoline as fn;
# and the constraints zuprima refuses.

test_that(
  "LINCOA's constraint_violation is PRIMA's measure, recomputed from A and b",
  quick_expectations({
    for (problem in hs_linear) {
      result <- run_hs(problem)
      expect_equal(
        result$constraint_violation,
        hs_cstrv(problem, result$x),
        tolerance = 1e-12,
        label = problem
      )
    }
  })
)

test_that(
  "a LINCOA run that ends outside its constraints says by how much",
  quick_expectations({
    # x0 = (3, 3) violates x1 + x2 <= 1; LINCOA moves the right-hand side to
    # 6 so that it does not, and steps towards (2, 2), which violates the
    # constraint the caller gave by 3. Of the points it evaluated, it returns
    # the one its filter prefers, measured against the caller's constraint:
    # with ctol = 10, (2, 2) itself.
    fn <- function(x) sum((x - 2)^2)
    run <- function(ctol = NULL) {
      prima_minimize(
        fn,
        c(3, 3),
        A_ineq = matrix(1, 1, 2),
        b_ineq = 1,
        control = prima_control(ctol = ctol)
      ) |>
        suppressWarnings(classes = "zuprima_solver_warning")
    }
    result <- run()
    expect_identical(result$method, "lincoa")
    expect_identical(result$status, "small_trust_region")
    expect_equal(
      result$constraint_violation,
      sum(result$x) - 1,
      tolerance = 1e-14
    )
    expect_gt(result$constraint_violation, 1)
    # success needs the violation to be at most ctol.
    expect_false(result$success)
    loose <- run(ctol = 10)
    expect_lte(max(abs(loose$x - 2)), 1e-3)
    expect_equal(
      loose$constraint_violation,
      sum(loose$x) - 1,
      tolerance = 1e-14
    )
    expect_gt(loose$constraint_violation, 2.99)
    expect_true(loose$success)
  })
)

test_that(
  "COBYLA's nonlinear and constraint_violation are nonlinear(x) recomputed",
  quick_expectations({
    # Eight evaluations from x0 = (-1, ..., -1), outside the ball, with steps
    # of 0.1, are not enough to get inside it: the simplex reaches
    # (-0.9, ..., -0.9), 0.2 from the ball.
    result <- prima_minimize(
      chrosen,
      rep(-1, 6),
      nonlinear = ball,
      control = prima_control(rhobeg = 0.1, maxfun = 8)
    )
    expect_identical(result$method, "cobyla")
    expect_identical(result$status, "maxfun_reached")
    expect_identical(result$nonlinear, ball(result$x))
    expect_gt(result$nonlinear, 0)
    expect_identical(result$constraint_violation, ball(result$x))
    expect_identical(result$value, chrosen(result$x))
  })
)

test_that(
  "COBYLA's constraint_violation counts every kind of constraint",
  quick_expectations({
    # The ball, sum(x) <= 3, x1 = x2 and bounds [-2, 0.5], none of them
    # satisfied for long by a run of ten evaluations from outside the ball.
    A_eq <- matrix(c(1, -1, 0, 0, 0, 0), 1)
    for (maxfun in c(10, 40, 200)) {
      result <- prima_minimize(
        chrosen,
        c(-1.5, -1, -1, -1, -1, 0.5),
        method = "cobyla",
        lower = -2,
        upper = 0.5,
        A_ineq = matrix(1, 1, 6),
        b_ineq = 3,
        A_eq = A_eq,
        b_eq = 0,
        nonlinear = ball,
        control = prima_control(rhobeg = 0.5, maxfun = maxfun)
      )
      x <- result$x
      expect_identical(result$nonlinear, ball(x), label = maxfun)
      expect_equal(
        result$constraint_violation,
        max(0, -2 - x, x - 0.5, sum(x) - 3, abs(x[1] - x[2]), ball(x)),
        tolerance = 1e-14,
        label = maxfun
      )
    }
  })
)

test_that(
  "m_nonlinear is learned from one evaluation at x0, which counts",
  quick_expectations({
    run <- function(m_nonlinear) {
      f <- logged(chrosen)
      g <- logged(ball)
      result <- prima_minimize(
        f$fn,
        rep(-1, 3),
        nonlinear = g$fn,
        m_nonlinear = m_nonlinear,
        control = prima_control(rhobeg = 0.5, maxfun = 60)
      )
      list(result = result, f = f$log, g = g$log)
    }
    learned <- run(NULL)
    # One call of nonlinear per evaluation, at the same points, the first at
    # x0, and no evaluation that the result does not count.
    expect_identical(learned$f$x[[1]], rep(-1, 3))
    expect_identical(learned$g$x, learned$f$x)
    expect_identical(learned$result$evaluations, length(learned$f$x))
    expect_identical(learned$result$evaluations, 60L)
    # Telling it the number changes nothing.
    given <- run(1)
    expect_identical(given$result, learned$result)
    expect_identical(given$f$x, learned$f$x)
  })
)

test_that(
  "COBYLA's value, x and nonlinear come from one logged evaluation",
  quick_expectations({
    f <- logged(chrosen)
    g <- logged(function(x) c(ball(x), x[[1]] - 0.9))
    result <- prima_minimize(
      f$fn,
      rep(-1, 4),
      nonlinear = g$fn,
      control = prima_control(rhobeg = 0.5, rhoend = 1e-4)
    )
    at <- which(vapply(f$log$x, identical, logical(1), result$x))
    expect_gte(length(at), 1)
    expect_identical(result$value, f$log$f[[at[[1]]]])
    expect_identical(result$nonlinear, g$log$f[[at[[1]]]])
    expect_identical(result$evaluations, length(f$log$x))
  })
)

test_that(
  "nonlinear may return no values at all",
  quick_expectations({
    result <- prima_minimize(
      sphere,
      c(0, 0),
      nonlinear = function(x) numeric(0),
      control = list(maxfun = 30)
    )
    expect_identical(result$method, "cobyla")
    expect_identical(result$nonlinear, numeric(0))
    expect_identical(result$constraint_violation, 0)
  })
)

test_that(
  "nonlinear gets x0's names and the arguments in ...",
  quick_expectations({
    seen <- NULL
    result <- prima_minimize(
      function(x, centre) sum((x - centre)^2),
      c(p = 0, q = 0),
      nonlinear = function(x, centre) {
        seen <<- x
        sum(x) - centre
      },
      centre = 0.25,
      control = list(maxfun = 40)
    )
    expect_named(seen, c("p", "q"))
    expect_lte(sum(result$x) - 0.25, 1e-6)
  })
)

test_that(
  "a nonlinear that does not return m_nonlinear numbers is zuprima_invalid_value",
  quick_expectations({
    # At x0, before PRIMA runs: m_nonlinear says 2, nonlinear returns 1.
    f <- logged(chrosen)
    err <- expect_error(
      prima_minimize(f$fn, c(-1, -1), nonlinear = ball, m_nonlinear = 2),
      class = "zuprima_invalid_value"
    )
    expect_identical(err$fun, "nonlinear")
    expect_identical(err$length, 1)
    expect_length(f$log$x, 1)
    expect_identical(err$result$evaluations, 1L)
    expect_identical(err$result$status, "terminated")
    expect_identical(err$result$value, NA_real_)
    expect_identical(err$result$constraint_violation, NA_real_)
    expect_null(err$result$nonlinear)
    expect_identical(err$result$x, c(-1, -1))
    expect_no_run_left()

    # Without m_nonlinear, x0's evaluation counts the values, and more than
    # .Machine$integer.max of them is no count: a compact sequence, so
    # nothing is allocated.
    err <- expect_error(
      prima_minimize(chrosen, c(-1, -1), nonlinear = function(x) 1:2^31),
      class = "zuprima_invalid_value"
    )
    expect_identical(err$fun, "nonlinear")
    expect_identical(err$length, 2^31)
    expect_identical(err$result$evaluations, 1L)
    expect_no_run_left()

    # Later, inside PRIMA: the fifth evaluation returns two values.
    g <- logged(function(x) if (length(g$log$x) == 5) c(1, 2) else ball(x))
    f <- logged(chrosen)
    err <- expect_error(
      prima_minimize(f$fn, c(-1, -1), nonlinear = g$fn),
      class = "zuprima_invalid_value"
    )
    expect_identical(err$length, 2)
    expect_length(f$log$x, 5)
    expect_identical(err$result$evaluations, 5L)
    # The best of the four evaluations before it, all of them complete.
    expect_true(any(vapply(f$log$x[1:4], identical, logical(1), err$result$x)))
    expect_true(err$result$value %in% unlist(f$log$f[1:4]))
    expect_no_run_left()
  })
)

test_that(
  "#34: .Machine$integer.max values at x0 meet the memory check first",
  quick_expectations({
    # The memory check refuses COBYLA's arrays for 2^31 - 1 constraint
    # values (a test-only limit, as where the allocator refuses them)
    # before anything of a size m decides is allocated. R's vector heap is
    # capped here, so a regression fails with R's own error rather than
    # allocating 2 x 16 GB.
    local_memory_limit(0)
    used <- sum(gc()[, 2])
    mem.maxVSize(used + 1024)
    withr::defer(mem.maxVSize(Inf))
    err <- tryCatch(
      prima_minimize(
        chrosen,
        c(-1, -1),
        nonlinear = function(x) 1:(2^31 - 1)
      ),
      error = function(e) e
    )
    expect_s3_class(err, "zuprima_cannot_allocate")
    expect_gt(err$bytes, 16 * 2^30)
    expect_no_run_left()
  })
)

test_that(
  "nonlinear must return numbers",
  quick_expectations({
    for (value in list("1", list(1), NULL, TRUE, 1i, sum)) {
      label <- deparse(value)[[1]]
      err <- expect_error(
        prima_minimize(sphere, c(0, 0), nonlinear = function(x) value),
        class = "zuprima_invalid_value",
        label = label
      )
      expect_identical(err$fun, "nonlinear", label = label)
      expect_identical(err$type, typeof(value), label = label)
      expect_identical(err$result$nonlinear, NULL, label = label)
      g <- logged(function(x) if (length(g$log$x) == 3) value else ball(x))
      err <- expect_error(
        prima_minimize(sphere, c(0, 0), nonlinear = g$fn),
        class = "zuprima_invalid_value",
        label = label
      )
      expect_identical(err$result$evaluations, 3L, label = label)
      expect_length(err$result$nonlinear, 1)
    }
    expect_no_run_left()
  })
)

test_that(
  "NaN, NA and Inf from nonlinear go to PRIMA's moderation",
  quick_expectations({
    for (bad in list(NaN, NA_real_, NA, NA_integer_, Inf)) {
      # The first step, to (0.5, 0), meets the bad value.
      g <- logged(function(x) if (x[[1]] >= 0.5) bad else sum(x^2) - 1)
      result <- prima_minimize(
        sphere,
        c(0, 0),
        nonlinear = g$fn,
        control = prima_control(rhobeg = 0.5, maxfun = 200)
      )
      label <- deparse(bad)
      expect_true(
        any(vapply(g$log$f, identical, logical(1), bad)),
        label = label
      )
      expect_lt(result$x[[1]], 0.5, label = label)
      expect_identical(result$nonlinear, sum(result$x^2) - 1, label = label)
    }
    # An integer vector is numbers too.
    result <- prima_minimize(
      sphere,
      c(0, 0),
      nonlinear = function(x) c(0L, -1L),
      control = list(maxfun = 30)
    )
    expect_identical(result$nonlinear, c(0, -1))
  })
)

test_that(
  "an error in nonlinear is raised again with the result",
  quick_expectations({
    # At x0: no value yet.
    err <- expect_error(
      prima_minimize(sphere, c(0, 0), nonlinear = function(x) stop("at x0")),
      "at x0"
    )
    expect_identical(err$result$evaluations, 1L)
    expect_identical(err$result$value, NA_real_)
    expect_identical(err$result$nonlinear, NULL)
    expect_identical(err$result$status, "terminated")
    expect_no_run_left()

    # At the fourth evaluation: the best of the three before it.
    f <- logged(sphere)
    g <- logged(function(x) {
      if (length(g$log$x) == 4) {
        stop("fourth")
      }
      sum(x^2) - 1
    })
    err <- expect_error(
      prima_minimize(f$fn, c(0, 0), nonlinear = g$fn, m_nonlinear = 1),
      "fourth"
    )
    expect_length(f$log$x, 4)
    expect_identical(err$result$evaluations, 4L)
    expect_identical(err$result$status, "terminated")
    expect_true(err$result$value %in% unlist(f$log$f[1:3]))
    expect_length(err$result$nonlinear, 1)
    expect_no_run_left()
  })
)

test_that(
  "an interrupt or a jump out of nonlinear ends the run cleanly",
  quick_expectations({
    interrupt <- function() {
      signalCondition(structure(
        class = c("interrupt", "condition"),
        list(message = character(0), call = NULL)
      ))
    }
    for (at in c(1, 6)) {
      g <- logged(function(x) {
        if (length(g$log$x) == at) {
          interrupt()
        }
        sum(x^2) - 1
      })
      cnd <- tryCatch(
        prima_minimize(sphere, c(0, 0), nonlinear = g$fn),
        interrupt = function(cnd) cnd
      )
      expect_s3_class(cnd, "interrupt")
      expect_identical(cnd$result$evaluations, as.integer(at))
      expect_identical(cnd$result$status, "terminated")
      expect_no_run_left()

      g <- logged(function(x) {
        if (length(g$log$x) == at) {
          invokeRestart("give_up", length(g$log$x))
        }
        sum(x^2) - 1
      })
      out <- withRestarts(
        prima_minimize(sphere, c(0, 0), nonlinear = g$fn),
        give_up = function(k) paste("gave up at", k)
      )
      expect_identical(out, paste("gave up at", at))
      expect_no_run_left()
    }
  })
)

test_that(
  "a zero row in A_ineq or A_eq is refused, as LINCOA would drop it",
  quick_expectations({
    # lincoa.f90:718 ignores a constraint whose gradient is 0, with a
    # warning; design D16 makes that a refusal, for every solver.
    for (method in list(NULL, "lincoa", "cobyla")) {
      expect_refused(prima_minimize(
        never,
        c(0, 0),
        method = method,
        A_ineq = rbind(c(1, 1), c(0, 0)),
        b_ineq = c(1, 1)
      ))
      expect_refused(prima_minimize(
        never,
        c(0, 0),
        method = method,
        A_eq = rbind(c(0, 0), c(1, 1)),
        b_eq = c(0, 0)
      ))
    }
  })
)

test_that(
  "a row is zero when its squares are, as LINCOA computes its norm",
  quick_expectations({
    # 1e-170^2 underflows to 0, so LINCOA would see a zero gradient;
    # 1e-160^2 is a subnormal number, and the row is a constraint.
    expect_refused(prima_minimize(
      never,
      c(0, 0),
      A_ineq = matrix(c(1e-170, 0), 1),
      b_ineq = 1
    ))
    expect_no_warning(
      result <- prima_minimize(
        sphere,
        c(0, 0),
        A_ineq = matrix(c(1e-160, 0), 1),
        b_ineq = 1,
        control = list(maxfun = 20)
      )
    )
    expect_identical(result$method, "lincoa")
  })
)

test_that(
  "a row whose squares overflow is refused, as LINCOA would lose it (#43)",
  quick_expectations({
    # LINCOA divides each row and its right-hand side by sqrt(sum(A^2)):
    # past the largest double that is Inf, and the constraint is lost with
    # no warning (ctest/run-test.c, "lincoa overflow"). 1.3e154 squares to
    # 1.69e308 and 1.4e154 to Inf; two entries of 9e153 sum to 1.62e308
    # and two of 1e154 to Inf.
    rows <- list(
      kept = list(c(1.3e154, 0), c(9e153, 9e153)),
      lost = list(c(1.4e154, 0), c(1e154, 1e154))
    )
    for (method in list(NULL, "lincoa", "cobyla")) {
      for (row in rows$lost) {
        cnd <- invalid_refusal(prima_minimize(
          never,
          c(0, 0),
          method = method,
          A_ineq = rbind(c(1, 1), row),
          b_ineq = c(1, 1)
        ))
        expect_true(grepl("Row 2 of `A_ineq`", conditionMessage(cnd)))
        cnd <- invalid_refusal(prima_minimize(
          never,
          c(0, 0),
          method = method,
          A_eq = matrix(row, 1),
          b_eq = 0
        ))
        expect_true(grepl("Row 1 of `A_eq`", conditionMessage(cnd)))
      }
    }
    # Kept: the constrained minimum of sum((x - 1)^2) under
    # s * (x1 + x2) <= s is (0.5, 0.5), whatever s is, and a lost row
    # would end at (1, 1). LINCOA, which divides the row by its norm,
    # reaches (0.5, 0.5); COBYLA, which does not, ends on the constraint
    # but where depends on the platform's arithmetic (on macOS arm64 at
    # (0.9943, 0.0057)), so it is held to x1 + x2 = 1 only.
    g <- function(x) sum((x - 1)^2)
    for (method in c("lincoa", "cobyla")) {
      result <- prima_minimize(
        g,
        c(0, 0),
        method = method,
        A_ineq = matrix(9e153, 1, 2),
        b_ineq = 9e153
      )
      expect_true(
        abs(sum(result$x) - 1) < 1e-4,
        label = paste(method, deparse(result$x))
      )
      if (method == "lincoa") {
        expect_true(
          max(abs(result$x - 0.5)) < 1e-4,
          label = paste(method, deparse(result$x))
        )
      }
      expect_true(
        prima_minimize(
          g,
          c(0, 0),
          method = method,
          A_eq = matrix(c(1.3e154, 0), 1),
          b_eq = 0,
          control = list(maxfun = 20)
        )$evaluations > 0
      )
    }
  })
)

test_that(
  "LINCOA may evaluate outside the constraints and bounds; BOBYQA does not (#45)",
  quick_expectations({
    # LINCOA's first points are x0 plus and minus rhobeg (1) along each
    # axis, whatever the bounds (lincoa/initialize.f90), as ?prima_minimize
    # says: from (0.25, 0.25) in [0, 10]^2, two of them are 0.75 below a
    # bound, none further than rhobeg. BOBYQA keeps every point inside.
    g <- function(x) sum((x - 1)^2)
    outside <- function(x, lower, upper) max(pmax(lower - x, x - upper, 0))
    lincoa <- prima_minimize(
      g,
      c(0.25, 0.25),
      lower = c(0, 0),
      upper = c(10, 10),
      method = "lincoa",
      control = prima_control(history = TRUE)
    )
    x <- lincoa$history$x
    expect_true(outside(x, 0, 10) > 0)
    expect_true(outside(x, 0, 10) <= 1)
    expect_identical(lincoa$constraint_violation, 0)
    # The same for linear constraints alone.
    lincoa <- prima_minimize(
      g,
      c(0.25, 0.25),
      A_ineq = -diag(2),
      b_ineq = c(0, 0),
      method = "lincoa",
      control = prima_control(history = TRUE)
    )
    expect_true(any(lincoa$history$x < 0))
    bobyqa <- suppressWarnings(prima_minimize(
      g,
      c(0.25, 0.25),
      lower = c(0, 0),
      upper = c(10, 10),
      method = "bobyqa",
      control = prima_control(history = TRUE)
    ))
    expect_identical(outside(bobyqa$history$x, 0, 10), 0)
  })
)

test_that(
  "LINCOA's success after loosening its constraints can be a poor point (#46)",
  quick_expectations({
    # x1 <= -0.5 from x0 = (0, 0): LINCOA loosens it to x1 <= 0, with a
    # warning, converges towards (0, 0), and returns the one point it
    # evaluated within ctol of the constraint as given, (-1, 0), as a
    # success. The constrained minimum is 0.25, at (-0.5, 0).
    warnings <- character(0)
    result <- withCallingHandlers(
      prima_minimize(
        function(x) sum(x^2),
        c(0, 0),
        A_ineq = matrix(c(1, 0), 1),
        b_ineq = -0.5,
        method = "lincoa"
      ),
      zuprima_solver_warning = function(w) {
        warnings <<- c(warnings, conditionMessage(w))
        invokeRestart("muffleWarning")
      }
    )
    expect_true(any(grepl("starting point is infeasible", warnings)))
    expect_true(result$success)
    expect_identical(result$constraint_violation, 0)
    expect_true(result$value >= 0.25 + 0.5)
    # From a feasible x0 LINCOA reaches it.
    result <- prima_minimize(
      function(x) sum(x^2),
      c(-1, 0),
      A_ineq = matrix(c(1, 0), 1),
      b_ineq = -0.5,
      method = "lincoa"
    )
    expect_true(abs(result$value - 0.25) < 1e-6)
  })
)

test_that(
  "ftarget ends a constrained run only at a point within ctol of the constraints",
  quick_expectations({
    # sphere(x) = sum((x - 0.25)^2) with x1 >= 1: the constrained minimum
    # is (1, 0.25), with value 0.5625. COBYLA starts at (0, 0), where fn is
    # 0.125 but the constraint is violated by 1, and passes through more
    # such points; LINCOA, which keeps to the constraints, at (2, 0).
    for (method in c("cobyla", "lincoa")) {
      run <- function(ftarget) {
        prima_minimize(
          sphere,
          if (method == "cobyla") c(0, 0) else c(2, 0),
          method = method,
          A_ineq = if (method == "lincoa") matrix(c(-1, 0), 1),
          b_ineq = if (method == "lincoa") -1,
          nonlinear = if (method == "cobyla") function(x) 1 - x[[1]],
          control = prima_control(ftarget = ftarget, maxfun = 500)
        )
      }
      # Below the constrained minimum: never reached where it counts.
      low <- run(0.3)
      expect_identical(low$status, "small_trust_region", label = method)
      expect_equal(low$value, 0.5625, tolerance = 1e-6, label = method)
      # Above it: reached, at a point within ctol.
      high <- run(0.6)
      expect_identical(high$status, "ftarget_reached", label = method)
      expect_lte(high$value, 0.6)
      expect_lte(high$constraint_violation, sqrt(.Machine$double.eps))
      expect_true(high$success, label = method)
    }
  })
)
