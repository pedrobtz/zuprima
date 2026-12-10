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
 *
 * The user's callback runs inside the same two guards, at each of PRIMA's
 * callbacks (zpr_eval_stop()), with what PRIMA reports; TRUE from it ends
 * the run there. The history of evaluations, when asked for, grows inside
 * an evaluation's guards too, before fn is called (zpr_history_reserve()).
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
    /* An NA is a NaN to PRIMA, and stays NA in the history. */
    case INTSXP: {
      int v = INTEGER_ELT(value, 0);
      ev->f = v == NA_INTEGER ? NA_REAL : (double) v;
      return;
    }
    case LGLSXP:
      if (LOGICAL_ELT(value, 0) == NA_LOGICAL) {
        ev->f = NA_REAL;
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

/* The largest of len numbers that zpr_eval_numbers() accepted, for the
 * history's constraint violation: NaN if one is NA or NaN, -Inf if there
 * are none. */
static double zpr_eval_max(SEXP value, R_xlen_t len) {
  double v, max = -INFINITY;

  for (R_xlen_t i = 0; i < len; i++) {
    switch (TYPEOF(value)) {
    case REALSXP:
      v = REAL_ELT(value, i);
      break;
    case INTSXP:
      v = INTEGER_ELT(value, i) == NA_INTEGER ? NAN : INTEGER_ELT(value, i);
      break;
    default:
      v = NAN;
      break;
    }
    if (isnan(v)) {
      return NAN;
    }
    max = fmax(max, v);
  }
  return max;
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
  if (ev->history.on) {
    ev->nl_max = zpr_eval_max(value, len);
  }
  if (ev->constr == NULL) {
    SET_VECTOR_ELT(ev->keep, ZPR_KEEP_NLCONSTR0, value);
    ev->m = (int) len;
    return;
  }
  zpr_eval_copy(value, ev->constr, ev->m);
}

/* A point as fn, nonlinear and the callback see it: a new double vector,
 * with x0's names. */
static SEXP zpr_eval_vector(const zpr_eval *ev, const double *x) {
  SEXP v = PROTECT(Rf_allocVector(REALSXP, ev->n));

  memcpy(REAL(v), x, (size_t) ev->n * sizeof(double));
  if (ev->names != R_NilValue) {
    Rf_setAttrib(v, R_NamesSymbol, ev->names);
  }
  UNPROTECT(1);
  return v;
}

static SEXP zpr_eval_point(const zpr_eval *ev) {
  return zpr_eval_vector(ev, ev->x);
}

/* R_tryCatchError()'s handler for an allocation that failed: *data = 0. */
static SEXP zpr_memory_refused(SEXP cond, void *data) {
  int *ok = data;

  (void) cond;
  *ok = 0;
  return R_NilValue;
}

/* More than any process's address space holds: x86-64 and arm64 give a
 * process at most 2^48 bytes (Linux maps above 2^47 only when asked).
 * Past it, or past PTRDIFF_MAX, no allocator would grant the bytes, so
 * none is asked: AddressSanitizer's allocator ends the process on such a
 * request rather than return NULL. */
#define ZPR_ADDRESS_SPACE 281474976710656.0 /* 2^48 */

/* --- The history (design sections 5 and 11) ------------------------------
 *
 * The buffer holds min(maxfun, ZPR_HISTORY_ROWS) rows at first, then twice
 * as many each time it is full: PRIMA makes at most maxfun evaluations, so
 * a short run takes little, and a long one is copied O(log(rows)) times.
 */
#define ZPR_HISTORY_ROWS 64

/* For tests (zpr_history_test_limit()): the most bytes the history buffer
 * may take; a growth past it fails as R_Realloc() does when realloc()
 * fails, with an R error. +Inf leaves it to R_Realloc(). */
static double zpr_history_limit = INFINITY;

/* History buffers allocated and not yet freed, for tests: 0 whenever no
 * run is in progress and every external pointer left behind by a non-local
 * exit has been collected. */
static int zpr_history_buffers = 0;

/* Frees the buffer an external pointer owns: when the run is done with it,
 * and as the pointer's finalizer if the run left zpr_minimize() another
 * way. */
static void zpr_history_free(SEXP ptr) {
  double *buf = R_ExternalPtrAddr(ptr);

  if (buf != NULL) {
    R_Free(buf);
    R_ClearExternalPtr(ptr);
    zpr_history_buffers--;
  }
}

typedef struct zpr_history_growth {
  SEXP ptr;
  size_t len; /* doubles */
} zpr_history_growth;

/* Under R_tryCatchError(): R_Realloc() raises an R error if realloc()
 * fails, and leaves the old buffer as it was. */
static SEXP zpr_history_realloc(void *data) {
  const zpr_history_growth *g = data;
  double *old = R_ExternalPtrAddr(g->ptr), *buf;

  if ((double) g->len * (double) sizeof(double) > zpr_history_limit) {
    Rf_error("the history may not grow past the test limit");
  }
  buf = R_Realloc(old, g->len, double);
  R_SetExternalPtrAddr(g->ptr, buf);
  if (old == NULL) {
    zpr_history_buffers++;
  }
  return R_NilValue;
}

/* Room for one more row, before fn is called: 0 if the buffer is full and
 * could not grow, with the bytes it asked for in ev->history.refused. */
static int zpr_history_reserve(zpr_eval *ev) {
  zpr_history *h = &ev->history;
  zpr_history_growth g;
  double rows, bytes;
  int ok = 1;

  if (h->rows < h->capacity) {
    return 1;
  }
  rows = h->capacity == 0 ? fmin(ZPR_HISTORY_ROWS, ev->run->maxfun)
                          : 2 * (double) h->capacity;
  bytes = rows * h->width * (double) sizeof(double);
  if (!(bytes <= ZPR_ADDRESS_SPACE) || !(bytes <= (double) PTRDIFF_MAX)) {
    h->refused = bytes;
    return 0;
  }
  g.ptr = VECTOR_ELT(ev->keep, ZPR_KEEP_HISTORY);
  g.len = (size_t) rows * (size_t) h->width;
  R_tryCatchError(zpr_history_realloc, &g, zpr_memory_refused, &ok);
  if (!ok) {
    h->refused = bytes;
    return 0;
  }
  h->capacity = (R_xlen_t) rows;
  return 1;
}

/* The largest of A x - b over m rows of A (by rows, n columns), or of
 * |A x - b| for equalities; -Inf for none. */
static double zpr_eval_rows(const double *a, const double *b, int m,
                            const double *x, int n, int equality) {
  double max = -INFINITY;

  for (int i = 0; i < m; i++) {
    double s = 0;

    for (int j = 0; j < n; j++) {
      s += a[(size_t) i * (size_t) n + (size_t) j] * x[j];
    }
    s -= b[i];
    max = fmax(max, equality ? fabs(s) : s);
  }
  return max;
}

/* The constraint violation at the point just evaluated, as the result's
 * constraint_violation measures it: the largest of 0, the bounds'
 * violations (a bound beyond PRIMA's BOUNDMAX is none), A_ineq x - b_ineq,
 * |A_eq x - b_eq| and nonlinear's values, NA if one of these is NA or NaN;
 * 0 for the solvers without constraints, as PRIMA reports. */
static double zpr_eval_cstrv(const zpr_eval *ev) {
  const zpr_run *run = ev->run;
  const double *x = ev->x;
  double c = 0;

  if (run->algorithm != PRIMA_LINCOA && run->algorithm != PRIMA_COBYLA) {
    return 0;
  }
  if (ev->m > 0 && isnan(ev->nl_max)) {
    return NA_REAL;
  }
  for (int i = 0; i < ev->n; i++) {
    if (run->xl != NULL && run->xl[i] > -ZPR_BOUNDMAX) {
      c = fmax(c, run->xl[i] - x[i]);
    }
    if (run->xu != NULL && run->xu[i] < ZPR_BOUNDMAX) {
      c = fmax(c, x[i] - run->xu[i]);
    }
  }
  c = fmax(c, zpr_eval_rows(run->a_ineq, run->b_ineq, run->m_ineq, x, ev->n,
                            0));
  c = fmax(c, zpr_eval_rows(run->a_eq, run->b_eq, run->m_eq, x, ev->n, 1));
  if (ev->m > 0) {
    c = fmax(c, ev->nl_max);
  }
  return c;
}

/* The evaluation just made, as a row of the history, in the room
 * zpr_history_reserve() made for it. */
static void zpr_history_add(zpr_eval *ev) {
  zpr_history *h = &ev->history;
  double *buf = R_ExternalPtrAddr(VECTOR_ELT(ev->keep, ZPR_KEEP_HISTORY));
  double *row = buf + (size_t) h->rows * (size_t) h->width;

  memcpy(row, ev->x, (size_t) ev->n * sizeof(double));
  row[ev->n] = ev->f;
  row[ev->n + 1] = zpr_eval_cstrv(ev);
  h->rows++;
}

/* Under R_tryCatch(): poll for an interrupt, make room in the history,
 * then call fn at ev->x, and nonlinear if there is one and fn returned a
 * number. */
static SEXP zpr_eval_body(void *data) {
  zpr_eval *ev = data;
  SEXP x, call, value;

  /* PRIMA's Fortran never polls, so an interrupt that arrived while it
   * computed is raised here, where the handler below catches it. */
  ev->fun = "fn";
  R_CheckUserInterrupt();
  if (ev->history.on && !zpr_history_reserve(ev)) {
    ev->state = ZPR_EVAL_MEMORY;
    return R_NilValue;
  }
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
  if (ev->history.on && ev->state == ZPR_EVAL_OK) {
    zpr_history_add(ev);
  }
  return R_NilValue;
}

/* One argument of the callback's call, tagged with its name. */
static SEXP zpr_eval_arg(SEXP cell, SEXP value, const char *name) {
  SETCAR(cell, value);
  SET_TAG(cell, Rf_install(name));
  return CDR(cell);
}

/* Under R_tryCatch(): poll for an interrupt, then call the user's callback
 * with what PRIMA reports, by name; TRUE from it, as isTRUE() says, asks
 * to stop. */
static SEXP zpr_eval_callback_body(void *data) {
  zpr_eval *ev = data;
  const zpr_progress *p = ev->progress;
  SEXP args, cell, v, call, value;

  ev->fun = "callback";
  R_CheckUserInterrupt();
  args = PROTECT(Rf_allocList(6));
  cell = zpr_eval_arg(args, zpr_eval_vector(ev, p->x), "x");
  cell = zpr_eval_arg(cell, Rf_ScalarReal(p->f), "value");
  cell = zpr_eval_arg(cell, Rf_ScalarInteger(p->nf), "evaluations");
  cell = zpr_eval_arg(cell, Rf_ScalarInteger(p->tr), "iteration");
  cell = zpr_eval_arg(cell, Rf_ScalarReal(p->cstrv), "constraint_violation");
  v = Rf_allocVector(REALSXP, p->m_nlcon);
  zpr_eval_arg(cell, v, "nonlinear");
  if (p->m_nlcon > 0) {
    memcpy(REAL(v), p->nlconstr, (size_t) p->m_nlcon * sizeof(double));
  }
  call = PROTECT(Rf_lcons(ev->callback, args));
  value = PROTECT(Rf_eval(call, R_GlobalEnv));
  ev->stop_asked = TYPEOF(value) == LGLSXP && XLENGTH(value) == 1 &&
                   LOGICAL_ELT(value, 0) != NA_LOGICAL &&
                   LOGICAL_ELT(value, 0) != 0;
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

  return R_tryCatch(ev->body, ev, VECTOR_ELT(ev->keep, ZPR_KEEP_CLASSES),
                    zpr_eval_caught, ev, NULL, NULL);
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

/* body, inside both guards: an evaluation or the callback. */
static void zpr_eval_guard(zpr_eval *ev, SEXP (*body)(void *)) {
  ev->body = body;
  if (setjmp(ev->unwound) == 0) {
    R_UnwindProtect(zpr_eval_guarded, ev, zpr_eval_unwound, ev,
                    VECTOR_ELT(ev->keep, ZPR_KEEP_TOKEN));
  } else {
    ev->state = ZPR_EVAL_JUMP;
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
  zpr_eval_guard(ev, zpr_eval_body);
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
  zpr_eval *ev = data;

  if (ev->state == ZPR_EVAL_OK && ev->callback != R_NilValue) {
    ev->progress = progress;
    zpr_eval_guard(ev, zpr_eval_callback_body);
    ev->progress = NULL;
  }
  return ev->state != ZPR_EVAL_OK || ev->stop_asked;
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

/* For tests (zpr_memory_test_limit()): the most bytes the pre-check
 * grants, as if no more could be allocated; +Inf leaves it to calloc(). */
static double zpr_memory_limit = INFINITY;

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

/* For tests (zpr_validate_test_skip()): the next run skips zpr_validate(),
 * so that what PRIMA reports when it refuses to start reaches zpr_result()
 * from a real run (#50). */
static int zpr_validate_skip = 0;

SEXP zpr_minimize(SEXP fn, SEXP nonlinear, SEXP algorithm, SEXP x0,
                  SEXP names, SEXP lower, SEXP upper, SEXP a_ineq,
                  SEXP b_ineq, SEXP a_eq, SEXP b_eq, SEXP m_nonlinear,
                  SEXP rhobeg, SEXP rhoend, SEXP maxfun, SEXP npt,
                  SEXP ftarget, SEXP ctol, SEXP callback, SEXP history) {
  const zpr_args args = {fn,     nonlinear,   algorithm, x0,     names,
                         lower,  upper,       a_ineq,    b_ineq, a_eq,
                         b_eq,   m_nonlinear, rhobeg,    rhoend, maxfun,
                         npt,    ftarget,     ctol,      callback,
                         history};
  const char *why;
  zpr_eval ev;
  zpr_run run;
  prima_rc_t rc = PRIMA_RC_DFT;
  SEXP keep, classes, ptr, result;
  int n, ran = 1;

  why = zpr_validate_skip ? NULL : zpr_validate(&args);
  zpr_validate_skip = 0;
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
  /* The history's owner, with nothing to own until the first evaluation. */
  ptr = R_MakeExternalPtr(NULL, R_NilValue, R_NilValue);
  SET_VECTOR_ELT(keep, ZPR_KEEP_HISTORY, ptr);
  R_RegisterCFinalizerEx(ptr, zpr_history_free, TRUE);

  memset(&ev, 0, sizeof ev);
  ev.fn = fn;
  ev.nonlinear = nonlinear;
  ev.callback = callback;
  ev.names = names;
  ev.keep = keep;
  ev.run = &run;
  ev.history.on = LOGICAL(history)[0];
  ev.history.width = n + 2;
  ev.nl_max = -INFINITY;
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
      run.m_nlcon = ev.m;
      run.f0 = ev.f;
    } else {
      ran = 0;
    }
  }

  if (ran) {
    /* Every size is known now, COBYLA's m_nlcon too, and nothing of a size
     * the problem decides is allocated before this check (#34). */
    double need = zpr_run_memory(&run);

    if (!zpr_memory_available(need)) {
      zpr_history_free(ptr);
      UNPROTECT(1);
      return zpr_result_memory(need);
    }
    if (!Rf_isNull(nonlinear)) {
      double *c0 = (double *) R_alloc((size_t) ev.m + 1, sizeof(double));

      zpr_eval_copy(VECTOR_ELT(keep, ZPR_KEEP_NLCONSTR0), c0, ev.m);
      SET_VECTOR_ELT(keep, ZPR_KEEP_NLCONSTR0, R_NilValue);
      run.nlconstr0 = c0;
      run.nlconstr = (double *) R_alloc((size_t) ev.m + 1, sizeof(double));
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
   * are restored. A non-local exit from fn, nonlinear or the callback can
   * now go where it was going; the history's finalizer frees it once the
   * external pointer is collected. */
  if (ev.state == ZPR_EVAL_JUMP) {
    R_ContinueUnwind(VECTOR_ELT(keep, ZPR_KEEP_TOKEN));
  }
  result = zpr_result(&run, rc, &ev, ran, R_ExternalPtrAddr(ptr));
  zpr_history_free(ptr);
  UNPROTECT(1);
  return result;
}

/* For tests: the history buffer's limit, in bytes; Inf removes it. */
SEXP zpr_history_test_limit(SEXP bytes) {
  zpr_history_limit = Rf_asReal(bytes);
  return R_NilValue;
}

/* For tests: how many history buffers are allocated now. */
SEXP zpr_history_live(void) {
  return Rf_ScalarInteger(zpr_history_buffers);
}

/* For tests: the pre-check's limit, in bytes; Inf removes it. */
SEXP zpr_memory_test_limit(SEXP bytes) {
  zpr_memory_limit = Rf_asReal(bytes);
  return R_NilValue;
}

/* For tests: the next run is not validated (#50). */
SEXP zpr_validate_test_skip(void) {
  zpr_validate_skip = 1;
  return R_NilValue;
}

/* For tests: what PRIMA's Fortran reports through its patched errstop()
 * and warning(), count times, into the current record: from inside fn,
 * the run's own (#38, #50). */
SEXP zpr_prima_test_report(SEXP kind, SEXP srname, SEXP message,
                           SEXP count) {
  const char *name = CHAR(STRING_ELT(srname, 0));
  const char *text = CHAR(STRING_ELT(message, 0));
  int n = Rf_asInteger(count);

  for (int i = 0; i < n; i++) {
    if (strcmp(CHAR(STRING_ELT(kind, 0)), "errstop") == 0) {
      zpr_prima_errstop(name, (int) strlen(name), text, (int) strlen(text),
                        102); /* VALIDATION_FAILS, infos.f90 */
    } else {
      zpr_prima_warning(name, (int) strlen(name), text, (int) strlen(text));
    }
  }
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
