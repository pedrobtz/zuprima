/*
 * The evaluation trampoline (design section 4, D2, D17): PRIMA's Fortran
 * calls zpr_eval_objective() for every evaluation, and it calls the R
 * objective. Nothing R does there may unwind through the Fortran frames
 * below it: gfortran's allocatables would leak and PRIMA's state would be
 * left half-updated. So each evaluation runs inside two guards:
 *
 *  - R_tryCatch() for conditions of class "error" and "interrupt": fn
 *    signalling either, or an interrupt pending since the last evaluation
 *    (R_CheckUserInterrupt() at the start of each one), ends there, and the
 *    condition is kept;
 *  - R_UnwindProtect() for any other non-local exit: a restart, or an
 *    exiting handler established outside prima_minimize() for a warning
 *    or message fn signals. Its clean-up function jumps back here with
 *    longjmp(), past nothing but R_UnwindProtect()'s own frame, and the
 *    exit is continued with R_ContinueUnwind() once PRIMA has returned.
 *
 * Either way the evaluation returns NaN, which PRIMA moderates; later
 * evaluations return NaN without calling R; and zuprima's callback ends the
 * run at PRIMA's next callback (zpr_run.c). R/prima.R then raises the kept
 * condition again, with the result attached.
 */
#include <math.h>
#include <string.h>

#include "zpr_eval.h"

/* What fn returned, as PRIMA's f: one double, integer or logical NA. */
static void zpr_eval_take(zpr_eval *ev, SEXP value) {
  if (Rf_xlength(value) == 1) {
    switch (TYPEOF(value)) {
    case REALSXP:
      ev->f = REAL_ELT(value, 0);
      return;
    case INTSXP: {
      int v = INTEGER_ELT(value, 0);
      ev->f = v == NA_INTEGER ? NAN : (double) v;
      return;
    }
    case LGLSXP:
      if (LOGICAL_ELT(value, 0) == NA_LOGICAL) {
        ev->f = NAN;
        return;
      }
      break;
    default:
      break;
    }
  }
  ev->state = ZPR_EVAL_INVALID;
  ev->invalid_type = Rf_type2char(TYPEOF(value));
  ev->invalid_length = (double) Rf_xlength(value);
}

/* Under R_tryCatch(): poll for an interrupt, then call fn at ev->x. */
static SEXP zpr_eval_body(void *data) {
  zpr_eval *ev = data;
  SEXP x, call, value;

  /* PRIMA's Fortran never polls, so an interrupt that arrived while it
   * computed is raised here, where the handler below catches it. */
  R_CheckUserInterrupt();
  x = PROTECT(Rf_allocVector(REALSXP, ev->n));
  memcpy(REAL(x), ev->x, (size_t) ev->n * sizeof(double));
  if (ev->names != R_NilValue) {
    Rf_setAttrib(x, R_NamesSymbol, ev->names);
  }
  call = PROTECT(Rf_lang2(ev->fn, x));
  ev->calls++;
  value = PROTECT(Rf_eval(call, R_GlobalEnv));
  ev->completed++;
  zpr_eval_take(ev, value);
  UNPROTECT(3);
  return R_NilValue;
}

/* R_tryCatch()'s handler, after the unwinding to it. */
static SEXP zpr_eval_caught(SEXP cond, void *data) {
  zpr_eval *ev = data;

  SET_VECTOR_ELT(ev->keep, ZPR_KEEP_CONDITION, cond);
  ev->state = Rf_inherits(cond, "interrupt") ? ZPR_EVAL_INTERRUPT
                                             : ZPR_EVAL_ERROR;
  return R_NilValue;
}

static SEXP zpr_eval_guarded(void *data) {
  zpr_eval *ev = data;

  return R_tryCatch(zpr_eval_body, ev,
                    VECTOR_ELT(ev->keep, ZPR_KEEP_CLASSES), zpr_eval_caught,
                    ev, NULL, NULL);
}

/* R_UnwindProtect()'s clean-up. On a non-local exit, R has unwound to
 * R_UnwindProtect()'s context and would continue the exit from there,
 * through PRIMA's frames; this jumps back to zpr_eval_objective() instead,
 * and the token keeps the exit for R_ContinueUnwind(). */
static void zpr_eval_unwound(void *data, Rboolean jump) {
  zpr_eval *ev = data;

  if (jump) {
    longjmp(ev->unwound, 1);
  }
}

void zpr_eval_objective(const double x[], double *const f,
                        const void *data) {
  /* PRIMA passes the data as const; the state is the trampoline's own. */
  zpr_eval *ev = (zpr_eval *) data;

  if (ev->state != ZPR_EVAL_OK) {
    *f = NAN;
    return;
  }
  ev->x = x;
  ev->f = NAN;
  if (setjmp(ev->unwound) == 0) {
    R_UnwindProtect(zpr_eval_guarded, ev, zpr_eval_unwound, ev,
                    VECTOR_ELT(ev->keep, ZPR_KEEP_TOKEN));
  } else {
    ev->state = ZPR_EVAL_JUMP;
  }
  *f = ev->state == ZPR_EVAL_OK ? ev->f : NAN;
}

int zpr_eval_stop(void *data) {
  const zpr_eval *ev = data;

  return ev->state != ZPR_EVAL_OK;
}

SEXP zpr_minimize(SEXP fn, SEXP algorithm, SEXP x0, SEXP names, SEXP lower,
                  SEXP upper, SEXP rhobeg, SEXP rhoend, SEXP maxfun, SEXP npt,
                  SEXP ftarget) {
  const char *why;
  zpr_eval ev;
  zpr_run run;
  prima_rc_t rc;
  SEXP keep, classes, result;
  int n;

  why = zpr_validate(fn, algorithm, x0, names, lower, upper, rhobeg, rhoend,
                     maxfun, npt, ftarget);
  if (why != NULL) {
    return zpr_result_invalid(why);
  }
  n = LENGTH(x0);

  /* Everything an evaluation needs from R is made now: inside one, an
   * allocation that failed outside the guards would unwind through PRIMA. */
  keep = PROTECT(Rf_allocVector(VECSXP, ZPR_KEEP_N));
  SET_VECTOR_ELT(keep, ZPR_KEEP_TOKEN, R_MakeUnwindCont());
  classes = Rf_allocVector(STRSXP, 2);
  SET_VECTOR_ELT(keep, ZPR_KEEP_CLASSES, classes);
  SET_STRING_ELT(classes, 0, Rf_mkChar("error"));
  SET_STRING_ELT(classes, 1, Rf_mkChar("interrupt"));

  memset(&ev, 0, sizeof ev);
  ev.fn = fn;
  ev.names = names;
  ev.keep = keep;
  ev.n = n;
  ev.state = ZPR_EVAL_OK;
  ev.invalid_type = "";

  memset(&run, 0, sizeof run);
  run.algorithm = (prima_algorithm_t) INTEGER(algorithm)[0];
  run.n = n;
  run.x0 = REAL(x0);
  run.xl = Rf_isNull(lower) ? NULL : REAL(lower);
  run.xu = Rf_isNull(upper) ? NULL : REAL(upper);
  run.calfun = zpr_eval_objective;
  run.data = &ev;
  run.stop = zpr_eval_stop;
  run.rhobeg = REAL(rhobeg)[0];
  run.rhoend = REAL(rhoend)[0];
  run.ftarget = REAL(ftarget)[0];
  run.maxfun = INTEGER(maxfun)[0];
  run.npt = INTEGER(npt)[0];
  run.x = (double *) R_alloc((size_t) n, sizeof(double));

  rc = zpr_run_minimize(&run);

  /* PRIMA has returned and freed its result; the run's context and record
   * are restored. A non-local exit from fn can now go where it was going. */
  if (ev.state == ZPR_EVAL_JUMP) {
    R_ContinueUnwind(VECTOR_ELT(keep, ZPR_KEEP_TOKEN));
  }
  result = zpr_result(&run, rc, &ev);
  UNPROTECT(1);
  return result;
}

/* For tests: is a run's context or record still current? Both must be
 * FALSE whenever no run is in progress, however the last one ended. */
SEXP zpr_run_state(void) {
  SEXP out = PROTECT(Rf_allocVector(LGLSXP, 2));

  LOGICAL(out)[0] = zpr_run_current() != NULL;
  LOGICAL(out)[1] = zpr_prima_hooks_pushed();
  UNPROTECT(1);
  return out;
}

SEXP zpr_build_info(SEXP a, SEXP b, SEXP c) {
  char version[256];
  int nchar = 0;
  double r = 0;
  double av = Rf_asReal(a), bv = Rf_asReal(b), cv = Rf_asReal(c);
  SEXP out, nms;

  zpr_probe_fma(&av, &bv, &cv, &r);
  zpr_probe_compiler(version, (int) sizeof version - 1, &nchar);
  version[nchar] = '\0';
  out = PROTECT(Rf_allocVector(VECSXP, 2));
  SET_VECTOR_ELT(out, 0, Rf_mkString(version));
  SET_VECTOR_ELT(out, 1, Rf_ScalarReal(r));
  nms = PROTECT(Rf_allocVector(STRSXP, 2));
  SET_STRING_ELT(nms, 0, Rf_mkChar("fortran"));
  SET_STRING_ELT(nms, 1, Rf_mkChar("fma_probe"));
  Rf_setAttrib(out, R_NamesSymbol, nms);
  UNPROTECT(2);
  return out;
}
