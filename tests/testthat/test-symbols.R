# R_init_zuprima is the only symbol the shared object exports (design
# section 12): hidden visibility for C, the linker's export list for
# PRIMA's Fortran (configure, src/zuprima.map), and zuprima-win.def on
# Windows. zuprima's own object files, PRIMA's included, reference no exit,
# abort, stdio or Fortran STOP and I/O (design section 8.2): the object
# files, because the flang runtime is linked statically, so the shared
# object holds its I/O whoever calls it.

test_that("the shared object exports only R_init_zuprima", {
  expect_identical(
    exported_symbols(zuprima_shared_object()),
    "R_init_zuprima"
  )
})

test_that("readobj_exports() reads llvm-readobj's export listing (#77)", {
  # llvm-readobj 19.1.7's --coff-exports output for a DLL exporting two
  # functions, as Rtools45-aarch64 printed it on a windows-11-arm runner.
  out <- c(
    "",
    "File: t.dll",
    "Format: COFF-ARM64",
    "Arch: aarch64",
    "AddressSize: 64bit",
    "Export {",
    "  Ordinal: 1",
    "  Name: R_init_t",
    "  RVA: 0x14B8",
    "}",
    "Export {",
    "  Ordinal: 2",
    "  Name: probe_one",
    "  RVA: 0x14A8",
    "}"
  )
  expect_identical(readobj_exports(out), c("R_init_t", "probe_one"))
  expect_identical(readobj_exports(character()), character())
})

test_that("routines are reached through registration only", {
  # R's own record of the DLL, set by R_useDynamicSymbols(dll, FALSE) and
  # R_forceSymbols(dll, TRUE) in R_init_zuprima.
  dll <- unclass(getLoadedDLLs()[["zuprima"]])
  expect_false(dll[["dynamicLookup"]])
  expect_true(dll[["forceSymbols"]])
})

test_that("only the linker's and an instrumented build's runtime symbols are ignored", {
  # foreign_symbol() decides what exported_symbols() leaves out; leaving out
  # too much would let a leaked export pass.
  names <- c(
    "R_init_zuprima",
    "zpr_leak",
    "mangle_path",
    "writeout_fn_list",
    "__gcov_init",
    "_init"
  )
  expect_identical(
    names[foreign_symbol(names, instrumented = FALSE)],
    "_init"
  )
  expect_identical(
    names[foreign_symbol(names, instrumented = TRUE)],
    c("mangle_path", "writeout_fn_list", "__gcov_init", "_init")
  )
})

test_that("zuprima's object files reference no exit, abort, stdio or Fortran STOP and I/O", {
  symbols <- object_symbols()
  # The listing is not empty: PRIMA's objects and zuprima's own are there.
  expect_true(any(startsWith(names(symbols), "prima/fortran/")))
  expect_true(any(startsWith(names(symbols), "prima/c/")))
  expect_true("zpr_prima_hooks.o" %in% basename(names(symbols)))
  # "object: symbol" for each forbidden reference, so a failure names both.
  bad <- unlist(lapply(names(symbols), function(object) {
    s <- symbols[[object]]
    s <- s[forbidden_symbol(s)]
    if (length(s) > 0) paste0(object, ": ", s)
  }))
  expect_null(bad)
})

test_that("the forbidden-symbol list catches the runtimes' STOP, I/O and stdio", {
  # forbidden_symbol() is the check's whole judgement: a name it misses is a
  # leak that passes.
  forbidden <- c(
    "_gfortran_st_write",
    "_gfortran_st_read",
    "_gfortran_st_open",
    "_gfortran_stop_string",
    "_gfortran_stop_numeric",
    "_gfortran_error_stop_string",
    "_gfortran_random_r8",
    "_FortranAioBeginExternalListOutput",
    "_FortranAioOutputAscii",
    "_FortranAStopStatement",
    "_FortranAStopStatementText",
    "_FortranAExit",
    "exit",
    "abort",
    "printf",
    "__printf_chk",
    "puts",
    "stderr",
    "__stderrp",
    "__sprintf_chk",
    "rand",
    "__assert_fail"
  )
  allowed <- c(
    "snprintf",
    "strtod",
    "malloc",
    "_gfortran_concat_string",
    "_gfortran_os_error_at",
    "_FortranAAllocatableAllocate",
    "__debug_mod_MOD_errstop",
    "zpr_prima_errstop",
    "R_init_zuprima"
  )
  expect_true(all(forbidden_symbol(forbidden)))
  expect_false(any(forbidden_symbol(allowed)))
})

test_that("zuprima's own C allocates only through R (#51)", {
  # CLAUDE.md's invariant: alloc-failure.yaml exempts every allocation
  # called from zuprima.so (PRIMA's), so a direct malloc() in zuprima's own
  # C would be neither counted nor failed. Its objects are src/zpr_*.o and
  # src/zuprima.o; PRIMA's (prima/) and the probe's (zpr/) may allocate.
  symbols <- object_symbols()
  own <- names(symbols)[grepl("^(zpr_[^/]*|zuprima)\\.o$", names(symbols))]
  expect_setequal(
    own,
    c(
      "zpr_eval.o",
      "zpr_prima_hooks.o",
      "zpr_result.o",
      "zpr_run.o",
      "zpr_validate.o",
      "zuprima.o"
    )
  )
  bad <- unlist(lapply(own, function(object) {
    s <- symbols[[object]]
    s <- s[c_allocator(s)]
    if (length(s) > 0) paste0(object, ": ", s)
  }))
  expect_null(bad)
})

test_that("c_allocator() names the C library's allocators and not R's", {
  expect_true(all(c_allocator(c(
    "malloc",
    "calloc",
    "realloc",
    "free",
    "posix_memalign",
    "aligned_alloc",
    "reallocf",
    "valloc",
    "memalign",
    "strdup"
  ))))
  expect_false(any(c_allocator(c(
    "R_chk_calloc",
    "R_chk_realloc",
    "R_chk_free",
    "R_alloc",
    "Rf_allocVector",
    "memcpy",
    "free_list"
  ))))
})
