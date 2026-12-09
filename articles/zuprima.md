# Get started with zuprima

``` r

library(zuprima)
```

Some objectives have no gradient you can compute: a likelihood with a
simulation inside, a fit to noisy market data. zuprima minimises them
from their values alone, using PRIMA’s corrected versions of Powell’s
five solvers. This page minimises one function, Rosenbrock’s, in each of
the ways the package offers.

``` r

rosen <- function(x) 100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
x0 <- c(-1.2, 1)
```

## One entry point

[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
takes the function and a starting point. Without `method`, it picks the
solver the way PRIMA does; with no constraints that is NEWUOA.

``` r

res <- prima_minimize(rosen, x0)
res$x
res$value
res$status
```

## Constraints choose the solver

Bounds give BOBYQA, linear constraints LINCOA, nonlinear constraints
`nonlinear(x) <= 0` COBYLA. The result has the same shape whichever
runs, and `res$method` says which one did.

``` r

prima_minimize(rosen, x0, lower = c(-2, -2), upper = c(0.5, 2))
prima_minimize(rosen, x0, A_ineq = matrix(c(1, 1), 1), b_ineq = 1)
prima_minimize(rosen, x0, nonlinear = function(x) sum(x^2) - 1)
```

## Stopping a run, by choice or by error

A `callback` that returns `TRUE` ends the run cleanly. An error inside
the objective never takes R down: the run stops, and the error is raised
again with the best result so far attached, so a long run that fails
late is not lost.

``` r

prima_minimize(rosen, x0, callback = function(x, value, ...) value < 1e-4)

calls <- 0
flaky <- function(x) {
  calls <<- calls + 1
  if (calls == 3) stop("simulation failed")
  rosen(x)
}
err <- tryCatch(prima_minimize(flaky, x0), error = identity)
err$result$x
```

## Coming from minqa

`bobyqa()`, `newuoa()` and `uobyqa()` take `minqa`’s arguments and
return its shape, so existing code changes only the package it loads.

``` r

bobyqa(x0, rosen, lower = c(-2, -2), upper = c(0.5, 2))
```

## Where next

Every function, its arguments and the full list of status codes are in
the
[reference](https://pedrobtz.github.io/zuprima/reference/index.html).
