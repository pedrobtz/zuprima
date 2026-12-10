# minqa's interface to BOBYQA, NEWUOA and UOBYQA

`bobyqa()`, `newuoa()` and `uobyqa()` take the arguments of the
functions of the same names in the `minqa` package and return their
result, so that code written for `minqa` runs PRIMA's solvers by loading
zuprima instead. They call
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
with `method` set to their name.

## Usage

``` r
bobyqa(par, fn, lower = -Inf, upper = Inf, control = list(), ...)

newuoa(par, fn, control = list(), ...)

uobyqa(par, fn, control = list(), ...)
```

## Arguments

- par:

  The starting point: a numeric vector of finite values. In `bobyqa()`,
  inside the bounds.

- fn:

  The objective, a function whose first argument is the vector of
  variables, returning one number.

- lower, upper:

  Bounds on the variables, for `bobyqa()`: one number for every
  variable, or one per variable; `-Inf` and `Inf` are no bound.

- control:

  A list of options by `minqa`'s names (see "Settings").

- ...:

  Further arguments to `fn`. As in `minqa`, an argument whose name
  begins one of the front end's own (`up` for `upper`, `con` for
  `control`) is taken by the front end: name it in full, or set
  `options(warnPartialMatchArgs = TRUE)` to be warned. The names of
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)'s
  arguments reach `fn`.

## Value

A list, as `minqa` returns (but without its class):

- `par`: the best point found, without names;

- `fval`: `fn` at `par`, to rounding (see `x` in
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md));

- `feval`: the number of calls of `fn`, an integer;

- `ierr`: why the run ended, an integer (see "The error code");

- `msg`: PRIMA's description of why the run ended.

## Details

`fn` is called as `fn(x, ...)`, with `x` named as `par` is.

## Settings

`control` takes `minqa`'s names, with `minqa`'s defaults (`minqa`
1.2.8):

- `npt`: the number of points in the quadratic models, `length(par) + 2`
  by default. Like `minqa`, a value below `length(par) + 2` or above
  \\(n + 1)(n + 2) / 2\\ is raised or lowered to that limit, without a
  warning, and a fraction is truncated. `uobyqa()` does not use it.

- `rhobeg`: the initial trust-region radius,
  `min(0.95, 0.2 * max(abs(par)))` by default; 0.95 if `par` is all
  zero, where `minqa` stops with an error. In `bobyqa()`, if the bounds
  of a variable are closer than `2 * rhobeg`, `rhobeg` becomes a fifth
  of the smallest distance between them, as in `minqa`; with a
  `zuprima_control_adjusted` warning if `rhobeg` was given.

- `rhoend`: the final trust-region radius, `1e-6 * rhobeg` by default,
  of the `rhobeg` used.

- `maxfun`: the most evaluations of `fn`, 10000 by default, or the least
  the solver takes where that is more: \\(n + 1)(n + 2) / 2 + 1\\ for
  `uobyqa()`, from 140 variables, and `npt + 1` for the others. `minqa`
  runs with 10000 there.

- `iprint`, `obstop` and `force.start` are accepted and ignored. Nothing
  is printed during a run (see
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)'s
  `callback` to follow one); `par` outside the bounds is always an
  error, as with `minqa`'s default `obstop = TRUE`; and BOBYQA moves a
  start within `rhobeg` of a bound as `minqa`'s does, without a warning.

`NA` for `rhobeg` or `rhoend`, or `NULL` for any of them, takes the
default. Any other name is ignored with a `zuprima_unused_control`
warning, as `minqa` warns of it. A value PRIMA cannot take (a `maxfun`
too small for `npt`, a `rhoend` above `rhobeg`, a value that is not a
number) is refused with a `zuprima_invalid_argument` error before the
run, and so are `par`, `fn`, `lower` and `upper` where
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
would refuse them as `x0`, `fn`, `lower` and `upper`.

## The error code

`ierr` says why the run ended, from
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)'s
`status`:

|  |  |  |
|----|----|----|
| `ierr` | `status` | `minqa`'s meaning |
| 0 | `"small_trust_region"`, `"ftarget_reached"` | a normal exit |
| 1 | `"maxfun_reached"`, `"maxtr_reached"` | the evaluations (or iterations) ran out |
| 2 | never | `npt` out of range: it is kept in range |
| 3 | `"trust_region_subproblem_failed"` | a trust-region step failed to reduce the model |
| 4 | `"no_space_between_bounds"`, never | bounds closer than `2 * rhobeg`: `rhobeg` is cut to fit |
| 5 | `"damaging_rounding"` | too much cancellation in a denominator |
| 6 | `"nan_inf_x"` | (none) `x` became `NaN` or infinite |
| 7 | `"nan_inf_f"` | (none) every value of `fn` was `NaN`, `NA`, `+Inf` or at least \\10^{30}\\, PRIMA's cap; `minqa`, which caps nothing, minimises such an `fn` |
| 8 | `"nan_inf_model"` | (none) the quadratic model became `NaN` or infinite |
| 9 | `"terminated"` | (none) the run was stopped |

PRIMA caps `fn`'s values at \\10^{30}\\ and takes `NaN` and `NA` as that
cap (see
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)):
`fval` is then the cap, and an `fn` that is never below it gives `ierr`
7.

`"ftarget_reached"` and `"terminated"` are not returned by these
functions, which set no target and take no callback; and an error or
interrupt in `fn` is raised again as
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
raises it, with its result in the condition's `result` field. `msg` is
PRIMA's message, not `minqa`'s.

## See also

[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md),
which they call;
[`prima_lme4_bobyqa()`](https://pedrobtz.github.io/zuprima/reference/prima_lme4_bobyqa.md)
for `lme4`.

## Examples

``` r
fr <- function(x) {   ## Rosenbrock Banana function
  100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
}
(x1 <- bobyqa(c(1, 2), fr, lower = c(0, 0), upper = c(4, 4)))
#> $par
#> [1] 1.000001 1.000002
#> 
#> $fval
#> [1] 1.204012e-12
#> 
#> $feval
#> [1] 171
#> 
#> $ierr
#> [1] 0
#> 
#> $msg
#> [1] "Trust region radius reaches its lower bound"
#> 
(x2 <- newuoa(c(1, 2), fr))
#> $par
#> [1] 1 1
#> 
#> $fval
#> [1] 2.640028e-13
#> 
#> $feval
#> [1] 105
#> 
#> $ierr
#> [1] 0
#> 
#> $msg
#> [1] "Trust region radius reaches its lower bound"
#> 
(x3 <- uobyqa(c(1, 2), fr))
#> $par
#> [1] 1 1
#> 
#> $fval
#> [1] 5.873651e-22
#> 
#> $feval
#> [1] 62
#> 
#> $ierr
#> [1] 0
#> 
#> $msg
#> [1] "Trust region radius reaches its lower bound"
#> 

# Too few evaluations: ierr 1.
str(newuoa(c(1, 2), fr, control = list(maxfun = 50)))
#> List of 5
#>  $ par  : num [1:2] 1.11 1.23
#>  $ fval : num 0.0128
#>  $ feval: int 50
#>  $ ierr : int 1
#>  $ msg  : chr "Maximum number of function evaluations reached"
```
