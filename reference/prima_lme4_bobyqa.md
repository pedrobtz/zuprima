# BOBYQA as an optimiser for lme4

`prima_lme4_bobyqa()` lets `lme4` fit a mixed model with PRIMA's BOBYQA:
name it in `lmerControl()` or `glmerControl()`, with zuprima attached.

## Usage

``` r
prima_lme4_bobyqa(par, fn, lower, upper, control = list(), ...)
```

## Arguments

- par:

  The starting point: a numeric vector of finite values. In
  [`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
  inside the bounds.

- fn:

  The objective, a function whose first argument is the vector of
  variables, returning one number.

- lower, upper:

  Bounds on the variables, as `lme4` gives them: one number for every
  variable, or one per variable, possibly infinite.

- control:

  A list of options by `minqa`'s names, `lme4`'s `optCtrl`.

- ...:

  Further arguments to `fn`. As in `minqa`, an argument whose name
  begins one of the front end's own (`up` for `upper`, `con` for
  `control`) is taken by the front end: name it in full, or set
  `options(warnPartialMatchArgs = TRUE)` to be warned. The names of
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)'s
  arguments reach `fn`.

## Value

A list with the fields `lme4` reads:

- `par`: the best point found;

- `fval`: `fn` at `par`;

- `feval`: the number of calls of `fn`;

- `conv`:
  [`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)'s
  `ierr`, an integer, 0 on success;

- `message`: PRIMA's description of why the run ended.

## Details

    library(zuprima)
    lme4::lmer(
      Reaction ~ Days + (Days | Subject), lme4::sleepstudy,
      control = lme4::lmerControl(optimizer = "prima_lme4_bobyqa")
    )

Give the name, as a string, not the function: `lme4` looks it up with
[`get()`](https://rdrr.io/r/base/get.html) from its own namespace, so
zuprima must be attached
([`library()`](https://rdrr.io/r/base/library.html)), not only loaded.
Given the function itself, `lmer()` fits, but `refit()`, `bootMer()` and
[`summary()`](https://rdrr.io/r/base/summary.html) of the fit fail
(`lme4` 2.0.6).

It runs
[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
with `minqa`'s settings and defaults: `lme4`'s `optCtrl` takes `npt`,
`rhobeg`, `rhoend` and `maxfun` (see "Settings" in
[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)).
`lme4`'s `verbose` is not passed to it, as `lme4` warns; nothing is
printed during a fit. Bounds may be infinite, as they are on the fixed
effects in `glmer()`'s second stage.

`conv` is
[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)'s
`ierr`: 0 when the run ended normally, positive otherwise, when `lme4`
warns with "convergence code `conv` from prima_lme4_bobyqa" and PRIMA's
message.

## See also

[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
which it runs.

## Examples

``` r
# As lme4 calls it:
fr <- function(x) 100 * (x[2] - x[1]^2)^2 + (1 - x[1])^2
str(prima_lme4_bobyqa(c(1, 2), fr, lower = c(0, -Inf), upper = Inf))
#> List of 5
#>  $ par    : num [1:2] 1 1
#>  $ fval   : num 1.2e-12
#>  $ feval  : int 171
#>  $ conv   : int 0
#>  $ message: chr "Trust region radius reaches its lower bound"
```
