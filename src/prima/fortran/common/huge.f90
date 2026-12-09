! zuprima: pre-processed from PRIMA fortran/common/huge.F90 by tools/vendor-prima;
! see src/prima/VERSION. Do not edit: change tools/patches/ and re-run it.

module huge_mod
!--------------------------------------------------------------------------------------------------!
! This module provides a function that returns HUGE(X). See infnan.f90 for more comments.
!
! Coded by Zaikun ZHANG (www.zhangzk.net).
!
! Started: July 2020.
!
! Last Modified: Tuesday, February 27, 2024 PM11:02:29
!--------------------------------------------------------------------------------------------------!

implicit none
private
public :: huge_value

interface huge_value
    module procedure huge_value_sp, huge_value_dp
end interface huge_value

contains

pure elemental function huge_value_sp(x) result(y)
use, non_intrinsic :: consts_mod, only : SP
implicit none
real(SP), intent(in) :: x
real(SP) :: y
y = huge(x)
end function huge_value_sp

pure elemental function huge_value_dp(x) result(y)
use, non_intrinsic :: consts_mod, only : DP
implicit none
real(DP), intent(in) :: x
real(DP) :: y
y = huge(x)
end function huge_value_dp

end module huge_mod
