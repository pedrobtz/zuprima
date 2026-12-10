# testthat's standard runner, guarded: testthat is only in Suggests, and
# CRAN's noSuggests flavour checks without it, where library(testthat) would
# fail the check (#11). Learn more about the roles of the files here:
# * https://r-pkgs.org/testing-design.html#sec-tests-files-overview
# * https://testthat.r-lib.org/articles/special-files.html

if (requireNamespace("testthat", quietly = TRUE)) {
  library(testthat)
  library(zuprima)

  test_check("zuprima")
}
