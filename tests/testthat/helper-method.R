# For test-method.R: upstream PRIMA's rule for choosing a solver, copied
# from minimize() in python/prima/__init__.py at the vendored commit (see
# test-method.R), and one small run for each set of constraints.

python_method <- function(nonlinear, linear, bounds) {
  if (nonlinear) {
    "cobyla"
  } else if (linear) {
    "lincoa"
  } else if (bounds) {
    "bobyqa"
  } else {
    "newuoa"
  }
}

python_refuses <- function(method, nonlinear, linear, bounds) {
  (method != "cobyla" && nonlinear) ||
    (!method %in% c("cobyla", "lincoa") && linear) ||
    (!method %in% c("cobyla", "bobyqa", "lincoa") && bounds)
}

# One small run with the constraints asked for, all of them satisfied at
# x0 = (0.5, 0.5) and inside BOBYQA's rhobeg of nothing: bounds [0, 1],
# x1 + x2 <= 2 or x1 + x2 = 1, and x1^2 + x2^2 <= 1.
run_choice <- function(method, nonlinear, linear, bounds, eq = FALSE) {
  prima_minimize(
    sphere,
    c(0.5, 0.5),
    method = method,
    lower = if (bounds) 0,
    upper = if (bounds) 1,
    A_ineq = if (linear && !eq) matrix(1, 1, 2),
    b_ineq = if (linear && !eq) 2,
    A_eq = if (linear && eq) matrix(1, 1, 2),
    b_eq = if (linear && eq) 1,
    nonlinear = if (nonlinear) function(x) sum(x^2) - 1,
    control = prima_control(maxfun = 12)
  )
}

method_cases <- expand.grid(
  nonlinear = c(FALSE, TRUE),
  linear = c(FALSE, TRUE),
  bounds = c(FALSE, TRUE)
)
