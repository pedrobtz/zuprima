/*
 * A run's outcome as an R list, for R/prima.R to turn into a
 * zuprima_result and the conditions to raise (design sections 5, 6, 9).
 * Everything is copied: PRIMA's result is freed by the time this runs.
 */
#include <string.h>

#include "zpr_eval.h"

static const char *const zpr_result_names[] = {
  "x", "f", "nf", "status", "success", "message", "evaluations",
  "completed", "state", "condition", "invalid_type", "invalid_length",
  "rc", "errstop", "errstop_code", "warnings", "warning_count",
  "callbacks", "stopped", "cstrv", "nlconstr", "has_nonlinear",
  "m_nonlinear", "fun"};

#define ZPR_RESULT_N (sizeof zpr_result_names / sizeof zpr_result_names[0])

static const char *zpr_state_name(zpr_eval_state state) {
  switch (state) {
  case ZPR_EVAL_OK:
    return "ok";
  case ZPR_EVAL_ERROR:
    return "error";
  case ZPR_EVAL_INTERRUPT:
    return "interrupt";
  case ZPR_EVAL_INVALID:
    return "invalid";
  case ZPR_EVAL_JUMP:
    return "jump";
  }
  return "unknown";
}

static void zpr_set_names(SEXP out) {
  SEXP nms = PROTECT(Rf_allocVector(STRSXP, (R_xlen_t) ZPR_RESULT_N));

  for (size_t i = 0; i < ZPR_RESULT_N; i++) {
    SET_STRING_ELT(nms, (R_xlen_t) i, Rf_mkChar(zpr_result_names[i]));
  }
  Rf_setAttrib(out, R_NamesSymbol, nms);
  UNPROTECT(1);
}

/* nlconstr: nonlinear's values at x when PRIMA ran with them; numeric(0)
 * without nonlinear; NULL when the run ended before PRIMA did. */
SEXP zpr_result(const zpr_run *run, prima_rc_t rc, const zpr_eval *ev,
                int ran) {
  const zpr_prima_record *rec = &run->record;
  /* PRIMA leaves x alone when prima_minimize() refuses to start. */
  const double *x = rc == PRIMA_RC_DFT ? run->x : run->x0;
  int kept = zpr_prima_record_kept(rec);
  SEXP out, v;

  out = PROTECT(Rf_allocVector(VECSXP, (R_xlen_t) ZPR_RESULT_N));
  zpr_set_names(out);

  v = Rf_allocVector(REALSXP, run->n);
  SET_VECTOR_ELT(out, 0, v);
  memcpy(REAL(v), x, (size_t) run->n * sizeof(double));
  if (ev->names != R_NilValue) {
    Rf_setAttrib(v, R_NamesSymbol, ev->names);
  }
  SET_VECTOR_ELT(out, 1, Rf_ScalarReal(run->f));
  SET_VECTOR_ELT(out, 2, Rf_ScalarInteger(run->nf));
  SET_VECTOR_ELT(out, 3, Rf_ScalarInteger(run->status));
  SET_VECTOR_ELT(out, 4, Rf_ScalarLogical(run->success != 0));
  SET_VECTOR_ELT(out, 5, Rf_mkString(run->message));
  SET_VECTOR_ELT(out, 6, Rf_ScalarInteger(ev->calls));
  SET_VECTOR_ELT(out, 7, Rf_ScalarInteger(ev->completed));
  SET_VECTOR_ELT(out, 8, Rf_mkString(zpr_state_name(ev->state)));
  SET_VECTOR_ELT(out, 9, VECTOR_ELT(ev->keep, ZPR_KEEP_CONDITION));
  SET_VECTOR_ELT(out, 10, Rf_mkString(ev->invalid_type));
  SET_VECTOR_ELT(out, 11, Rf_ScalarReal(ev->invalid_length));
  SET_VECTOR_ELT(out, 12, Rf_ScalarInteger(rc));
  if (rec->errstop_n > 0) {
    SET_VECTOR_ELT(out, 13, Rf_mkString(rec->errstop_text));
  }
  SET_VECTOR_ELT(out, 14, Rf_ScalarInteger(rec->errstop_code));
  v = Rf_allocVector(STRSXP, kept);
  SET_VECTOR_ELT(out, 15, v);
  for (int i = 0; i < kept; i++) {
    SET_STRING_ELT(v, i, Rf_mkChar(rec->warning_text[i]));
  }
  SET_VECTOR_ELT(out, 16, Rf_ScalarInteger(rec->warning_n));
  SET_VECTOR_ELT(out, 17, Rf_ScalarInteger(run->callbacks));
  SET_VECTOR_ELT(out, 18, Rf_ScalarLogical(run->stopped != 0));
  SET_VECTOR_ELT(out, 19, Rf_ScalarReal(run->cstrv));
  if (ev->nonlinear == R_NilValue) {
    SET_VECTOR_ELT(out, 20, Rf_allocVector(REALSXP, 0));
  } else if (ran && rc == PRIMA_RC_DFT) {
    v = Rf_allocVector(REALSXP, run->m_nlcon);
    SET_VECTOR_ELT(out, 20, v);
    if (run->m_nlcon > 0) {
      memcpy(REAL(v), run->nlconstr, (size_t) run->m_nlcon * sizeof(double));
    }
  }
  SET_VECTOR_ELT(out, 21, Rf_ScalarLogical(ev->nonlinear != R_NilValue));
  SET_VECTOR_ELT(out, 22, Rf_ScalarInteger(ev->m));
  SET_VECTOR_ELT(out, 23, Rf_mkString(ev->fun));
  UNPROTECT(1);
  return out;
}

SEXP zpr_result_invalid(const char *why) {
  SEXP out = PROTECT(Rf_allocVector(VECSXP, 1));
  SEXP nms = PROTECT(Rf_mkString("invalid"));

  Rf_setAttrib(out, R_NamesSymbol, nms);
  SET_VECTOR_ELT(out, 0, Rf_mkString(why));
  UNPROTECT(2);
  return out;
}

SEXP zpr_result_memory(double bytes) {
  SEXP out = PROTECT(Rf_allocVector(VECSXP, 1));
  SEXP nms = PROTECT(Rf_mkString("memory"));

  Rf_setAttrib(out, R_NamesSymbol, nms);
  SET_VECTOR_ELT(out, 0, Rf_ScalarReal(bytes));
  UNPROTECT(2);
  return out;
}
