# R_init_zuprima is the only symbol the shared object exports (design
# section 12): hidden visibility from src/Makevars, and zuprima-win.def on
# Windows. Stage 1 adds the check on the object files for the Fortran
# runtime's stop and I/O symbols.

test_that("the shared object exports only R_init_zuprima", {
  expect_identical(
    exported_symbols(zuprima_shared_object()),
    "R_init_zuprima"
  )
})

test_that("routines are reached through registration only", {
  # R's own record of the DLL, set by R_useDynamicSymbols(dll, FALSE) and
  # R_forceSymbols(dll, TRUE) in R_init_zuprima.
  dll <- unclass(getLoadedDLLs()[["zuprima"]])
  expect_false(dll[["dynamicLookup"]])
  expect_true(dll[["forceSymbols"]])
})
