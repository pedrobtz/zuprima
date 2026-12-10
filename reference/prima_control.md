# Options for prima_minimize()

Options for prima_minimize()

## Usage

``` r
prima_control(
  rhobeg = NULL,
  rhoend = NULL,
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
  `NULL` takes PRIMA's default: 1, or `10 * rhoend` if that is larger;
  for BOBYQA, 1 or a quarter of the smallest distance between a lower
  and an upper bound, whichever is smaller. BOBYQA requires it to be at
  most half that distance.

- rhoend:

  The final trust-region radius: the run ends when the radius would
  shrink below it, so it sets the accuracy of the result. At least 0 and
  at most `rhobeg`. `NULL` takes PRIMA's default, `1e-6 * rhobeg` of the
  `rhobeg` used, at most `1e-6` and at least `.Machine$double.eps` (but
  never above `rhobeg`): `1e-6` for the default `rhobeg` of 1.

- maxfun:

  The most evaluations of `fn`: `NULL` for PRIMA's default, 500 per
  variable (UOBYQA: at least \\(n + 1)(n + 2) / 2 + 1\\). At least the
  number of variables plus 3 (COBYLA: plus 2; UOBYQA: \\(n + 1)(n + 2) /
  2 + 1\\).

- ftarget:

  The run ends as soon as `fn` is at most `ftarget` (for LINCOA and
  COBYLA, at a point within `ctol` of the constraints).

- npt:

  The number of points in the quadratic models of NEWUOA, BOBYQA and
  LINCOA: `NULL` for PRIMA's default, twice the number of variables
  plus 1. Between the number of variables plus 2 and \\(n + 1)(n + 2) /
  2\\, and less than `maxfun`. UOBYQA and COBYLA do not use it.

- ctol:

  The largest constraint violation a solution may have, for LINCOA and
  COBYLA: `NULL` for PRIMA's default, `sqrt(.Machine$double.eps)`. It
  decides which point the run returns and whether it is a `success`, not
  the steps it takes. NEWUOA, UOBYQA and BOBYQA do not use it.

- history:

  `TRUE` to keep every evaluation in the result's `history`, `FALSE` not
  to (see "History" in
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)).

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
