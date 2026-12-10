# The lme4 adapter, prima_lme4_bobyqa() (design section 5, D13, D24): fits
# through lme4's own optimizer interface, by name, with zuprima attached, as
# the test runners attach it.

test_that(
  "the adapter returns lme4's fields, conv 0 on success",
  quick_expectations({
    result <- prima_lme4_bobyqa(c(1, 2), fr, lower = -Inf, upper = Inf)
    expect_named(result, c("par", "fval", "feval", "conv", "message"))
    expect_type(result$conv, "integer")
    expect_identical(result$conv, 0L)
    expect_type(result$feval, "integer")
    # The same run as bobyqa(), with minqa's names changed to lme4's.
    minqa_shaped <- bobyqa(c(1, 2), fr)
    expect_identical(
      unname(result),
      unname(minqa_shaped)
    )
    # lme4 accepts it as an optimizer: it needs fn, par, lower and control.
    expect_true(all(
      c("fn", "par", "lower", "control") %in% names(formals(prima_lme4_bobyqa))
    ))
  })
)

test_that(
  "lmer() on sleepstudy reaches minqa's REML criterion",
  quick_expectations({
    skip_if_not_installed("minqa")
    ours <- fit_sleep("prima_lme4_bobyqa")
    theirs <- fit_sleep("bobyqa")
    # Both stop with rhoend 2e-7 (minqa's default: 1e-6 times rhobeg, 0.2):
    # the criterion, about 1743.6, agrees to 1e-8 of itself (measured
    # 2026-12-10: to 2e-13 on macOS x86_64).
    expect_equal(lme4::REMLcrit(ours), lme4::REMLcrit(theirs), tolerance = 1e-8)
    expect_equal(lme4::fixef(ours), lme4::fixef(theirs), tolerance = 1e-4)
    info <- ours@optinfo
    expect_identical(info$optimizer, "prima_lme4_bobyqa")
    expect_identical(info$conv$opt, 0L)
    expect_type(info$feval, "integer")
    expect_gt(info$feval, 0L)
    expect_type(info$message, "character")
    expect_match(info$message, "Trust region radius reaches its lower bound")
    expect_length(info$warnings, 0)
  })
)

test_that(
  "refit() and summary() work on a fit made with the adapter",
  quick_expectations({
    ours <- fit_sleep("prima_lme4_bobyqa")
    again <- lme4::refit(ours)
    expect_identical(again@optinfo$optimizer, "prima_lme4_bobyqa")
    expect_equal(lme4::REMLcrit(again), lme4::REMLcrit(ours), tolerance = 1e-6)
    # A new response: the same model on Reaction / 10 has the same theta.
    scaled <- lme4::refit(ours, newresp = lme4::sleepstudy$Reaction / 10)
    expect_equal(
      lme4::getME(scaled, "theta"),
      lme4::getME(ours, "theta"),
      tolerance = 1e-4
    )
    s <- summary(ours)
    expect_s3_class(s, "summary.merMod")
    expect_equal(s$coefficients, summary(again)$coefficients, tolerance = 1e-6)
    expect_no_error(utils::capture.output(print(s)))
  })
)

test_that(
  "glmer() on cbpp reaches the default optimizer's fixed effects",
  quick_expectations({
    # The second stage takes the fixed effects too, without bounds. The
    # default optimizer (bobyqa, then Nelder_Mead) and minqa's BOBYQA stop at
    # fixed effects 1e-5 apart, deviances about 73.47 1.1e-4 apart, 1.5e-6 of
    # themselves (measured 2026-12-10, macOS x86_64). The adapter's deviance
    # was 5e-7 from minqa's there and 8.4e-6 (1.1e-7 of itself) on Ubuntu
    # x86_64: closer than lme4's own optimizers are to each other, so 1e-6
    # of itself is the bound.
    ours <- fit_cbpp("prima_lme4_bobyqa")
    default <- fit_cbpp()
    expect_identical(ours@optinfo$optimizer, "prima_lme4_bobyqa")
    expect_identical(ours@optinfo$conv$opt, 0L)
    expect_equal(lme4::fixef(ours), lme4::fixef(default), tolerance = 1e-4)
    expect_equal(
      stats::deviance(ours),
      stats::deviance(default),
      tolerance = 1e-5
    )
    skip_if_not_installed("minqa")
    theirs <- fit_cbpp("bobyqa")
    expect_equal(lme4::fixef(ours), lme4::fixef(theirs), tolerance = 1e-5)
    expect_equal(
      stats::deviance(ours),
      stats::deviance(theirs),
      tolerance = 1e-6
    )
  })
)

test_that(
  "a non-zero conv is named in lme4's convergence warning",
  quick_expectations({
    # lme4 also warns that the gradient is not small, as the fit stopped early.
    warnings <- capture_warnings(
      ours <- fit_sleep("prima_lme4_bobyqa", optCtrl = list(maxfun = 10))
    )
    expect_match(
      warnings,
      "convergence code 1 from prima_lme4_bobyqa: Maximum number of function evaluations reached",
      fixed = TRUE,
      all = FALSE
    )
    expect_identical(ours@optinfo$conv$opt, 1L)
    expect_identical(ours@optinfo$feval, 10L)
    expect_match(
      ours@optinfo$message,
      "Maximum number of function evaluations reached"
    )
    summary_text <- utils::capture.output(print(summary(ours)))
    expect_match(
      summary_text,
      "optimizer (prima_lme4_bobyqa) convergence code: 1",
      fixed = TRUE,
      all = FALSE
    )
  })
)

test_that(
  "optCtrl takes minqa's names; others are ignored with a warning",
  quick_expectations({
    ours <- fit_sleep("prima_lme4_bobyqa")
    tuned <- fit_sleep(
      "prima_lme4_bobyqa",
      optCtrl = list(rhobeg = 0.1, rhoend = 1e-8, npt = 7, maxfun = 5000)
    )
    expect_false(identical(tuned@optinfo$feval, ours@optinfo$feval))
    expect_equal(lme4::REMLcrit(tuned), lme4::REMLcrit(ours), tolerance = 1e-6)
    expect_warning(
      fit_sleep("prima_lme4_bobyqa", optCtrl = list(xtol_abs = 1e-8)),
      class = "zuprima_unused_control"
    )
  })
)

test_that(
  "lme4's verbose is not passed to the adapter, as lme4 says",
  quick_expectations({
    skip_if_not_installed("lme4")
    expect_warning(
      lme4::lmer(
        sleep_formula,
        lme4::sleepstudy,
        control = lme4::lmerControl(optimizer = "prima_lme4_bobyqa"),
        verbose = 1
      ),
      "'verbose' not yet passed to optimizer 'prima_lme4_bobyqa'",
      fixed = TRUE
    )
  })
)
