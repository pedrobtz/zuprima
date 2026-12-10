# The R suite as CI runs it, against the installed package: from the package
# root after `R CMD INSTALL .`, run `Rscript tools/ci-run-tests.R`. A file,
# not `Rscript -e`, because a multi-line `-e` dies on Windows before it runs
# anything. The coverage workflow's native job runs it.
#
# The tests run in the package's namespace, as under R CMD check, so internal
# functions are visible to them.
#
# Shuffled (the definition of done's `devtools::test(shuffle = TRUE)`, on
# every run): the tests in each file run in a random order, so one that leans
# on another's leftovers fails here. The seed is printed; ZUPRIMA_TEST_SEED
# replays an order.
#
# testthat rewrites each snapshot file in the order its tests ran, so a
# shuffled run from the source tree reordered tests/testthat/_snaps/*.md
# (#37). The runner keeps every snapshot file as it was: a file whose
# snapshots only moved is put back; one whose snapshots changed (added,
# dropped or rewritten without a failure, as a new snapshot is) fails the
# run, and is left as testthat wrote it, for review with git diff.
library(testthat)
library(zuprima)

snaps_dir <- file.path("tests", "testthat", "_snaps")

# Every file under _snaps/, by path, as its lines.
read_snaps <- function(dir) {
  files <- list.files(dir, recursive = TRUE, all.files = TRUE)
  stats::setNames(
    lapply(file.path(dir, files), readLines, warn = FALSE),
    files
  )
}

# A snapshot file's blocks, one per test ("# <test>" and its lines),
# sorted: two files with the same blocks in another order are the same.
snap_blocks <- function(lines) {
  starts <- cumsum(startsWith(lines, "# "))
  blocks <- vapply(
    split(lines, starts),
    function(block) paste(sub("\\s+$", "", block), collapse = "\n"),
    character(1)
  )
  sort(unname(blocks[nzchar(trimws(blocks))]))
}

# Puts back the files whose snapshots only moved; returns the paths of
# those that changed otherwise (or appeared, or went).
settle_snaps <- function(before, dir) {
  after <- read_snaps(dir)
  changed <- character()
  for (file in union(names(before), names(after))) {
    old <- before[[file]]
    new <- after[[file]]
    if (identical(old, new)) {
      next
    }
    if (
      !is.null(old) &&
        !is.null(new) &&
        identical(snap_blocks(old), snap_blocks(new))
    ) {
      writeLines(old, file.path(dir, file))
    } else {
      changed <- c(changed, file)
    }
  }
  changed
}

seed <- suppressWarnings(as.integer(Sys.getenv("ZUPRIMA_TEST_SEED")))
if (is.na(seed)) {
  seed <- as.integer(Sys.time()) %% 100000L
}
cat("test order seed:", seed, "(ZUPRIMA_TEST_SEED to replay)\n")
set.seed(seed)
snaps_before <- read_snaps(snaps_dir)
changed <- NULL
tryCatch(
  test_dir(
    "tests/testthat",
    package = "zuprima",
    load_package = "installed",
    reporter = "summary",
    stop_on_failure = TRUE,
    shuffle = TRUE
  ),
  finally = changed <- settle_snaps(snaps_before, snaps_dir)
)
if (length(changed) > 0) {
  stop(
    "the run changed these snapshot files; review them with git diff: ",
    paste(file.path(snaps_dir, changed), collapse = ", "),
    call. = FALSE
  )
}
