# How this build compiled PRIMA's Fortran, from src/zpr/zpr_probe.f90,
# which is compiled with PRIMA's flags: `fortran`, the compiler's
# COMPILER_VERSION(), and `fma_probe`, a * b + c at a = 1 + 2^-30,
# b = 1 - 2^-30 and c = -1, which is 0 when the product is rounded before
# the sum and -2^-60 when the compiler fuses them into one multiply-add.
# The tests use it to decide whether the upstream fixtures can match bit
# for bit (design section 13). `heap_flag`: whether configure gave the
# Fortran compiler flang's -mmlir -fdynamic-heap-array, which keeps PRIMA's
# automatic arrays off the C stack (design D19).
zpr_build <- function() {
  .Call(zpr_build_info, 1 + 2^-30, 1 - 2^-30, -1)
}

#' Describe this build of zuprima
#'
#' Reports which PRIMA is built into the package and how this installation
#' compiled it: the facts a bug report needs.
#'
#' @return A named list with, in this order:
#' \describe{
#'   \item{`version`}{the package version, a string.}
#'   \item{`prima_commit`}{the 40-character commit of
#'     [PRIMA](https://github.com/libprima/prima) that the package includes.}
#'   \item{`prima_commit_date`}{the date of that commit.}
#'   \item{`prima_release`}{the newest PRIMA release the commit contains.}
#'   \item{`patches`}{the names of the local patches applied to PRIMA, in
#'     order.}
#'   \item{`fortran`}{the Fortran compiler's own version string.}
#'   \item{`fma`}{`TRUE` if the Fortran compiler fused multiplications and
#'     additions into one operation, which changes the last digits of a run.}
#'   \item{`heap_flag`}{`TRUE` if `flang`'s `-mmlir -fdynamic-heap-array`
#'     was given, which keeps PRIMA's automatic arrays off the C stack.}
#' }
#'
#' @examples
#' zuprima_info()$prima_commit
#' @export
zuprima_info <- function() {
  build <- zpr_build()
  list(
    version = as.character(utils::packageVersion("zuprima")),
    prima_commit = zpr_prima_version$commit,
    prima_commit_date = zpr_prima_version$commit_date,
    prima_release = zpr_prima_version$release,
    patches = zpr_prima_version$patches,
    fortran = build$fortran,
    fma = build$fma_probe != 0,
    heap_flag = build$heap_flag
  )
}
