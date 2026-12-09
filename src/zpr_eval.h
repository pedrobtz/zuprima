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

/* How the evaluations of a run went. Anything but ZPR_EVAL_OK ends the
 * run at PRIMA's next callback, and no later evaluation calls R. */
typedef enum {
  ZPR_EVAL_OK = 0,
  ZPR_EVAL_ERROR,     /* fn signalled an error; the condition is kept */
  ZPR_EVAL_INTERRUPT, /* an interrupt, in fn or before it; kept */
  ZPR_EVAL_INVALID,   /* fn returned something that is not one number */
  ZPR_EVAL_JUMP       /* any other non-local exit; continued after the run */
} zpr_eval_state;

/* Slots of zpr_eval.keep, a list the .Call frame protects. */
enum {
  ZPR_KEEP_CONDITION = 0, /* the condition an error or interrupt carried */
  ZPR_KEEP_TOKEN,         /* R_UnwindProtect's continuation token */
  ZPR_KEEP_CLASSES,       /* c("error", "interrupt"), for R_tryCatch */
  ZPR_KEEP_N
};

typedef struct zpr_eval {
  SEXP fn;      /* function(x): the user's fn with its ... */
  SEXP names;   /* names for each x, or R_NilValue */
  SEXP keep;    /* see the ZPR_KEEP_ slots */
  int n;
  zpr_eval_state state;
  int calls;     /* calls of fn, the one that failed included */
  int completed; /* calls that returned a value, usable or not */
  const char *invalid_type; /* what fn returned, when ZPR_EVAL_INVALID */
  double invalid_length;
  const double *x; /* the point being evaluated */
  double f;        /* its value, when the evaluation succeeded */
  jmp_buf unwound; /* where an intercepted non-local exit lands */
} zpr_eval;

/* PRIMA's objective (prima_obj_t), with a zpr_eval as data. */
void zpr_eval_objective(const double x[], double *const f, const void *data);
/* zpr_run's stop function: has an evaluation gone wrong? */
int zpr_eval_stop(void *data);

/* .Call entries. */
SEXP zpr_minimize(SEXP fn, SEXP algorithm, SEXP x0, SEXP names, SEXP lower,
                  SEXP upper, SEXP rhobeg, SEXP rhoend, SEXP maxfun, SEXP npt,
                  SEXP ftarget);
SEXP zpr_build_info(SEXP a, SEXP b, SEXP c);
SEXP zpr_run_state(void);

/* src/zpr_validate.c: NULL when the arguments are as R's validation
 * leaves them, else what is wrong. */
const char *zpr_validate(SEXP fn, SEXP algorithm, SEXP x0, SEXP names,
                         SEXP lower, SEXP upper, SEXP rhobeg, SEXP rhoend,
                         SEXP maxfun, SEXP npt, SEXP ftarget);

/* src/zpr_result.c: the run's outcome as an R list, for R/prima.R. */
SEXP zpr_result(const zpr_run *run, prima_rc_t rc, const zpr_eval *ev);
/* A list saying R's validation let through what it should not have. */
SEXP zpr_result_invalid(const char *why);

#endif
