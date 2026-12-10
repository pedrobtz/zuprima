# Heavy problem sets (design section 13) run only when asked: CRAN's suite
# must stay under 15 s. ZUPRIMA_HEAVY_TESTS=true turns them on; the coverage
# workflow's native job sets it, so they run on CI on every pull request.
heavy_tests <- function() {
  identical(tolower(Sys.getenv("ZUPRIMA_HEAVY_TESTS")), "true")
}

skip_heavy <- function() {
  if (heavy_tests()) {
    return(invisible(TRUE))
  }
  skip("heavy problem set; set ZUPRIMA_HEAVY_TESTS=true to run it")
}

# How many random cases a property test draws: a few where only CRAN's
# suite runs, many on the heavy set. The cases are seeded, so the few are
# the first of the many.
cases <- function(cran, heavy) {
  if (heavy_tests()) heavy else cran
}
