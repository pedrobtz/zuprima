# Helpers for test-memory.R: the memory pre-check (design section 11, D20).

# As if no more than `bytes` could be allocated, until the calling test
# ends.
local_memory_limit <- function(bytes, env = parent.frame()) {
  .Call(zpr_memory_test_limit, as.double(bytes))
  withr::defer(.Call(zpr_memory_test_limit, Inf), envir = env)
}

# The zuprima_cannot_allocate error expr raises, or NULL if it raises none.
refusal <- function(expr) {
  tryCatch(
    {
      expr
      NULL
    },
    zuprima_cannot_allocate = function(e) e
  )
}

memory_methods <- function() {
  c("newuoa", "uobyqa", "bobyqa", "lincoa", "cobyla")
}

# One small problem per solver: x0 and the arguments that choose it.
memory_case <- function(method) {
  switch(
    method,
    newuoa = list(x0 = c(-1.2, 1, 0.5), args = list()),
    uobyqa = list(x0 = c(-1.2, 1, 0.5), args = list()),
    bobyqa = list(x0 = c(-1, 1, 0.5), args = list(lower = -2, upper = 2)),
    lincoa = list(
      x0 = c(-1.2, 1, 0.5),
      args = list(A_ineq = matrix(1, 2, 3), b_ineq = c(3, 4))
    ),
    cobyla = list(
      x0 = c(-1.2, 1, 0.5),
      args = list(nonlinear = function(x) c(sum(x^2) - 4, x[[1]] - 3))
    )
  )
}

# memory_case(method) run with maxfun 30.
memory_run <- function(method, fn = chrosen, ...) {
  case <- memory_case(method)
  do.call(
    prima_minimize,
    c(
      list(fn, case$x0, method = method),
      case$args,
      list(control = prima_control(maxfun = 30), ...)
    )
  )
}
