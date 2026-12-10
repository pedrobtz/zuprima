# Helpers for test-lme4.R: lme4's sleepstudy and cbpp fits, by optimizer.
# Each skips unless lme4 is installed.

sleep_formula <- Reaction ~ Days + (Days | Subject)
cbpp_formula <- cbind(incidence, size - incidence) ~ period + (1 | herd)

fit_sleep <- function(optimizer, ...) {
  skip_if_not_installed("lme4")
  lme4::lmer(
    sleep_formula,
    lme4::sleepstudy,
    control = lme4::lmerControl(optimizer = optimizer, ...)
  )
}

fit_cbpp <- function(optimizer = NULL, ...) {
  skip_if_not_installed("lme4")
  control <- if (is.null(optimizer)) {
    lme4::glmerControl()
  } else {
    lme4::glmerControl(optimizer = optimizer, ...)
  }
  lme4::glmer(
    cbpp_formula,
    data = lme4::cbpp,
    family = stats::binomial,
    control = control
  )
}
