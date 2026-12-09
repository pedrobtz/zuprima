/*
 * zuprima's run layer (src/zpr_run.c), the part of the trampoline with no
 * R in it, driven from C (roadmap Stage 2). Prints one line per check, "ok"
 * or "FAIL", and exits with status 1 if any failed.
 *
 *  - A stop function ends the run at PRIMA's next callback, with status
 *    PRIMA_CALLBACK_TERMINATE, as zpr_eval.c's does after an R error.
 *  - A run inside another's objective leaves the outer run as it was
 *    without it, and each run's record keeps its own warnings (D3, D16).
 *  - Each PRIMA warning site BOBYQA can reach fires for the input
 *    tests/testthat/test-warnings.R names, and not for the input just
 *    inside its limit, where zuprima's validation lets a run through.
 *  - zpr_bobyqa_start() is where PRIMA starts: on random problems, PRIMA's
 *    first evaluation from x0 is at zpr_bobyqa_start(x0), and from there
 *    PRIMA moves nothing and warns nothing.
 *  - The probe of how PRIMA's arithmetic is compiled answers 0 or -2^-60;
 *    with --no-fma, 0 (fixtures-check builds without contraction).
 *
 * With --alloc, the workload of alloc-failure.yaml instead: three short
 * runs, each of which must either succeed with the right answer or say
 * "cannot allocate" (PRIMA_MEMORY_ALLOCATION_FAILS) and exit 1. With
 * --startup, nothing: alloc-failure.yaml's baseline, which counts the
 * allocations made before main() so that the sweep starts after them.
 */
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

static int counted_stop(void *data) {
  const counted *c = data;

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

/* --- The alloc-failure workload ----------------------------------------- */

static int alloc_workload(void) {
  for (int n = 2; n <= 4; n++) {
    double x0[4] = {-1, -1, -1, -1}, xl[4] = {-2, -2, -2, -2};
    double xu[4] = {2, 2, 2, 2}, x[4];
    counted c = {0, 0, {0}};
    zpr_run run;
    prima_rc_t rc;

    init_run(&run, n, x0, n == 3 ? NULL : xl, n == 3 ? NULL : xu, x, &c);
    run.stop = NULL;
    run.maxfun = 30;
    rc = zpr_run_minimize(&run);
    if (rc == PRIMA_MEMORY_ALLOCATION_FAILS) {
      printf("run-test: cannot allocate PRIMA's result\n");
      return 1;
    }
    if (rc != PRIMA_RC_DFT || run.status != PRIMA_MAXFUN_REACHED ||
        run.nf != 30 || c.calls != 30 || run.record.errstop_n != 0 ||
        !(run.f < zpr_chrosen(x0, n))) {
      printf("FAIL run-test: n = %d ended with rc %d, status %d, nf %d, "
             "%d calls, %d errstops\n",
             n, rc, run.status, run.nf, c.calls, run.record.errstop_n);
      return 1;
    }
  }
  printf("all runs finished\n");
  return 0;
}

int main(int argc, char **argv) {
  int no_fma = argc > 1 && strcmp(argv[1], "--no-fma") == 0;

  if (argc > 1 && strcmp(argv[1], "--startup") == 0) {
    return 0;
  }
  if (argc > 1 && strcmp(argv[1], "--alloc") == 0) {
    return alloc_workload();
  }

  test_stop();
  test_nesting();
  test_sites();
  test_ctol_site();
  test_start();
  test_probe(no_fma);
  if (failures > 0) {
    printf("%d check(s) failed\n", failures);
    return 1;
  }
  printf("all checks passed\n");
  return 0;
}
