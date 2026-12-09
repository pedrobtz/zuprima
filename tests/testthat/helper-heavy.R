# Heavy problem sets (design section 13) run only when asked: CRAN's suite
# must stay under 15 s. ZUPRIMA_HEAVY_TESTS=true turns them on; the coverage
# workflow's native job sets it, so they run on CI on every pull request.
skip_heavy <- function() {
  if (identical(tolower(Sys.getenv("ZUPRIMA_HEAVY_TESTS")), "true")) {
    return(invisible(TRUE))
  }
  skip("heavy problem set; set ZUPRIMA_HEAVY_TESTS=true to run it")
}
