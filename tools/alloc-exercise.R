# The workload alloc-failure.yaml runs once per injected allocation failure
# (pedrobtz/r-actions' alloc-failure.yml): every path of the evaluation
# trampoline (src/zpr_eval.c), each small. A failed allocation should end
# this script with an R error ("cannot allocate": R's, or zuprima's when its
# memory pre-check refuses a run), never with a signal or the Fortran
# runtime's exit; a result that comes back wrong ends it with
# "alloc-exercise:", which the sweep reports. The pre-check's refusal is
# never caught here, so it reaches the top level as it is.
#
# With the argument "startup" it stops before the first run: the sweep's
# baseline, so that the sweep starts at the runs' allocations rather than
# in R's start-up and library().
#
# The JIT is off. R 4.6's TRE dereferences a null pointer when one of the
# allocations in a regex compile fails (#24), and R's byte compiler
# calls grep() and sub() as it compiles the closures below. Without the
# JIT, fn runs in R's interpreter and nothing here compiles a regex:
# zuprima's R code calls none. Turn it back on once the runners' R
# carries R-devel's fix.
invisible(compiler::enableJIT(0))
library(zuprima)

check <- function(ok, what) {
  if (!isTRUE(ok)) stop("alloc-exercise: ", what, call. = FALSE)
}

rosen <- function(x) 100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
control <- prima_control(maxfun = 40)
if (identical(commandArgs(trailingOnly = TRUE), "startup")) {
  quit(save = "no")
}

# A run that ends normally, with bounds.
r <- prima_minimize(
  rosen,
  c(-1.2, 1),
  method = "bobyqa",
  lower = -2,
  upper = 2,
  control = control
) |>
  suppressWarnings(classes = "zuprima_x0_adjusted")
check(r$evaluations == 40L && r$status == "maxfun_reached", "bounded run")

# An error at the third evaluation, raised again with the result.
k <- 0L
e <- tryCatch(
  prima_minimize(
    function(x) {
      k <<- k + 1L
      if (k == 3L) {
        stop("third")
      }
      rosen(x)
    },
    c(-1.2, 1),
    method = "bobyqa",
    control = control
  ),
  error = function(e) {
    # Any other error (a failed allocation in fn, or the pre-check's
    # refusal) ends the script with its own message.
    if (!identical(conditionMessage(e), "third")) {
      stop(e)
    }
    e
  }
)
check(identical(conditionMessage(e), "third"), "error in fn")
check(e$result$evaluations == 3L, "error in fn: result")

# A value that is not a number.
e <- tryCatch(
  prima_minimize(function(x) "a", c(1, 2), method = "bobyqa"),
  zuprima_invalid_value = function(e) e
)
check(inherits(e, "zuprima_invalid_value"), "invalid value")

# An interrupt, as R_CheckUserInterrupt() signals it.
k <- 0L
e <- tryCatch(
  prima_minimize(
    function(x) {
      k <<- k + 1L
      if (k == 5L) {
        signalCondition(structure(
          class = c("interrupt", "condition"),
          list(message = character(0), call = NULL)
        ))
      }
      rosen(x)
    },
    c(-1.2, 1),
    method = "bobyqa",
    control = control
  ),
  interrupt = function(e) e
)
check(e$result$status == "terminated", "interrupt")

# A handler outside the run takes a warning from fn: a non-local exit.
out <- tryCatch(
  prima_minimize(
    function(x) {
      warning("w")
      rosen(x)
    },
    c(-1.2, 1),
    method = "bobyqa",
    control = control
  ),
  warning = function(w) "jumped"
)
check(identical(out, "jumped"), "non-local exit")

# A run inside fn, and PRIMA's own warning signalled after a run.
r <- prima_minimize(
  function(x) {
    prima_minimize(
      function(y) sum((y - x)^2),
      c(0, 0),
      method = "bobyqa",
      control = prima_control(maxfun = 6)
    )$value +
      rosen(x)
  },
  c(-1.2, 1),
  method = "bobyqa",
  control = prima_control(maxfun = 6)
)
check(r$evaluations == 6L, "nested run")
w <- tryCatch(
  prima_minimize(
    function(x) x^2,
    1e6 + 0.2,
    method = "bobyqa",
    lower = 1e6,
    upper = 1e6 + 1,
    control = prima_control(rhobeg = 0.2, maxfun = 6)
  ),
  zuprima_solver_warning = function(w) w
)
check(inherits(w, "zuprima_solver_warning"), "solver warning")
