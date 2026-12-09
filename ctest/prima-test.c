/*
 * PRIMA as zuprima vendors and patches it, driven from C without R
 * (roadmap Stage 1). Prints one line per check, "ok" or "FAIL", and exits
 * with status 1 if any failed.
 *
 *  - Each solver reaches Rosenbrock's optimum, (1, 1), from (-1.2, 1).
 *  - Patch 0003: a run started from inside an objective, with another
 *    objective, user data and no callback, leaves the outer run exactly as
 *    it was without it: same x, f, evaluations and callback calls.
 *  - Patch 0001 and 0002: a warning of PRIMA's, with numbers formatted by
 *    real2str, reaches the C hook, and the run goes on.
 */
#include <math.h>
#include <stdio.h>
#include <string.h>

#include "prima/prima.h"
#include "problems.h"
#include "zpr_prima_hooks.h"

static int failures;

static void check(int ok, const char *solver, const char *what) {
  printf("%s %s: %s\n", ok ? "ok  " : "FAIL", solver, what);
  if (!ok) {
    failures++;
  }
}

/* --- Rosenbrock ---------------------------------------------------------- */

static void rosen(const double x[], double *const f, const void *data) {
  (void) data;
  *f = zpr_chrosen(x, 2);
}

static void rosen_c(const double x[], double *const f, double constr[],
                    const void *data) {
  (void) data;
  (void) constr;
  *f = zpr_chrosen(x, 2);
}

static void test_rosenbrock(prima_algorithm_t algorithm) {
  const char *s = zpr_solver_name(algorithm);
  /* COBYLA's linear models take about 12,500 evaluations to reach 1e-5
   * here, the quadratic models of the others under 200. */
  int cobyla = algorithm == PRIMA_COBYLA;
  double xtol = cobyla ? 1e-4 : 1e-5;
  double ftol = cobyla ? 1e-8 : 1e-10;
  double x0[2] = {-1.2, 1.0};
  prima_problem_t problem;
  prima_options_t options;
  prima_result_t result;
  prima_rc_t rc;

  zpr_prima_hooks_reset();
  prima_init_problem(&problem, 2);
  problem.x0 = x0;
  if (algorithm == PRIMA_COBYLA) {
    problem.calcfc = rosen_c;
  } else {
    problem.calfun = rosen;
  }
  prima_init_options(&options);
  options.rhobeg = 0.5;
  options.rhoend = 1e-8;
  options.maxfun = 20000;
  rc = prima_minimize(algorithm, problem, options, &result);
  check(rc == PRIMA_RC_DFT && result.status == PRIMA_SMALL_TR_RADIUS &&
          result.success,
        s, "Rosenbrock: status SMALL_TR_RADIUS");
  check(fabs(result.x[0] - 1.0) < xtol && fabs(result.x[1] - 1.0) < xtol,
        s, cobyla ? "Rosenbrock: x within 1e-4 of (1, 1)"
                  : "Rosenbrock: x within 1e-5 of (1, 1)");
  check(result.f < ftol, s,
        cobyla ? "Rosenbrock: f below 1e-8" : "Rosenbrock: f below 1e-10");
  check(zpr_prima_errstop_count() == 0 && zpr_prima_warning_count() == 0,
        s, "Rosenbrock: no errstop, no warning");
  printf("     nf %d, x (%.10f, %.10f), f %.3g\n", result.nf, result.x[0],
         result.x[1], result.f);
  prima_free_result(&result);
}

/* --- A run inside a run (patch 0003) ------------------------------------- */

typedef struct {
  prima_algorithm_t algorithm;
  int nest_at;     /* the evaluation that starts the inner run; 0: none */
  int calls;
  int inner_ok;
} outer_data;

typedef struct {
  double centre;   /* the inner objective's minimum, at (centre, centre) */
} inner_data;

static int outer_callbacks;

static void inner_obj(const double x[], double *const f, const void *data) {
  const inner_data *d = data;
  double a = x[0] - d->centre;
  double b = x[1] - d->centre;

  *f = a * a + b * b;
}

static void inner_objcon(const double x[], double *const f, double constr[],
                         const void *data) {
  (void) constr;
  inner_obj(x, f, data);
}

static int run_inner(prima_algorithm_t algorithm) {
  double x0[2] = {0.0, 0.0};
  inner_data d = {3.0};
  prima_problem_t problem;
  prima_options_t options;
  prima_result_t result;
  int ok;

  prima_init_problem(&problem, 2);
  problem.x0 = x0;
  if (algorithm == PRIMA_COBYLA) {
    problem.calcfc = inner_objcon;
  } else {
    problem.calfun = inner_obj;
  }
  prima_init_options(&options);
  options.rhobeg = 1.0;
  options.rhoend = 1e-8;
  options.maxfun = 2000;
  options.data = &d;
  /* No callback: the outer run's must still be called afterwards. */
  prima_minimize(algorithm, problem, options, &result);
  ok = fabs(result.x[0] - 3.0) < 1e-5 && fabs(result.x[1] - 3.0) < 1e-5;
  prima_free_result(&result);
  return ok;
}

static void outer_obj(const double x[], double *const f, const void *data) {
  /* PRIMA declares the data const; the counters are the test's own. */
  outer_data *d = (outer_data *) data;

  d->calls++;
  if (d->calls == d->nest_at) {
    d->inner_ok = run_inner(d->algorithm);
  }
  *f = zpr_chrosen(x, 2);
}

static void outer_objcon(const double x[], double *const f, double constr[],
                         const void *data) {
  (void) constr;
  outer_obj(x, f, data);
}

static void outer_callback(const int n, const double x[], const double f,
                           const int nf, const int tr, const double cstrv,
                           const int m_nlcon, const double nlconstr[],
                           bool *const terminate) {
  (void) n;
  (void) x;
  (void) f;
  (void) nf;
  (void) tr;
  (void) cstrv;
  (void) m_nlcon;
  (void) nlconstr;
  outer_callbacks++;
  *terminate = false;
}

typedef struct {
  double x[2];
  double f;
  int nf;
  int callbacks;
  int calls;
  int inner_ok;
} outer_run;

static outer_run run_outer(prima_algorithm_t algorithm, int nest_at) {
  double x0[2] = {-1.2, 1.0};
  outer_data d = {algorithm, nest_at, 0, 0};
  prima_problem_t problem;
  prima_options_t options;
  prima_result_t result;
  outer_run out;

  prima_init_problem(&problem, 2);
  problem.x0 = x0;
  if (algorithm == PRIMA_COBYLA) {
    problem.calcfc = outer_objcon;
  } else {
    problem.calfun = outer_obj;
  }
  prima_init_options(&options);
  options.rhobeg = 0.5;
  options.rhoend = 1e-8;
  options.maxfun = 5000;
  options.data = &d;
  options.callback = outer_callback;
  outer_callbacks = 0;
  prima_minimize(algorithm, problem, options, &result);
  out.x[0] = result.x[0];
  out.x[1] = result.x[1];
  out.f = result.f;
  out.nf = result.nf;
  out.callbacks = outer_callbacks;
  out.calls = d.calls;
  out.inner_ok = d.inner_ok;
  prima_free_result(&result);
  return out;
}

static void test_nested(prima_algorithm_t algorithm) {
  const char *s = zpr_solver_name(algorithm);
  outer_run plain = run_outer(algorithm, 0);
  outer_run nested = run_outer(algorithm, 3);

  check(plain.callbacks > 0, s, "nested: the callback is called");
  check(nested.inner_ok, s, "nested: the inner run reaches its optimum");
  check(nested.x[0] == plain.x[0] && nested.x[1] == plain.x[1] &&
          nested.f == plain.f && nested.nf == plain.nf,
        s, "nested: the outer x, f and evaluations are as without it");
  check(nested.calls == plain.calls && nested.callbacks == plain.callbacks,
        s, "nested: the outer objective and callback calls are as without it");
}

/* --- A warning (patches 0001, 0002) ------------------------------------- */

static void test_warning(void) {
  double x0[2] = {0.0, 0.0};
  double xl[2] = {-1.0, -1.0};
  double xu[2] = {1.0, 1.0};
  prima_problem_t problem;
  prima_options_t options;
  prima_result_t result;
  prima_rc_t rc;
  const char *m;

  zpr_prima_hooks_reset();
  prima_init_problem(&problem, 2);
  problem.x0 = x0;
  problem.xl = xl;
  problem.xu = xu;
  problem.calfun = rosen;
  prima_init_options(&options);
  /* BOBYQA needs RHOBEG <= MINVAL(XU - XL)/2 = 1. */
  options.rhobeg = 3.0;
  options.rhoend = 1e-6;
  rc = prima_minimize(PRIMA_BOBYQA, problem, options, &result);
  m = zpr_prima_warning_message();
  printf("     %d warning(s), the last: %s\n", zpr_prima_warning_count(), m);
  /* Two: RHOBEG is first set to 1, then, with x0 at distance 1 from the
   * bounds, to 0.5. The hook keeps the count and the last message. */
  check(zpr_prima_warning_count() == 2, "bobyqa", "warning: both recorded");
  check(strncmp(m, "BOBYQA: RHOBEG is revised from  3.0000000000000000E+000 "
                   "to  5.0000000000000000E-001 ", 84) == 0,
        "bobyqa", "warning: the last recorded, numbers as Fortran's 1PE24.16E3");
  check(zpr_prima_errstop_count() == 0, "bobyqa", "warning: no errstop");
  check(rc == PRIMA_RC_DFT && result.status == PRIMA_SMALL_TR_RADIUS &&
          result.success,
        "bobyqa", "warning: the run goes on and succeeds");
  prima_free_result(&result);
}

int main(void) {
  for (int a = PRIMA_UOBYQA; a <= PRIMA_COBYLA; a++) {
    test_rosenbrock((prima_algorithm_t) a);
  }
  for (int a = PRIMA_UOBYQA; a <= PRIMA_COBYLA; a++) {
    test_nested((prima_algorithm_t) a);
  }
  test_warning();
  if (failures > 0) {
    printf("%d check(s) failed\n", failures);
    return 1;
  }
  printf("all checks passed\n");
  return 0;
}
