# The vendored PRIMA is what src/prima/VERSION says it is (design section 8,
# D10), and the upstream fixtures were made from that same commit (D11).
# tools/vendor-prima writes VERSION; .github/workflows/vendor.yaml also
# re-vendors from upstream and compares.

test_that("every vendored file has the SHA-256 that VERSION records, and no other file is there", {
  skip_if_not(
    exists("sha256sum", envir = asNamespace("tools")),
    "tools::sha256sum() needs R 4.5 or later"
  )
  dir <- zuprima_source_dir()
  skip_if(is.null(dir), "the package's sources are not beside its tests")
  prima <- file.path(dir, "src", "prima")
  version <- read_prima_version(file.path(prima, "VERSION"))

  files <- list.files(prima, recursive = TRUE, all.files = TRUE)
  files <- sort(files[files != "VERSION" & !build_product(files)])
  # Both directions: nothing vendored is unrecorded, nothing recorded is
  # missing.
  expect_identical(files, sort(names(version$sha256)))

  sha256sum <- get("sha256sum", envir = asNamespace("tools"))
  actual <- sha256sum(file.path(prima, names(version$sha256)))
  names(actual) <- names(version$sha256)
  expect_identical(actual, version$sha256)
})

test_that("the fixtures come from the commit VERSION records", {
  dir <- zuprima_source_dir()
  skip_if(is.null(dir), "the package's sources are not beside its tests")
  version <- read_prima_version(file.path(dir, "src", "prima", "VERSION"))
  expect_match(version$fields$commit, "^[0-9a-f]{40}$")

  fixtures <- list.files(test_path("fixtures"), pattern = "^prima-.*\\.json$")
  expect_setequal(
    fixtures,
    paste0(
      "prima-",
      c("uobyqa", "newuoa", "bobyqa", "lincoa", "cobyla"),
      ".json"
    )
  )
  for (f in fixtures) {
    lines <- readLines(test_path("fixtures", f), warn = FALSE)
    commit <- regmatches(
      lines,
      regexpr('(?<="commit": ")[0-9a-f]{40}', lines, perl = TRUE)
    )
    expect_identical(commit, version$fields$commit, label = f)
  }
})
