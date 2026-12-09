/*
 * The second check of a run's arguments (design section 4). R/prima.R
 * validates everything first and raises zuprima_invalid_argument; this
 * repeats its checks on what reaches .Call, so that nothing PRIMA would
 * revise, refuse or warn about with a warning zuprima pre-empts reaches it
 * (design D16). A failure here means R let something through, and is
 * reported as zuprima_internal_error.
 *
 * The constants and expressions are PRIMA's own, in the same order of
 * operations (bobyqa.f90 and preproc.f90 at the vendored commit), so that
 * the comparisons round as PRIMA's do.
 */
#include <math.h>

#include "zpr_eval.h"

static int zpr_is_scalar(SEXP x, int type) {
  return TYPEOF(x) == type && XLENGTH(x) == 1;
}

const char *zpr_validate(SEXP fn, SEXP algorithm, SEXP x0, SEXP names,
                         SEXP lower, SEXP upper, SEXP rhobeg, SEXP rhoend,
                         SEXP maxfun, SEXP npt, SEXP ftarget) {
  const double *x, *lo, *up;
  double minwidth = INFINITY, rb, re, pairs;
  int n, mf, np;

  if (!Rf_isFunction(fn)) {
    return "fn is not a function";
  }
  if (!zpr_is_scalar(algorithm, INTSXP) ||
      INTEGER(algorithm)[0] != PRIMA_BOBYQA) {
    return "the algorithm is not BOBYQA";
  }

  if (TYPEOF(x0) != REALSXP || XLENGTH(x0) < 1 ||
      XLENGTH(x0) > ZPR_MAX_N) {
    return "x0 is not a double vector of length 1 to 46339";
  }
  n = LENGTH(x0);
  x = REAL(x0);
  for (int i = 0; i < n; i++) {
    if (!isfinite(x[i])) {
      return "x0 is not finite";
    }
  }
  if (names != R_NilValue &&
      (TYPEOF(names) != STRSXP || XLENGTH(names) != n)) {
    return "names is neither NULL nor n strings";
  }

  /* BOBYQA: both bounds, n values each (zpr_run.h). */
  if (TYPEOF(lower) != REALSXP || XLENGTH(lower) != n ||
      TYPEOF(upper) != REALSXP || XLENGTH(upper) != n) {
    return "the bounds are not two double vectors of length n";
  }
  lo = REAL(lower);
  up = REAL(upper);
  for (int i = 0; i < n; i++) {
    double xl, xu;

    if (isnan(lo[i]) || isnan(up[i]) || lo[i] == INFINITY ||
        up[i] == -INFINITY) {
      return "a bound is NaN, or infinite on the wrong side";
    }
    xl = zpr_bobyqa_lower(lo[i]);
    xu = zpr_bobyqa_upper(up[i]);
    /* bobyqa.f90 returns NO_SPACE_BETWEEN_BOUNDS, with a warning. */
    if (xu - xl < 2 * ZPR_EPS) {
      return "the bounds leave no space for a variable";
    }
    minwidth = fmin(minwidth, xu - xl);
  }

  /* preproc.f90 revises RHOBEG, with a warning, if it is not finite and
   * positive or exceeds MINVAL(XU - XL) / 2; RHOEND if it is not finite or
   * not in [0, RHOBEG]. */
  if (!zpr_is_scalar(rhobeg, REALSXP) || !zpr_is_scalar(rhoend, REALSXP)) {
    return "rhobeg or rhoend is not one double";
  }
  rb = REAL(rhobeg)[0];
  re = REAL(rhoend)[0];
  if (!(isfinite(rb) && rb > 0) || rb > minwidth / 2) {
    return "rhobeg is not in (0, min(upper - lower) / 2]";
  }
  if (!(isfinite(re) && re >= 0 && re <= rb)) {
    return "rhoend is not in [0, rhobeg]";
  }

  /* preproc.f90 revises MAXFUN below N + 3 and NPT outside
   * [N + 2, MAXFUN) or above (N + 1)(N + 2) / 2, with warnings. */
  if (!zpr_is_scalar(maxfun, INTSXP) || !zpr_is_scalar(npt, INTSXP)) {
    return "maxfun or npt is not one integer";
  }
  mf = INTEGER(maxfun)[0];
  np = INTEGER(npt)[0];
  if (mf == NA_INTEGER || (double) mf < (double) n + 3) {
    return "maxfun is less than n + 3";
  }
  pairs = ((double) n + 1) * ((double) n + 2);
  if (np == NA_INTEGER || (double) np < (double) n + 2 || np >= mf ||
      2 * (double) np > pairs) {
    return "npt is not in [n + 2, min(maxfun - 1, (n + 1)(n + 2) / 2)]";
  }

  if (!zpr_is_scalar(ftarget, REALSXP) || isnan(REAL(ftarget)[0])) {
    return "ftarget is not one number";
  }

  /* x0 must be inside the bounds and where PRIMA would leave it. */
  for (int i = 0; i < n; i++) {
    double xl = zpr_bobyqa_lower(lo[i]), xu = zpr_bobyqa_upper(up[i]);

    if (x[i] < xl || x[i] > xu) {
      return "x0 is outside the bounds";
    }
    if (zpr_bobyqa_start(x[i], xl, xu, rb) != x[i]) {
      return "x0 is not where BOBYQA would start";
    }
  }
  return NULL;
}
