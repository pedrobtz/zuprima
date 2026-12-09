# Options for prima_minimize()

Options for prima_minimize()

## Usage

``` r
prima_control(
  rhobeg = NULL,
  rhoend = 1e-06,
  maxfun = NULL,
  ftarget = -Inf,
  npt = NULL,
  ctol = NULL,
  history = FALSE
)
```

## Arguments

- rhobeg:

  The initial trust-region radius: roughly the size of the first steps.
  `NULL` takes PRIMA's default: 1, or a quarter of the smallest distance
  between a lower and an upper bound if that is smaller. BOBYQA requires
  it to be at most half that distance.

- rhoend:

  The final trust-region radius: the run ends when the radius would
  shrink below it, so it sets the accuracy of the result. At least 0 and
  at most `rhobeg`.

- maxfun:

  The most evaluations of `fn`: `NULL` for PRIMA's default, 500 per
  variable. At least the number of variables plus 3.

- ftarget:

  The run ends as soon as `fn` is at most `ftarget`.

- npt:

  The number of points in BOBYQA's quadratic models: `NULL` for PRIMA's
  default, twice the number of variables plus 1. Between the number of
  variables plus 2 and \\(n + 1)(n + 2) / 2\\, and less than `maxfun`.

- ctol:

  The largest constraint violation a solution may have, for LINCOA and
  COBYLA; `NULL` for PRIMA's default. BOBYQA does not use it.

- history:

  Not available yet; must be `FALSE`.

## Value

A `zuprima_control` object, for
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md).

## Examples

``` r
prima_control(rhoend = 1e-8, maxfun = 2000)
#> $rhobeg
#> NULL
#> 
#> $rhoend
#> [1] 1e-08
#> 
#> $maxfun
#> [1] 2000
#> 
#> $ftarget
#> [1] -Inf
#> 
#> $npt
#> NULL
#> 
#> $ctol
#> NULL
#> 
#> $history
#> [1] FALSE
#> 
#> attr(,"class")
#> [1] "zuprima_control"
```
