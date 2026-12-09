# Helpers for test-callback.R and test-history.R: runs whose every
# evaluation and every callback is logged, and the test-only hooks of the
# history buffer (src/zpr_eval.c).

# The arguments prima_minimize() passes to callback, by name, in order.
callback_arguments <- c(
  "x",
  "value",
  "evaluations",
  "iteration",
  "constraint_violation",
  "nonlinear"
)

# memory_case(method) with x0 named, fn and nonlinear logged, and a callback
# that logs its arguments, with the number of fn calls made by then, and
# answers what answer(k) does at its k-th call. log$x, log$f and log$c hold
# each evaluation's point, value and nonlinear's values; log$calls each
# callback's arguments, and `seen`.
traced <- function(
  method,
  answer = function(k) FALSE,
  fn = chrosen,
  control = list(maxfun = 60),
  ...
) {
  case <- memory_case(method)
  x0 <- stats::setNames(case$x0, c("a", "b", "c"))
  log <- new.env()
  log$x <- list()
  log$f <- numeric()
  log$c <- list()
  log$calls <- list()
  args <- case$args
  logged_fn <- function(x) {
    log$x[[length(log$x) + 1]] <- x
    value <- fn(x)
    log$f[[length(log$f) + 1]] <- value
    value
  }
  if (!is.null(args$nonlinear)) {
    nonlinear <- args$nonlinear
    args$nonlinear <- function(x) {
      value <- nonlinear(x)
      log$c[[length(log$f)]] <- value
      value
    }
  }
  callback <- function(...) {
    k <- length(log$calls) + 1
    log$calls[[k]] <- c(list(...), list(seen = length(log$x)))
    answer(k)
  }
  result <- do.call(
    prima_minimize,
    c(
      list(logged_fn, x0, method = method),
      args,
      list(control = control, callback = callback, ...)
    )
  )
  list(result = result, log = log)
}

# The same run as traced(method, ...) gives, with no callback at all.
untraced <- function(method, fn = chrosen, control = list(maxfun = 60)) {
  case <- memory_case(method)
  x0 <- stats::setNames(case$x0, c("a", "b", "c"))
  do.call(
    prima_minimize,
    c(list(fn, x0, method = method), case$args, list(control = control))
  )
}

# The constraint violation of x for memory_case(method), recomputed in R as
# the result's constraint_violation documents it.
case_cstrv <- function(method, x) {
  args <- memory_case(method)$args
  if (!method %in% c("lincoa", "cobyla")) {
    return(0)
  }
  max(
    0,
    if (!is.null(args$A_ineq)) args$A_ineq %*% x - args$b_ineq,
    if (!is.null(args$nonlinear)) args$nonlinear(x)
  )
}

# As if the history buffer could hold no more than `bytes`, until the
# calling test ends.
local_history_limit <- function(bytes, env = parent.frame()) {
  .Call(zpr_history_test_limit, as.double(bytes))
  withr::defer(.Call(zpr_history_test_limit, Inf), envir = env)
}

# How many history buffers are allocated now.
history_buffers <- function() {
  .Call(zpr_history_live)
}

# What signalling an interrupt from R code looks like to a handler: what
# R_CheckUserInterrupt() signals.
interrupt_condition <- function() {
  structure(
    class = c("interrupt", "condition"),
    list(message = character(0), call = NULL)
  )
}

# A run of memory_case(method) whose callback stops it at its sixth call,
# with a run of BOBYQA nested in fn ("fn") or in the callback ("callback"),
# or none ("none").
nested_runs <- function(where, method = "bobyqa") {
  inner <- function(x) {
    prima_minimize(
      function(y) sum((y - x)^2),
      c(0, 0, 0),
      method = "bobyqa",
      lower = -3,
      upper = 3,
      callback = function(iteration, ...) iteration == 2
    )
  }
  fn <- if (where == "fn") {
    function(x) {
      inner(x)
      chrosen(x)
    }
  } else {
    chrosen
  }
  answer <- function(k) {
    if (where == "callback") {
      inner(c(1, 2, 3))
    }
    k == 6
  }
  traced(method, answer = answer, fn = fn)
}

# The history buffer's first size, in rows, and its growth (src/zpr_eval.c,
# ZPR_HISTORY_ROWS): min(maxfun, 64) rows, then twice as many each time it
# is full.
history_rows <- 64L

with_history <- function(control = list()) {
  control$history <- TRUE
  control
}
