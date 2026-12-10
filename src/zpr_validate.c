/*
 * The second check of a run's arguments (design section 4). R/prima.R
 * validates everything first and raises zuprima_invalid_argument; this
 * repeats its checks on what reaches .Call, so that nothing PRIMA would
 * revise, refuse or warn about with a warning zuprima pre-empts reaches it
 * (design D16). A failure here means R let something through, and is
 * reported as zuprima_internal_error.
 *
 * The constants and expressions are PRIMA's own, in the same order of
 * operations (preproc.f90 and the solvers at the vendored commit), so that
 * the comparisons round as PRIMA's do.
 */
#include <math.h>

#include "zpr_eval.h"

static int zpr_is_scalar(SEXP x, int type) {
  return TYPEOF(x) == type && XLENGTH(x) == 1;
}

/* Linear constraints A x <= b or A x = b as R passes them: both NULL, or
 * b m >= 1 finite doubles and A, by rows, m * n finite doubles with no row
 * whose squares are all 0 and none whose squares sum past the largest
 * double. lincoa.f90 computes a row's norm as SQRT(SUM(A**2)): it ignores
 * a row whose norm is 0, every square underflowing, with a warning; and
 * divides a row whose norm is Inf, with its b, by it, losing the
 * constraint with no warning (#43). */
static const char *zpr_validate_linear(SEXP a, SEXP b, int n) {
  const double *av, *bv;
  R_xlen_t m;

  if (Rf_isNull(a) && Rf_isNull(b)) {
    return NULL;
  }
  if (TYPEOF(a) != REALSXP || TYPEOF(b) != REALSXP) {
    return "a linear constraint is not two double vectors";
  }
  m = XLENGTH(b);
  if (m < 1 || m > INT_MAX || XLENGTH(a) != m * (R_xlen_t) n) {
    return "a linear constraint's A is not m by n for its m values of b";
  }
  av = REAL(a);
  bv = REAL(b);
  for (R_xlen_t i = 0; i < m; i++) {
    double squares = 0;

    if (!isfinite(bv[i])) {
      return "a linear constraint's b is not finite";
    }
    for (int j = 0; j < n; j++) {
      double aij = av[i * n + j];

      if (!isfinite(aij)) {
        return "a linear constraint's A is not finite";
      }
      squares += aij * aij;
    }
    if (!isfinite(squares)) {
      return "a linear constraint's squares sum past the largest double";
    }
    if (squares == 0) {
      return "a linear constraint has a zero gradient";
    }
  }
  return NULL;
}

/* The least MAXFUN preproc.f90 keeps for the solver. */
static double zpr_min_maxfun(int algorithm, int n) {
  switch (algorithm) {
  case PRIMA_UOBYQA:
    return ((double) n + 1) * ((double) n + 2) / 2 + 1;
  case PRIMA_COBYLA:
    return (double) n + 2;
  default:
    return (double) n + 3;
  }
}

const char *zpr_validate(const zpr_args *a) {
  const double *x, *lo = NULL, *up = NULL;
  double minwidth = INFINITY, rb, re, pairs, ct;
  int n, alg, mf, np, bounded, linear, takes_npt;
  const char *why;

  if (!Rf_isFunction(a->fn)) {
    return "fn is not a function";
  }
  if (!Rf_isNull(a->callback) && !Rf_isFunction(a->callback)) {
    return "callback is neither NULL nor a function";
  }
  if (!zpr_is_scalar(a->history, LGLSXP) ||
      LOGICAL(a->history)[0] == NA_LOGICAL) {
    return "history is not TRUE or FALSE";
  }
  if (!zpr_is_scalar(a->algorithm, INTSXP)) {
    return "the algorithm is not one integer";
  }
  alg = INTEGER(a->algorithm)[0];
  if (alg != PRIMA_UOBYQA && alg != PRIMA_NEWUOA && alg != PRIMA_BOBYQA &&
      alg != PRIMA_LINCOA && alg != PRIMA_COBYLA) {
    return "the algorithm is not one of PRIMA's";
  }
  bounded = alg == PRIMA_BOBYQA || alg == PRIMA_LINCOA || alg == PRIMA_COBYLA;
  linear = alg == PRIMA_LINCOA || alg == PRIMA_COBYLA;
  takes_npt =
    alg == PRIMA_NEWUOA || alg == PRIMA_BOBYQA || alg == PRIMA_LINCOA;

  if (TYPEOF(a->x0) != REALSXP || XLENGTH(a->x0) < 1 ||
      XLENGTH(a->x0) > ZPR_MAX_N) {
    return "x0 is not a double vector of length 1 to 46339";
  }
  n = LENGTH(a->x0);
  x = REAL(a->x0);
  for (int i = 0; i < n; i++) {
    if (!isfinite(x[i])) {
      return "x0 is not finite";
    }
  }
  if (a->names != R_NilValue &&
      (TYPEOF(a->names) != STRSXP || XLENGTH(a->names) != n)) {
    return "names is neither NULL nor n strings";
  }

  /* Bounds: both n values each for BOBYQA, LINCOA and COBYLA (zpr_run.h),
   * none for NEWUOA and UOBYQA. */
  if (!bounded) {
    if (!Rf_isNull(a->lower) || !Rf_isNull(a->upper)) {
      return "bounds for a solver that takes none";
    }
  } else {
    if (TYPEOF(a->lower) != REALSXP || XLENGTH(a->lower) != n ||
        TYPEOF(a->upper) != REALSXP || XLENGTH(a->upper) != n) {
      return "the bounds are not two double vectors of length n";
    }
    lo = REAL(a->lower);
    up = REAL(a->upper);
    for (int i = 0; i < n; i++) {
      double xl, xu;

      if (isnan(lo[i]) || isnan(up[i]) || lo[i] == INFINITY ||
          up[i] == -INFINITY) {
        return "a bound is NaN, or infinite on the wrong side";
      }
      xl = zpr_bobyqa_lower(lo[i]);
      xu = zpr_bobyqa_upper(up[i]);
      /* bobyqa.f90 returns NO_SPACE_BETWEEN_BOUNDS, with a warning;
       * zuprima refuses such bounds for every solver (design section 9). */
      if (xu - xl < 2 * ZPR_EPS) {
        return "the bounds leave no space for a variable";
      }
      minwidth = fmin(minwidth, xu - xl);
    }
  }

  /* Linear constraints, LINCOA and COBYLA only. */
  if (!linear) {
    if (!Rf_isNull(a->a_ineq) || !Rf_isNull(a->b_ineq) ||
        !Rf_isNull(a->a_eq) || !Rf_isNull(a->b_eq)) {
      return "linear constraints for a solver that takes none";
    }
  } else {
    why = zpr_validate_linear(a->a_ineq, a->b_ineq, n);
    if (why == NULL) {
      why = zpr_validate_linear(a->a_eq, a->b_eq, n);
    }
    if (why != NULL) {
      return why;
    }
  }

  /* Nonlinear constraints, COBYLA only; m_nonlinear only with them. */
  if (!Rf_isNull(a->nonlinear) &&
      (alg != PRIMA_COBYLA || !Rf_isFunction(a->nonlinear))) {
    return "nonlinear is not a function, or not for COBYLA";
  }
  if (!Rf_isNull(a->m_nonlinear) &&
      (Rf_isNull(a->nonlinear) || !zpr_is_scalar(a->m_nonlinear, INTSXP) ||
       INTEGER(a->m_nonlinear)[0] == NA_INTEGER ||
       INTEGER(a->m_nonlinear)[0] < 0)) {
    return "m_nonlinear is not a count, or comes without nonlinear";
  }

  /* preproc.f90 revises RHOBEG, with a warning, if it is not finite and
   * positive or, for BOBYQA, exceeds MINVAL(XU - XL) / 2; RHOEND if it is
   * not finite or not in [0, RHOBEG]. */
  if (!zpr_is_scalar(a->rhobeg, REALSXP) ||
      !zpr_is_scalar(a->rhoend, REALSXP)) {
    return "rhobeg or rhoend is not one double";
  }
  rb = REAL(a->rhobeg)[0];
  re = REAL(a->rhoend)[0];
  if (!(isfinite(rb) && rb > 0) ||
      (alg == PRIMA_BOBYQA && rb > minwidth / 2)) {
    return "rhobeg is not positive, or not at most min(upper - lower) / 2";
  }
  if (!(isfinite(re) && re >= 0 && re <= rb)) {
    return "rhoend is not in [0, rhobeg]";
  }

  /* preproc.f90 revises MAXFUN below the solver's least and NPT outside
   * [N + 2, MAXFUN) or above (N + 1)(N + 2) / 2, with warnings. UOBYQA and
   * COBYLA take no NPT, and R passes 0, PRIMA's "absent". */
  if (!zpr_is_scalar(a->maxfun, INTSXP) || !zpr_is_scalar(a->npt, INTSXP)) {
    return "maxfun or npt is not one integer";
  }
  mf = INTEGER(a->maxfun)[0];
  np = INTEGER(a->npt)[0];
  if (mf == NA_INTEGER || (double) mf < zpr_min_maxfun(alg, n)) {
    return "maxfun is less than the solver's least";
  }
  if (takes_npt) {
    pairs = ((double) n + 1) * ((double) n + 2);
    if (np == NA_INTEGER || (double) np < (double) n + 2 || np >= mf ||
        2 * (double) np > pairs) {
      return "npt is not in [n + 2, min(maxfun - 1, (n + 1)(n + 2) / 2)]";
    }
  } else if (np != 0) {
    return "npt is given to a solver that takes none";
  }

  if (!zpr_is_scalar(a->ftarget, REALSXP) || isnan(REAL(a->ftarget)[0])) {
    return "ftarget is not one number";
  }
  /* preproc.f90 replaces a CTOL that is NaN or negative, with a warning
   * for COBYLA. */
  if (!zpr_is_scalar(a->ctol, REALSXP)) {
    return "ctol is not one double";
  }
  ct = REAL(a->ctol)[0];
  if (!(ct >= 0)) {
    return "ctol is NaN or negative";
  }

  /* x0 inside the bounds: for BOBYQA, where PRIMA would leave it; for
   * LINCOA and COBYLA, outside by rounding error at most, PRIMA's measure
   * of a point on a bound (preproc.f90), as R/prima.R requires. */
  if (bounded) {
    for (int i = 0; i < n; i++) {
      if (alg == PRIMA_BOBYQA) {
        double xl = zpr_bobyqa_lower(lo[i]), xu = zpr_bobyqa_upper(up[i]);

        if (x[i] < xl || x[i] > xu) {
          return "x0 is outside the bounds";
        }
        if (zpr_bobyqa_start(x[i], xl, xu, rb) != x[i]) {
          return "x0 is not where BOBYQA would start";
        }
      } else if (x[i] < lo[i] - ZPR_EPS * fmax(1.0, fabs(lo[i])) ||
                 x[i] > up[i] + ZPR_EPS * fmax(1.0, fabs(up[i]))) {
        return "x0 is outside the bounds by more than rounding error";
      }
    }
  }
  return NULL;
}
