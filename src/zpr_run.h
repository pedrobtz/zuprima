/*
 * One run of a PRIMA solver, as zuprima makes it: the part of the
 * trampoline that needs no R (design section 4), so ctest/ can drive it.
 * src/zpr_eval.c fills a zpr_run from R's arguments, with an objective that
 * calls R; ctest/ fills one with C objectives.
 *
 * zpr_run_minimize() calls prima_minimize() with PRIMA's own callback set
 * to zuprima's, which asks the run's stop function whether to end the run.
 * prima_callback_t has no user-data argument, so the callback finds its
 * run through one static pointer, which zpr_run_minimize() saves before
 * the run and restores after it (design D3). It does the same with the
 * record of PRIMA's warnings and errstops (zpr_prima_hooks.h), so a run
 * started inside another's objective leaves the outer run's context and
 * warnings as they were.
 *
 * No R headers.
 */
#ifndef ZPR_RUN_H
#define ZPR_RUN_H

#include <float.h>

#include "prima/prima.h"
#include "zpr_prima_hooks.h"

/* What PRIMA's callback reports (prima.h): the best point so far, x, n
 * values, with its value f, its constraint violation cstrv (0 for the
 * solvers without constraints) and, for COBYLA, its m_nlcon nonlinear
 * constraint values; the evaluations so far, nf; and the trust-region
 * iterations, tr, 0 at the callback after the initial evaluations. The
 * arrays are PRIMA's, valid during the call only. */
typedef struct zpr_progress {
  int n;
  const double *x;
  double f;
  int nf;
  int tr;
  double cstrv;
  int m_nlcon;
  const double *nlconstr;
} zpr_progress;

/* Asked at each of PRIMA's callbacks, with what it reports; nonzero ends
 * the run there. */
typedef int (*zpr_stop_t)(void *data, const zpr_progress *progress);

typedef struct zpr_run {
  /* The problem. xl and xu are both NULL or both n values: PRIMA's
   * <solver>_c deallocates XL when XU is allocated, so one without the
   * other would be wrong (CLAUDE.md, "Vendored native code"). */
  prima_algorithm_t algorithm;
  int n;
  const double *x0;
  const double *xl;
  const double *xu;
  prima_obj_t calfun;   /* every solver but COBYLA */
  prima_objcon_t calcfc; /* COBYLA */
  void *data;     /* to calfun, calcfc and stop */
  zpr_stop_t stop; /* NULL: never stop early */

  /* Linear constraints, LINCOA and COBYLA: A_ineq x <= b_ineq and
   * A_eq x = b_eq, each A m by n in row-major order (prima.h), or 0 and
   * NULL. */
  int m_ineq;
  const double *a_ineq;
  const double *b_ineq;
  int m_eq;
  const double *a_eq;
  const double *b_eq;
  /* COBYLA's nonlinear constraints: how many calcfc returns, and, if
   * nlconstr0 is not NULL, calcfc's values at x0, f0 and nlconstr0, which
   * COBYLA then uses as its first evaluation instead of calling calcfc
   * (prima.h). */
  int m_nlcon;
  double f0;
  const double *nlconstr0;

  /* Options, passed as given; NaN or 0 is PRIMA's "absent", except for
   * ctol, which PRIMA's C interface always passes on (prima_init_options()
   * sets sqrt(DBL_EPSILON)). */
  double rhobeg;
  double rhoend;
  double ftarget;
  double ctol;
  int maxfun;
  int npt;

  /* Results. x is the caller's, n values, and nlconstr the caller's,
   * m_nlcon values, or NULL; the rest are written. */
  double *x;
  double *nlconstr;
  double f;
  double cstrv;    /* 0 for the solvers without constraints */
  int nf;
  int status;      /* the solver's prima_rc_t; see zpr_run_minimize() */
  int success;
  const char *message;
  int callbacks;   /* calls of zuprima's callback */
  int stopped;     /* stop() ended the run */
  zpr_prima_record record; /* PRIMA's warnings and errstops in this run */
} zpr_run;

/*
 * Runs PRIMA on run. Returns prima_minimize()'s value: PRIMA_RC_DFT when
 * the solver ran, and then run->status is the solver's code; otherwise the
 * code of what prima_minimize() refused or failed to allocate, and
 * run->status is the same, run->x and run->nlconstr unchanged and run->nf
 * 0.
 */
prima_rc_t zpr_run_minimize(zpr_run *run);

/* The run whose callback PRIMA would call now, or NULL: for tests. */
const zpr_run *zpr_run_current(void);

/*
 * At least the bytes PRIMA holds on the heap at once while it runs run:
 * the solver's work arrays, the copies its drivers and C interface make,
 * and the temporaries the Fortran compiler makes for array expressions
 * (design section 11, D20), from the problem's sizes alone: algorithm, n,
 * npt, the linear constraints, m_nlcon, the bounds given and maxfun. Every
 * term is an array PRIMA declares, at the vendored commit; zpr_run.c says
 * which. ctest/heap-test.c checks it against the peak a malloc interposer
 * measures. A double, as it can exceed SIZE_MAX.
 */
double zpr_run_memory(const zpr_run *run);

/* PRIMA's constants (consts.f90, double precision): a bound at least
 * ZPR_BOUNDMAX in magnitude is no bound; ZPR_EPS is its EPS. */
#define ZPR_BOUNDMAX (0.25 * DBL_MAX)
#define ZPR_EPS DBL_EPSILON
/* The largest n for which (n + 1)(n + 2), which preproc.f90 computes in
 * default (32-bit) integers, does not overflow. */
#define ZPR_MAX_N 46339

/* BOBYQA's bounds as bobyqa.f90 reads them: NaN, and anything beyond
 * ZPR_BOUNDMAX, become -ZPR_BOUNDMAX or ZPR_BOUNDMAX. */
double zpr_bobyqa_lower(double xl);
double zpr_bobyqa_upper(double xu);

/*
 * Where BOBYQA starts coordinate x, between bounds xl < xu as
 * zpr_bobyqa_lower() and zpr_bobyqa_upper() give them, when RHOBEG is
 * given (honour_x0 is then false): the projection onto the bounds
 * (bobyqa.f90); the move onto a bound closer than RHOBEG / 2, or to RHOBEG
 * away from one closer than RHOBEG (preproc.f90, which warns "X0 is
 * revised"); then, silently, onto a bound it "essentially equals"
 * (preproc.f90). R/prima.R moves x0 the same way, and src/zpr_validate.c
 * requires x0 to be a fixed point, so PRIMA never moves it.
 */
double zpr_bobyqa_start(double x, double xl, double xu, double rhobeg);

/* src/zpr/zpr_probe.f90, compiled with PRIMA's flags: *r = *a * *b + *c
 * as they compile it, and their compiler's COMPILER_VERSION(), at most
 * buflen characters, unterminated, their number in *nchar. */
void zpr_probe_fma(const double *a, const double *b, const double *c,
                   double *r);
void zpr_probe_compiler(char *buf, int buflen, int *nchar);

#endif
