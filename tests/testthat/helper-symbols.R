# Reading the built shared object's symbol tables, for test-symbols.R.
#
# The only reason to skip is a missing tool: nm, or objdump on Windows,
# where a DLL's exports are in its export table rather than its symbol
# table. Every CI leg has binutils or LLVM's equivalent, so there the check
# runs.

zuprima_shared_object <- function() {
  dll <- getLoadedDLLs()[["zuprima"]]
  if (is.null(dll)) {
    fail("zuprima's shared object is not loaded")
  }
  dll[["path"]]
}

# The tool's output, one line per element. A missing tool skips, saying
# which; a non-zero exit fails, since an empty listing would pass a check.
symbol_tool <- function(tool, args) {
  path <- Sys.which(tool)
  if (!nzchar(path)) {
    skip(paste(tool, "is not on the PATH, so the symbol table cannot be read"))
  }
  out <- suppressWarnings(system2(path, args, stdout = TRUE, stderr = FALSE))
  status <- attr(out, "status")
  if (!is.null(status) && status != 0) {
    fail(paste(tool, "exited with status", status))
  }
  out
}

# Symbols the linker or a coverage runtime defines, not zuprima. A build
# instrumented for coverage (covr, or coverage.yaml's native job) links
# libgcov or LLVM's profile runtime, which export their own symbols:
# libgcov's mangle_path (GCC 13 and later), and the reset_fn_list and
# writeout_fn_list of LLVM's gcov-compatible runtime (Apple clang). Those
# are dropped only when the object is instrumented, so the same name in an
# ordinary build still fails the check.
foreign_symbol <- function(names, instrumented) {
  linker <- names %in% c("_init", "_fini", "_edata", "_end", "__bss_start")
  runtime <- grepl("^(__gcov_|__llvm_)", names) |
    names %in% c("mangle_path", "reset_fn_list", "writeout_fn_list")
  linker | (instrumented & runtime)
}

# TRUE when the object carries a coverage runtime: its full symbol table
# names gcov's or LLVM's profiling entry points.
coverage_instrumented <- function(path) {
  all <- symbol_tool("nm", shQuote(path))
  any(grepl("__gcov_|__llvm_profile_", all))
}

# Names of the symbols the shared object at `path` exports.
exported_symbols <- function(path) {
  if (.Platform$OS.type == "windows") {
    names <- windows_exports(symbol_tool("objdump", c("-p", shQuote(path))))
  } else {
    darwin <- Sys.info()[["sysname"]] == "Darwin"
    # macOS: external and defined. ELF: the dynamic symbol table, defined.
    args <- if (darwin) "-gU" else c("-D", "--defined-only")
    out <- symbol_tool("nm", c(args, shQuote(path)))
    fields <- strsplit(trimws(out[nzchar(trimws(out))]), "[[:space:]]+")
    # Absolute symbols ("A") are the linker's, not the package's.
    absolute <- vapply(
      fields,
      function(x) length(x) >= 2 && x[[length(x) - 1]] == "A",
      logical(1)
    )
    names <- vapply(fields[!absolute], function(x) x[[length(x)]], "")
    names <- sub("@.*$", "", names)
    if (darwin) {
      names <- sub("^_", "", names)
    }
  }
  instrumented <- .Platform$OS.type != "windows" &&
    coverage_instrumented(path)
  sort(unique(names[!foreign_symbol(names, instrumented)]))
}

# The names in `objdump -p`'s export table: the rows after its header, up to
# the first blank line. Rows read "[   0] name" or, in newer binutils,
# "+base[   1]  0000 name"; the name is the last field.
windows_exports <- function(out) {
  start <- grep("[Ordinal/Name Pointer] Table", out, fixed = TRUE)
  if (length(start) == 0) {
    return(character())
  }
  rows <- out[-seq_len(start[[1]])]
  end <- which(!nzchar(trimws(rows)))
  if (length(end) > 0) {
    rows <- rows[seq_len(end[[1]] - 1)]
  }
  rows <- rows[grepl("\\[\\s*[0-9]+\\]", rows)]
  sub("^.*\\s", "", trimws(rows))
}
