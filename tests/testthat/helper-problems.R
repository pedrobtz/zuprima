# Constrained problems with published optima, for LINCOA and COBYLA, which
# no R package implements (LINCOA) or implements differently (nloptr's
# COBYLA): Hock and Schittkowski, "Test Examples for Nonlinear Programming
# Codes", Lecture Notes in Economics and Mathematical Systems 187 (1981),
# problems 21, 28, 35, 43, 48 and 76. Each has one minimum: a convex
# objective on a convex set (HS21's objective is convex too). zuprima's
# constraints are A_ineq x <= b_ineq, A_eq x = b_eq and nonlinear(x) <= 0;
# the book writes inequalities as g(x) >= 0, so their signs are flipped
# here. The starting points are the book's, except where it starts outside
# the bounds (HS21), which zuprima refuses (design section 9).
hs_problems <- list(
  hs21 = list(
    fn = function(x) 0.01 * x[1]^2 + x[2]^2 - 100,
    x0 = c(2, 1),
    lower = c(2, -50),
    upper = c(50, 50),
    # 10 x1 - x2 >= 10
    A_ineq = matrix(c(-10, 1), 1),
    b_ineq = -10,
    x_star = c(2, 0),
    f_star = -99.96
  ),
  hs28 = list(
    fn = function(x) (x[1] + x[2])^2 + (x[2] + x[3])^2,
    x0 = c(-4, 1, 1),
    A_eq = matrix(c(1, 2, 3), 1),
    b_eq = 1,
    x_star = c(0.5, -0.5, 0.5),
    f_star = 0
  ),
  hs35 = list(
    fn = function(x) {
      9 -
        8 * x[1] -
        6 * x[2] -
        4 * x[3] +
        2 * x[1]^2 +
        2 * x[2]^2 +
        x[3]^2 +
        2 * x[1] * x[2] +
        2 * x[1] * x[3]
    },
    x0 = c(0.5, 0.5, 0.5),
    lower = 0,
    # x1 + x2 + 2 x3 <= 3
    A_ineq = matrix(c(1, 1, 2), 1),
    b_ineq = 3,
    x_star = c(4 / 3, 7 / 9, 4 / 9),
    f_star = 1 / 9
  ),
  hs43 = list(
    # Rosen and Suzuki's problem, Powell's own test of COBYLA (1994).
    fn = function(x) {
      x[1]^2 +
        x[2]^2 +
        2 * x[3]^2 +
        x[4]^2 -
        5 * x[1] -
        5 * x[2] -
        21 * x[3] +
        7 * x[4]
    },
    x0 = c(0, 0, 0, 0),
    nonlinear = function(x) {
      -c(
        8 - x[1]^2 - x[2]^2 - x[3]^2 - x[4]^2 - x[1] + x[2] - x[3] + x[4],
        10 - x[1]^2 - 2 * x[2]^2 - x[3]^2 - 2 * x[4]^2 + x[1] + x[4],
        5 - 2 * x[1]^2 - x[2]^2 - x[3]^2 - 2 * x[1] + x[2] + x[4]
      )
    },
    x_star = c(0, 1, 2, -1),
    f_star = -44
  ),
  hs48 = list(
    fn = function(x) (x[1] - 1)^2 + (x[2] - x[3])^2 + (x[4] - x[5])^2,
    x0 = c(3, 5, -3, 2, -2),
    A_eq = rbind(c(1, 1, 1, 1, 1), c(0, 0, 1, -2, -2)),
    b_eq = c(5, -3),
    x_star = c(1, 1, 1, 1, 1),
    f_star = 0
  ),
  hs76 = list(
    fn = function(x) {
      x[1]^2 +
        0.5 * x[2]^2 +
        x[3]^2 +
        0.5 * x[4]^2 -
        x[1] * x[3] +
        x[3] * x[4] -
        x[1] -
        3 * x[2] +
        x[3] -
        x[4]
    },
    x0 = c(0.5, 0.5, 0.5, 0.5),
    lower = 0,
    # x1 + 2 x2 + x3 + x4 <= 5, 3 x1 + x2 + 2 x3 - x4 <= 4,
    # x2 + 4 x3 >= 1.5
    A_ineq = rbind(c(1, 2, 1, 1), c(3, 1, 2, -1), c(0, -1, -4, 0)),
    b_ineq = c(5, 4, -1.5),
    # The book gives 0.2727273, 2.090909, -0.26e-10 and 0.5454545.
    x_star = c(3 / 11, 23 / 11, 0, 6 / 11),
    f_star = -103 / 22
  )
)

# The problems with linear constraints only, for LINCOA.
hs_linear <- c("hs21", "hs28", "hs35", "hs48", "hs76")

# One problem through prima_minimize(), with its constraints.
run_hs <- function(problem, method = NULL, control = prima_control()) {
  p <- hs_problems[[problem]]
  prima_minimize(
    p$fn,
    p$x0,
    method = method,
    lower = p$lower,
    upper = p$upper,
    A_ineq = p$A_ineq,
    b_ineq = p$b_ineq,
    A_eq = p$A_eq,
    b_eq = p$b_eq,
    nonlinear = p$nonlinear,
    control = control
  )
}

# The constraint violation of x for a problem, as PRIMA defines it: the
# largest of 0, every bound's violation, A_ineq x - b_ineq, |A_eq x - b_eq|
# and nonlinear(x).
hs_cstrv <- function(problem, x) {
  p <- hs_problems[[problem]]
  max(
    0,
    if (!is.null(p$lower)) p$lower - x,
    if (!is.null(p$upper)) x - p$upper,
    if (!is.null(p$A_ineq)) p$A_ineq %*% x - p$b_ineq,
    if (!is.null(p$A_eq)) abs(p$A_eq %*% x - p$b_eq),
    if (!is.null(p$nonlinear)) p$nonlinear(x)
  )
}

# nloptr's COBYLA, with its constraints as g(x) <= 0 and a stopping rule
# close to rhoend: a relative change in x of 1e-10.
nloptr_cobyla <- function(
  fn,
  x0,
  lower = NULL,
  upper = NULL,
  ineq = NULL,
  eq = NULL,
  maxeval = 20000
) {
  nloptr::nloptr(
    x0,
    eval_f = fn,
    lb = lower,
    ub = upper,
    eval_g_ineq = ineq,
    eval_g_eq = eq,
    opts = list(
      algorithm = "NLOPT_LN_COBYLA",
      xtol_rel = 1e-10,
      maxeval = maxeval
    )
  )
}

# nloptr's COBYLA on one of the problems, its linear constraints as
# functions and its bounds one per variable.
nloptr_hs <- function(problem) {
  p <- hs_problems[[problem]]
  n <- length(p$x0)
  nloptr_cobyla(
    p$fn,
    p$x0,
    lower = if (!is.null(p$lower)) rep_len(p$lower, n),
    upper = if (!is.null(p$upper)) rep_len(p$upper, n),
    ineq = if (!is.null(p$A_ineq)) {
      function(x) drop(p$A_ineq %*% x - p$b_ineq)
    } else {
      p$nonlinear
    },
    eq = if (!is.null(p$A_eq)) function(x) drop(p$A_eq %*% x - p$b_eq)
  )
}
