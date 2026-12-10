# zuprima

zuprima minimises a function of several variables from its values alone,
with Powell’s five derivative-free solvers as
[PRIMA](https://github.com/libprima/prima) implements them.

- One entry point,
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md),
  handles bounds, linear constraints and nonlinear constraints, and
  picks the solver from the constraints.
- An error or interrupt in your function stops the run and comes back
  with the best result so far.
- [`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
  [`newuoa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
  and
  [`uobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
  take `minqa`’s arguments, and an optimiser for `lme4` is included.

## Installation

Install the released version from CRAN with:

``` r

install.packages("zuprima")
```

Or the development version from GitHub with:

``` r

# install.packages("pak")
pak::pak("pedrobtz/zuprima")
```

## Usage

Minimise Rosenbrock’s function from a starting point, with bounds on
both variables:

``` r

library(zuprima)
rosenbrock <- function(x) 100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
prima_minimize(rosenbrock, c(-1.2, 1), lower = c(-2, -2), upper = c(0.5, 2))
#> <zuprima_result> BOBYQA: small_trust_region (success)
#>   x            0.5 0.25
#>   value        0.25
#>   evaluations  93
#>   message      Trust region radius reaches its lower bound
```

zuprima does more than this; the Get started article shows it.

## Learn more

- [Get
  started](https://pedrobtz.github.io/zuprima/articles/zuprima.html):
  constraints, callbacks, errors and the `minqa` front ends in one
  example.
- [Reference](https://pedrobtz.github.io/zuprima/reference/index.html):
  every function, the status codes and the `ierr` table.

zuprima does not use gradients or look for global minima; for a smooth
function whose gradient you can compute, use a gradient-based method.
