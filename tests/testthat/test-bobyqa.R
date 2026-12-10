# BOBYQA through prima_minimize(), against the upstream build's own results
# (design D11, section 13) and against minqa's BOBYQA, Powell's Fortran 77.

test_that(
  "BOBYQA reproduces the upstream fixtures bit for bit",
  quick_expectations({
    skip_unless_fixtures_exact()
    for (run in read_fixtures("bobyqa")) {
      result <- run_fixture(run)
      expect_identical(result$x, run$x, label = run$problem)
      expect_identical(result$value, run$f, label = run$problem)
      expect_identical(
        result$evaluations,
        as.integer(run$nf),
        label = run$problem
      )
      expect_identical(
        result$status,
        fixture_status(run$status),
        label = run$problem
      )
    }
  })
)

test_that(
  "BOBYQA reaches the fixtures' optima to rhoend on any build",
  quick_expectations({
    for (run in fixture_runs("bobyqa")) {
      result <- run_fixture(run, history = TRUE)
      optimum <- fixture_optimum(run)
      expect_identical(result$status, "small_trust_region", label = run$problem)
      expect_true(result$success, label = run$problem)
      expect_optimum(result$x, result$value, optimum$x, optimum$f, run$rhoend)
      expect_value_evaluated(result, label = run$problem)
    }
  })
)

test_that(
  "minqa's BOBYQA reaches the same optima",
  quick_expectations({
    skip_if_not_installed("minqa")
    for (run in fixture_runs("bobyqa")) {
      bounded <- grepl("_bounds$", run$problem)
      theirs <- minqa::bobyqa(
        run$x0,
        chrosen,
        lower = if (bounded) -2 else -Inf,
        upper = if (bounded) 0.5 else Inf,
        control = list(
          rhobeg = run$rhobeg,
          rhoend = run$rhoend,
          npt = run$npt,
          maxfun = run$maxfun
        )
      )
      ours <- run_fixture(run)
      optimum <- fixture_optimum(run)
      expect_identical(theirs$ierr, 0L, label = run$problem)
      expect_optimum(theirs$par, theirs$fval, optimum$x, optimum$f, run$rhoend)
      expect_optimum(ours$x, ours$value, theirs$par, theirs$fval, run$rhoend)
    }
  })
)

test_that(
  "fixtures_exact_for() requires all four of the build's facts",
  quick_expectations({
    ok <- list(
      sysname = "Linux",
      platform = "x86_64-pc-linux-gnu",
      fortran = "GCC version 15.2.0",
      fma_probe = 0
    )
    expect_true(do.call(fixtures_exact_for, ok))
    expect_true(do.call(
      fixtures_exact_for,
      modifyList(ok, list(platform = "x86_64-redhat-linux-gnu"))
    ))
    wrong <- list(
      sysname = "Darwin",
      platform = "x86_64-apple-darwin20",
      fortran = "flang version 23.0.0",
      fma_probe = -2^-60
    )
    for (fact in names(wrong)) {
      expect_false(
        do.call(fixtures_exact_for, modifyList(ok, wrong[fact])),
        label = fact
      )
    }
    expect_false(do.call(
      fixtures_exact_for,
      modifyList(ok, list(platform = "aarch64-unknown-linux-gnu"))
    ))
    expect_false(do.call(
      fixtures_exact_for,
      modifyList(ok, list(platform = "x86_64-pc-linux-musl"))
    ))
  })
)

test_that(
  "the fixtures' guard fails where the build is required to be exact (#57)",
  quick_expectations({
    facts <- "Linux x86_64-pc-linux-gnu GCC version 16.2.1 (Red Hat 16.2.1-3)"
    required <- "^Linux x86_64-.* GCC .*Red Hat"
    expect_identical(fixtures_guard(TRUE, facts, ""), "run")
    expect_identical(fixtures_guard(TRUE, facts, required), "run")
    expect_identical(fixtures_guard(FALSE, facts, ""), "skip")
    expect_identical(fixtures_guard(FALSE, facts, required), "fail")
    ubuntu <- "Linux x86_64-pc-linux-gnu GCC version 15.2.0 (Ubuntu 15.2.0-4)"
    expect_identical(fixtures_guard(FALSE, ubuntu, required), "skip")
    # This build's facts name its system, platform and compiler.
    expect_true(startsWith(
      fixtures_facts(),
      paste(Sys.info()[["sysname"]], R.version$platform, zpr_build()$fortran)
    ))
  })
)

test_that(
  "the build probe gives one of the two possible answers",
  quick_expectations({
    info <- zpr_build()
    expect_type(info$fortran, "character")
    expect_true(nzchar(info$fortran))
    # 0 rounded the product before the sum; -2^-60 fused them.
    expect_true(info$fma_probe %in% c(0, -2^-60))
  })
)

test_that(
  "a result has the fields of design section 5",
  quick_expectations({
    result <- prima_minimize(
      chrosen,
      c(a = -1.2, b = 1),
      method = "bobyqa",
      lower = -2,
      upper = 2
    ) |>
      suppressWarnings(classes = "zuprima_x0_adjusted")
    expect_s3_class(result, "zuprima_result")
    expect_named(
      result,
      c(
        "x",
        "value",
        "status",
        "success",
        "message",
        "evaluations",
        "constraint_violation",
        "nonlinear",
        "method",
        "history"
      )
    )
    expect_named(result$x, c("a", "b"))
    expect_type(result$value, "double")
    expect_type(result$evaluations, "integer")
    expect_type(result$message, "character")
    expect_identical(result$method, "bobyqa")
  })
)

test_that(
  "BOBYQA keeps every evaluation inside the bounds",
  quick_expectations({
    lower <- c(-2, 0.25, -1)
    upper <- c(0.5, 3, 1)
    seen <- list()
    fn <- function(x) {
      seen[[length(seen) + 1]] <<- x
      chrosen(x)
    }
    result <- prima_minimize(
      fn,
      c(0, 1, 0),
      method = "bobyqa",
      lower = lower,
      upper = upper
    )
    points <- do.call(rbind, seen)
    expect_true(all(t(points) >= lower & t(points) <= upper))
    expect_true(all(result$x >= lower & result$x <= upper))
  })
)
