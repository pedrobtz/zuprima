/*
 * One run of a PRIMA solver; see zpr_run.h.
 */
#include <math.h>
#include <stdbool.h>
#include <stddef.h>

#include "zpr_run.h"

/* The run in progress, for zpr_callback(), which PRIMA calls with no user
 * data (design D3). Saved and restored around every run. Not thread-safe,
 * like PRIMA's C interface; R calls the solvers from one thread. */
static zpr_run *zpr_current_run = NULL;

const zpr_run *zpr_run_current(void) {
  return zpr_current_run;
}

static void zpr_callback(const int n, const double x[], const double f,
                         const int nf, const int tr, const double cstrv,
                         const int m_nlcon, const double nlconstr[],
                         bool *const terminate) {
  zpr_run *run = zpr_current_run;
  zpr_progress progress;

  /* PRIMA reads terminate after every call, so it is always written. */
  *terminate = false;
  if (run == NULL) {
    return;
  }
  run->callbacks++;
  progress.n = n;
  progress.x = x;
  progress.f = f;
  progress.nf = nf;
  progress.tr = tr;
  progress.cstrv = cstrv;
  progress.m_nlcon = m_nlcon;
  progress.nlconstr = nlconstr;
  /* The stop function may start a run of its own (an R callback that calls
   * prima_minimize()): that run restores zpr_current_run before it
   * returns, and run is this one's either way. */
  if (run->stop != NULL && run->stop(run->data, &progress)) {
    run->stopped = 1;
    *terminate = true;
  }
}

prima_rc_t zpr_run_minimize(zpr_run *run) {
  zpr_run *outer_run = zpr_current_run;
  zpr_prima_record *outer_record;
  prima_problem_t problem;
  prima_options_t options;
  prima_result_t result;
  prima_rc_t rc;

  run->f = 0;
  run->cstrv = 0;
  run->nf = 0;
  run->status = PRIMA_RESULT_INITIALIZED;
  run->success = 0;
  run->message = "";
  run->callbacks = 0;
  run->stopped = 0;

  prima_init_problem(&problem, run->n);
  problem.x0 = (double *) run->x0;
  problem.xl = (double *) run->xl;
  problem.xu = (double *) run->xu;
  problem.calfun = run->calfun;
  problem.calcfc = run->calcfc;
  problem.m_ineq = run->m_ineq;
  problem.Aineq = (double *) run->a_ineq;
  problem.bineq = (double *) run->b_ineq;
  problem.m_eq = run->m_eq;
  problem.Aeq = (double *) run->a_eq;
  problem.beq = (double *) run->b_eq;
  problem.m_nlcon = run->m_nlcon;
  if (run->nlconstr0 != NULL) {
    problem.f0 = run->f0;
    problem.nlconstr0 = (double *) run->nlconstr0;
  }

  prima_init_options(&options);
  options.rhobeg = run->rhobeg;
  options.rhoend = run->rhoend;
  options.ftarget = run->ftarget;
  options.ctol = run->ctol;
  options.maxfun = run->maxfun;
  options.npt = run->npt;
  options.iprint = PRIMA_MSG_NONE;
  options.data = run->data;
  options.callback = zpr_callback;

  /* This run's context and record, until PRIMA returns. */
  outer_record = zpr_prima_hooks_push(&run->record);
  zpr_current_run = run;
  rc = prima_minimize(run->algorithm, problem, options, &result);
  zpr_current_run = outer_run;
  zpr_prima_hooks_pop(outer_record);

  if (rc == PRIMA_RC_DFT) {
    for (int i = 0; i < run->n; i++) {
      run->x[i] = result.x[i];
    }
    run->f = result.f;
    run->cstrv = result.cstrv;
    if (run->nlconstr != NULL) {
      for (int i = 0; i < run->m_nlcon; i++) {
        run->nlconstr[i] = result.nlconstr[i];
      }
    }
    run->nf = result.nf;
    run->status = result.status;
    run->success = result.success;
    run->message = result.message != NULL ? result.message : "";
  } else {
    run->status = rc;
  }
  /* Whatever prima_minimize() returned (prima.h), except when it could not
   * allocate the result: prima_init_result() then frees result.x without
   * setting it to NULL when the second malloc() fails, and freeing it
   * again would be a double free (an upstream bug, prima.c). */
  if (rc != PRIMA_MEMORY_ALLOCATION_FAILS) {
    prima_free_result(&result);
  }
  return rc;
}

/* --- The memory a run needs (design section 11, D20) ---------------------
 *
 * Counted in doubles, integers as doubles too, then times 8. Each term
 * names the arrays it stands for: automatic arrays and ALLOCATE statements
 * of the vendored solver (<solver>b.f90 holds the main loop's arrays, the
 * driver <solver>.f90 and c/<solver>_c.f90 their copies), and the array
 * temporaries the compiler makes for an expression involving the large ones
 * (gfortran's -Warray-temporaries names each site). Terms that exist at
 * different times are added anyway, except where a solver's setup and its
 * main loop are said to be the larger of the two, so the sum is an upper
 * bound and not an exact count. */

/* PRIMA's MAXHISTMEM (consts.f90): the bytes its filters may take. */
#define ZPR_MAXHISTMEM 3e8

/* preproc.f90's MAXFILT, from MAXFILT_DFT = 2000, for a filter that keeps
 * unit doubles per entry, then cobylb.f90's MIN(MAX(MAXFILT, 1), MAXFUN).
 * preproc.f90 computes unit * 8 in default integers: past INT_MAX it
 * overflows, and MAXFILT can then be anything up to 2000. */
static double zpr_maxfilt(double unit, double maxfun) {
  double f = 2000;

  if (unit * 8 > 2147483647.0) {
    return fmin(maxfun, f);
  }
  if (f > floor(ZPR_MAXHISTMEM / (unit * 8))) {
    f = floor(ZPR_MAXHISTMEM / (unit * 8));
  }
  return fmax(1, fmin(maxfun, fmax(200, f)));
}

/* NEWUOA, BOBYQA and LINCOA keep a quadratic model through npt = q points:
 * newuob.f90, bobyqb.f90 and lincob.f90 declare ZMAT(q, q - n - 1),
 * BMAT(n, q + n), XPT(n, q), HQ(n, n) and vectors of q and of n. */
static double zpr_memory_qmodel(double n, double q) {
  double k = q - n - 1;

  return 2 * q * k            /* ZMAT, and one temporary of its size:
                                 shiftbase.f90's TRANSPOSE(ZMAT), BOBYQA's
                                 rescue.f90:397 ZMAT(TRUELOC(...), :), the
                                 initialisation's EYE(q - n - 1) */
         + 3 * n * (q + n)    /* BMAT, and the two OUTPROD results of
                                 BMAT + OUTPROD(...) + OUTPROD(...)
                                 (powalg.f90 updateh, bobyqa/update.f90) */
         + 5 * n * q          /* XPT, and shiftbase.f90's XPTXAV, YMAT and
                                 two temporaries of matrix products */
         + 2 * n * k          /* shiftbase.f90's YZMAT and YZMAT_C */
         + 5 * n * n          /* HQ, shiftbase.f90's BYMAT and VXOPT, the
                                 trust-region step's copy of HQ, and one
                                 temporary */
         + 60 * (q + n);      /* vectors: the loop's and those of the
                                 geometry step (BOBYQA's are 3 by q), the
                                 rescue, the trust-region step and the
                                 interpolation-set index IJ */
}

double zpr_run_memory(const zpr_run *run) {
  double n = run->n, words = 0;
  double maxfun = run->maxfun > 0 ? run->maxfun : 500 * n;
  double q = run->npt > 0 ? run->npt : fmin(maxfun - 1, 2 * n + 1);
  double mineq = run->m_ineq, meq = run->m_eq, mnl = run->m_nlcon;
  double mbounds = 0, mlin, m, filt, setup, loop;

  /* A bound beyond BOUNDMAX in magnitude, or NaN, is none (preproc.f90). */
  for (int i = 0; i < run->n; i++) {
    if (run->xl != NULL && run->xl[i] > -ZPR_BOUNDMAX) {
      mbounds++;
    }
    if (run->xu != NULL && run->xu[i] < ZPR_BOUNDMAX) {
      mbounds++;
    }
  }
  /* The linear constraints LINCOA and COBYLA keep: one per bound, two per
   * equality, one per inequality (lincoa.f90 and cobyla.f90, get_lincon). */
  mlin = mbounds + 2 * meq + mineq;

  switch (run->algorithm) {
  case PRIMA_NEWUOA:
    words = zpr_memory_qmodel(n, q);
    break;
  case PRIMA_BOBYQA:
    words = zpr_memory_qmodel(n, q) + 30 * (q + n);
    break;
  case PRIMA_UOBYQA:
    /* uobyqb.f90: PL(q - 1, q) for q = (n + 1)(n + 2) / 2, XPT(n, q), H(n,
     * n) and vectors of q. */
    q = (n + 1) * (n + 2) / 2;
    words = 2 * q * (q - 1)   /* PL, and update.f90's PL - OUTPROD(...) */
            + 2 * n * q       /* XPT, and shiftbase.f90's SPREAD(XOPT) */
            + 4 * n * n       /* H, and the copies of geometry.f90's geostep
                                 and trustregion.f90's trstep */
            + 30 * (q + n);   /* vectors */
    break;
  case PRIMA_LINCOA:
    /* lincob.f90: the model; the filter XFILT(n, MAXFILT), with n + 2
     * doubles an entry (preproc.f90); AMAT(n, m), allocated by lincoa.f90
     * with the copies of Aineq and Aeq that it and lincoa_c.f90 make;
     * QFAC(n, n) and RFAC(n, n). */
    filt = zpr_maxfilt(n + 2, maxfun);
    /* Setup, get_lincon: IDMAT(n, n) and the RESHAPE that builds AMAT from
     * sections of IDMAT, Aeq and Aineq and their transposes, at most four
     * temporaries of AMAT's size. The loop: a section AMAT(:, TRUELOC(...))
     * in geometry.f90 and trustregion.f90. */
    setup = 4 * n * mlin + n * n;
    loop = zpr_memory_qmodel(n, q) + 30 * (q + n)
           + 2 * n * filt     /* XFILT, and selectx.f90's XFILT(:, INDEX) */
           + 5 * filt         /* FFILT, CFILT, and savefilt's vectors */
           + n * mlin         /* the section of AMAT */
           + 3 * n * n        /* QFAC, RFAC, and getact.f90's EYE(n) */
           + 20 * mlin;       /* vectors of m */
    words = n * mlin                 /* AMAT */
            + 2 * n * (mineq + meq)  /* the copies of Aineq and Aeq */
            + fmax(setup, loop);
    break;
  case PRIMA_COBYLA:
    /* cobylb.f90: A(n, m), CONMAT(m, n + 1), SIM(n, n + 1), SIMI(n, n), the
     * filter CONFILT(m, MAXFILT) and XFILT(n, MAXFILT), with m + n + 2
     * doubles an entry (preproc.f90); cobyla.f90's AMAT(n, m - m_nlcon),
     * and the copies of Aineq and Aeq that cobyla_c.f90 makes. */
    m = mlin + mnl;
    filt = zpr_maxfilt(m + n + 2, maxfun);
    /* Setup, get_lincon: IDMAT(n, n) and the RESHAPE that builds AMAT, at
     * most four temporaries of its size. The loop: getcpen's copies of A,
     * CONMAT, SIM and SIMI; trustregion.f90's trstlp, A_AUG(n, m + 1), the
     * two temporaries of RESHAPE([A, G]) and two more of ABS(A(:, IACT));
     * or, before trstlp, the four temporaries cobylb.f90 makes computing
     * A's nonlinear columns; update.f90's copies of SIM and SIMI. */
    setup = 4 * n * mlin + n * n;
    loop = 2 * n * m                /* A, and getcpen's copy */
           + 5 * n * (m + 1)        /* trstlp, or the four temporaries */
           + 2 * m * filt           /* CONFILT, and selectx.f90's
                                       CONFILT(:, INDEX) */
           + 2 * n * filt           /* XFILT, and selectx.f90's */
           + 5 * filt               /* FFILT, CFILT, savefilt's vectors */
           + 2 * m * (n + 1)        /* CONMAT, and getcpen's copy */
           + 16 * (n + 1) * (n + 1) /* SIM, SIMI, getcpen's copies,
                                       trstlp's Z, update.f90's SIM_OLD,
                                       SIMI_OLD, SIMI_TEST and its matrix
                                       products */
           + 30 * (m + 1);          /* vectors of m */
    words = n * mlin + 2 * n * (mineq + meq) + 4 * mnl + fmax(setup, loop);
    break;
  }
  /* Vectors of n everywhere (copies of x in the C interface, the drivers'
   * XL and XU), and a margin for the C and Fortran runtimes' own. */
  words += 40 * n;
  return 8 * words + 65536;
}

double zpr_bobyqa_lower(double xl) {
  return (isnan(xl) || xl < -ZPR_BOUNDMAX) ? -ZPR_BOUNDMAX : xl;
}

double zpr_bobyqa_upper(double xu) {
  return (isnan(xu) || xu > ZPR_BOUNDMAX) ? ZPR_BOUNDMAX : xu;
}

/* preproc.f90's WHERE blocks, one coordinate at a time, in its order of
 * operations: HALF * RHOBEG is exact, so no compiler's contraction of
 * XL + HALF * RHOBEG changes it. */
double zpr_bobyqa_start(double x, double xl, double xu, double rhobeg) {
  int low, up;

  x = fmax(xl, fmin(xu, x));
  if (x <= xl + 0.5 * rhobeg) {
    x = xl;
  } else if (x < xl + rhobeg) {
    x = xl + rhobeg;
  }
  if (x >= xu - 0.5 * rhobeg) {
    x = xu;
  } else if (x > xu - rhobeg) {
    x = xu - rhobeg;
  }
  /* Both tests first, then both moves, the upper last, as preproc.f90
   * computes LBX and UBX before it assigns. */
  low = x - xl <= ZPR_EPS * fmax(1.0, fabs(xl));
  up = x - xu >= -ZPR_EPS * fmax(1.0, fabs(xu));
  if (low) {
    x = xl;
  }
  if (up) {
    x = xu;
  }
  return x;
}
