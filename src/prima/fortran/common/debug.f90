! zuprima: pre-processed from PRIMA fortran/common/debug.F90 by tools/vendor-prima;
! see src/prima/VERSION. Do not edit: change tools/patches/ and re-run it.

module debug_mod
!--------------------------------------------------------------------------------------------------!
! This is a module defining some procedures concerning debugging, errors, and warnings.
!
! Coded by Zaikun ZHANG (www.zhangzk.net).
!
! Started: July 2020.
!
! Last Modified: Tue 09 Sep 2025 11:53:28 PM CST
!--------------------------------------------------------------------------------------------------!
implicit none
private
public :: assert, validate, wassert, backtr, warning, errstop

contains

subroutine assert(condition, description, srname)
!--------------------------------------------------------------------------------------------------!
! This subroutine checks whether ASSERTION is true.
! If no but DEBUGGING is true, print the following message to STDERR and then stop the program:
! 'ERROR: ' // SRNAME // 'Assertion fails: ' // DESCRIPTION
! MATLAB analogue: assert(condition, sprintf('%s: Assertion fails: %s', srname, description))
! Python analogue: assert condition, srname + ': Assertion fails: ' + description
! C analogue: assert(condition)  
! N.B.: As in C, we design ASSERT to operate only in the debug mode, i.e., when 0 == 1;
! when 0 == 0, ASSERT does nothing. For the checking that should take effect in both
! the debug and release modes, use VALIDATE (see below) instead. In the optimized mode of Python
! (python -O), the Python `assert` will also be ignored. MATLAB does not behave in this way.
!--------------------------------------------------------------------------------------------------!
use, non_intrinsic :: consts_mod, only : DEBUGGING
use, non_intrinsic :: infos_mod, only : ASSERTION_FAILS
implicit none
logical, intent(in) :: condition  ! A condition that is expected to be true
character(len=*), intent(in) :: description  ! Description of the condition in human language
character(len=*), intent(in) :: srname  ! Name of the subroutine that calls this procedure
if (DEBUGGING .and. .not. condition) then
    call errstop(trim(adjustl(srname)), 'Assertion fails: '//trim(adjustl(description)), ASSERTION_FAILS)
end if
end subroutine assert

subroutine validate(condition, description, srname)
!--------------------------------------------------------------------------------------------------!
! This subroutine checks whether CONDITION is true.
! If no, print the following message to STDERR and then stop the program:
! 'ERROR: ' // SRNAME // 'Validation fails: ' // DESCRIPTION
! MATLAB analogue: assert(condition, sprintf('%s: Validation fails: %s', srname, description))
! In Python or C, VALIDATE can be implemented following the Fortran implementation below.
! N.B.: ASSERT checks the condition only when debugging, but VALIDATE does it always.
!--------------------------------------------------------------------------------------------------!
use, non_intrinsic :: infos_mod, only : VALIDATION_FAILS
implicit none
logical, intent(in) :: condition  ! A condition that is expected to be true
character(len=*), intent(in) :: description  ! Description of the condition in human language
character(len=*), intent(in) :: srname  ! Name of the subroutine that calls this procedure
if (.not. condition) then
    call errstop(trim(adjustl(srname)), 'Validation fails: '//trim(adjustl(description)), VALIDATION_FAILS)
end if
end subroutine validate

subroutine wassert(condition, description, srname)
!--------------------------------------------------------------------------------------------------!
! This subroutine checks whether CONDITION is true.
! If no but DEBUGGING is true, print the following message to STDERR (but do not stop the program):
! 'Warning: ' // SRNAME // 'Assertion fails: ' // DESCRIPTION
! MATLAB analogue:
! !if ~condition
! !    warning(sprintf('%s: Assertion fails: %s', srname, description))
! !end
! In Python or C, WASSERT can be implemented following the Fortran implementation below.
! N.B.: When DEBUGGING is true, ASSERT stops the program with an error if the condition is false,
! but WASSERT only raises a warning.
!--------------------------------------------------------------------------------------------------!
use, non_intrinsic :: consts_mod, only : DEBUGGING
implicit none
logical, intent(in) :: condition  ! A condition that is expected to be true
character(len=*), intent(in) :: description  ! Description of the condition in human language
character(len=*), intent(in) :: srname  ! Name of the subroutine that calls this procedure
if (DEBUGGING .and. .not. condition) then
    call backtr()
    call warning(trim(adjustl(srname)), 'Assertion fails: '//trim(adjustl(description)))
end if
end subroutine wassert

subroutine errstop(srname, msg, code)
!--------------------------------------------------------------------------------------------------!
! zuprima: upstream prints the message to STDERR and ends the program with ERROR STOP. Inside R
! that would end the R process, and an R package must not write to STDERR. The message and the
! code go to zpr_prima_errstop() (C, in zuprima's src/zpr_prima_hooks.c), which records them, and
! this subroutine returns to its caller.
!--------------------------------------------------------------------------------------------------!
use, intrinsic :: iso_c_binding, only : C_CHAR, C_INT
implicit none
character(len=*), intent(in) :: srname
character(len=*), intent(in) :: msg
integer, intent(in), optional :: code

interface
    subroutine zpr_prima_errstop(srname, srname_len, msg, msg_len, code) bind(C, name="zpr_prima_errstop")
    import :: C_CHAR, C_INT
    implicit none
    character(kind=C_CHAR), intent(in) :: srname(*)
    integer(C_INT), intent(in), value :: srname_len
    character(kind=C_CHAR), intent(in) :: msg(*)
    integer(C_INT), intent(in), value :: msg_len
    integer(C_INT), intent(in), value :: code
    end subroutine zpr_prima_errstop
end interface

integer(C_INT) :: code_loc

call backtr()

code_loc = 0_C_INT
if (present(code)) then
    code_loc = int(code, C_INT)
end if
call zpr_prima_errstop(srname, int(len(srname), C_INT), msg, int(len(msg), C_INT), code_loc)
end subroutine errstop

subroutine backtr()
!--------------------------------------------------------------------------------------------------!
! This subroutine calls a compiler-dependent intrinsic to show a backtrace if we are in the
! debugging mode, i.e., 0 == 1.
! N.B.:
! 1. The intrinsic is compiler-dependent and does not exist in all compilers. Indeed, it is not
! standard-conforming. Therefore, compilers may warn that a non-standard intrinsic is in use.
! 2. More seriously, if the compiler is instructed to conform to the standards (e.g., gfortran with
! the option -std=f2018) while 0 is set to 1, then the compilation may FAIL when
! linking, complaining that a subroutine cannot be found (e.g., `backtrace` for gfortran). In that
! case, we must either use the `-fall-intrinsics` option of `gfortran`, or set 0 to 0
! in ppf.h. This is also why in this subroutine we do not use the constant DEBUGGING defined in the
! consts_mod module but use the macro 0 in ppf.h.
! 3. As of gfortran 12.1.0, even without calling `backtrace`, a backtrace is printed when the
! program is stopped by an error stop. Therefore, in `errstop`, we do not call `backtr` if the
! compiler is gfortran. However, we cannot remove `backtrace` in `backtr`, because `backtr` is
! also invoked in `wassert`, where `backtrace` is still needed as error stop is not involved.
!--------------------------------------------------------------------------------------------------!
end subroutine backtr

subroutine warning(srname, msg)
!--------------------------------------------------------------------------------------------------!
! zuprima: upstream prints the warning to STDERR, which an R package must not do. It goes to
! zpr_prima_warning() (C, in zuprima's src/zpr_prima_hooks.c) instead, which records it.
!--------------------------------------------------------------------------------------------------!
use, intrinsic :: iso_c_binding, only : C_CHAR, C_INT
implicit none
character(len=*), intent(in) :: srname
character(len=*), intent(in) :: msg

interface
    subroutine zpr_prima_warning(srname, srname_len, msg, msg_len) bind(C, name="zpr_prima_warning")
    import :: C_CHAR, C_INT
    implicit none
    character(kind=C_CHAR), intent(in) :: srname(*)
    integer(C_INT), intent(in), value :: srname_len
    character(kind=C_CHAR), intent(in) :: msg(*)
    integer(C_INT), intent(in), value :: msg_len
    end subroutine zpr_prima_warning
end interface

call zpr_prima_warning(srname, int(len(srname), C_INT), msg, int(len(msg), C_INT))
end subroutine warning

end module debug_mod
