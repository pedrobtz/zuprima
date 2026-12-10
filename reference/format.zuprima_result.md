# Print a result of prima_minimize()

A `zuprima_result` prints as a summary: the solver and the status, then
the point, its value, the number of evaluations, for LINCOA and COBYLA
the constraint violation and the nonlinear constraint values, the number
of rows of the history, if it was kept, and PRIMA's message. Numbers are
formatted with [`format()`](https://rdrr.io/r/base/format.html), so R's
`digits` and `OutDec` options apply. The result itself is the list
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
describes.

## Usage

``` r
# S3 method for class 'zuprima_result'
format(x, digits = max(3L, getOption("digits") - 3L), ...)

# S3 method for class 'zuprima_result'
print(x, ...)
```

## Arguments

- x:

  A `zuprima_result`, from
  [`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md).

- digits:

  The significant digits for numbers.

- ...:

  For [`print()`](https://rdrr.io/r/base/print.html), passed on to
  [`format()`](https://rdrr.io/r/base/format.html), so that
  `print(x, digits = 3)` shows three digits; any other argument is
  ignored.

## Value

[`format()`](https://rdrr.io/r/base/format.html): a character vector,
one element per line. [`print()`](https://rdrr.io/r/base/print.html):
`x`, invisibly.

## Examples

``` r
fit <- prima_minimize(function(x) sum((x - 1)^2), c(0, 0))
fit
#> <zuprima_result> NEWUOA: small_trust_region (success)
#>   x            1 1
#>   value        0
#>   evaluations  19
#>   message      Trust region radius reaches its lower bound
format(fit)
#> [1] "<zuprima_result> NEWUOA: small_trust_region (success)"     
#> [2] "  x            1 1"                                        
#> [3] "  value        0"                                          
#> [4] "  evaluations  19"                                         
#> [5] "  message      Trust region radius reaches its lower bound"
```
