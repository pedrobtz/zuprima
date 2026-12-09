module fprint_mod
!--------------------------------------------------------------------------------------------------!
! This module provides a subroutine that prints a string to STDOUT, STDERR, or a normal file.
!
! N.B.: When interfacing the code with MATLAB, this module needs to be revised to use the MATLAB
! MEX function mexPrintf instead of WRITE. This is because the Fortran WRITE cannot write to the
! STDOUT when the code is interfaced with MATLAB, since the STDOUT is hijacked by MEX. See
! https://stackoverflow.com/questions/26271154/how-can-i-make-a-mex-function-printf-while-its-running
! https://www.mathworks.com/matlabcentral/answers/132527-in-mex-files-where-does-output-to-stdout-and-stderr-go
!
! Coded by Zaikun ZHANG (www.zhangzk.net) based on Powell's code and papers.
!
! Started: July 2020
!
! Last Modified: Sunday, May 21, 2023 AM01:29:25
!--------------------------------------------------------------------------------------------------!

implicit none
private
public :: fprint


contains


subroutine fprint(string, funit, fname, faction)
!--------------------------------------------------------------------------------------------------!
! zuprima: upstream writes STRING to STDOUT, STDERR or a file, line by line. PRIMA prints only when
! IPRINT is not 0, and zuprima always passes 0; even so, the WRITE, OPEN and CLOSE statements would
! link the Fortran runtime's I/O, which an R package must not hold. STRING goes to
! zpr_prima_fprint() (C, in zuprima's src/zpr_prima_hooks.c) instead, which discards it.
!--------------------------------------------------------------------------------------------------!
use, intrinsic :: iso_c_binding, only : C_CHAR, C_INT
use, non_intrinsic :: consts_mod, only : STDOUT, STDERR
implicit none

! Inputs
character(len=*), intent(in) :: string
integer, intent(in), optional :: funit
character(len=*), intent(in), optional :: fname
character(len=*), intent(in), optional :: faction

interface
    subroutine zpr_prima_fprint(string, string_len, to_file) bind(C, name="zpr_prima_fprint")
    import :: C_CHAR, C_INT
    implicit none
    character(kind=C_CHAR), intent(in) :: string(*)
    integer(C_INT), intent(in), value :: string_len
    integer(C_INT), intent(in), value :: to_file
    end subroutine zpr_prima_fprint
end interface

! Local variables
integer(C_INT) :: to_file  ! 1 when upstream would have written to a file

to_file = 0_C_INT
if (present(fname) .or. present(faction)) then
    to_file = 1_C_INT
elseif (present(funit)) then
    to_file = merge(0_C_INT, 1_C_INT, funit == STDOUT .or. funit == STDERR)
end if
call zpr_prima_fprint(string, int(len(string), C_INT), to_file)
end subroutine fprint


end module fprint_mod
