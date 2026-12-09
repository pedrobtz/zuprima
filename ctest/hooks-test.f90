! The C hooks of patches 0001 and 0002 against what they replace
! (roadmap Stage 1). Prints one line per check, "ok" or "FAIL", and stops
! with code 1 if any failed. This is a test program, so it may use Fortran
! I/O, which the package itself must not.
!
!  - Patch 0002: num2str() on a double, which now formats through
!    zpr_prima_real2str(), equals the compiler's own WRITE with the format
!    upstream used, 1PEw.dEe, for values at the edges of that format.
!  - Patch 0001: validate() on a false condition calls errstop(), which
!    records the message and the code and returns, where upstream ended the
!    process with ERROR STOP.
program hooks_test
use, intrinsic :: iso_c_binding, only : C_INT
use, intrinsic :: ieee_arithmetic, only : ieee_value, ieee_quiet_nan, ieee_positive_inf, ieee_negative_inf
use, non_intrinsic :: consts_mod, only : RP
use, non_intrinsic :: debug_mod, only : validate
use, non_intrinsic :: infos_mod, only : VALIDATION_FAILS
use, non_intrinsic :: string_mod, only : num2str
implicit none

interface
    subroutine zpr_prima_hooks_reset() bind(C, name="zpr_prima_hooks_reset")
    end subroutine zpr_prima_hooks_reset
    function zpr_prima_errstop_count() result(n) bind(C, name="zpr_prima_errstop_count")
        import :: C_INT
        integer(C_INT) :: n
    end function zpr_prima_errstop_count
    function zpr_prima_errstop_code() result(n) bind(C, name="zpr_prima_errstop_code")
        import :: C_INT
        integer(C_INT) :: n
    end function zpr_prima_errstop_code
end interface

integer :: failures
integer :: i, j
real(RP) :: values(16)
integer :: ndgt(4), nexp(3)

failures = 0
values = [0.0_RP, -0.0_RP, 1.0_RP, -1.5_RP, 0.1_RP, 2.0_RP / 3.0_RP, 9.9999999999999999e-1_RP, &
    & 123456.789_RP, 1.0e-10_RP, 1.0e100_RP, -1.0e-300_RP, 5.0e-324_RP, tiny(0.0_RP), &
    & huge(0.0_RP), 1.0e+99_RP, 9.5_RP]
ndgt = [0, 1, 5, 16]
nexp = [1, 2, 3]

! The default format, as PRIMA's messages use it.
do i = 1, size(values)
    call compare(values(i), 16, 3, num2str(values(i)))
end do
! Other widths, digits and exponents, including exponents too wide.
do i = 1, size(values)
    do j = 1, size(ndgt)
        call compare(values(i), ndgt(j), nexp(1), num2str(values(i), ndgt(j), nexp(1)))
        call compare(values(i), ndgt(j), nexp(2), num2str(values(i), ndgt(j), nexp(2)))
        call compare(values(i), ndgt(j), nexp(3), num2str(values(i), ndgt(j), nexp(3)))
    end do
end do
! Values that are not finite: gfortran's list-directed spelling, which the
! hook writes for every compiler.
call expect(num2str(ieee_value(0.0_RP, ieee_quiet_nan)) == 'NaN', 'num2str(NaN) is NaN')
call expect(num2str(ieee_value(0.0_RP, ieee_positive_inf)) == 'Infinity', 'num2str(Inf) is Infinity')
call expect(num2str(ieee_value(0.0_RP, ieee_negative_inf)) == '-Infinity', 'num2str(-Inf) is -Infinity')

! validate() returns, with the failure recorded.
call zpr_prima_hooks_reset()
call validate(.false., 'a condition that does not hold', 'HOOKS_TEST')
call expect(zpr_prima_errstop_count() == 1, 'validate(.false.) returns, with errstop recorded once')
call expect(zpr_prima_errstop_code() == VALIDATION_FAILS, 'errstop records VALIDATION_FAILS')
call validate(.true., 'a condition that holds', 'HOOKS_TEST')
call expect(zpr_prima_errstop_count() == 1, 'validate(.true.) records nothing')

if (failures > 0) then
    print '(I0, A)', failures, ' check(s) failed'
    error stop 1
end if
print '(A)', 'all checks passed'

contains

subroutine compare(x, d, e, got)
real(RP), intent(in) :: x
integer, intent(in) :: d, e
character(len=*), intent(in) :: got
character(len=64) :: fmt, want
character(len=32) :: label

write (fmt, '(A, I0, A, I0, A, I0, A)') '(1PE', d + e + 5, '.', d, 'E', e, ')'
write (want, fmt) x
write (label, '(A)') trim(fmt)
! Leading spaces count: real2str keeps them.
if (len(got) == len_trim(want) .and. got == trim(want)) then
    print '(A, ES24.16E3, 1X, A)', 'ok   ', x, trim(label)
else
    print '(A, ES24.16E3, 1X, A, 4A)', 'FAIL ', x, trim(label), ' want "', trim(want), '" got "', got//'"'
    failures = failures + 1
end if
end subroutine compare

subroutine expect(ok, what)
logical, intent(in) :: ok
character(len=*), intent(in) :: what
if (ok) then
    print '(2A)', 'ok   ', what
else
    print '(2A)', 'FAIL ', what
    failures = failures + 1
end if
end subroutine expect

end program hooks_test
