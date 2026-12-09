# How this build compiled PRIMA's Fortran, from src/zpr/zpr_probe.f90,
# which is compiled with PRIMA's flags: `fortran`, the compiler's
# COMPILER_VERSION(), and `fma_probe`, a * b + c at a = 1 + 2^-30,
# b = 1 - 2^-30 and c = -1, which is 0 when the product is rounded before
# the sum and -2^-60 when the compiler fuses them into one multiply-add.
# The tests use it to decide whether the upstream fixtures can match bit
# for bit (design section 13). `heap_flag`: whether configure gave the
# Fortran compiler flang's -mmlir -fdynamic-heap-array, which keeps PRIMA's
# automatic arrays off the C stack (design D19).
zpr_build <- function() {
  .Call(zpr_build_info, 1 + 2^-30, 1 - 2^-30, -1)
}
