# Get started with zuprima

``` r

library(zuprima)
```

Some objectives have no gradient you can compute: a likelihood with a
simulation inside, a fit to noisy market data. zuprima minimises them
from their values alone, using PRIMA’s corrected versions of Powell’s
five solvers. This page minimises one function, Rosenbrock’s, in each of
the ways the package offers.

The solvers are for objectives where each evaluation is costly and the
number of evaluations is what counts. zuprima makes about as many
evaluations as `minqa` does, but spends more time on each, so a function
that takes under about 250 microseconds a call, and has a gradient you
can compute, is better minimised another way.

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
#> [1] 1.000001 1.000001
res$value
#> [1] 2.665025e-13
res$status
#> [1] "small_trust_region"
```

## Constraints choose the solver

Bounds give BOBYQA, linear constraints LINCOA, nonlinear constraints
`nonlinear(x) <= 0` COBYLA. The result has the same shape whichever
runs, and `res$method` says which one did.

``` r

box <- prima_minimize(rosen, x0, lower = c(-2, -2), upper = c(0.5, 2))
line <- prima_minimize(rosen, x0, A_ineq = matrix(c(1, 1), 1), b_ineq = 1)
disc <- prima_minimize(rosen, x0, nonlinear = function(x) sum(x^2) - 1)
sapply(list(box, line, disc), `[[`, "method")
#> [1] "bobyqa" "lincoa" "cobyla"
rbind(box = box$x, line = line$x, disc = disc$x)
#>           [,1]      [,2]
#> box  0.5000000 0.2500000
#> line 0.6187956 0.3812044
#> disc 0.7864155 0.6176979
```

`constraint_violation` says how far the answer is outside the
constraints, and `success` whether that is within `ctol`.

``` r

disc$constraint_violation
#> [1] 2.000107e-10
disc$success
#> [1] TRUE
```

## Options and the record of a run

[`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md)
sets the accuracy (`rhoend`), the evaluation budget (`maxfun`) and other
options. With `history = TRUE` the result keeps every evaluation, which
is how you see where the solver went and how much of the budget it
spent.

``` r

traced <- prima_minimize(rosen, x0, control = prima_control(history = TRUE))
head(traced$history$f, 4)
#> [1]   24.2   93.6   36.2 1484.8
nrow(traced$history) == traced$evaluations
#> [1] TRUE
```

## Stopping a run, by choice or by error

A `callback` that returns `TRUE` ends the run cleanly. An error inside
the objective never takes R down: the run stops, and the error is raised
again with the best result so far attached, so a long run that fails
late is not lost.

``` r

prima_minimize(rosen, x0, callback = function(x, value, ...) value < 1e-4)
#> <zuprima_result> NEWUOA: terminated
#>   x            0.9951 0.9904
#>   value        2.547e-05
#>   evaluations  125
#>   message      Callback function requested termination of optimization

calls <- 0
flaky <- function(x) {
  calls <<- calls + 1
  if (calls == 3) stop("simulation failed")
  rosen(x)
}
err <- tryCatch(prima_minimize(flaky, x0), error = identity)
err$result$x
#> [1] -1.2  1.0
```

A mistake the package refuses before it starts is a classed error, so
that code can tell it from a failure in your function. Here the bounds
are the wrong way round:

``` r

prima_minimize(rosen, x0, lower = c(1, 1), upper = c(0, 0))
#> Error in `prima_minimize()`:
#> ! `lower` exceeds `upper` for variable 1.
```

## Coming from minqa

[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
[`newuoa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md) and
[`uobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
take `minqa`’s arguments and return its shape, so existing code changes
only the package it loads. `ierr` is 0 for a normal exit, as in `minqa`.
They also keep `minqa`’s defaults for the number of points (`npt`) and
the first step (`rhobeg`), which differ from
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)’s,
so the two count a slightly different number of evaluations.

``` r

bobyqa(x0, rosen, lower = c(-2, -2), upper = c(0.5, 2))
#> $par
#> [1] 0.50 0.25
#> 
#> $fval
#> [1] 0.25
#> 
#> $feval
#> [1] 122
#> 
#> $ierr
#> [1] 0
#> 
#> $msg
#> [1] "Trust region radius reaches its lower bound"
```

For `lme4`, name `"prima_lme4_bobyqa"` as the optimizer, with zuprima
attached: `lmerControl(optimizer = "prima_lme4_bobyqa")`.

## Where next

- [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.html)
  has every argument, the status codes and the conditions it signals.
- [`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.html)
  sets the accuracy, the evaluation budget and `history = TRUE`.
- [`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.html)
  has the table from `ierr` to `status`.
- [The reference
  index](https://pedrobtz.github.io/zuprima/reference/index.html) lists
  every function.
