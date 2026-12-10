# The package's source tree and its object files, for test-vendor.R and
# test-symbols.R.
#
# devtools::test() runs in the source tree, so it is two levels up. R CMD
# check runs a copy of the tests in zuprima.Rcheck/tests/testthat and keeps
# the unpacked sources in zuprima.Rcheck/00_pkg_src/zuprima. NULL when
# neither exists, as when the tests of an installed package are run.
zuprima_source_dir <- function() {
  candidates <- c(
    test_path("..", ".."),
    test_path("..", "..", "00_pkg_src", "zuprima")
  )
  for (dir in candidates) {
    if (file.exists(file.path(dir, "src", "prima", "VERSION"))) {
      return(normalizePath(dir))
    }
  }
  NULL
}

# src/prima/VERSION as a list: the "key: value" lines, and the SHA-256 of
# every vendored file, a named character vector, from the lines after
# "sha256:".
read_prima_version <- function(path) {
  lines <- readLines(path, warn = FALSE)
  at <- match("sha256:", lines)
  if (is.na(at)) {
    fail(paste("no sha256: line in", path))
  }
  head <- lines[seq_len(at - 1)]
  head <- head[!startsWith(head, "#")]
  fields <- sub("^[^:]*: ?", "", head)
  names(fields) <- sub(":.*$", "", head)
  sums <- lines[-seq_len(at)]
  sums <- sums[nzchar(sums)]
  hashes <- sub(" .*$", "", sums)
  names(hashes) <- sub("^[0-9a-f]+ +", "", sums)
  list(fields = as.list(fields), sha256 = hashes)
}

# Files a build leaves beside the vendored sources: objects, and the
# coverage tools' notes and counts.
build_product <- function(files) {
  grepl("\\.(o|obj|gcno|gcda|so|dll|dylib)$", files)
}

# The symbol names, defined and undefined, of each of zuprima's own object
# files: a named list, one character vector per object. Prefers
# libs/symbols.rds, the table R CMD INSTALL writes under R CMD check;
# otherwise runs nm on the objects devtools::test() or covr built in the
# source tree. Skips only when neither exists. Read once a session: nm
# over PRIMA's objects takes two seconds.
object_symbols <- function() {
  if (is.null(object_symbols_cache$symbols)) {
    object_symbols_cache$symbols <- read_object_symbols()
  }
  object_symbols_cache$symbols
}

object_symbols_cache <- new.env()

read_object_symbols <- function() {
  rds <- system.file(
    "libs",
    .Platform$r_arch,
    "symbols.rds",
    package = "zuprima"
  )
  if (nzchar(rds)) {
    tables <- readRDS(rds)
    symbols <- lapply(tables, function(tab) unname(tab[, "name"]))
  } else {
    dir <- zuprima_source_dir()
    objects <- if (is.null(dir)) {
      character()
    } else {
      list.files(
        file.path(dir, "src"),
        pattern = "\\.o$",
        recursive = TRUE
      )
    }
    if (length(objects) == 0) {
      skip("neither libs/symbols.rds nor built objects in src/ to read")
    }
    symbols <- lapply(objects, function(o) {
      out <- symbol_tool("nm", shQuote(file.path(dir, "src", o)))
      out <- trimws(out[nzchar(trimws(out))])
      vapply(strsplit(out, "[[:space:]]+"), function(x) x[[length(x)]], "")
    })
    names(symbols) <- objects
  }
  if (Sys.info()[["sysname"]] == "Darwin") {
    # Mach-O prefixes every C name with an underscore.
    symbols <- lapply(symbols, function(s) sub("^_", "", s))
  }
  symbols
}

# The names R's compiled-code check reports (tools:::so_symbol_names_table)
# and their relatives: the C library's exit, abort, stdio and random number
# generator, and the Fortran runtimes' STOP, I/O and random numbers, of
# gfortran (_gfortran_*) and of flang (_FortranA*).
forbidden_symbol <- function(names) {
  c_library <- c(
    "abort",
    "exit",
    "_exit",
    "_Exit",
    "printf",
    "__printf_chk",
    "vprintf",
    "__vprintf_chk",
    "puts",
    "putchar",
    "stdout",
    "stderr",
    "__stdoutp",
    "__stderrp",
    "sprintf",
    "__sprintf_chk",
    "vsprintf",
    "__vsprintf_chk",
    "rand",
    "rand_r",
    "random",
    "srand",
    "srandom",
    "srand48",
    "__assert_fail",
    "__assert_rtn",
    "__assert"
  )
  fortran <- paste0(
    "^_gfortran_(st_|stop_|error_stop_|exit_|abort$|rand$|random_|arandom_)",
    "|^_FortranA(io|StopStatement|FailImageStatement|PauseStatement|Exit$|",
    "Abort|Random)"
  )
  names %in% c_library | grepl(fortran, names)
}

# The C library's allocators, which zuprima's own C must not call (it
# allocates through R_alloc(), R_Calloc() and R's vectors): anything R's
# allocation-failure sweep would not see (#51).
c_allocator <- function(names) {
  names %in%
    c(
      "malloc",
      "calloc",
      "realloc",
      "reallocf",
      "free",
      "posix_memalign",
      "aligned_alloc",
      "memalign",
      "valloc",
      "pvalloc",
      "strdup",
      "strndup"
    )
}
