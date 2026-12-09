! zuprima's own Fortran, compiled with PRIMA's flags, which says how this
! build of PRIMA does its arithmetic. The tests compare the results with the
! upstream fixtures bit for bit only on a build that can reproduce them:
! Linux x86_64, gfortran, and no fused multiply-add (design section 13).
! Whether gfortran fuses depends on the flags and the default target, which
! R's FCFLAGS do not show (Ubuntu 26.04's gfortran targets x86-64-v3, with
! FMA), so this file asks the compiler's output itself.
!
! In a subdirectory of src/, so that R, which looks only at the top level,
! still links the package as one without Fortran of its own (design 8.3).
!
! No I/O, no STOP: the forbidden-symbol test reads this object too.

! R = A*B + C, as the compiler compiles it with these flags. With
! A = 1 + 2**-30, B = 1 - 2**-30 and C = -1, A*B is 1 - 2**-60, which rounds
! to 1: R is 0 when the product is rounded before the sum, and -2**-60 when
! the two are fused into one rounding.
subroutine zpr_probe_fma(a, b, c, r) bind(C, name='zpr_probe_fma')
use, intrinsic :: iso_c_binding, only : C_DOUBLE
implicit none
real(C_DOUBLE), intent(in) :: a
real(C_DOUBLE), intent(in) :: b
real(C_DOUBLE), intent(in) :: c
real(C_DOUBLE), intent(out) :: r
r = a * b + c
end subroutine zpr_probe_fma

! The compiler's COMPILER_VERSION(), at most BUFLEN characters into BUF,
! with their number in NCHAR; no terminating NUL.
subroutine zpr_probe_compiler(buf, buflen, nchar) bind(C, name='zpr_probe_compiler')
use, intrinsic :: iso_c_binding, only : C_CHAR, C_INT
use, intrinsic :: iso_fortran_env, only : compiler_version
implicit none
integer(C_INT), intent(in), value :: buflen
character(kind=C_CHAR), intent(out) :: buf(buflen)
integer(C_INT), intent(out) :: nchar
character(len=*), parameter :: version = compiler_version()
integer :: i
nchar = int(min(int(buflen), len(version)), C_INT)
do i = 1, nchar
    buf(i) = version(i:i)
end do
end subroutine zpr_probe_compiler
