# Helpers for test-lme4.R: lme4's sleepstudy and cbpp fits, by optimizer.
# Each skips unless lme4 is installed.

sleep_formula <- Reaction ~ Days + (Days | Subject)
cbpp_formula <- cbind(incidence, size - incidence) ~ period + (1 | herd)

# A fit with the optimizer's own defaults is the same every time (nothing
# in it draws), and the tests only read it: it is made once per session.
sleep_fits <- new.env(parent = emptyenv())

fit_sleep <- function(optimizer, ...) {
  skip_if_not_installed("lme4")
  fit <- function() {
    lme4::lmer(
      sleep_formula,
      lme4::sleepstudy,
      control = lme4::lmerControl(optimizer = optimizer, ...)
    )
  }
  if (...length() > 0) {
    return(fit())
  }
  if (is.null(sleep_fits[[optimizer]])) {
    sleep_fits[[optimizer]] <- fit()
  }
  sleep_fits[[optimizer]]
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
