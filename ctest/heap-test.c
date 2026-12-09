/*
 * The oracle for zpr_run_memory() (design section 11, D20): over a grid of
 * problems for each solver, the peak of the heap during zpr_run_minimize(),
 * as heap-peak.c measures it, must not exceed the estimate, and the heap
 * must be back where it was when the run returns (section 11: PRIMA frees
 * what it allocates). Prints one line per run with the estimate, the peak,
 * their ratio and the bytes left, then the smallest ratio per solver, and
 * exits with status 1 if any run peaked above its estimate or left bytes
 * behind.
 *
 * gfortran only. flang 23 leaks the temporaries of a vector subscript on
 * the left of an assignment, y(trueloc(x > 0)) = 0, which PRIMA writes in
 * every solver, so a flang run's heap grows with its evaluations, past any
 * estimate made before it starts (design section 11).
 *
 * Run under the interposer: make heap-check (glibc only), which preloads
 * build/<compiler>/heap-peak.so. Without it there is nothing to measure,
 * and the program fails.
 *
 * The runs are short, a few hundred evaluations at most, but each solver's
 * arrays are allocated, and its trust-region and geometry steps taken,
 * whatever the number of evaluations; the largest temporaries (shiftbase,
 * UOBYQA's update, the filters) arise in the first iterations.
 */
#include <dlfcn.h>
#include <float.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "problems.h"
#include "zpr_run.h"

typedef size_t (*zpr_heap_getter)(void);
typedef void (*zpr_heap_resetter)(void);

static zpr_heap_getter heap_live, heap_peak;
static zpr_heap_resetter heap_reset;

static int failures, runs;
static double least_ratio[5] = {INFINITY, INFINITY, INFINITY, INFINITY,
                                INFINITY};

typedef struct problem {
  int n;
  int m; /* nonlinear constraints, COBYLA */
} problem;

static void objective(const double x[], double *const f, const void *data) {
  const problem *p = data;

  *f = zpr_chrosen(x, p->n);
}

static void objcon(const double x[], double *const f, double constr[],
                   const void *data) {
  const problem *p = data;
  double ball = zpr_ball(x, p->n);

  *f = zpr_chrosen(x, p->n);
  for (int i = 0; i < p->m; i++) {
    constr[i] = ball - (double) (i % 7);
  }
}

/* One run: n variables from x0 = (-0.5, ...), bounds [-2, 2] if bounded,
 * m_ineq inequalities and m_eq equalities that hold at x0, m_nl nonlinear
 * constraints (COBYLA), npt points (0: PRIMA's default) and maxfun. */
static void run_one(prima_algorithm_t algorithm, int n, int npt, int m_ineq,
                    int m_eq, int m_nl, int bounded, int maxfun) {
  double *x0 = calloc((size_t) n, sizeof(double));
  double *x = calloc((size_t) n, sizeof(double));
  double *xl = calloc((size_t) n, sizeof(double));
  double *xu = calloc((size_t) n, sizeof(double));
  double *a_ineq = calloc((size_t) m_ineq * n + 1, sizeof(double));
  double *b_ineq = calloc((size_t) m_ineq + 1, sizeof(double));
  double *a_eq = calloc((size_t) m_eq * n + 1, sizeof(double));
  double *b_eq = calloc((size_t) m_eq + 1, sizeof(double));
  double *nlconstr = calloc((size_t) m_nl + 1, sizeof(double));
  problem p = {n, m_nl};
  zpr_run run;
  size_t before, peak, after;
  double estimate, ratio, seconds;
  clock_t start;
  int ok;

  if (x0 == NULL || x == NULL || xl == NULL || xu == NULL || a_ineq == NULL ||
      b_ineq == NULL || a_eq == NULL || b_eq == NULL || nlconstr == NULL) {
    printf("FAIL heap-test: cannot allocate a problem\n");
    exit(1);
  }
  for (int i = 0; i < n; i++) {
    x0[i] = -0.5;
    xl[i] = -2;
    xu[i] = 2;
  }
  /* Inequalities a x <= b with b = 10 + k, which x0 satisfies; equalities
   * x_k - x_(k+1) = 0, which it satisfies too. */
  for (int k = 0; k < m_ineq; k++) {
    for (int i = 0; i < n; i++) {
      a_ineq[k * n + i] = (i % (k + 1)) == 0 ? 1 : 0.5;
    }
    b_ineq[k] = 10 + k;
  }
  for (int k = 0; k < m_eq; k++) {
    a_eq[k * n + k % n] = 1;
    a_eq[k * n + (k + 1) % n] = n > 1 ? -1 : 0;
    if (n == 1) {
      b_eq[k] = -0.5;
    }
  }

  memset(&run, 0, sizeof run);
  run.algorithm = algorithm;
  run.n = n;
  run.x0 = x0;
  run.x = x;
  if (bounded) {
    run.xl = xl;
    run.xu = xu;
  }
  if (algorithm == PRIMA_COBYLA) {
    run.calcfc = objcon;
    run.m_nlcon = m_nl;
    run.nlconstr = nlconstr;
  } else {
    run.calfun = objective;
  }
  run.data = &p;
  run.m_ineq = m_ineq;
  run.a_ineq = m_ineq > 0 ? a_ineq : NULL;
  run.b_ineq = m_ineq > 0 ? b_ineq : NULL;
  run.m_eq = m_eq;
  run.a_eq = m_eq > 0 ? a_eq : NULL;
  run.b_eq = m_eq > 0 ? b_eq : NULL;
  run.rhobeg = 0.5;
  run.rhoend = 1e-6;
  run.ftarget = -INFINITY;
  run.ctol = sqrt(DBL_EPSILON);
  run.maxfun = maxfun;
  run.npt = npt;

  estimate = zpr_run_memory(&run);
  before = heap_live();
  heap_reset();
  start = clock();
  zpr_run_minimize(&run);
  seconds = (double) (clock() - start) / CLOCKS_PER_SEC;
  peak = heap_peak() - before;
  after = heap_live();
  ratio = estimate / (double) peak;
  ok = estimate >= (double) peak && after <= before;
  printf("%s %s n=%d npt=%d m_ineq=%d m_eq=%d m_nl=%d bounds=%d "
         "maxfun=%d: nf %d, peak %zu, estimate %.0f, ratio %.2f, left %zu, "
         "%.2f s\n",
         ok ? "ok  " : "FAIL", zpr_solver_name(algorithm), n, npt, m_ineq,
         m_eq, m_nl, bounded, maxfun, run.nf, peak, estimate, ratio,
         after > before ? after - before : 0, seconds);
  fflush(stdout);
  runs++;
  if (!ok) {
    failures++;
  }
  if (ratio < least_ratio[algorithm]) {
    least_ratio[algorithm] = ratio;
  }
  free(x0);
  free(x);
  free(xl);
  free(xu);
  free(a_ineq);
  free(b_ineq);
  free(a_eq);
  free(b_eq);
  free(nlconstr);
}

/* NEWUOA and BOBYQA: the least, the default and the largest npt; the
 * largest up to n = 20 (BOBYQA's run at n = 30 takes two minutes). */
static void grid_qmodel(prima_algorithm_t algorithm) {
  static const int ns[] = {1, 2, 5, 10, 20, 30};

  for (size_t i = 0; i < sizeof ns / sizeof ns[0]; i++) {
    int n = ns[i], full = (n + 1) * (n + 2) / 2;
    int npts[3] = {n + 2, 2 * n + 1, n <= 20 ? full : 2 * n + 1};

    for (int j = 0; j < 3; j++) {
      if (j > 0 && npts[j] == npts[j - 1]) {
        continue;
      }
      run_one(algorithm, n, npts[j], 0, 0, 0, algorithm == PRIMA_BOBYQA,
              npts[j] + 2 * n + 50);
    }
  }
}

static void grid_uobyqa(void) {
  static const int ns[] = {1, 2, 5, 10, 15, 20, 25};

  for (size_t i = 0; i < sizeof ns / sizeof ns[0]; i++) {
    int n = ns[i];

    run_one(PRIMA_UOBYQA, n, 0, 0, 0, 0, 0, (n + 1) * (n + 2) / 2 + 50);
  }
}

static void grid_lincoa(void) {
  static const int ns[] = {1, 5, 20};
  static const int ms[] = {0, 10, 500};

  for (size_t i = 0; i < sizeof ns / sizeof ns[0]; i++) {
    int n = ns[i], full = (n + 1) * (n + 2) / 2;

    for (size_t j = 0; j < sizeof ms / sizeof ms[0]; j++) {
      run_one(PRIMA_LINCOA, n, 2 * n + 1, ms[j], 0, 0, 0, 3000);
      run_one(PRIMA_LINCOA, n, 2 * n + 1, ms[j], 2, 0, 1, 200);
      run_one(PRIMA_LINCOA, n, full, ms[j], 1, 0, 1, full + 60);
    }
  }
}

static void grid_cobyla(void) {
  static const int ns[] = {1, 5, 20};
  static const int ms[] = {0, 10, 300};
  static const int maxfuns[] = {60, 2500};

  for (size_t i = 0; i < sizeof ns / sizeof ns[0]; i++) {
    for (size_t j = 0; j < sizeof ms / sizeof ms[0]; j++) {
      for (size_t k = 0; k < sizeof maxfuns / sizeof maxfuns[0]; k++) {
        int n = ns[i];

        run_one(PRIMA_COBYLA, n, 0, 0, 0, ms[j], 0, maxfuns[k]);
        run_one(PRIMA_COBYLA, n, 0, 20, 2, ms[j], 1, maxfuns[k]);
      }
    }
  }
  /* A filter cut for memory (preproc.f90:236), past 18750 doubles an
   * entry, and one of more than 187500, where MAXFILT is its least, 200. */
  run_one(PRIMA_COBYLA, 1, 0, 0, 0, 20000, 0, 2500);
  run_one(PRIMA_COBYLA, 1, 0, 0, 0, 200000, 0, 300);
}

int main(void) {
  /* POSIX's way to take a function's address from dlsym(). */
  *(void **) (&heap_live) = dlsym(RTLD_DEFAULT, "zpr_heap_live");
  *(void **) (&heap_peak) = dlsym(RTLD_DEFAULT, "zpr_heap_peak");
  *(void **) (&heap_reset) = dlsym(RTLD_DEFAULT, "zpr_heap_reset");
  if (heap_live == NULL || heap_peak == NULL || heap_reset == NULL) {
    printf("FAIL heap-test: no heap interposer; run it with make heap-check\n");
    return 1;
  }

  grid_qmodel(PRIMA_NEWUOA);
  grid_qmodel(PRIMA_BOBYQA);
  grid_uobyqa();
  grid_lincoa();
  grid_cobyla();

  for (int a = 0; a < 5; a++) {
    printf("     %s: estimate / peak at least %.2f\n",
           zpr_solver_name((prima_algorithm_t) a), least_ratio[a]);
  }
  if (failures > 0) {
    printf("%d of %d run(s) peaked above the estimate or left bytes "
           "behind\n",
           failures, runs);
    return 1;
  }
  printf("all %d runs peaked at or below the estimate and freed what they "
         "allocated\n",
         runs);
  return 0;
}
