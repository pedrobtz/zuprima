/*
 * Routine registration. R_init_zuprima is the only symbol the shared object
 * exports (design section 12): every other function is static or hidden by
 * $(C_VISIBILITY) in Makevars, and on Windows, where visibility does not
 * apply, zuprima-win.def lists the exports. Dynamic lookup is off and
 * symbols are forced, so R reaches only the registered routines, and only
 * through their R objects, never by name.
 */
#define R_NO_REMAP
#include <R.h>
#include <Rinternals.h>
#include <R_ext/Rdynload.h>
#include <R_ext/Visibility.h>

#include "zpr_eval.h"

static const R_CallMethodDef zpr_call_entries[] = {
  {"zpr_minimize", (DL_FUNC) &zpr_minimize, 20},
  {"zpr_build_info", (DL_FUNC) &zpr_build_info, 3},
  {"zpr_run_state", (DL_FUNC) &zpr_run_state, 0},
  {"zpr_memory_test_limit", (DL_FUNC) &zpr_memory_test_limit, 1},
  {"zpr_history_test_limit", (DL_FUNC) &zpr_history_test_limit, 1},
  {"zpr_history_live", (DL_FUNC) &zpr_history_live, 0},
  {"zpr_validate_test_skip", (DL_FUNC) &zpr_validate_test_skip, 0},
  {"zpr_prima_test_report", (DL_FUNC) &zpr_prima_test_report, 4},
  {NULL, NULL, 0}
};

void attribute_visible R_init_zuprima(DllInfo *dll) {
  R_registerRoutines(dll, NULL, zpr_call_entries, NULL, NULL);
  R_useDynamicSymbols(dll, FALSE);
  R_forceSymbols(dll, TRUE);
}
