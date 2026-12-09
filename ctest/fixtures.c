/*
 * The fixture driver (design D11): runs one solver over every problem of
 * problems.h that it takes, with every option set explicitly, and prints
 * one JSON object per run, one per line. tools/make-prima-fixtures links it
 * with upstream PRIMA, unpatched, and wraps the lines into
 * tests/testthat/fixtures/prima-<solver>.json; ctest/Makefile links it with
 * the vendored PRIMA and compares its lines with those files.
 *
 * Doubles are printed with %a, exactly; R reads them with as.numeric().
 *
 * Usage: fixtures <solver>
 */
#include <math.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

#include "prima/prima.h"
#include "problems.h"

#define ZPR_MAX_N 10

/* One problem: an objective with optional bounds, linear constraints and
 * the ball constraint. Each applies to the solvers that take it. */
typedef struct {
  const char *name;
  int n;
  double x0;      /* every x0[i]; rosen2 starts at Rosenbrock's (-1.2, 1) */
  int bounds;     /* xl = -2, xu = 0.5 */
  int ineq;       /* sum(x) <= 3 */
  int eq;         /* sum(x) = 3 */
  int ball;       /* zpr_ball(x) <= 0 */
} zpr_problem;

static const zpr_problem zpr_problems[] = {
  {"rosen2", 2, -1.2, 0, 0, 0, 0},
  {"chrosen6", 6, -1.0, 0, 0, 0, 0},
  {"chrosen10", 10, -1.0, 0, 0, 0, 0},
  {"chrosen6_bounds", 6, -1.0, 1, 0, 0, 0},
  {"chrosen6_ineq", 6, -1.0, 0, 1, 0, 0},
  {"chrosen6_eq", 6, -1.0, 0, 0, 1, 0},
  {"chrosen6_ball", 6, -1.0, 0, 0, 0, 1},
};

#define ZPR_N_PROBLEMS (sizeof zpr_problems / sizeof zpr_problems[0])

/* Whether algorithm takes what problem needs. */
static int zpr_applies(prima_algorithm_t algorithm, const zpr_problem *p) {
  switch (algorithm) {
  case PRIMA_UOBYQA:
  case PRIMA_NEWUOA:
    return !p->bounds && !p->ineq && !p->eq && !p->ball;
  case PRIMA_BOBYQA:
    return !p->ineq && !p->eq && !p->ball;
  case PRIMA_LINCOA:
    return !p->ball;
  case PRIMA_COBYLA:
    return 1;
  }
  return 0;
}

static const zpr_problem *current;

static void calfun(const double x[], double *const f, const void *data) {
  (void) data;
  *f = zpr_chrosen(x, current->n);
}

static void calcfc(const double x[], double *const f, double constr[],
                   const void *data) {
  (void) data;
  *f = zpr_chrosen(x, current->n);
  if (current->ball) {
    constr[0] = zpr_ball(x, current->n);
  }
}

static void print_double(const char *key, double v, const char *sep) {
  printf("\"%s\": \"%a\"%s", key, v, sep);
}

static void print_vector(const char *key, const double *v, int n,
                         const char *sep) {
  printf("\"%s\": [", key);
  for (int i = 0; i < n; i++) {
    printf("\"%a\"%s", v[i], i + 1 < n ? ", " : "");
  }
  printf("]%s", sep);
}

static int run(prima_algorithm_t algorithm, const zpr_problem *p) {
  double x0[ZPR_MAX_N], xl[ZPR_MAX_N], xu[ZPR_MAX_N], a[ZPR_MAX_N], b[1];
  int n = p->n;
  int takes_npt = algorithm == PRIMA_NEWUOA || algorithm == PRIMA_BOBYQA ||
                  algorithm == PRIMA_LINCOA;
  int takes_ctol = algorithm == PRIMA_LINCOA || algorithm == PRIMA_COBYLA;
  prima_problem_t problem;
  prima_options_t options;
  prima_result_t result;
  prima_rc_t rc;

  current = p;
  for (int i = 0; i < n; i++) {
    x0[i] = p->x0;
    xl[i] = -2.0;
    xu[i] = 0.5;
    a[i] = 1.0;
  }
  if (strcmp(p->name, "rosen2") == 0) {
    x0[1] = 1.0;
  }
  b[0] = 3.0;

  prima_init_problem(&problem, n);
  problem.x0 = x0;
  if (algorithm == PRIMA_COBYLA) {
    problem.calcfc = calcfc;
    problem.m_nlcon = p->ball ? 1 : 0;
  } else {
    problem.calfun = calfun;
  }
  if (p->bounds) {
    problem.xl = xl;
    problem.xu = xu;
  }
  if (p->ineq) {
    problem.m_ineq = 1;
    problem.Aineq = a;
    problem.bineq = b;
  }
  if (p->eq) {
    problem.m_eq = 1;
    problem.Aeq = a;
    problem.beq = b;
  }

  /* Every option, so no default of PRIMA's decides a fixture. */
  prima_init_options(&options);
  options.rhobeg = 0.5;
  options.rhoend = 1e-6;
  options.maxfun = 500 * n;
  options.iprint = PRIMA_MSG_NONE;
  options.ftarget = -INFINITY;
  options.npt = 2 * n + 1;
  options.ctol = 0x1p-26; /* sqrt(DBL_EPSILON), PRIMA's default */
  options.data = NULL;
  options.callback = NULL;

  rc = prima_minimize(algorithm, problem, options, &result);

  printf("{\"solver\": \"%s\", \"problem\": \"%s\", \"n\": %d, ",
         zpr_solver_name(algorithm), p->name, n);
  print_vector("x0", x0, n, ", ");
  print_double("rhobeg", options.rhobeg, ", ");
  print_double("rhoend", options.rhoend, ", ");
  printf("\"maxfun\": %d, ", options.maxfun);
  print_double("ftarget", options.ftarget, ", ");
  if (takes_npt) {
    printf("\"npt\": %d, ", options.npt);
  } else {
    printf("\"npt\": null, ");
  }
  if (takes_ctol) {
    print_double("ctol", options.ctol, ", ");
  } else {
    printf("\"ctol\": null, ");
  }
  /* prima_minimize() returns 0 once the solver has run, and its status in
   * the result; a refused problem never reaches the solver. */
  printf("\"status\": %d, \"nf\": %d, ",
         rc == PRIMA_RC_DFT ? (int) result.status : (int) rc, result.nf);
  print_double("f", result.f, ", ");
  print_double("cstrv", result.cstrv, ", ");
  print_vector("x", result.x, n, "}\n");
  prima_free_result(&result);
  return 0;
}

int main(int argc, char **argv) {
  prima_algorithm_t algorithm;
  int found = 0;

  if (argc != 2) {
    fprintf(stderr, "usage: fixtures <solver>\n");
    return 2;
  }
  for (int a = PRIMA_UOBYQA; a <= PRIMA_COBYLA; a++) {
    if (strcmp(argv[1], zpr_solver_name((prima_algorithm_t) a)) == 0) {
      algorithm = (prima_algorithm_t) a;
      found = 1;
    }
  }
  if (!found) {
    fprintf(stderr, "fixtures: unknown solver %s\n", argv[1]);
    return 2;
  }
  for (size_t i = 0; i < ZPR_N_PROBLEMS; i++) {
    if (zpr_applies(algorithm, &zpr_problems[i])) {
      run(algorithm, &zpr_problems[i]);
    }
  }
  return 0;
}
