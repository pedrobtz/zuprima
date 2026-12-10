# zuprima_info() (design section 5, D9): the PRIMA facts come from
# R/prima-version.R, which tools/vendor-prima writes from what
# src/prima/VERSION records; the build facts are zpr_build()'s.

test_that("the PRIMA fields are what VERSION records", {
  dir <- zuprima_source_dir()
  skip_if(is.null(dir), "the package's sources are not beside its tests")
  recorded <- read_prima_version(file.path(dir, "src", "prima", "VERSION"))$fields
  info <- zuprima_info()
  quick_expectations({
    expect_identical(info$prima_commit, recorded$commit)
    expect_identical(info$prima_commit_date, recorded[["commit-date"]])
    expect_identical(info$prima_release, recorded$release)
    expect_identical(info$patches, strsplit(recorded$patches, " ")[[1]])
    expect_match(info$prima_commit, "^[0-9a-f]{40}$")
  })
})

test_that("the build fields are zpr_build()'s and the list is in its fixed order", {
  info <- zuprima_info()
  build <- zpr_build()
  quick_expectations({
    expect_identical(
      names(info),
      c(
        "version", "prima_commit", "prima_commit_date", "prima_release",
        "patches", "fortran", "fma", "heap_flag"
      )
    )
    expect_identical(info$fortran, build$fortran)
    expect_identical(info$fma, build$fma_probe != 0)
    expect_identical(info$heap_flag, build$heap_flag)
    expect_identical(info$version, as.character(utils::packageVersion("zuprima")))
    expect_false(is.object(info))
  })
})
