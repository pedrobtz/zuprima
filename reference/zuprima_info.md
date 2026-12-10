# Describe this build of zuprima

Reports which PRIMA is built into the package and how this installation
compiled it: the facts a bug report needs.

## Usage

``` r
zuprima_info()
```

## Value

A named list with, in this order:

- `version`:

  the package version, a string.

- `prima_commit`:

  the 40-character commit of [PRIMA](https://github.com/libprima/prima)
  that the package includes.

- `prima_commit_date`:

  the date of that commit.

- `prima_release`:

  the newest PRIMA release the commit contains.

- `patches`:

  the names of the local patches applied to PRIMA, in order.

- `fortran`:

  the Fortran compiler's own version string.

- `fma`:

  `TRUE` if the Fortran compiler fused multiplications and additions
  into one operation, which changes the last digits of a run.

- `heap_flag`:

  `TRUE` if `flang`'s `-mmlir -fdynamic-heap-array` was given, which
  keeps PRIMA's automatic arrays off the C stack.

## Examples

``` r
zuprima_info()$prima_commit
#> [1] "2e786b40d7a3a368352a41ac6c58e5a123804d06"
```
