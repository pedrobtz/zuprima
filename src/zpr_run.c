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

  (void) n;
  (void) x;
  (void) f;
  (void) nf;
  (void) tr;
  (void) cstrv;
  (void) m_nlcon;
  (void) nlconstr;
  /* PRIMA reads terminate after every call, so it is always written. */
  *terminate = false;
  if (run == NULL) {
    return;
  }
  run->callbacks++;
  if (run->stop != NULL && run->stop(run->data)) {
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
