/*
 * The objectives of ctest/fixtures.c, which tools/make-prima-fixtures runs
 * against upstream PRIMA (design D11), and of ctest/prima-test.c.
 *
 * The objectives are scalar loops with no library call, written so R can
 * repeat their operations in the same order and get the same bits:
 *
 *   f <- 0
 *   for (i in seq_len(n - 1)) {
 *     a <- x[i + 1] - x[i] * x[i]
 *     b <- 1 - x[i]
 *     f <- f + (100 * (a * a) + b * b)
 *   }
 *
 * Compile with -ffp-contract=off, so no compiler fuses a multiply and an
 * add that R would round separately.
 */
#ifndef ZPR_CTEST_PROBLEMS_H
#define ZPR_CTEST_PROBLEMS_H

#include "prima/prima.h"

/* The chained Rosenbrock function; for n = 2, Rosenbrock's. Its minimum is
 * 0, at x = (1, ..., 1). */
static inline double zpr_chrosen(const double *x, int n) {
  double f = 0.0;

  for (int i = 0; i < n - 1; i++) {
    double a = x[i + 1] - x[i] * x[i];
    double b = 1.0 - x[i];
    f = f + (100.0 * (a * a) + b * b);
  }
  return f;
}

/* The constraint of the "ball" problem, sum(x^2) - 4 <= 0: x inside the
 * ball of radius 2, which (1, ..., 1) is outside of once n > 4. */
static inline double zpr_ball(const double *x, int n) {
  double s = 0.0;

  for (int i = 0; i < n; i++) {
    s = s + x[i] * x[i];
  }
  return s - 4.0;
}

static inline const char *zpr_solver_name(prima_algorithm_t algorithm) {
  switch (algorithm) {
  case PRIMA_UOBYQA:
    return "uobyqa";
  case PRIMA_NEWUOA:
    return "newuoa";
  case PRIMA_BOBYQA:
    return "bobyqa";
  case PRIMA_LINCOA:
    return "lincoa";
  case PRIMA_COBYLA:
    return "cobyla";
  }
  return "?";
}

#endif
