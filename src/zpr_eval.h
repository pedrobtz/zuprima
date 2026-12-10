/*
 * The evaluation trampoline (design section 4): the C between PRIMA's
 * Fortran and the R objective, and the .Call entry that starts a run.
 */
#ifndef ZPR_EVAL_H
#define ZPR_EVAL_H

#define R_NO_REMAP
#include <setjmp.h>

#include <R.h>
#include <Rinternals.h>

#include "zpr_run.h"

/* How the evaluations and callbacks of a run went. Anything but
 * ZPR_EVAL_OK ends the run at PRIMA's next callback, and nothing later
 * calls R. */
typedef enum {
  ZPR_EVAL_OK = 0,
  ZPR_EVAL_ERROR,     /* fn, nonlinear or callback signalled an error; the
                         condition is kept */
  ZPR_EVAL_INTERRUPT, /* an interrupt, in one of them or before it; kept */
  ZPR_EVAL_INVALID,   /* fn or nonlinear returned something that is not
                         the numbers it should */
  ZPR_EVAL_JUMP,      /* any other non-local exit; continued after the run */
  ZPR_EVAL_MEMORY     /* the history could not grow: no evaluation made */
} zpr_eval_state;

/* Slots of zpr_eval.keep, a list the .Call frame protects. */
enum {
  ZPR_KEEP_CONDITION = 0, /* the condition an error or interrupt carried */
  ZPR_KEEP_TOKEN,         /* R_UnwindProtect's continuation token */
  ZPR_KEEP_CLASSES,       /* c("error", "interrupt"), for R_tryCatch */
  ZPR_KEEP_NLCONSTR0,     /* what nonlinear returned at x0 */
  ZPR_KEEP_HISTORY,       /* the external pointer owning the history */
  ZPR_KEEP_N
};

/* The history of a run's evaluations (design sections 5 and 11), when it is
 * asked for: rows of n + 2 doubles, the point, what fn returned and the
 * constraint violation there, in a buffer allocated with R_Realloc() and
 * owned by the external pointer in ZPR_KEEP_HISTORY, whose finalizer frees
 * it if the run leaves zpr_minimize() other than by returning. It grows
 * inside an evaluation's guards, before fn is called, so that a failed
 * allocation stops the run instead of unwinding through PRIMA. */
typedef struct zpr_history {
  int on;           /* asked for */
  int width;        /* n + 2 */
  R_xlen_t rows;    /* rows kept */
  R_xlen_t capacity; /* rows the buffer holds */
  double refused;   /* the bytes a growth asked for and could not have */
} zpr_history;

/*
 * One evaluation is a call of fn and, for COBYLA with nonlinear
 * constraints, a call of nonlinear at the same point, both inside the same
 * guards. COBYLA's first evaluation, at x0, is made before PRIMA runs
 * (zpr_minimize()): it tells how many values nonlinear returns, m, and its
 * values go to PRIMA as f0 and nlconstr0.
 */
typedef struct zpr_eval {
  SEXP fn;        /* function(x): the user's fn with its ... */
  SEXP nonlinear; /* function(x), the user's nonlinear, or R_NilValue */
  SEXP callback;  /* the user's callback, or R_NilValue */
  SEXP names;     /* names for each x, or R_NilValue */
  SEXP keep;      /* see the ZPR_KEEP_ slots */
  const zpr_run *run; /* the run's problem: its bounds and constraints */
  int n;
  int m;          /* values nonlinear returns; -1 until it is known */
  zpr_eval_state state;
  int calls;     /* calls of fn, the one that failed included */
  int completed; /* evaluations whose last call returned, usable or not */
  int stop_asked; /* the callback returned TRUE */
  const char *fun; /* "fn", "nonlinear" or "callback": called last */
  const char *invalid_type; /* what it returned, when ZPR_EVAL_INVALID */
  double invalid_length;
  const double *x; /* the point being evaluated */
  double f;        /* its value, when the evaluation succeeded */
  double *constr;  /* where nonlinear's m values go, or NULL at x0 */
  double nl_max;   /* the largest of them, NaN if one is NA or NaN */
  const zpr_progress *progress; /* what PRIMA reports, for the callback */
  SEXP (*body)(void *); /* what runs inside the guards */
  zpr_history history;
  jmp_buf unwound; /* where an intercepted non-local exit lands */
} zpr_eval;

/* PRIMA's objective (prima_obj_t), with a zpr_eval as data. */
void zpr_eval_objective(const double x[], double *const f, const void *data);
/* COBYLA's objective and constraints (prima_objcon_t). */
void zpr_eval_objcon(const double x[], double *const f, double constr[],
                     const void *data);
/* zpr_run's stop function: has an evaluation gone wrong? If not, the R
 * callback, if there is one, is called inside the same guards, and TRUE
 * from it stops the run. */
int zpr_eval_stop(void *data, const zpr_progress *progress);

/* .Call entries. */
SEXP zpr_minimize(SEXP fn, SEXP nonlinear, SEXP algorithm, SEXP x0,
                  SEXP names, SEXP lower, SEXP upper, SEXP a_ineq,
                  SEXP b_ineq, SEXP a_eq, SEXP b_eq, SEXP m_nonlinear,
                  SEXP rhobeg, SEXP rhoend, SEXP maxfun, SEXP npt,
                  SEXP ftarget, SEXP ctol, SEXP callback, SEXP history);
SEXP zpr_build_info(SEXP a, SEXP b, SEXP c);
SEXP zpr_run_state(void);
SEXP zpr_memory_test_limit(SEXP bytes);
SEXP zpr_history_test_limit(SEXP bytes);
SEXP zpr_history_live(void);
SEXP zpr_validate_test_skip(void);
SEXP zpr_prima_test_report(SEXP kind, SEXP srname, SEXP message,
                           SEXP count);

/* What reaches .Call(zpr_minimize, ...), as R/prima.R passes it. */
typedef struct zpr_args {
  SEXP fn, nonlinear, algorithm, x0, names, lower, upper, a_ineq, b_ineq,
    a_eq, b_eq, m_nonlinear, rhobeg, rhoend, maxfun, npt, ftarget, ctol,
    callback, history;
} zpr_args;

/* src/zpr_validate.c: NULL when the arguments are as R's validation
 * leaves them, else what is wrong. */
const char *zpr_validate(const zpr_args *a);

/* src/zpr_result.c: the run's outcome as an R list, for R/prima.R; ran
 * is 0 when the run ended at x0, before PRIMA started; history is the
 * history buffer, or NULL. */
SEXP zpr_result(const zpr_run *run, prima_rc_t rc, const zpr_eval *ev,
                int ran, const double *history);
/* A list saying R's validation let through what it should not have. */
SEXP zpr_result_invalid(const char *why);
/* A list saying the run was not started: the bytes zpr_run_memory()
 * estimated could not be allocated. */
SEXP zpr_result_memory(double bytes);

#endif
