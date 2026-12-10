# Where the CRAN-visible suite's time goes (design section 13: under 15 s on
# every leg, Windows's R CMD check being the slowest: its `Running testthat.R`
# was 14 to 18 s with this script's total, without test-symbols.R, at 10.7 s on
# an i5-8500B, 5 s of it before the first test and the runner's speed varying by
# half; Linux's was 11 s). From the package root
# after `R CMD INSTALL .`:
#
#   Rscript tools/test-times.R            # per file, and the total
#   Rscript tools/test-times.R tests      # the 25 costliest tests too
#
# Heavy sets stay off unless ZUPRIMA_HEAVY_TESTS=true is set, as on CRAN.
# test-symbols.R reads the objects with `nm` here (about 2 s, each object a
# process); under R CMD check it reads libs/symbols.rds, so its share is not
# in R CMD check's time.
library(testthat)
library(zuprima)
results <- as.data.frame(test_dir(
  "tests/testthat",
  package = "zuprima",
  load_package = "installed",
  reporter = "silent",
  stop_on_failure = FALSE
))
files <- stats::aggregate(real ~ file, results, sum)
files <- files[order(-files$real), ]
options(width = 160)
cat("\nSeconds per file\n")
print(files, row.names = FALSE, digits = 3)
cat(sprintf(
  "\nTotal %.1f s, of which test-symbols.R %.1f s (nm; R CMD check reads libs/symbols.rds). Failed or errored: %d, skipped: %d.\n",
  sum(results$real),
  sum(results$real[results$file == "test-symbols.R"]),
  sum(results$failed) + sum(results$error),
  sum(results$skipped)
))
if ("tests" %in% commandArgs(trailingOnly = TRUE)) {
  costly <- results[order(-results$real), c("file", "test", "real")]
  costly$test <- substr(costly$test, 1, 90)
  cat("\nCostliest tests\n")
  print(utils::head(costly, 25), row.names = FALSE, digits = 3)
}
