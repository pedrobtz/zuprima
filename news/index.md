# Changelog

## zuprima 0.0.0.9000

- Initial CRAN submission.
- Bundles PRIMA, Zaikun Zhang’s Fortran implementation of Powell’s
  derivative-free solvers, with its C interface, at upstream commit
  `2e786b4`, patched so that it never stops R, writes to the console or
  needs an executable stack. It builds with gfortran and with LLVM
  `flang-new`. There is no R function to call it yet.
