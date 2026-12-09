/*
 * zuprima's run layer (src/zpr_run.c), the part of the trampoline with no
 * R in it, driven from C (roadmap Stage 2). Prints one line per check, "ok"
 * or "FAIL", and exits with status 1 if any failed.
 *
 *  - A stop function ends the run at PRIMA's next callback, with status
 *    PRIMA_CALLBACK_TERMINATE, as zpr_eval.c's does after an R error or
 *    when the R callback returns TRUE; and it is given what PRIMA's
 *    callback reports, which zpr_eval.c passes to the R callback: the
 *    evaluations so far, the best point and its value, the iteration, and
 *    COBYLA's constraint values and violation there.
 *  - A run inside another's objective leaves the outer run as it was
 *    without it, and each run's record keeps its own warnings (D3, D16).
 *  - Each PRIMA warning site BOBYQA can reach fires for the input
 *    tests/testthat/test-warnings.R names, and not for the input just
 *    inside its limit, where zuprima's validation lets a run through; so
 *    do the sites the other solvers add (Stage 3): MAXFUN's least for
 *    each, LINCOA's zero gradients and infeasible start, and COBYLA's
 *    filter cut for memory.
 *  - COBYLA given f0 and nlconstr0, as zpr_eval.c gives them after its
 *    own evaluation at x0, runs as COBYLA evaluating x0 itself: the same
 *    x, f, constraint values, nf and status, with one call fewer; and the
 *    run layer reports the constraint values and violation at x.
 *  - zpr_bobyqa_start() is where PRIMA starts: on random problems, PRIMA's
 *    first evaluation from x0 is at zpr_bobyqa_start(x0), and from there
 *    PRIMA moves nothing and warns nothing.
 *  - The probe of how PRIMA's arithmetic is compiled answers 0 or -2^-60;
 *    with --no-fma, 0 (fixtures-check builds without contraction).
 *
 * alloc-failure.yaml does not sweep this program (design section 11):
 * PRIMA's Fortran cannot survive every failed allocation, and the gfortran
 * runtime ends the process when an automatic array cannot be had. zuprima
 * checks a run's memory before PRIMA starts instead (zpr_eval.c, D20), and
 * the sweep covers the trampoline.
 */
#include <float.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

#include "problems.h"
#include "zpr_run.h"

static int failures;

static void check(int ok, const char *what) {
  printf("%s %s\n", ok ? "ok  " : "FAIL", what);
  if (!ok) {
    failures++;
  }
}

/* --- Objectives ---------------------------------------------------------- */

typedef struct counted {
  int calls;
  int stop_after; /* stop() answers yes once calls reach it; 0: never */
  double first[8];
} counted;

static void counted_obj(const double x[], double *const f,
                        const void *data) {
  counted *c = (counted *) data;
  const zpr_run *run = zpr_run_current();

  if (c->calls == 0) {
    for (int i = 0; i < run->n && i < 8; i++) {
      c->first[i] = x[i];
    }
  }
  c->calls++;
  *f = zpr_chrosen(x, run->n);
}

static int counted_stop(void *data, const zpr_progress *progress) {
  const counted *c = data;

  (void) progress;
  return c->stop_after > 0 && c->calls >= c->stop_after;
}

static void init_run(zpr_run *run, int n, const double *x0, const double *xl,
                     const double *xu, double *x, counted *c) {
  memset(run, 0, sizeof *run);
  run->algorithm = PRIMA_BOBYQA;
  run->n = n;
  run->x0 = x0;
  run->xl = xl;
  run->xu = xu;
  run->calfun = counted_obj;
  run->data = c;
  run->stop = counted_stop;
  run->rhobeg = NAN;
  run->rhoend = NAN;
  run->ftarget = -INFINITY;
  run->ctol = sqrt(DBL_EPSILON); /* prima_init_options()'s, and R's */
  run->x = x;
}

/* --- Stop ---------------------------------------------------------------- */

static void test_stop(void) {
  double x0[3] = {-1, -1, -1}, x[3];
  counted c = {0, 10, {0}};
  zpr_run run;
  prima_rc_t rc;

  init_run(&run, 3, x0, NULL, NULL, x, &c);
  rc = zpr_run_minimize(&run);
  printf("     stopped after %d calls, nf %d, %d callbacks\n", c.calls,
         run.nf, run.callbacks);
  check(rc == PRIMA_RC_DFT && run.status == PRIMA_CALLBACK_TERMINATE &&
          run.stopped && !run.success,
        "stop: the run ends with PRIMA_CALLBACK_TERMINATE");
  /* BOBYQA's npt = 7 initial evaluations come before its first callback;
   * after that, one evaluation per iteration at most. */
  check(c.calls == run.nf && c.calls >= 10 && c.calls <= 11,
        "stop: no more than one evaluation after stop() says yes");
  check(zpr_run_current() == NULL && !zpr_prima_hooks_pushed(),
        "stop: no run or record is current afterwards");
}

/* --- Progress ------------------------------------------------------------ */

/* What each solver's callbacks report, against what its objective saw: nf
 * the calls so far, tr 0 then 1 more each time, f the least value so far
 * (COBYLA: a value it returned, with the constraint value there, as COBYLA
 * reports its best vertex by merit, not by value alone), x where it was
 * returned (up to rounding: the solvers other than COBYLA rebuild x from a
 * base point and a displacement). */
typedef struct watched {
  int n;
  int calls;
  int log_n;
  double log_f[400];
  double log_c[400];
  double log_x[400][3];
  int reports;
  int bad_nf, bad_tr, bad_f, bad_x, bad_c, bad_n;
} watched;

static void watched_log(watched *w, const double x[], double f, double c) {
  if (w->log_n < 400) {
    w->log_f[w->log_n] = f;
    w->log_c[w->log_n] = c;
    for (int i = 0; i < w->n; i++) {
      w->log_x[w->log_n][i] = x[i];
    }
    w->log_n++;
  }
}

static void watched_obj(const double x[], double *const f,
                        const void *data) {
  watched *w = (watched *) data;

  w->calls++;
  *f = zpr_chrosen(x, w->n);
  watched_log(w, x, *f, 0);
}

static void watched_objcon(const double x[], double *const f,
                           double constr[], const void *data) {
  watched *w = (watched *) data;

  w->calls++;
  *f = zpr_chrosen(x, w->n);
  constr[0] = zpr_ball(x, w->n);
  watched_log(w, x, *f, constr[0]);
}

static int watched_stop(void *data, const zpr_progress *p) {
  watched *w = data;
  int at = -1;
  double least = INFINITY;

  if (p->nf != w->calls) {
    w->bad_nf++;
  }
  if (p->tr != w->reports) {
    w->bad_tr++;
  }
  for (int k = 0; k < w->log_n && k < p->nf; k++) {
    if (w->log_f[k] < least) {
      least = w->log_f[k];
    }
    if (w->log_f[k] == p->f && at < 0) {
      at = k;
    }
  }
  if (at < 0 || (p->m_nlcon == 0 && p->f != least)) {
    w->bad_f++;
  } else {
    for (int i = 0; i < p->n; i++) {
      double xi = w->log_x[at][i];

      if (fabs(p->x[i] - xi) > 1e-14 * (1 + fabs(xi))) {
        w->bad_x++;
      }
    }
    if (p->m_nlcon == 1 ? p->nlconstr[0] != w->log_c[at] ||
                              p->cstrv != fmax(0, w->log_c[at])
                        : p->cstrv != 0) {
      w->bad_c++;
    }
  }
  if (p->n != w->n) {
    w->bad_n++;
  }
  w->reports++;
  return 0;
}

static void test_progress(void) {
  static const prima_algorithm_t solvers[] = {
    PRIMA_UOBYQA, PRIMA_NEWUOA, PRIMA_BOBYQA, PRIMA_LINCOA, PRIMA_COBYLA};
  double x0[3] = {-1.2, 1, 0.5}, xl[3] = {-2, -2, -2}, xu[3] = {2, 2, 2};
  double x[3], nlconstr[1];
  char what[160];

  for (size_t k = 0; k < sizeof solvers / sizeof solvers[0]; k++) {
    static watched w;
    zpr_run run;
    int cobyla = solvers[k] == PRIMA_COBYLA;

    memset(&w, 0, sizeof w);
    w.n = 3;
    init_run(&run, 3, x0, NULL, NULL, x, NULL);
    run.algorithm = solvers[k];
    if (solvers[k] == PRIMA_BOBYQA) {
      run.xl = xl;
      run.xu = xu;
    }
    run.data = &w;
    run.stop = watched_stop;
    run.maxfun = 300;
    if (cobyla) {
      run.calfun = NULL;
      run.calcfc = watched_objcon;
      run.m_nlcon = 1;
      run.nlconstr = nlconstr;
    } else {
      run.calfun = watched_obj;
    }
    zpr_run_minimize(&run);
    printf("     %s: %d reports over %d evaluations\n",
           zpr_solver_name(solvers[k]), w.reports, w.calls);
    snprintf(what, sizeof what,
             "progress, %s: nf, tr and n as the run made them",
             zpr_solver_name(solvers[k]));
    check(w.reports > 2 && w.reports == run.callbacks && w.bad_nf == 0 &&
            w.bad_tr == 0 && w.bad_n == 0,
          what);
    snprintf(what, sizeof what,
             "progress, %s: x, f and the constraints at the best point",
             zpr_solver_name(solvers[k]));
    check(w.bad_f == 0 && w.bad_x == 0 && w.bad_c == 0, what);
  }
}

/* --- Nesting ------------------------------------------------------------- */

typedef struct nesting {
  counted outer;
  int nest_at;
  int current_ok;
  int inner_warnings;
  int inner_status;
} nesting;

/* An inner run that warns: RHOBEG is revised for rounding (preproc.f90's
 * warning at line 378), the case test-warnings.R raises in R. */
static int run_warning_inner(int *status) {
  double x0[1] = {1e6 + 0.2}, xl[1] = {1e6}, xu[1] = {1e6 + 1}, x[1];
  counted c = {0, 0, {0}};
  zpr_run run;

  init_run(&run, 1, x0, xl, xu, x, &c);
  run.rhobeg = 0.2;
  run.maxfun = 10;
  zpr_run_minimize(&run);
  *status = run.status;
  return run.record.warning_n;
}

static void nesting_obj(const double x[], double *const f,
                        const void *data) {
  nesting *t = (nesting *) data;
  const zpr_run *before = zpr_run_current();

  t->outer.calls++;
  if (t->outer.calls == t->nest_at) {
    t->inner_warnings = run_warning_inner(&t->inner_status);
    t->current_ok = zpr_run_current() == before && before != NULL;
  }
  *f = zpr_chrosen(x, 2);
}

static void test_nesting(void) {
  double x0[2] = {-1.2, 1}, xl[2] = {-2, -2}, xu[2] = {2, 2};
  double plain_x[2], nested_x[2];
  nesting plain = {{0, 0, {0}}, 0, 0, 0, 0};
  nesting nested = {{0, 0, {0}}, 5, 0, 0, 0};
  zpr_run a, b;

  init_run(&a, 2, x0, xl, xu, plain_x, NULL);
  a.calfun = nesting_obj;
  a.data = &plain;
  a.stop = NULL;
  zpr_run_minimize(&a);
  init_run(&b, 2, x0, xl, xu, nested_x, NULL);
  b.calfun = nesting_obj;
  b.data = &nested;
  b.stop = NULL;
  zpr_run_minimize(&b);

  check(nested.current_ok,
        "nesting: the outer run is current again after the inner one");
  check(zpr_run_current() == NULL && !zpr_prima_hooks_pushed(),
        "nesting: no run or record is current afterwards");
  printf("     inner status %d\n", nested.inner_status);
  check(nested.inner_warnings == 1,
        "nesting: the inner run's record holds its warning");
  check(b.record.warning_n == 0 && a.record.warning_n == 0,
        "nesting: the outer run's record holds none");
  check(b.x[0] == a.x[0] && b.x[1] == a.x[1] && b.f == a.f && b.nf == a.nf &&
          b.callbacks == a.callbacks && b.status == a.status,
        "nesting: the outer run is as without the inner one");
}

/* --- PRIMA's warning sites ----------------------------------------------- */

typedef struct site {
  const char *name;   /* preproc.f90 or bobyqa.f90 and the line */
  const char *expect; /* the start of the message, after "BOBYQA: " */
  int n;
  double x0[2], xl[2], xu[2]; /* xl[0] > xu[0]: no bounds */
  double rhobeg, rhoend;
  int maxfun, npt;
} site;

/* Each site twice: the input that triggers it, then the input just inside
 * its limit, which must give no warning at all. */
static const site sites[] = {
  {"preproc.f90:177", "Invalid MAXFUN", 2, {0, 0}, {1, 0}, {0, 0},
   NAN, NAN, 4, 4},
  {"preproc.f90:177", NULL, 2, {0, 0}, {1, 0}, {0, 0}, NAN, NAN, 5, 4},
  {"preproc.f90:200", "Invalid NPT", 2, {0, 0}, {1, 0}, {0, 0},
   NAN, NAN, 0, 3},
  {"preproc.f90:200", NULL, 2, {0, 0}, {1, 0}, {0, 0}, NAN, NAN, 0, 4},
  {"preproc.f90:200", "Invalid NPT", 2, {0, 0}, {1, 0}, {0, 0},
   NAN, NAN, 0, 7},
  {"preproc.f90:200", NULL, 2, {0, 0}, {1, 0}, {0, 0}, NAN, NAN, 0, 6},
  {"preproc.f90:306", "Invalid RHOBEG", 2, {0.5, 0.5}, {0, 0}, {1, 1},
   0.5000000000000001, NAN, 0, 0},
  {"preproc.f90:306", NULL, 2, {0.5, 0.5}, {0, 0}, {1, 1}, 0.5, NAN, 0, 0},
  {"preproc.f90:320", "Invalid RHOBEG", 2, {0, 0}, {1, 0}, {0, 0},
   -0.1, NAN, 0, 0},
  {"preproc.f90:326", "Invalid RHOEND", 2, {0, 0}, {1, 0}, {0, 0},
   0.1, 0.10000000000000002, 0, 0},
  {"preproc.f90:326", NULL, 2, {0, 0}, {1, 0}, {0, 0}, 0.1, 0.1, 0, 0},
  {"preproc.f90:362", "X0 is revised", 2, {0.1, 0.8}, {0, 0}, {1, 1},
   0.25, NAN, 0, 0},
  {"preproc.f90:362", NULL, 2, {0, 0.75}, {0, 0}, {1, 1}, 0.25, NAN, 0, 0},
  {"preproc.f90:378", "RHOBEG is revised", 1, {1e6 + 0.2}, {1e6}, {1e6 + 1},
   0.2, NAN, 0, 0},
  {"preproc.f90:378", NULL, 1, {1e6 + 0.25}, {1e6}, {1e6 + 1},
   0.25, NAN, 0, 0},
  {"bobyqa.f90:311", "There is no space", 2, {0, 1}, {-1, 1}, {1, 1},
   NAN, NAN, 0, 0},
  /* With the default RHOBEG zuprima passes, min(1, MINVAL(XU - XL) / 4)
   * but at least EPS: left to BOBYQA, it would be 1, and too large. */
  {"bobyqa.f90:311", NULL, 2, {0, 1}, {-1, 1}, {1, 1 + 2 * ZPR_EPS},
   ZPR_EPS, 0, 0, 0},
};

static void test_sites(void) {
  for (size_t i = 0; i < sizeof sites / sizeof sites[0]; i++) {
    const site *s = &sites[i];
    int bounded = s->xl[0] <= s->xu[0];
    double x[2];
    counted c = {0, 0, {0}};
    zpr_run run;
    char what[160];
    const char *text;
    int ok;

    init_run(&run, s->n, s->x0, bounded ? s->xl : NULL,
             bounded ? s->xu : NULL, x, &c);
    run.rhobeg = s->rhobeg;
    run.rhoend = s->rhoend;
    run.maxfun = s->maxfun;
    run.npt = s->npt;
    run.stop = NULL;
    zpr_run_minimize(&run);
    text = run.record.warning_text[0];
    if (s->expect != NULL) {
      /* An input past one limit can trip a second site after the first
       * (an invalid RHOBEG is then also "revised"); the first is its own. */
      ok = run.record.warning_n >= 1 &&
           strncmp(text, "BOBYQA: ", 8) == 0 &&
           strncmp(text + 8, s->expect, strlen(s->expect)) == 0;
      snprintf(what, sizeof what, "site %s: \"%s\" for its input",
               s->name, s->expect);
    } else {
      ok = run.record.warning_n == 0 && run.record.errstop_n == 0;
      snprintf(what, sizeof what, "site %s: no warning just inside", s->name);
    }
    if (!ok) {
      for (int w = 0; w < zpr_prima_record_kept(&run.record); w++) {
        printf("     warning %d: %s\n", w + 1, run.record.warning_text[w]);
      }
    }
    check(ok, what);
  }
}

/* CTOL (preproc.f90:396) is LINCOA's and COBYLA's, not BOBYQA's, and
 * preproc.f90 warns only for COBYLA, the one solver that tells it whether
 * the problem is constrained; LINCOA replaces a negative CTOL silently.
 * zuprima refuses one in prima_control(), for every solver. */
static void rosen2_c(const double x[], double *const f, double constr[],
                     const void *data) {
  (void) data;
  (void) constr;
  *f = zpr_chrosen(x, 2);
}

static void test_ctol_site(void) {
  for (int negative = 1; negative >= 0; negative--) {
    double x0[2] = {0, 0}, a[2] = {1, 1}, b[1] = {10};
    zpr_prima_record rec, *outer;
    prima_problem_t problem;
    prima_options_t options;
    prima_result_t result;

    prima_init_problem(&problem, 2);
    problem.x0 = x0;
    problem.calcfc = rosen2_c;
    problem.m_ineq = 1;
    problem.Aineq = a;
    problem.bineq = b;
    prima_init_options(&options);
    options.ctol = negative ? -1e-8 : 0;
    options.maxfun = 10;
    outer = zpr_prima_hooks_push(&rec);
    prima_minimize(PRIMA_COBYLA, problem, options, &result);
    zpr_prima_hooks_pop(outer);
    prima_free_result(&result);
    for (int w = 0; w < zpr_prima_record_kept(&rec); w++) {
      printf("     warning %d: %s\n", w + 1, rec.warning_text[w]);
    }
    if (negative) {
      check(rec.warning_n == 1 &&
              strncmp(rec.warning_text[0], "COBYLA: Invalid CTOL", 20) == 0,
            "site preproc.f90:396: \"Invalid CTOL\" for its input (COBYLA)");
    } else {
      check(rec.warning_n == 0, "site preproc.f90:396: no warning at 0");
    }
  }
}

/* --- The other solvers' warning sites ----------------------------------- */

/* COBYLA's constraints, for the sites and the differential pair: data is
 * a counted whose calls this counts; constr gets m values, all -1 (the
 * filter site) or, for m = 1, the ball. */
typedef struct cobyla_data {
  int calls;
  int m;
} cobyla_data;

static void cobyla_objcon(const double x[], double *const f, double constr[],
                          const void *data) {
  cobyla_data *d = (cobyla_data *) data;
  const zpr_run *run = zpr_run_current();

  d->calls++;
  *f = zpr_chrosen(x, run->n);
  if (d->m == 1) {
    constr[0] = zpr_ball(x, run->n);
  } else {
    for (int i = 0; i < d->m; i++) {
      constr[i] = -1;
    }
  }
}

/* One run of a solver for a site: the record's warnings, checked as
 * test_sites() checks BOBYQA's. */
static void check_site(const zpr_run *run, const char *name,
                       const char *solver, const char *expect) {
  const char *text = run->record.warning_text[0];
  size_t len = strlen(solver);
  char what[200];
  int ok;

  if (expect != NULL) {
    ok = run->record.warning_n >= 1 && strncmp(text, solver, len) == 0 &&
         strncmp(text + len, ": ", 2) == 0 &&
         strncmp(text + len + 2, expect, strlen(expect)) == 0;
    snprintf(what, sizeof what, "site %s: \"%s\" for its input (%s)", name,
             expect, solver);
  } else {
    ok = run->record.warning_n == 0 && run->record.errstop_n == 0;
    snprintf(what, sizeof what, "site %s: no warning just inside (%s)", name,
             solver);
  }
  if (!ok) {
    for (int w = 0; w < zpr_prima_record_kept(&run->record); w++) {
      printf("     warning %d: %s\n", w + 1, run->record.warning_text[w]);
    }
  }
  check(ok, what);
}

/* preproc.f90:177, each solver's least MAXFUN for n = 2: UOBYQA's
 * (n + 1)(n + 2) / 2 + 1 = 7, COBYLA's n + 2 = 4, NEWUOA's and LINCOA's
 * n + 3 = 5. R refuses one less (tests/testthat/test-warnings.R). */
static void test_maxfun_sites(void) {
  static const struct {
    prima_algorithm_t algorithm;
    int least;
  } solvers[] = {{PRIMA_UOBYQA, 7},
                 {PRIMA_NEWUOA, 5},
                 {PRIMA_LINCOA, 5},
                 {PRIMA_COBYLA, 4}};

  for (size_t i = 0; i < sizeof solvers / sizeof solvers[0]; i++) {
    for (int maxfun = solvers[i].least - 1; maxfun <= solvers[i].least;
         maxfun++) {
      double x0[2] = {0, 0}, x[2];
      char solver[8];
      counted c = {0, 0, {0}};
      cobyla_data d = {0, 0};
      zpr_run run;

      init_run(&run, 2, x0, NULL, NULL, x, &c);
      run.algorithm = solvers[i].algorithm;
      run.stop = NULL;
      run.maxfun = maxfun;
      if (run.algorithm == PRIMA_COBYLA) {
        run.calfun = NULL;
        run.calcfc = cobyla_objcon;
        run.data = &d;
      }
      zpr_run_minimize(&run);
      snprintf(solver, sizeof solver, "%s", zpr_solver_name(run.algorithm));
      for (char *p = solver; *p != '\0'; p++) {
        *p = (char) (*p - 'a' + 'A');
      }
      check_site(&run, "preproc.f90:177", solver,
                 maxfun < solvers[i].least ? "Invalid MAXFUN" : NULL);
    }
  }
}

/* lincoa.f90:718, a linear constraint whose gradient is zero, as LINCOA
 * computes its norm, SQRT(SUM(A**2)): a row of 1e-170 squares to 0 and is
 * zero; a row of 1e-160 squares to a subnormal and is not. R refuses the
 * first and lets the second through (test-constraints.R). lincoa.f90:768,
 * a starting point outside the constraints by more than 1e-6 rhoend: R
 * lets it through and passes the warning on (test-warnings.R). */
static void test_lincoa_sites(void) {
  static const struct {
    const char *name;
    const char *expect;
    double a1, b, x0;
  } cases[] = {
    {"lincoa.f90:718", "Some linear constraints have zero gradients", 1e-170,
     1, 0},
    {"lincoa.f90:718", NULL, 1e-160, 1, 0},
    {"lincoa.f90:768", "The starting point is infeasible", 1, 1, 1},
    {"lincoa.f90:768", NULL, 1, 2, 1},
  };

  for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++) {
    double x0[2] = {cases[i].x0, cases[i].x0}, x[2];
    double a[2] = {cases[i].a1, cases[i].a1 == 1 ? 1 : 0}, b[1] = {cases[i].b};
    counted c = {0, 0, {0}};
    zpr_run run;

    init_run(&run, 2, x0, NULL, NULL, x, &c);
    run.algorithm = PRIMA_LINCOA;
    run.stop = NULL;
    run.maxfun = 20;
    run.m_ineq = 1;
    run.a_ineq = a;
    run.b_ineq = b;
    zpr_run_minimize(&run);
    check_site(&run, cases[i].name, "LINCOA", cases[i].expect);
  }
}

/* preproc.f90:236, COBYLA's filter cut for memory: it keeps (m + n + 2)
 * doubles per filter entry, and at most MAXHISTMEM = 3e8 bytes, so for
 * n = 1 and MAXFUN at least the default filter size of 2000, m = 18748
 * cuts it to 1999 and m = 18747 does not. FTARGET = Inf ends each run at
 * x0, which satisfies every constraint.
 *
 * cobylb.f90's filter, CONFILT(M, MIN(MAXFILT, MAXFUN)), is an automatic
 * array, about 300 MB here: flang would put it on the stack, and the
 * Makefile gives flang -mmlir -fdynamic-heap-array, as configure does R's
 * build (design D19, #18). */
static void test_cobyla_filter_site(void) {
  for (int m = 18748; m >= 18747; m--) {
    double x0[1] = {0}, x[1];
    cobyla_data d = {0, m};
    zpr_run run;

    init_run(&run, 1, x0, NULL, NULL, x, NULL);
    run.algorithm = PRIMA_COBYLA;
    run.calfun = NULL;
    run.calcfc = cobyla_objcon;
    run.data = &d;
    run.stop = NULL;
    run.m_nlcon = m;
    run.maxfun = 2000;
    run.ftarget = INFINITY;
    zpr_run_minimize(&run);
    check_site(&run, "preproc.f90:236", "COBYLA",
               m == 18748 ? "MAXFILT is reduced from 2000 to 1999" : NULL);
  }
}

/* --- COBYLA's first evaluation ------------------------------------------ */

/* The ball problem of the fixtures, n = 6 from (-1, ..., -1), with bounds,
 * a linear inequality and an equality, run twice: once as COBYLA evaluates
 * x0 itself, once given f0 and nlconstr0 as zpr_minimize() gives them.
 * With MAXFUN 8 the run ends outside the ball; with 300, inside. */
static void test_cobyla_first(int maxfun) {
  enum { N = 6 };
  double x0[N], xl[N], xu[N], a_ineq[N], b_ineq[1] = {3};
  double a_eq[N] = {1, -1, 0, 0, 0, 0}, b_eq[1] = {0};
  double x[2][N], nlconstr[2][1], c0[1], viol = 0, sum = 0;
  cobyla_data d[2] = {{0, 1}, {0, 1}};
  zpr_run run[2];
  char what[160];
  int same = 1;

  for (int i = 0; i < N; i++) {
    x0[i] = -1;
    xl[i] = -2;
    xu[i] = 2;
    a_ineq[i] = 1;
  }
  for (int k = 0; k < 2; k++) {
    init_run(&run[k], N, x0, xl, xu, x[k], NULL);
    run[k].algorithm = PRIMA_COBYLA;
    run[k].calfun = NULL;
    run[k].calcfc = cobyla_objcon;
    run[k].data = &d[k];
    run[k].stop = NULL;
    run[k].m_ineq = 1;
    run[k].a_ineq = a_ineq;
    run[k].b_ineq = b_ineq;
    run[k].m_eq = 1;
    run[k].a_eq = a_eq;
    run[k].b_eq = b_eq;
    run[k].m_nlcon = 1;
    run[k].nlconstr = nlconstr[k];
    run[k].rhobeg = 0.1;
    run[k].rhoend = 1e-6;
    run[k].maxfun = maxfun;
  }
  c0[0] = zpr_ball(x0, N);
  run[1].f0 = zpr_chrosen(x0, N);
  run[1].nlconstr0 = c0;
  for (int k = 0; k < 2; k++) {
    zpr_run_minimize(&run[k]);
  }
  printf("     COBYLA, maxfun %d: status %d, nf %d, f %a, cstrv %a\n", maxfun,
         run[0].status, run[0].nf, run[0].f, run[0].cstrv);
  for (int i = 0; i < N; i++) {
    same = same && memcmp(&x[0][i], &x[1][i], sizeof(double)) == 0;
  }
  same = same && memcmp(&run[0].f, &run[1].f, sizeof(double)) == 0 &&
         memcmp(&run[0].cstrv, &run[1].cstrv, sizeof(double)) == 0 &&
         memcmp(nlconstr[0], nlconstr[1], sizeof(double)) == 0 &&
         run[0].nf == run[1].nf && run[0].status == run[1].status &&
         run[0].record.warning_n == 0 && run[1].record.warning_n == 0;
  snprintf(what, sizeof what,
           "cobyla first, maxfun %d: f0 and nlconstr0 give the same run, "
           "bit for bit", maxfun);
  check(same, what);
  snprintf(what, sizeof what,
           "cobyla first, maxfun %d: given them, COBYLA evaluates x0 no "
           "more, and counts it", maxfun);
  check(d[0].calls == run[0].nf && d[1].calls == run[1].nf - 1, what);

  /* What the run layer reports, against x: COBYLA's violation is the
   * largest of 0, the bounds', A_ineq x - b_ineq, |A_eq x - b_eq| and the
   * nonlinear values, none of them normalised. */
  for (int i = 0; i < N; i++) {
    viol = fmax(viol, fmax(xl[i] - x[0][i], x[0][i] - xu[i]));
    sum = sum + x[0][i];
  }
  viol = fmax(viol, fabs(x[0][0] - x[0][1]));
  viol = fmax(viol, sum - 3);
  viol = fmax(viol, nlconstr[0][0]);
  snprintf(what, sizeof what,
           "cobyla first, maxfun %d: the run reports f and nlconstr at x",
           maxfun);
  check(nlconstr[0][0] == zpr_ball(x[0], N) &&
          run[0].f == zpr_chrosen(x[0], N),
        what);
  snprintf(what, sizeof what,
           "cobyla first, maxfun %d: the run reports the violation at x",
           maxfun);
  check(fabs(run[0].cstrv - viol) <= 1e-12 * (1 + viol) &&
          (maxfun > 8 || run[0].cstrv > 0.1),
        what);
}

/* --- Where BOBYQA starts -------------------------------------------------- */

/* A small LCG, so the problems are the same on every platform. */
static unsigned long long lcg_state = 20261209ULL;

static double uniform(void) {
  lcg_state = lcg_state * 6364136223846793005ULL + 1442695040888963407ULL;
  return (double) (lcg_state >> 11) / 9007199254740992.0;
}

static void test_start(void) {
  int checked = 0, moved = 0, first_ok = 0, quiet_ok = 0;

  for (int k = 0; k < 400; k++) {
    int n = 1 + (int) (uniform() * 3);
    double scale = pow(10.0, floor(uniform() * 10) - 3);
    double xl[3], xu[3], x0[3], start[3], x[3], rhobeg = INFINITY;
    counted raw = {0, 0, {0}}, fixed = {0, 0, {0}};
    zpr_run run;
    int same = 1;

    for (int i = 0; i < n; i++) {
      xl[i] = (uniform() * 3 - 2) * scale;
      xu[i] = xl[i] + (0.01 + uniform() * 3) * scale;
      rhobeg = fmin(rhobeg, xu[i] - xl[i]);
    }
    if (uniform() < 0.25) {
      /* A few rounding errors of the bounds, where PRIMA's last step, onto
       * a bound x0 "essentially equals", matters. */
      double big = 1;

      for (int i = 0; i < n; i++) {
        big = fmax(big, fmax(fabs(xl[i]), fabs(xu[i])));
      }
      rhobeg = big * ZPR_EPS * ldexp(1, (int) (uniform() * 4) - 1);
    } else {
      rhobeg = rhobeg / 2 * uniform();
    }
    for (int i = 0; i < n; i++) {
      /* On a bound, or rhobeg / 2 or rhobeg from it, give or take one or
       * two rounding errors; inside the bounds or at most just outside. */
      double offset = floor(uniform() * 3) / 2 * rhobeg;
      double wiggle = (floor(uniform() * 5) - 2) * ZPR_EPS;
      double base = uniform() < 0.5 ? xl[i] + offset : xu[i] - offset;

      x0[i] = base * (1 + wiggle);
      x0[i] = fmax(xl[i], fmin(xu[i], x0[i]));
      start[i] = zpr_bobyqa_start(x0[i], xl[i], xu[i], rhobeg);
      same = same && start[i] == x0[i];
    }
    moved += !same;

    init_run(&run, n, x0, xl, xu, x, &raw);
    run.rhobeg = rhobeg;
    run.rhoend = 0;
    run.maxfun = n + 3;
    run.stop = NULL;
    zpr_run_minimize(&run);
    first_ok += memcmp(raw.first, start, (size_t) n * sizeof(double)) == 0;

    init_run(&run, n, start, xl, xu, x, &fixed);
    run.rhobeg = rhobeg;
    run.rhoend = 0;
    run.maxfun = n + 3;
    run.stop = NULL;
    zpr_run_minimize(&run);
    for (int w = 0; w < zpr_prima_record_kept(&run.record); w++) {
      if (strstr(run.record.warning_text[w], "X0 is revised") != NULL) {
        quiet_ok--;
      }
    }
    quiet_ok += memcmp(fixed.first, start, (size_t) n * sizeof(double)) == 0;
    checked++;
  }
  printf("     %d problems, %d with x0 moved\n", checked, moved);
  check(first_ok == checked,
        "start: PRIMA's first evaluation from x0 is at zpr_bobyqa_start(x0)");
  check(quiet_ok == checked,
        "start: from zpr_bobyqa_start(x0), PRIMA moves nothing and warns nothing");
  check(moved > checked / 4, "start: the problems move x0 often enough");
}

/* --- The arithmetic probe ------------------------------------------------ */

static void test_probe(int no_fma) {
  double a = 1 + ldexp(1, -30), b = 1 - ldexp(1, -30), c = -1, r = 1;
  char version[256];
  int nchar = 0;

  zpr_probe_fma(&a, &b, &c, &r);
  zpr_probe_compiler(version, (int) sizeof version - 1, &nchar);
  version[nchar > 0 ? nchar : 0] = '\0';
  printf("     %s; a * b + c = %a\n", version, r);
  check(nchar > 0, "probe: the compiler names itself");
  check(r == 0 || r == -ldexp(1, -60), "probe: a * b + c is 0 or -2^-60");
  if (no_fma) {
    check(r == 0, "probe: no fused multiply-add in this build");
  }
}

int main(int argc, char **argv) {
  int no_fma = argc > 1 && strcmp(argv[1], "--no-fma") == 0;

  test_stop();
  test_progress();
  test_nesting();
  test_sites();
  test_ctol_site();
  test_maxfun_sites();
  test_lincoa_sites();
  test_cobyla_filter_site();
  test_cobyla_first(8);
  test_cobyla_first(300);
  test_start();
  test_probe(no_fma);
  if (failures > 0) {
    printf("%d check(s) failed\n", failures);
    return 1;
  }
  printf("all checks passed\n");
  return 0;
}
