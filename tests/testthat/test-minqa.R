# The minqa front ends, bobyqa(), newuoa() and uobyqa() (design section 5,
# D23): minqa's own examples against minqa and the known minimum, minqa's
# settings, the ierr table one row at a time, and the refusals.

test_that(
  "minqa's examples reach minqa's optimum, with minqa's fields",
  quick_expectations({
    # Each help page's first example: Rosenbrock from (1, 2), minimum 0 at
    # (1, 1); bobyqa() inside [0, 4]^2.
    for (method in minqa_methods) {
      ours <- front_end(method, c(1, 2), fr)
      expect_minqa_shape(ours, 2)
      expect_identical(ours$ierr, 0L, label = method)
      # minqa's default rhoend: 1e-6 * rhobeg, rhobeg 0.2 * max(abs(par)).
      rhoend <- 1e-6 * 0.4
      expect_optimum(ours$par, ours$fval, c(1, 1), 0, rhoend)
      skip_if_not_installed("minqa")
      theirs <- switch(
        method,
        bobyqa = minqa::bobyqa(c(1, 2), fr, lower = c(0, 0), upper = c(4, 4)),
        newuoa = minqa::newuoa(c(1, 2), fr),
        uobyqa = minqa::uobyqa(c(1, 2), fr)
      )
      expect_named(ours, names(theirs))
      expect_identical(theirs$ierr, ours$ierr, label = method)
      expect_optimum(ours$par, ours$fval, theirs$par, theirs$fval, rhoend)
    }
  })
)

test_that(
  "minqa's maxfun = 50 examples stop at 50 evaluations with ierr 1",
  quick_expectations({
    for (method in minqa_methods) {
      ours <- front_end(method, c(1, 2), fr, control = list(maxfun = 50))
      expect_minqa_shape(ours, 2)
      expect_identical(ours$feval, 50L, label = method)
      expect_identical(ours$ierr, 1L, label = method)
      # fval is fn at an evaluated point, which par equals to rounding, not
      # always bit for bit (#11, D28): on builds that fuse multiply-adds
      # BOBYQA's par here is an ulp from the point it evaluated.
      traced <- explicit_run(
        method,
        c(1, 2),
        fr,
        list(rhobeg = 0.4, rhoend = 4e-7, maxfun = 50, npt = 4),
        lower = if (method == "bobyqa") c(0, 0),
        upper = if (method == "bobyqa") c(4, 4),
        history = TRUE
      )
      expect_identical(ours$par, unname(traced$x), label = method)
      expect_identical(ours$fval, traced$value, label = method)
      expect_value_evaluated(traced, label = method)
      skip_if_not_installed("minqa")
      theirs <- switch(
        method,
        bobyqa = minqa::bobyqa(
          c(1, 2),
          fr,
          lower = c(0, 0),
          upper = c(4, 4),
          control = list(maxfun = 50)
        ),
        newuoa = minqa::newuoa(c(1, 2), fr, control = list(maxfun = 50)),
        uobyqa = minqa::uobyqa(c(1, 2), fr, control = list(maxfun = 50))
      )
      expect_identical(theirs$feval, ours$feval, label = method)
      expect_equal(theirs$ierr, ours$ierr, label = method)
    }
  })
)

test_that(
  "minqa's npt = 1 examples run, npt raised to n + 2 as minqa does",
  quick_expectations({
    for (method in c("bobyqa", "newuoa")) {
      ours <- front_end(method, c(2, 2), fr, control = list(npt = 1))
      expect_identical(ours$ierr, 0L, label = method)
      expect_optimum(ours$par, ours$fval, c(1, 1), 0, 1e-6 * 0.4)
      # The same run as npt = n + 2, minqa's least.
      expect_identical(
        ours,
        front_end(method, c(2, 2), fr, control = list(npt = 4)),
        label = method
      )
      skip_if_not_installed("minqa")
      theirs <- switch(
        method,
        bobyqa = minqa::bobyqa(
          c(2, 2),
          fr,
          lower = c(0, 0),
          upper = c(4, 4),
          control = list(npt = 1)
        ),
        newuoa = minqa::newuoa(c(2, 2), fr, control = list(npt = 1))
      )
      expect_optimum(ours$par, ours$fval, theirs$par, theirs$fval, 1e-6 * 0.4)
    }
  })
)

test_that(
  "minqa's tight-bounds example runs with rhobeg a fifth of the width",
  quick_expectations({
    # minqa cuts rhobeg to 0.2 * min(upper - lower), 2e-8 here, and warns;
    # zuprima cuts its default silently, and takes rhoend from the rhobeg it
    # uses (D23). The minimum on the edge x2 = 4 is near x1 = 2, f = 0.999.
    ours <- expect_silent(bobyqa(
      c(4, 4),
      fr,
      lower = c(0, 3.9999999),
      upper = c(4, 4)
    ))
    width <- 4 - 3.9999999
    expect_identical(
      ours,
      {
        explicit <- explicit_run(
          "bobyqa",
          c(4, 4),
          fr,
          list(
            rhobeg = 0.2 * width,
            rhoend = 1e-6 * (0.2 * width),
            maxfun = 10000,
            npt = 4
          ),
          lower = c(0, 3.9999999),
          upper = c(4, 4)
        )
        list(
          par = explicit$x,
          fval = explicit$value,
          feval = explicit$evaluations,
          ierr = 0L,
          msg = explicit$message
        )
      }
    )
    # The constrained minimum, found without either solver (#11): with
    # x1^2 < x2 near it, f grows with x2, so x2 is at its lower bound, and
    # x1 is the root of df/dx1 = -400 x1 (x2 - x1^2) - 2 (1 - x1) near 2.
    edge <- 3.9999999
    x1 <- stats::uniroot(
      function(x1) -400 * x1 * (edge - x1^2) - 2 * (1 - x1),
      c(1.9, 2.1),
      tol = 1e-15
    )$root
    expect_identical(ours$ierr, 0L)
    expect_optimum(ours$par, ours$fval, c(x1, edge), fr(c(x1, edge)), 1e-12)
    skip_if_not_installed("minqa")
    expect_warning(
      theirs <- minqa::bobyqa(
        c(4, 4),
        fr,
        lower = c(0, 3.9999999),
        upper = c(4, 4)
      )
    )
    # minqa is no oracle here: where its Fortran fuses multiply-adds (macOS
    # arm64) it stops at f = 1.43 with ierr 3, "a trust region step failed
    # to reduce q"; elsewhere it reaches the minimum. zuprima reaches it on
    # both, so it is never worse than minqa.
    expect_lte(ours$fval, theirs$fval + 1e-12)
  })
)

test_that("expect_value_evaluated() finds the evaluation a value came from", {
  # #11: the oracle of the maxfun = 50 test, which must fail a value no
  # evaluation returned and a point further than rounding from it.
  result <- list(
    x = c(1, 2),
    value = 5,
    history = list(f = c(7, 5), x = rbind(c(0, 0), c(1, 2)))
  )
  expect_success(expect_value_evaluated(result))
  ulp <- result
  ulp$x[2] <- 2 + 2 * .Machine$double.eps
  expect_success(expect_value_evaluated(ulp))
  unevaluated <- result
  unevaluated$value <- 6
  expect_failure(expect_value_evaluated(unevaluated), "Inf >")
  moved <- result
  moved$x[2] <- 2 + 1e-12
  expect_failure(expect_value_evaluated(moved), "returning value")
})

test_that(
  "the default settings are minqa's",
  quick_expectations({
    # minqa's own commonArgs() is the oracle; each front end must run as
    # prima_minimize() does with those settings given.
    for (par in list(c(1, 2), c(-3, 0.5, 2), c(0.01, 0.02))) {
      settings <- minqa_settings(par)
      for (method in minqa_methods) {
        ours <- front_end(method, par, sphere, lower = -10, upper = 10)
        explicit <- explicit_run(
          method,
          par,
          sphere,
          settings,
          lower = if (method == "bobyqa") -10,
          upper = if (method == "bobyqa") 10
        )
        expect_same_run(ours, explicit, label = method)
      }
    }
  })
)

test_that(
  "the default maxfun is at least the least the solver takes (#55)",
  quick_expectations({
    # minqa's 10000, raised to UOBYQA's least, (n + 1)(n + 2) / 2 + 1, from
    # n = 140 (10012), and to NEWUOA's and BOBYQA's, npt + 1, for an npt
    # that needs it. 139 is the last n where 10000 is enough (9871).
    settings_maxfun <- function(method, n, given = list()) {
      zpr_minqa_settings(
        given,
        rep(1, n),
        list(lower = rep(-Inf, n), upper = rep(Inf, n)),
        method,
        NULL
      )$maxfun
    }
    expect_identical(settings_maxfun("uobyqa", 139), 10000L)
    expect_identical(settings_maxfun("uobyqa", 140), 10012L)
    expect_identical(settings_maxfun("uobyqa", 141), 10154L)
    for (method in c("newuoa", "bobyqa")) {
      expect_identical(
        settings_maxfun(method, 140, list(npt = 9999)),
        10000L,
        label = method
      )
      expect_identical(
        settings_maxfun(method, 140, list(npt = 10000)),
        10001L,
        label = method
      )
      expect_identical(
        settings_maxfun(method, 140, list(npt = 10011)),
        10012L,
        label = method
      )
    }
    # A maxfun given is kept, and below the least it is refused.
    expect_identical(
      settings_maxfun("uobyqa", 140, list(maxfun = 20000)),
      20000L
    )
    # The call itself runs at n = 140, up to the memory check, which a test
    # limit of 0 bytes refuses: no zuprima_invalid_argument before it. A
    # maxfun given below the least is refused before it.
    local_memory_limit(0)
    expect_refused(
      uobyqa(rep(1, 140), function(x) sum(x^2), control = list(maxfun = 10011))
    )
    for (n in c(139, 140)) {
      expect_s3_class(
        refusal(uobyqa(rep(1, n), function(x) sum(x^2))),
        "zuprima_cannot_allocate"
      )
    }
  })
)

test_that(
  "minqa_settings() fails, not skips, without minqa's commonArgs() (#57)",
  {
    expect_error(
      minqa_settings(c(1, 2), ns = new.env()),
      "minqa has no commonArgs()",
      fixed = TRUE
    )
    ns <- new.env()
    ns$commonArgs <- function(par, fn, ctrl, rho) {
      list(npt = 4L, rhobeg = 0.4, rhoend = 4e-7, maxfun = 10000L)
    }
    expect_identical(
      minqa_settings(c(1, 2), ns = ns),
      list(npt = 4L, rhobeg = 0.4, rhoend = 4e-7, maxfun = 10000L)
    )
  }
)

test_that(
  "npt, rhobeg, rhoend and maxfun reach prima_control()",
  quick_expectations({
    control <- list(npt = 6, rhobeg = 0.3, rhoend = 1e-5, maxfun = 300)
    par <- c(1, 2, 0.5)
    settings <- minqa_settings(par, control)
    expect_identical(
      settings,
      list(npt = 6L, rhobeg = 0.3, rhoend = 1e-5, maxfun = 300)
    )
    for (method in minqa_methods) {
      ours <- front_end(
        method,
        par,
        sphere,
        control = control,
        lower = -10,
        upper = 10
      )
      explicit <- explicit_run(
        method,
        par,
        sphere,
        settings,
        lower = if (method == "bobyqa") -10,
        upper = if (method == "bobyqa") 10
      )
      expect_same_run(ours, explicit, label = method)
    }
  })
)

test_that(
  "rhoend alone takes rhobeg's default; NA and NULL mean the default",
  quick_expectations({
    for (method in minqa_methods) {
      # NULL, for control or for one of its options, is the default too.
      expect_identical(
        front_end(method, c(1, 2), fr, control = NULL),
        front_end(method, c(1, 2), fr),
        label = method
      )
      expect_identical(
        front_end(
          method,
          c(1, 2),
          fr,
          control = list(
            npt = NULL,
            rhobeg = NULL,
            rhoend = NULL,
            maxfun = NULL
          )
        ),
        front_end(method, c(1, 2), fr),
        label = method
      )
      expect_identical(
        front_end(
          method,
          c(1, 2),
          fr,
          control = list(rhobeg = NA, rhoend = NA)
        ),
        front_end(method, c(1, 2), fr),
        label = method
      )
      expect_identical(
        front_end(method, c(1, 2), fr, control = list(rhoend = 1e-4)),
        front_end(
          method,
          c(1, 2),
          fr,
          control = list(rhobeg = 0.4, rhoend = 1e-4)
        ),
        label = method
      )
      # rhobeg alone: rhoend 1e-6 times it, as minqa.
      expect_identical(
        front_end(method, c(1, 2), fr, control = list(rhobeg = 0.1)),
        front_end(
          method,
          c(1, 2),
          fr,
          control = list(rhobeg = 0.1, rhoend = 1e-6 * 0.1)
        ),
        label = method
      )
    }
  })
)

test_that(
  "npt is kept between n + 2 and (n + 1)(n + 2) / 2, as minqa keeps it",
  quick_expectations({
    par <- c(1, 2, 0.5)
    for (method in c("bobyqa", "newuoa")) {
      run <- function(npt) {
        front_end(
          method,
          par,
          sphere,
          control = list(npt = npt),
          lower = -10,
          upper = 10
        )
      }
      # n = 3: from 5 to 10. minqa truncates what is left to an integer.
      expect_identical(run(4), run(5), label = method)
      expect_identical(run(-Inf), run(5), label = method)
      expect_identical(run(11), run(10), label = method)
      expect_identical(run(Inf), run(10), label = method)
      expect_identical(run(.Machine$integer.max + 1), run(10), label = method)
      expect_identical(run(7.9), run(7), label = method)
      expect_false(identical(run(5), run(6)), label = method)
      expect_false(identical(run(9), run(10)), label = method)
      for (npt in c(4, 5, 7.9, 11)) {
        expect_identical(
          minqa_settings(par, list(npt = npt))$npt,
          max(5L, min(as.integer(npt), 10L))
        )
      }
    }
  })
)

test_that(
  "a rhobeg given wider than the bounds allow is cut, with a warning",
  quick_expectations({
    # minqa: upper - lower must be at least 2 * rhobeg, else rhobeg becomes
    # 0.2 * min(upper - lower), with a warning; at exactly half it is kept.
    run <- function(rhobeg) {
      bobyqa(
        c(0.5, 0.5),
        sphere,
        lower = c(0, -1),
        upper = c(1, 1),
        control = list(rhobeg = rhobeg, rhoend = 1e-8)
      )
    }
    expect_silent(run(0.5))
    expect_warning(cut <- run(0.5 + 1e-12), class = "zuprima_control_adjusted")
    expect_identical(cut, run(0.2))
    w <- tryCatch(run(0.6), warning = identity)
    expect_s3_class(w, "zuprima_warning")
    expect_identical(w$option, "rhobeg")
    expect_identical(w$given, 0.6)
    expect_identical(w$used, 0.2)
    expect_identical(w$call[[1]], quote(bobyqa))
    # The numbers in the message do not follow R's options.
    withr::local_options(OutDec = ",", scipen = -5, digits = 3)
    w <- tryCatch(run(0.6), warning = identity)
    expect_match(conditionMessage(w), "(0.6)", fixed = TRUE)
    expect_match(conditionMessage(w), "(0.2)", fixed = TRUE)
  })
)

test_that(
  "an all-zero par takes rhobeg 0.95, where minqa stops",
  quick_expectations({
    for (method in minqa_methods) {
      expect_identical(
        front_end(method, c(0, 0), sphere, lower = -10, upper = 10),
        front_end(
          method,
          c(0, 0),
          sphere,
          control = list(rhobeg = 0.95),
          lower = -10,
          upper = 10
        ),
        label = method
      )
    }
    skip_if_not_installed("minqa")
    expect_error(minqa::newuoa(c(0, 0), sphere))
  })
)

test_that(
  "iprint, obstop and force.start are accepted and ignored",
  quick_expectations({
    for (method in minqa_methods) {
      plain <- front_end(method, c(1, 2), fr)
      for (control in list(
        list(iprint = 3),
        list(iprint = "anything"),
        list(obstop = FALSE),
        list(force.start = TRUE)
      )) {
        expect_identical(
          expect_silent(front_end(method, c(1, 2), fr, control = control)),
          plain,
          label = paste(method, names(control))
        )
      }
    }
    # obstop = FALSE does not let par outside the bounds.
    expect_refused(bobyqa(
      c(5, 2),
      never,
      lower = 0,
      upper = 4,
      control = list(obstop = FALSE)
    ))
  })
)

test_that(
  "unknown control names are ignored with a warning, as minqa does",
  quick_expectations({
    for (method in minqa_methods) {
      plain <- front_end(method, c(1, 2), fr)
      w <- NULL
      ours <- withCallingHandlers(
        front_end(method, c(1, 2), fr, control = list(xtol = 1, ftarget = 0)),
        zuprima_unused_control = function(cnd) {
          w <<- cnd
          tryInvokeRestart("muffleWarning")
        }
      )
      expect_identical(ours, plain, label = method)
      expect_s3_class(w, "zuprima_warning")
      expect_identical(w$names, c("xtol", "ftarget"))
      expect_match(conditionMessage(w), "`xtol`, `ftarget`", fixed = TRUE)
      expect_match(conditionMessage(w), paste0(method, "()"), fixed = TRUE)
      expect_identical(w$call[[1]], as.name(method))
    }
    # Names arrive as given: one alone, a non-ASCII one.
    odd <- "\u00f1u"
    w <- tryCatch(
      newuoa(c(1, 2), fr, control = stats::setNames(list(1), odd)),
      warning = identity
    )
    expect_identical(w$names, odd)
    expect_match(
      conditionMessage(w),
      paste0("an option newuoa() does not use, ignored: `", odd, "`."),
      fixed = TRUE
    )
    skip_if_not_installed("minqa")
    expect_warning(
      minqa::newuoa(c(1, 2), fr, control = list(xtol = 1)),
      "unused control arguments ignored"
    )
  })
)

test_that(
  "... reaches fn, whatever its names",
  quick_expectations({
    # Names that would match prima_minimize()'s own arguments by partial
    # matching (n: nonlinear, m: m_nonlinear, A: A_ineq or A_eq, meth: method,
    # x: x0) must reach fn untouched.
    f <- function(p, n, m, A, meth, x) {
      stopifnot(n == 1, m == 2, A == 3, meth == "four", x == 5)
      sum((p - 0.25)^2)
    }
    expect_identical(
      bobyqa(
        c(1, 2),
        f,
        0,
        4,
        list(),
        n = 1,
        m = 2,
        A = 3,
        meth = "four",
        x = 5
      ),
      bobyqa(c(1, 2), sphere, 0, 4)
    )
    expect_identical(
      newuoa(c(1, 2), f, n = 1, m = 2, A = 3, meth = "four", x = 5),
      newuoa(c(1, 2), sphere)
    )
    expect_identical(
      uobyqa(c(1, 2), f, n = 1, m = 2, A = 3, meth = "four", x = 5),
      uobyqa(c(1, 2), sphere)
    )
    # Through prima_lme4_bobyqa() too.
    expect_identical(
      prima_lme4_bobyqa(
        c(1, 2),
        f,
        0,
        4,
        n = 1,
        m = 2,
        A = 3,
        meth = "four",
        x = 5
      ),
      prima_lme4_bobyqa(c(1, 2), sphere, 0, 4)
    )
  })
)

test_that(
  "prima_minimize()'s own argument names reach fn through the front ends (#54)",
  quick_expectations({
    # The front ends bind ... to fn themselves, so none of these is taken by
    # prima_minimize() (design D30). bobyqa()'s own lower and upper are left
    # out: they are its bounds, as in minqa.
    extras <- list(
      method = "m",
      A_ineq = 1,
      b_eq = 2,
      nonlinear = 3,
      m_nonlinear = 4L,
      callback = 5,
      x0 = 6
    )
    seen <- list()
    f <- function(
      p,
      method,
      A_ineq,
      b_eq,
      nonlinear,
      m_nonlinear,
      callback,
      x0
    ) {
      seen[[length(seen) + 1]] <<- list(
        method = method,
        A_ineq = A_ineq,
        b_eq = b_eq,
        nonlinear = nonlinear,
        m_nonlinear = m_nonlinear,
        callback = callback,
        x0 = x0
      )
      sum((p - 0.25)^2)
    }
    runs <- list(
      bobyqa = function() do.call(bobyqa, c(list(c(1, 2), f, 0, 4), extras)),
      newuoa = function() do.call(newuoa, c(list(c(1, 2), f), extras)),
      uobyqa = function() do.call(uobyqa, c(list(c(1, 2), f), extras)),
      prima_lme4_bobyqa = function() {
        do.call(prima_lme4_bobyqa, c(list(c(1, 2), f, 0, 4), extras))
      }
    )
    for (name in names(runs)) {
      seen <- list()
      result <- runs[[name]]()
      expect_equal(result$par, c(0.25, 0.25), tolerance = 1e-5, label = name)
      expect_true(
        length(seen) > 0 && all(vapply(seen, identical, logical(1), extras)),
        label = name
      )
    }
  })
)

test_that(
  "a front end partially matches its own arguments as minqa does (#54)",
  quick_expectations({
    # minqa's signatures are kept (design D30): up = 3 is bobyqa()'s upper,
    # in minqa as here, and con = is control.
    shifted <- function(x, up = 0) sum((x - up)^2)
    ours <- bobyqa(c(1, 1), shifted, up = 3)
    expect_equal(ours$par, c(0, 0), tolerance = 1e-5)
    expect_identical(ours, bobyqa(c(1, 1), shifted, upper = 3))
    expect_identical(
      newuoa(c(1, 2), fr, con = list(maxfun = 50)),
      newuoa(c(1, 2), fr, control = list(maxfun = 50))
    )
    skip_if_not_installed("minqa")
    theirs <- minqa::bobyqa(c(1, 1), shifted, up = 3)
    expect_equal(ours$par, theirs$par, tolerance = 1e-5)
  })
)

test_that(
  "fn sees par's names, and par comes back without them, as in minqa",
  quick_expectations({
    for (method in minqa_methods) {
      seen <- NULL
      ours <- front_end(method, c(a = 1, b = 2), function(x) {
        seen <<- names(x)
        fr(unname(x))
      })
      expect_identical(seen, c("a", "b"), label = method)
      expect_null(names(ours$par))
    }
    skip_if_not_installed("minqa")
    expect_null(names(minqa::newuoa(c(a = 1, b = 2), fr)$par))
  })
)

test_that(
  "the result is a plain list, not a zuprima_result",
  quick_expectations({
    for (method in minqa_methods) {
      ours <- front_end(method, c(1, 2), fr)
      expect_identical(class(ours), "list")
      expect_identical(attributes(ours), list(names = names(minqa_fields)))
    }
  })
)

test_that(
  "bobyqa() moves a start near a bound silently, as minqa's BOBYQA does",
  quick_expectations({
    # 0.1 is within rhobeg (0.2 * 3, about 0.6) of the lower bound 0.
    expect_warning(
      direct <- prima_minimize(
        fr,
        c(0.1, 3),
        lower = 0,
        upper = 4,
        control = prima_control(
          rhobeg = 0.2 * 3,
          rhoend = 1e-6 * (0.2 * 3),
          npt = 4,
          maxfun = 10000
        )
      ),
      class = "zuprima_x0_adjusted"
    )
    ours <- expect_silent(bobyqa(c(0.1, 3), fr, lower = 0, upper = 4))
    expect_same_run(ours, direct)
  })
)

test_that(
  "an error in fn is raised again, with prima_minimize()'s result",
  quick_expectations({
    for (method in minqa_methods) {
      calls <- 0
      err <- expect_error(
        front_end(method, c(1, 2), function(x) {
          calls <<- calls + 1
          if (calls == 5) {
            stop("simulation failed")
          }
          fr(x)
        }),
        "simulation failed"
      )
      expect_s3_class(err$result, "zuprima_result")
      expect_identical(err$result$evaluations, 5L)
      expect_no_run_left()
    }
  })
)

test_that(
  "each status becomes the ierr of the table, with PRIMA's message",
  quick_expectations({
    # Statuses no run of these problems reaches are returned by a stand-in for
    # the run (zpr_solve()); the front end maps what it is given.
    for (status in names(ierr_table)) {
      local_mocked_bindings(
        zpr_solve = function(...) {
          hand_result(status = status, message = paste("message for", status))
        }
      )
      for (method in minqa_methods) {
        ours <- front_end(method, c(1, 2), never)
        expect_identical(ours$ierr, ierr_table[[status]], label = status)
        expect_identical(ours$msg, paste("message for", status))
        expect_identical(ours$par, c(1, 1))
        expect_identical(ours$feval, 186L)
      }
    }
  })
)

test_that(
  "the table covers every status a run of these solvers returns",
  quick_expectations({
    returned <- setdiff(
      unname(zpr_status_names),
      c("invalid_input", "zero_linear_constraint")
    )
    expect_setequal(names(zpr_minqa_ierr), returned)
    expect_identical(zpr_minqa_ierr[names(ierr_table)], ierr_table)
    # 2 (npt) is never returned: zuprima keeps npt in range. Neither is 4:
    # bounds closer than 2 * EPS are refused, and rhobeg is cut to fit.
    expect_false(2L %in% zpr_minqa_ierr)
  })
)

test_that(
  "real runs give the table's normal, maxfun, model and capped rows",
  quick_expectations({
    # -1e300 times a square: the values overflow the quadratic model, which
    # PRIMA reports as "nan_inf_model".
    downhill <- function(x) -1e300 * sum(x^2)
    # Every value at or above PRIMA's cap, 1e30: "nan_inf_f" (#42, D29),
    # where minqa, which caps nothing, minimises.
    capped <- function(x) 1e30 * (1 + sum((x - 1)^2))
    for (method in minqa_methods) {
      expect_identical(
        front_end(method, c(1, 2), capped)$ierr,
        7L,
        label = method
      )
      expect_identical(front_end(method, c(1, 2), fr)$ierr, 0L, label = method)
      expect_identical(
        front_end(method, c(1, 2), fr, control = list(maxfun = 50))$ierr,
        1L,
        label = method
      )
      model <- front_end(method, c(1, 2), downhill)
      expect_identical(model$ierr, 8L, label = method)
      direct <- prima_minimize(
        downhill,
        c(1, 2),
        method = method,
        lower = if (method == "bobyqa") 0,
        upper = if (method == "bobyqa") 4,
        control = list(
          rhobeg = 0.2 * 2,
          rhoend = 1e-6 * (0.2 * 2),
          npt = 4,
          maxfun = 10000
        )
      )
      expect_identical(direct$status, "nan_inf_model", label = method)
      expect_identical(model$msg, direct$message, label = method)
    }
  })
)

test_that(
  "arguments minqa would refuse are refused, naming them",
  quick_expectations({
    for (method in minqa_methods) {
      refused <- function(
        par = c(1, 2),
        fn = never,
        control = list(),
        pattern = NULL
      ) {
        err <- invalid_refusal(front_end(method, par, fn, control = control))
        if (!is.null(pattern)) {
          expect_match(conditionMessage(err), pattern, fixed = TRUE)
        }
        expect_identical(err$call[[1]], as.name(method))
        invisible(err)
      }
      refused(fn = "fr", pattern = "`fn`")
      refused(fn = NULL, pattern = "`fn`")
      err <- refused(par = "1", pattern = "`par`")
      expect_identical(err$call[[1]], as.name(method))
      refused(par = numeric(0), pattern = "`par`")
      refused(par = c(1, NA), pattern = "`par`")
      refused(par = c(1, Inf), pattern = "`par`")
      refused(par = matrix(1:4, 2), pattern = "`par`")
      refused(par = TRUE, pattern = "`par`")
      refused(control = "maxfun = 10", pattern = "`control`")
      refused(control = list(100), pattern = "`control`")
      refused(control = list(maxfun = 10, maxfun = 20), pattern = "`control`")
      refused(control = list(maxfun = 0), pattern = "`maxfun`")
      refused(control = list(maxfun = NA), pattern = "`maxfun`")
      refused(control = list(maxfun = 1.5), pattern = "`maxfun`")
      refused(
        control = list(maxfun = .Machine$integer.max + 1),
        pattern = "`maxfun`"
      )
      refused(control = list(maxfun = Inf), pattern = "`maxfun`")
      # The least maxfun: n + 3 (UOBYQA: (n + 1)(n + 2) / 2 + 1).
      refused(
        control = list(maxfun = if (method == "uobyqa") 6 else 4),
        pattern = "`maxfun`"
      )
      refused(control = list(npt = NA), pattern = "`npt`")
      refused(control = list(npt = "5"), pattern = "`npt`")
      refused(control = list(rhobeg = -1), pattern = "`rhobeg`")
      refused(control = list(rhobeg = Inf), pattern = "`rhobeg`")
      refused(control = list(rhobeg = "1"), pattern = "`rhobeg`")
      refused(control = list(rhobeg = c(1, 2)), pattern = "`rhobeg`")
      refused(control = list(rhoend = -1), pattern = "`rhoend`")
      refused(
        control = list(rhoend = .Machine$integer.max + 1),
        pattern = "`rhoend`"
      )
      refused(control = list(rhobeg = 0.1, rhoend = 0.2), pattern = "`rhoend`")
      expect_no_run_left()
    }
    # npt must stay below maxfun: n = 2, npt at least 4.
    expect_refused(newuoa(c(1, 2), never, control = list(maxfun = 5, npt = 5)))
    expect_identical(
      newuoa(c(1, 2), fr, control = list(maxfun = 5, npt = 4))$feval,
      5L
    )
  })
)

test_that(
  "bounds minqa would refuse are refused, naming them",
  quick_expectations({
    refused <- function(par = c(1, 2), lower = 0, upper = 4, pattern) {
      err <- expect_error(
        bobyqa(par, never, lower = lower, upper = upper),
        class = "zuprima_invalid_argument"
      )
      expect_match(conditionMessage(err), pattern, fixed = TRUE)
    }
    refused(par = c(5, 2), pattern = "`par` is outside the bounds")
    refused(par = c(-1e-3, 2), pattern = "`par` is outside the bounds")
    refused(lower = NA, pattern = "`lower`")
    refused(upper = c(1, 2, 3), pattern = "`upper`")
    refused(lower = "0", pattern = "`lower`")
    refused(lower = 5, upper = 4, pattern = "`lower`")
    refused(lower = c(0, 2), upper = c(4, 2), pattern = "no space")
    refused(lower = Inf, pattern = "`lower`")
    refused(upper = -Inf, pattern = "`upper`")
    skip_if_not_installed("minqa")
    expect_error(minqa::bobyqa(c(5, 2), fr, lower = 0, upper = 4))
    expect_error(minqa::bobyqa(c(1, 2), fr, lower = c(0, 2), upper = c(4, 2)))
  })
)

test_that(
  "a par as large as prima_minimize() refuses is refused as par",
  quick_expectations({
    err <- expect_error(
      newuoa(numeric(46340), never),
      class = "zuprima_invalid_argument"
    )
    expect_match(conditionMessage(err), "`par` has 46340 values", fixed = TRUE)
  })
)

test_that(
  "maxfun is 10000 by default, as minqa's",
  quick_expectations({
    # Where the solver's least is below it; #55's test has the rest.
    for (method in minqa_methods) {
      expect_identical(
        zpr_minqa_settings(
          list(),
          c(1, 2),
          list(lower = c(0, 0), upper = c(4, 4)),
          method,
          NULL
        )$maxfun,
        10000L,
        label = method
      )
    }
    expect_identical(minqa_settings(c(1, 2))$maxfun, 10000L)
  })
)

test_that(
  "prima_lme4_bobyqa() refuses as bobyqa() does, naming its arguments",
  quick_expectations({
    refused <- function(..., pattern) {
      err <- expect_error(
        prima_lme4_bobyqa(..., fn = never),
        class = "zuprima_invalid_argument"
      )
      expect_match(conditionMessage(err), pattern, fixed = TRUE)
      expect_identical(err$call[[1]], quote(prima_lme4_bobyqa))
    }
    refused(par = c(1, NA), lower = -Inf, upper = Inf, pattern = "`par`")
    refused(par = c(1, 2), lower = NA, upper = Inf, pattern = "`lower`")
    refused(par = c(1, 2), lower = 0, upper = c(1, 2, 3), pattern = "`upper`")
    refused(par = c(5, 2), lower = 0, upper = 4, pattern = "`par` is outside")
    refused(
      par = c(1, 2),
      lower = -Inf,
      upper = Inf,
      control = list(maxfun = 0),
      pattern = "`maxfun`"
    )
    w <- tryCatch(
      prima_lme4_bobyqa(c(1, 2), fr, -Inf, Inf, control = list(xtol_abs = 1)),
      warning = identity
    )
    expect_s3_class(w, "zuprima_unused_control")
    expect_match(conditionMessage(w), "prima_lme4_bobyqa()", fixed = TRUE)
  })
)
