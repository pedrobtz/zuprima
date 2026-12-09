# pre-install for the R-devel Linux legs (r-actions README, "pre-install"),
# run by R-CMD-check.yaml before the dependency install. Measured on the
# quick clang23 leg (roadmap, Stage 0, 2026-12-09):
#
# - No repository those jobs use carries R-devel binaries, so every Suggests
#   was built from source: 4m50s of a 5m45s leg, the Rcpp, RcppEigen, lme4
#   chain about 2.5 minutes of it.
# - With the binaries, pak still installed the build-time system packages
#   of what it no longer builds (cmake, libuv1-dev, libcurl and libssl
#   headers) and pandoc: 57 MB from archive.ubuntu.com, which took over 3
#   minutes on two runs out of three.
#
# So: install the Suggests and rcmdcheck, with their dependencies, as
# cran.r-universe.dev binaries for this R and distribution; take pandoc
# (which the vignette build needs) from its GitHub release; and, only when
# every one of those packages then loads, turn pak's system-package step off
# for the rest of the job (PKG_SYSREQS=false in GITHUB_ENV). pak keeps an
# installed package that satisfies DESCRIPTION, so the install that follows
# builds nothing. Any failure here leaves the job as it was without this
# script: slower, the same result.
if (
  R.version$status != "Under development (unstable)" ||
    Sys.info()[["sysname"]] != "Linux"
) {
  quit(save = "no")
}

pandoc_version <- "3.14"

os <- readLines("/etc/os-release")
codename <- sub(".*=", "", grep("^VERSION_CODENAME=", os, value = TRUE))
if (length(codename) != 1 || !nzchar(codename)) {
  quit(save = "no")
}
minor <- paste(R.version$major, sub("[.].*", "", R.version$minor), sep = ".")
repo <- sprintf(
  "https://cran.r-universe.dev/bin/linux/%s-%s/%s/",
  codename,
  R.version$arch,
  minor
)
available <- tryCatch(
  utils::available.packages(repos = repo),
  error = function(e) NULL
)
if (is.null(available) || nrow(available) == 0) {
  cat("no binaries at", repo, "; leaving the Suggests to the source install\n")
  quit(save = "no")
}

suggests <- read.dcf("DESCRIPTION", fields = "Suggests")[[1]]
suggests <- trimws(sub("\\(.*", "", strsplit(suggests, ",")[[1]]))
wanted <- c(suggests[nzchar(suggests)], "rcmdcheck")
binaries <- intersect(wanted, rownames(available))
cat("binaries from", repo, "for:", binaries, "\n")
utils::install.packages(binaries, repos = repo, available = available)

loads <- vapply(
  binaries,
  function(p) {
    ok <- requireNamespace(p, quietly = TRUE)
    if (!ok) {
      cat("does not load:", p, "\n")
    }
    ok
  },
  logical(1)
)

has_pandoc <- nzchar(Sys.which("pandoc"))
if (!has_pandoc) {
  url <- sprintf(
    "https://github.com/jgm/pandoc/releases/download/%s/pandoc-%s-linux-amd64.tar.gz",
    pandoc_version,
    pandoc_version
  )
  archive <- tempfile(fileext = ".tar.gz")
  has_pandoc <- tryCatch(
    {
      options(timeout = 300)
      utils::download.file(url, archive, mode = "wb", quiet = TRUE)
      status <- system2(
        "tar",
        c("-xzf", archive, "-C", "/usr/local", "--strip-components=1")
      )
      status == 0 && nzchar(Sys.which("pandoc"))
    },
    error = function(e) FALSE,
    warning = function(w) FALSE
  )
  cat("pandoc", pandoc_version, "from GitHub:", has_pandoc, "\n")
}

env_file <- Sys.getenv("GITHUB_ENV")
if (
  all(loads) && setequal(binaries, wanted) && has_pandoc && nzchar(env_file)
) {
  cat("PKG_SYSREQS=false\n", file = env_file, append = TRUE)
  cat("every package loads and pandoc is in place: pak's apt step is off\n")
} else {
  cat("leaving pak's system-package step on\n")
}
