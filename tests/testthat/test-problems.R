# The standard problem sets (design sections 13 and 14): the More-Garbow-
# Hillstrom functions (fixtures/problems-mgh.csv) and Powell's own test
# problems (fixtures/problems-powell.csv), each with the optimum its source
# publishes. The fixtures' headers say where every number comes from and what
# was checked. The runs are heavy (ZUPRIMA_HEAVY_TESTS=true, skip_heavy());
# what checks the data is not, and is cheap.

test_that(
  "published_resolution() is one unit in the last digit a paper printed",
  quick_expectations({
    expect_identical(published_resolution("8.21487e-3"), 1e-8)
    expect_identical(published_resolution("48.9842"), 1e-4)
    expect_identical(published_resolution("2.93660e-4"), 1e-9)
    expect_identical(published_resolution("85822.2"), 0.1)
    expect_identical(published_resolution("1.098e-5"), 1e-8)
    # Exact numbers have no resolution: integers, quotients, zero.
    for (text in c("0", "5", "-1", "90/42", "1e6", NA)) {
      expect_identical(published_resolution(text), 0, label = text)
    }
  })
)

test_that(
  "expect_published() accepts the published optimum and refuses a run beyond rhoend",
  quick_expectations({
    problem <- list(
      id = "p",
      f_star = 8.21487e-3,
      f_text = "8.21487e-3",
      x_star = c(1, 2),
      x_text = c("1", "2"),
      check_x = "yes"
    )
    expect_true(reaches_published(c(1, 2), 8.21487e-3, problem, 1e-8))
    # Within the printed digits of the value, and of the point.
    expect_true(reaches_published(c(1, 2), 8.21487e-3 + 9e-9, problem, 1e-8))
    # Beyond rhoend in the value, or in x (sqrt(rhoend) = 1e-4).
    expect_false(reaches_published(c(1, 2), 8.21487e-3 + 1e-6, problem, 1e-8))
    expect_false(reaches_published(c(1 + 2e-4, 2), 8.21487e-3, problem, 1e-8))
    # Zero is exact: the value is within rhoend of it, not of the digits.
    zero <- list(id = "z", f_star = 0, f_text = "0", check_x = "no")
    expect_true(reaches_published(c(5, 5), 9e-9, zero, 1e-8))
    expect_false(reaches_published(c(5, 5), 2e-8, zero, 1e-8))
    # Where x is not compared, a point far away passes on its value.
    expect_true(reaches_published(c(50, 50), 0, zero, 1e-8))
    # A kink: the distance to x* decides, within 1000 rhoend, the value not.
    kink <- list(
      id = "k",
      f_star = 0,
      f_text = "0",
      x_star = c(1, 2),
      check_x = "sharp"
    )
    expect_true(reaches_published(c(1 + 5e-6, 2), 17, kink, 1e-8))
    expect_false(reaches_published(c(1 + 5e-5, 2), 0, kink, 1e-8))
    # A positive minimum is also reached to a thousandth of itself, which
    # rhoend alone does not ask of one that is small: 1e-8 beside 1.1e-8.
    small <- list(
      id = "s",
      f_star = 1.12793e-8,
      f_text = "1.12793e-8",
      check_x = "no"
    )
    expect_true(reaches_published(c(0, 0), 1.12793e-8, small, 1e-8))
    expect_false(reaches_published(c(0, 0), 2e-8, small, 1e-8))
  })
)

test_that(
  "the fixtures' rows are well formed",
  quick_expectations({
    # One expectation for the whole table: each broken rule adds a line naming
    # its row, and none is the pass. (A few hundred expectations cost a second.)
    broken <- character(0)
    for (file in c("problems-mgh.csv", "problems-powell.csv")) {
      for (p in problems(file)) {
        rules <- c(
          "x0 has n entries" = length(p$x0) == p$n,
          "solvers are known" = all(
            p$solvers %in% c("newuoa", "uobyqa", "bobyqa")
          ),
          "x0 is inside the bounds" = all(p$x0 > p$lower & p$x0 < p$upper),
          # BOBYQA needs rhobeg at most half the narrowest width.
          "rhobeg is at most half the width" = p$rhobeg <=
            (p$upper - p$lower) / 2,
          "0 < rhoend < rhobeg" = p$rhoend > 0 && p$rhoend < p$rhobeg,
          "x_star has n entries and is inside the bounds" = length(p$x_star) ==
            0 ||
            (length(p$x_star) == p$n &&
              all(p$x_star > p$lower & p$x_star < p$upper)),
          "check_x is yes, no or sharp" = p$check_x %in%
            c("yes", "no", "sharp"),
          "a point to compare" = p$check_x == "no" || length(p$x_star) == p$n
        )
        if (!all(rules)) {
          broken <- c(broken, paste(p$id, "-", names(rules)[!rules]))
        }
      }
    }
    expect_identical(broken, character(0))
  })
)

test_that(
  "the MGH fixtures cover the paper's 35 functions, and each instance has the paper's m",
  quick_expectations({
    mgh <- problems("problems-mgh.csv")
    expect_length(unique(vapply(mgh, function(p) p$name, "")), 35)
    # The residual vector has m entries: a function and its row agree.
    lengths <- vapply(
      mgh,
      function(p) length(mgh_residuals(p$name, p$n, p$m)(p$x0)),
      0L
    )
    expect_identical(
      lengths,
      vapply(mgh, function(p) as.integer(p$m), 0L)
    )
  })
)

test_that(
  "every published minimum is where its function says",
  quick_expectations({
    # The value at the point the source prints, as exact as the point is: to
    # rounding where the point is exact, to a thousandth where the paper
    # printed four digits of it (Freudenstein and Roth, Powell badly scaled,
    # Jennrich and Sampson). As in expect_equal(): relative to the published
    # value, absolute where that is below the tolerance. One expectation for
    # all of them: each miss adds a line, and none is the pass.
    off <- character(0)
    agree <- function(what, value, published, tolerance) {
      if (
        !(abs(value - published) <=
          tolerance * if (abs(published) > tolerance) abs(published) else 1)
      ) {
        off <<- c(
          off,
          sprintf("%s: %.10g, published %.10g", what, value, published)
        )
      }
    }
    for (file in c("problems-mgh.csv", "problems-powell.csv")) {
      for (p in problems(file)) {
        if (length(p$x_star) == p$n && p$check_x != "sharp") {
          exact <- length(p$x_text) == 0 ||
            all(vapply(p$x_text, published_resolution, 0) == 0)
          agree(
            paste(p$id, "at the published point"),
            p$fn(p$x_star),
            p$f_star,
            if (exact) 1e-12 else 1e-3
          )
        }
        # The other published minima that have a point.
        for (other in p$other_minima) {
          if (length(other$x) == p$n) {
            agree(
              paste(p$id, "at another minimum"),
              p$fn(other$x),
              other$f,
              1e-12
            )
          }
        }
        # The random problems' optimum is zero at the x* they construct.
        if (p$name %in% c("trigssqs", "trigsabs", "bobyqa71")) {
          agree(paste(p$id, "at its x*"), p$fn(p$x_star), 0, 1e-300)
          if (!(p$fn(p$x0) > 0)) {
            off <- c(off, paste(p$id, "starts at a minimum"))
          }
        }
      }
    }
    expect_identical(off, character(0))
  })
)

test_that(
  "a random instance is made again from its seed, and differs from another",
  quick_expectations({
    one <- powell_function("trigssqs", 10, seed = 7)
    again <- powell_function("trigssqs", 10, seed = 7)
    other <- powell_function("trigssqs", 10, seed = 8)
    expect_identical(one$x0, again$x0)
    expect_identical(one$x_star, again$x_star)
    expect_identical(one$fn(one$x0), again$fn(again$x0))
    expect_false(identical(one$x_star, other$x_star))
    # The seed does not change the generator the rest of the suite draws
    # from. This test's own seeding is undone when it ends (#48): the
    # shuffle draws every later file's order from the same generator.
    withr::local_seed(1)
    before <- stats::runif(1)
    set.seed(1)
    powell_function("trigssqs", 10, seed = 7)
    expect_identical(stats::runif(1), before)
  })
)

# The runs: each solver on each instance that lists it, to the instance's
# own rhoend (expect_reaches_published(), helper-mgh.R).
for (solver in c("newuoa", "uobyqa", "bobyqa")) {
  local({
    solver <- solver
    test_that(
      paste(
        solver,
        "reaches the published optima of the More-Garbow-Hillstrom problems"
      ),
      quick_expectations({
        skip_heavy()
        expect_reaches_published("problems-mgh.csv", solver)
      })
    )
    test_that(
      paste(solver, "reaches the optima of Powell's test problems"),
      quick_expectations({
        skip_heavy()
        expect_reaches_published("problems-powell.csv", solver)
      })
    )
  })
}

test_that(
  "minqa reaches the same optima where it can, with the same settings",
  quick_expectations({
    skip_heavy()
    skip_if_not_installed("minqa")
    counts <- data.frame()
    for (file in c("problems-mgh.csv", "problems-powell.csv")) {
      for (p in problems(file)) {
        for (solver in p$minqa) {
          asserted <- !solver %in% p$minqa_stalls
          label <- paste("minqa", p$id, solver)
          theirs <- run_minqa(p, solver)
          ours <- run_problem(p, solver)
          if (asserted) {
            expect_published(
              theirs$par,
              theirs$fval,
              p,
              p$rhoend,
              label = label
            )
          }
          # Ours is asserted where the instance lists the solver: some only
          # reach the optimum on some builds (the instance's note).
          if (solver %in% p$solvers) {
            expect_published(ours$x, ours$value, p, p$rhoend, label = label)
          }
          counts <- rbind(
            counts,
            data.frame(
              problem = p$id,
              solver = solver,
              zuprima = ours$evaluations,
              minqa = theirs$feval
            )
          )
        }
      }
    }
    expect_gt(nrow(counts), 0)
    record_counts("zuprima and minqa, evaluations at the same settings", counts)
  })
)
