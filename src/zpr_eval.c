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
 *
 * For COBYLA with nonlinear constraints, an evaluation calls fn, then
 * nonlinear at the same point, inside the same two guards; its constraint
 * values are NaN when it fails. The first, at x0, runs before PRIMA does,
 * through the same guards, as PRIMA's other interfaces make it (prima.h on
 * f0 and nlconstr0).
 */
#include <limits.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "zpr_eval.h"

static void zpr_eval_invalid(zpr_eval *ev, SEXP value) {
  ev->state = ZPR_EVAL_INVALID;
  ev->invalid_type = Rf_type2char(TYPEOF(value));
  ev->invalid_length = (double) Rf_xlength(value);
}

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
  zpr_eval_invalid(ev, value);
}

/* Is value numbers, as nonlinear may return them: doubles, integers, or
 * logical NAs, any of them NA? */
static int zpr_eval_numbers(SEXP value) {
  switch (TYPEOF(value)) {
  case REALSXP:
  case INTSXP:
    return 1;
  case LGLSXP: {
    R_xlen_t len = XLENGTH(value);

    for (R_xlen_t i = 0; i < len; i++) {
      if (LOGICAL_ELT(value, i) != NA_LOGICAL) {
        return 0;
      }
    }
    return 1;
  }
  default:
    return 0;
  }
}

/* m numbers from value, which zpr_eval_numbers() accepted, as doubles. */
static void zpr_eval_copy(SEXP value, double *dst, int m) {
  for (int i = 0; i < m; i++) {
    switch (TYPEOF(value)) {
    case REALSXP:
      dst[i] = REAL_ELT(value, i);
      break;
    case INTSXP: {
      int v = INTEGER_ELT(value, i);
      dst[i] = v == NA_INTEGER ? NAN : (double) v;
      break;
    }
    default:
      dst[i] = NAN;
      break;
    }
  }
}

/* What nonlinear returned: m numbers, into ev->constr; or, at x0, where
 * ev->constr is NULL, kept for zpr_minimize(), which learns m from it if
 * it was not given. */
static void zpr_eval_take_constr(zpr_eval *ev, SEXP value) {
  R_xlen_t len = Rf_xlength(value);

  if (!zpr_eval_numbers(value) || (ev->m >= 0 && len != ev->m) ||
      (ev->m < 0 && len > INT_MAX)) {
    zpr_eval_invalid(ev, value);
    return;
  }
  if (ev->constr == NULL) {
    SET_VECTOR_ELT(ev->keep, ZPR_KEEP_NLCONSTR0, value);
    ev->m = (int) len;
    return;
  }
  zpr_eval_copy(value, ev->constr, ev->m);
}

/* x as fn and nonlinear see it: a new double vector, with x0's names. */
static SEXP zpr_eval_point(const zpr_eval *ev) {
  SEXP x = PROTECT(Rf_allocVector(REALSXP, ev->n));

  memcpy(REAL(x), ev->x, (size_t) ev->n * sizeof(double));
  if (ev->names != R_NilValue) {
    Rf_setAttrib(x, R_NamesSymbol, ev->names);
  }
  UNPROTECT(1);
  return x;
}

/* Under R_tryCatch(): poll for an interrupt, then call fn at ev->x, and
 * nonlinear if there is one and fn returned a number. */
static SEXP zpr_eval_body(void *data) {
  zpr_eval *ev = data;
  SEXP x, call, value;

  /* PRIMA's Fortran never polls, so an interrupt that arrived while it
   * computed is raised here, where the handler below catches it. */
  ev->fun = "fn";
  R_CheckUserInterrupt();
  x = PROTECT(zpr_eval_point(ev));
  call = PROTECT(Rf_lang2(ev->fn, x));
  ev->calls++;
  value = PROTECT(Rf_eval(call, R_GlobalEnv));
  zpr_eval_take(ev, value);
  UNPROTECT(3);
  if (ev->state == ZPR_EVAL_OK && ev->nonlinear != R_NilValue) {
    ev->fun = "nonlinear";
    x = PROTECT(zpr_eval_point(ev));
    call = PROTECT(Rf_lang2(ev->nonlinear, x));
    value = PROTECT(Rf_eval(call, R_GlobalEnv));
    zpr_eval_take_constr(ev, value);
    UNPROTECT(3);
  }
  ev->completed++;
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

/* One evaluation at x, inside both guards, unless an earlier one went
 * wrong. */
static void zpr_eval_at(zpr_eval *ev, const double x[]) {
  if (ev->state != ZPR_EVAL_OK) {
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
}

void zpr_eval_objective(const double x[], double *const f,
                        const void *data) {
  /* PRIMA passes the data as const; the state is the trampoline's own. */
  zpr_eval *ev = (zpr_eval *) data;

  zpr_eval_at(ev, x);
  *f = ev->state == ZPR_EVAL_OK ? ev->f : NAN;
}

void zpr_eval_objcon(const double x[], double *const f, double constr[],
                     const void *data) {
  zpr_eval *ev = (zpr_eval *) data;

  ev->constr = constr;
  zpr_eval_at(ev, x);
  ev->constr = NULL;
  *f = ev->state == ZPR_EVAL_OK ? ev->f : NAN;
  if (ev->state != ZPR_EVAL_OK) {
    for (int i = 0; i < ev->m; i++) {
      constr[i] = NAN;
    }
  }
}

int zpr_eval_stop(void *data, const zpr_progress *progress) {
  const zpr_eval *ev = data;

  (void) progress;
  return ev->state != ZPR_EVAL_OK;
}

/* The memory pre-check (design section 11, D20). Before PRIMA starts, the
 * bytes zpr_run_memory() estimates are allocated and freed at once, through
 * R's R_Calloc(), which raises an R error when calloc() fails: that error
 * is caught, and the run refused. Nothing runs inside PRIMA yet, so an R
 * error here unwinds through no Fortran frame. calloc(), not malloc(): the
 * pages of an allocation this large are mapped fresh, so calloc() need not
 * write them, and neither touches the memory. zuprima's C allocates only
 * through R (alloc-failure.yaml relies on it). */
static SEXP zpr_memory_try(void *data) {
  const size_t *bytes = data;
  char *p = R_Calloc(*bytes, char);

  R_Free(p);
  return R_NilValue;
}

static SEXP zpr_memory_refused(SEXP cond, void *data) {
  int *ok = data;

  (void) cond;
  *ok = 0;
  return R_NilValue;
}

/* For tests (zpr_memory_test_limit()): the most bytes the pre-check
 * grants, as if no more could be allocated; +Inf leaves it to calloc(). */
static double zpr_memory_limit = INFINITY;

/* More than any process's address space holds: x86-64 and arm64 give a
 * process at most 2^48 bytes (Linux maps above 2^47 only when asked).
 * Past it, or past PTRDIFF_MAX, no allocator would grant the bytes, so
 * none is asked: AddressSanitizer's allocator ends the process on such a
 * request rather than return NULL. */
#define ZPR_ADDRESS_SPACE 281474976710656.0 /* 2^48 */

/* Can bytes be allocated now? */
static int zpr_memory_available(double bytes) {
  size_t size;
  int ok = 1;

  if (!(bytes <= zpr_memory_limit) || !(bytes <= ZPR_ADDRESS_SPACE) ||
      !(bytes <= (double) PTRDIFF_MAX)) {
    return 0;
  }
  size = (size_t) bytes;
  R_tryCatchError(zpr_memory_try, &size, zpr_memory_refused, &ok);
  return ok;
}

/* Values from R's vectors, as zpr_validate() left them: a double vector,
 * or NULL for NULL. */
static const double *zpr_doubles(SEXP x) {
  return Rf_isNull(x) ? NULL : REAL(x);
}

SEXP zpr_minimize(SEXP fn, SEXP nonlinear, SEXP algorithm, SEXP x0,
                  SEXP names, SEXP lower, SEXP upper, SEXP a_ineq,
                  SEXP b_ineq, SEXP a_eq, SEXP b_eq, SEXP m_nonlinear,
                  SEXP rhobeg, SEXP rhoend, SEXP maxfun, SEXP npt,
                  SEXP ftarget, SEXP ctol) {
  const zpr_args args = {fn,     nonlinear,   algorithm, x0,     names,
                         lower,  upper,       a_ineq,    b_ineq, a_eq,
                         b_eq,   m_nonlinear, rhobeg,    rhoend, maxfun,
                         npt,    ftarget,     ctol};
  const char *why;
  zpr_eval ev;
  zpr_run run;
  prima_rc_t rc = PRIMA_RC_DFT;
  SEXP keep, classes, result;
  int n, ran = 1;

  why = zpr_validate(&args);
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
  ev.nonlinear = nonlinear;
  ev.names = names;
  ev.keep = keep;
  ev.n = n;
  ev.m = Rf_isNull(nonlinear) ? 0
         : Rf_isNull(m_nonlinear) ? -1
                                   : INTEGER(m_nonlinear)[0];
  ev.state = ZPR_EVAL_OK;
  ev.fun = "fn";
  ev.invalid_type = "";

  memset(&run, 0, sizeof run);
  run.algorithm = (prima_algorithm_t) INTEGER(algorithm)[0];
  run.n = n;
  run.x0 = REAL(x0);
  run.xl = zpr_doubles(lower);
  run.xu = zpr_doubles(upper);
  run.data = &ev;
  run.stop = zpr_eval_stop;
  run.m_ineq = Rf_isNull(b_ineq) ? 0 : LENGTH(b_ineq);
  run.a_ineq = zpr_doubles(a_ineq);
  run.b_ineq = zpr_doubles(b_ineq);
  run.m_eq = Rf_isNull(b_eq) ? 0 : LENGTH(b_eq);
  run.a_eq = zpr_doubles(a_eq);
  run.b_eq = zpr_doubles(b_eq);
  run.rhobeg = REAL(rhobeg)[0];
  run.rhoend = REAL(rhoend)[0];
  run.ftarget = REAL(ftarget)[0];
  run.ctol = REAL(ctol)[0];
  run.maxfun = INTEGER(maxfun)[0];
  run.npt = INTEGER(npt)[0];
  run.x = (double *) R_alloc((size_t) n, sizeof(double));
  if (run.algorithm == PRIMA_COBYLA) {
    run.calcfc = zpr_eval_objcon;
  } else {
    run.calfun = zpr_eval_objective;
  }

  /* COBYLA with nonlinear constraints: the first evaluation, at x0, here,
   * where it learns m, and PRIMA takes its values as f0 and nlconstr0. */
  if (!Rf_isNull(nonlinear)) {
    zpr_eval_at(&ev, run.x0);
    if (ev.state == ZPR_EVAL_JUMP) {
      R_ContinueUnwind(VECTOR_ELT(keep, ZPR_KEEP_TOKEN));
    }
    if (ev.state == ZPR_EVAL_OK) {
      double *c0 = (double *) R_alloc((size_t) ev.m + 1, sizeof(double));

      zpr_eval_copy(VECTOR_ELT(keep, ZPR_KEEP_NLCONSTR0), c0, ev.m);
      SET_VECTOR_ELT(keep, ZPR_KEEP_NLCONSTR0, R_NilValue);
      run.m_nlcon = ev.m;
      run.f0 = ev.f;
      run.nlconstr0 = c0;
      run.nlconstr = (double *) R_alloc((size_t) ev.m + 1, sizeof(double));
    } else {
      ran = 0;
    }
  }

  if (ran) {
    /* Every size is known now, COBYLA's m_nlcon too. */
    double need = zpr_run_memory(&run);

    if (!zpr_memory_available(need)) {
      UNPROTECT(1);
      return zpr_result_memory(need);
    }
    rc = zpr_run_minimize(&run);
  } else {
    /* The run ended at x0, before PRIMA: as if PRIMA's callback had. */
    memcpy(run.x, run.x0, (size_t) n * sizeof(double));
    run.f = NAN;
    run.cstrv = NAN;
    run.status = PRIMA_CALLBACK_TERMINATE;
    run.message = "";
  }

  /* PRIMA has returned and freed its result; the run's context and record
   * are restored. A non-local exit from fn can now go where it was going. */
  if (ev.state == ZPR_EVAL_JUMP) {
    R_ContinueUnwind(VECTOR_ELT(keep, ZPR_KEEP_TOKEN));
  }
  result = zpr_result(&run, rc, &ev, ran);
  UNPROTECT(1);
  return result;
}

/* For tests: the pre-check's limit, in bytes; Inf removes it. */
SEXP zpr_memory_test_limit(SEXP bytes) {
  zpr_memory_limit = Rf_asReal(bytes);
  return R_NilValue;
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
  out = PROTECT(Rf_allocVector(VECSXP, 3));
  SET_VECTOR_ELT(out, 0, Rf_mkString(version));
  SET_VECTOR_ELT(out, 1, Rf_ScalarReal(r));
  /* configure defines ZPR_HEAP_FLAG when it gave the Fortran compiler
   * -mmlir -fdynamic-heap-array (design D19). */
#ifdef ZPR_HEAP_FLAG
  SET_VECTOR_ELT(out, 2, Rf_ScalarLogical(TRUE));
#else
  SET_VECTOR_ELT(out, 2, Rf_ScalarLogical(FALSE));
#endif
  nms = PROTECT(Rf_allocVector(STRSXP, 3));
  SET_STRING_ELT(nms, 0, Rf_mkChar("fortran"));
  SET_STRING_ELT(nms, 1, Rf_mkChar("fma_probe"));
  SET_STRING_ELT(nms, 2, Rf_mkChar("heap_flag"));
  Rf_setAttrib(out, R_NamesSymbol, nms);
  UNPROTECT(2);
  return out;
}
