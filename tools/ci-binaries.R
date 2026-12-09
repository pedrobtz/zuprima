# pre-install for the R-devel Linux legs (r-actions README, "pre-install"),
# run by R-CMD-check.yaml before the dependency install. No repository those
# jobs use carries R-devel binaries, so every Suggests built from source,
# and the Rcpp -> RcppEigen -> lme4 chain alone took about 2.5 minutes of a
# 5m45s clang23 leg (2026-12-09, pull request #15). cran.r-universe.dev
# builds Linux binaries of CRAN's releases for R-devel on the distribution
# the r-hub images use: install the Suggests and their dependencies from
# there. pak keeps an installed package that satisfies DESCRIPTION, so the
# install that follows leaves them alone and builds only what is missing.
# If r-universe has no index for this R, nothing is installed here and the
# ordinary install builds everything, slower but the same.
if (
  R.version$status != "Under development (unstable)" ||
    Sys.info()[["sysname"]] != "Linux"
) {
  quit(save = "no")
}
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
suggests <- intersect(suggests[nzchar(suggests)], rownames(available))
cat("binaries from", repo, "for:", suggests, "\n")
utils::install.packages(suggests, repos = repo, available = available)
