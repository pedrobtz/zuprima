module cobyla_c_mod
!--------------------------------------------------------------------------------------------------!
! cobyla_c_mod provides cobyla_c, a simplified interface to cobyla for interoperability with C
!
! Dedicated to the late Professor M. J. D. Powell FRS (1936--2015).
!--------------------------------------------------------------------------------------------------!
use, intrinsic :: iso_c_binding, only : C_FUNPTR, C_NULL_FUNPTR, C_PTR, C_NULL_PTR
implicit none
private
public :: cobyla_c

! zuprima: the C objective, the C callback and the user data, for the duration of one call of
! COBYLA_C. Upstream makes CALCFC and CALLBACK_FCN internal procedures of COBYLA_C, which reach them by
! host association. Passing an internal procedure as an argument needs a trampoline on the stack,
! so the object asks for an executable stack, and glibc 2.41 and later refuse to load a shared
! object that does. Here they are module procedures reading these module variables. COBYLA_C saves
! the previous values and restores them before it returns, so a run started from inside the
! objective or the callback leaves the outer run's context as it was. The pointers are kept as
! TYPE(C_FUNPTR): gfortran gives a module procedure pointer with a BIND(C) interface a global C
! name, which would clash across the five solvers' modules. Module variables are not
! thread-safe; R calls the solvers from one thread.
type(C_FUNPTR), save :: obj_fun = C_NULL_FUNPTR
type(C_FUNPTR), save :: cb_fun = C_NULL_FUNPTR
type(C_PTR), save :: obj_data = C_NULL_PTR


contains


subroutine cobyla_c(m_nlcon, cobjcon_ptr, data_ptr, n, x, f, cstrv, nlconstr, m_ineq, Aineq, bineq, m_eq, Aeq, beq, &
    & xl, xu, f0, nlconstr0, nf, rhobeg, rhoend, ftarget, maxfun, iprint, ctol, callback_ptr, info) bind(C)
use, intrinsic :: iso_c_binding, only : C_DOUBLE, C_INT, C_FUNPTR, C_PTR, C_ASSOCIATED, C_F_PROCPOINTER, C_F_POINTER
use, non_intrinsic :: cobyla_mod, only : cobyla
use, non_intrinsic :: consts_mod, only : RP, IK
use, non_intrinsic :: infnan_mod, only : is_nan
use, non_intrinsic :: memory_mod, only : safealloc
implicit none

! Compulsory arguments
integer(C_INT), intent(in), value :: m_nlcon
type(C_FUNPTR), intent(in), value :: cobjcon_ptr
type(C_PTR), intent(in), value :: data_ptr
integer(C_INT), intent(in), value :: n
real(C_DOUBLE), intent(inout) :: x(n)  ! We cannot use assumed-shape arrays for C interoperability
real(C_DOUBLE), intent(out) :: f
real(C_DOUBLE), intent(out) :: cstrv
real(C_DOUBLE), intent(out) :: nlconstr(m_nlcon)
integer(C_INT), intent(in), value :: m_ineq
real(C_DOUBLE), intent(in) :: Aineq(n, m_ineq)
real(C_DOUBLE), intent(in) :: bineq(m_ineq)
integer(C_INT), intent(in), value :: m_eq
real(C_DOUBLE), intent(in) :: Aeq(n, m_eq)
real(C_DOUBLE), intent(in) :: beq(m_eq)
type(C_PTR), intent(in), value :: xl
type(C_PTR), intent(in), value :: xu
real(C_DOUBLE), intent(in), value :: f0
type(C_PTR), intent(in), value :: nlconstr0
integer(C_INT), intent(out) :: nf
real(C_DOUBLE), intent(in), value :: rhobeg
real(C_DOUBLE), intent(in), value :: rhoend
real(C_DOUBLE), intent(in), value :: ftarget
integer(C_INT), intent(in), value :: maxfun
integer(C_INT), intent(in), value :: iprint
real(C_DOUBLE), intent(in), value :: ctol
type(C_FUNPTR), intent(in), value :: callback_ptr
integer(C_INT), intent(out) :: info

! Local variables
integer(IK) :: info_loc
integer(IK) :: iprint_loc
integer(IK) :: m_nlcon_loc
integer(IK) :: nf_loc
integer(IK), allocatable :: maxfun_loc
! zuprima: the context of the run this one is nested in, if any.
type(C_FUNPTR) :: obj_fun_prev
type(C_FUNPTR) :: cb_fun_prev
type(C_PTR) :: obj_data_prev
real(C_DOUBLE), pointer :: nlconstr0_loc_interm(:)
real(C_DOUBLE), pointer :: xl_loc_interm(:)
real(C_DOUBLE), pointer :: xu_loc_interm(:)
real(RP), allocatable :: Aeq_loc(:, :)
real(RP), allocatable :: Aineq_loc(:, :)
real(RP), allocatable :: beq_loc(:)
real(RP), allocatable :: bineq_loc(:)
real(RP) :: cstrv_loc
real(RP) :: ctol_loc
real(RP) :: f_loc
real(RP) :: ftarget_loc
real(RP), allocatable :: nlconstr_loc(:)
real(RP), allocatable :: x_loc(:)
real(RP), allocatable :: f0_loc
real(RP), allocatable :: nlconstr0_loc(:)
real(RP), allocatable :: rhobeg_loc
real(RP), allocatable :: rhoend_loc
real(RP), allocatable :: xl_loc(:)
real(RP), allocatable :: xu_loc(:)
! zuprima: allocatable, not automatic, so that flang keeps them off the C stack (tools/patches/0004).
allocate (Aeq_loc(m_eq, n))
allocate (Aineq_loc(m_ineq, n))
allocate (beq_loc(m_eq))
allocate (bineq_loc(m_ineq))
allocate (nlconstr_loc(m_nlcon))
allocate (x_loc(n))

! Read the inputs and convert them to the Fortran side types
! Note that `transpose` is needed when reading 2D arrays, since they are stored in the row-major
! order in c but column-major in Fortran.

! The following inputs correspond to compulsory arguments in the Fortran code.
x_loc = real(x, kind(x_loc))
m_nlcon_loc = int(m_nlcon, kind(m_nlcon_loc))
! zuprima: save the context of the run this one is nested in, if any, then set this run's.
obj_fun_prev = obj_fun
cb_fun_prev = cb_fun
obj_data_prev = obj_data
obj_fun = cobjcon_ptr
cb_fun = callback_ptr
obj_data = data_ptr

! The following inputs correspond to optional arguments in the Fortran code.
! Since C does not support optional arguments, we use NaN to represent an absent real scalar, 0 to
! represent an absent integer scalar (all integer arguments are expected positive), and an
! unassociated pointer to represent an absent array. In case of NaN, 0, or unassociated pointers,
! the allocatable variables such as RHOBEG_LOC will be left uninitialized and hence unallocated, and
! then treated as an absent argument when passed to the Fortran code.
! See Sec. 9.7.1.3 (4) and 15.5.2.13 (1) of J3/24-007 (Fortran 2023 Interpretation Document).
Aineq_loc = real(transpose(Aineq), kind(Aineq_loc))
bineq_loc = real(bineq, kind(bineq_loc))
Aeq_loc = real(transpose(Aeq), kind(Aeq_loc))
beq_loc = real(beq, kind(beq_loc))
if (c_associated(xl)) then
    call c_f_pointer(xl, xl_loc_interm, shape=[n])
    call safealloc(xl_loc, int(n, IK))
    xl_loc = real(xl_loc_interm, kind(xl_loc))
end if
if (c_associated(xu)) then
    call c_f_pointer(xu, xu_loc_interm, shape=[n])
    call safealloc(xu_loc, int(n, IK))
    xu_loc = real(xu_loc_interm, kind(xu_loc))
end if
if (c_associated(nlconstr0)) then
    call c_f_pointer(nlconstr0, nlconstr0_loc_interm, shape=[m_nlcon])
    call safealloc(nlconstr0_loc, int(m_nlcon, IK))
    nlconstr0_loc = real(nlconstr0_loc_interm, kind(nlconstr0_loc))
    !!! N.B.: We require that NLCONSTR0 and F0 are either both provided or both absent !!!
    f0_loc = real(f0, kind(f0_loc))
end if
if (.not. is_nan(rhobeg)) then
    rhobeg_loc = real(rhobeg, kind(rhobeg_loc))
end if
if (.not. is_nan(rhoend)) then
    rhoend_loc = real(rhoend, kind(rhoend_loc))
end if
ftarget_loc = real(ftarget, kind(ftarget_loc))
if (maxfun /= 0) then
    maxfun_loc = int(maxfun, kind(maxfun_loc))
end if
iprint_loc = int(iprint, kind(iprint_loc))
ctol_loc = real(ctol, kind(ctol_loc))

! Call the Fortran code
if (c_associated(callback_ptr)) then
    ! If a C callback function is provided, CALLBACK_FCN calls it: we provide it to the algorithm.
    call cobyla(calcfc, m_nlcon_loc, x_loc, f_loc, cstrv=cstrv_loc, nlconstr=nlconstr_loc, Aineq=Aineq_loc, &
        & bineq=bineq_loc, Aeq=Aeq_loc, beq=beq_loc, xl=xl_loc, xu=xu_loc, f0=f0_loc, nlconstr0=nlconstr0_loc, &
        & nf=nf_loc, rhobeg=rhobeg_loc, rhoend=rhoend_loc, ftarget=ftarget_loc, ctol=ctol_loc, maxfun=maxfun_loc, &
        & iprint=iprint_loc, callback_fcn=callback_fcn, info=info_loc)
else
    call cobyla(calcfc, m_nlcon_loc, x_loc, f_loc, cstrv=cstrv_loc, nlconstr=nlconstr_loc, Aineq=Aineq_loc, &
        & bineq=bineq_loc, Aeq=Aeq_loc, beq=beq_loc, xl=xl_loc, xu=xu_loc, f0=f0_loc, nlconstr0=nlconstr0_loc, &
        & nf=nf_loc, rhobeg=rhobeg_loc, rhoend=rhoend_loc, ftarget=ftarget_loc, ctol=ctol_loc, maxfun=maxfun_loc, &
        & iprint=iprint_loc, info=info_loc)
end if

! Write the outputs
! zuprima: restore the context of the run this one is nested in, if any.
obj_fun = obj_fun_prev
cb_fun = cb_fun_prev
obj_data = obj_data_prev

x = real(x_loc, kind(x))
f = real(f_loc, kind(f))
cstrv = real(cstrv_loc, kind(cstrv))
nf = int(nf_loc, kind(nf))
info = int(info_loc, kind(info))
nlconstr = real(nlconstr_loc, kind(nlconstr))

! Deallocate variables not needed any more. We prefer explicit deallocation to the automatic one.
if (allocated(maxfun_loc)) deallocate (maxfun_loc)
if (allocated(rhoend_loc)) deallocate (rhoend_loc)
if (allocated(rhobeg_loc)) deallocate (rhobeg_loc)
if (allocated(xu_loc)) deallocate (xu_loc)
if (allocated(xu_loc)) deallocate (xl_loc)

end subroutine cobyla_c


!--------------------------------------------------------------------------------------------------!
! This subroutine defines `calcfc` using the C function pointer.
! zuprima: a module procedure reading the module variables above, not an internal subroutine; see
! the comment on them.
! This subroutine is identical across 4 out of 5 algorithms; COBYLA requires a slightly different
! signature.
!--------------------------------------------------------------------------------------------------!
subroutine calcfc(x_sub, f_sub, constr_sub)
use, intrinsic :: iso_c_binding, only : C_DOUBLE, C_F_PROCPOINTER
use, non_intrinsic :: cintrf_mod, only : COBJCON
use, non_intrinsic :: consts_mod, only : RP
implicit none
real(RP), intent(in) :: x_sub(:) ! We name some variables _sub to avoid masking the parent variables
real(RP), intent(out) :: f_sub
real(RP), intent(out) :: constr_sub(:)

! Local variables
procedure(COBJCON), pointer :: objcon_ptr
real(C_DOUBLE), allocatable :: x_sub_loc(:)
real(C_DOUBLE) :: f_sub_loc
real(C_DOUBLE), allocatable :: constr_sub_loc(:)
! zuprima: allocatable, not automatic, so that flang keeps them off the C stack (tools/patches/0004).
allocate (x_sub_loc(size(x_sub)))
allocate (constr_sub_loc(size(constr_sub)))

! Read the inputs and convert them to the types specified in COBJCON
x_sub_loc = real(x_sub, kind(x_sub_loc))

! Call the C objective function
call c_f_procpointer(obj_fun, objcon_ptr)
call objcon_ptr(x_sub_loc, f_sub_loc, constr_sub_loc, obj_data)

! Write the output
f_sub = real(f_sub_loc, kind(f_sub))
constr_sub = real(constr_sub_loc, kind(constr_sub))

end subroutine calcfc


!--------------------------------------------------------------------------------------------------!
! This subroutine defines `callback_fcn` using the C function pointer.
! zuprima: a module procedure reading the module variables above, not an internal subroutine; see
! the comment on them.
! This subroutine is identical across all 5 algorithms.
!--------------------------------------------------------------------------------------------------!
subroutine callback_fcn(x_sub, f_sub, nf_sub, tr, cstrv_sub, nlconstr_sub, terminate)
use, intrinsic :: iso_c_binding, only : C_DOUBLE, C_INT, C_BOOL, C_F_PROCPOINTER
use, non_intrinsic :: cintrf_mod, only : CCALLBACK
use, non_intrinsic :: consts_mod, only : RP, IK
use, non_intrinsic :: memory_mod, only : safealloc
implicit none

! Inputs
real(RP), intent(in) :: x_sub(:) ! We name some variables _sub to avoid masking the parent variables
real(RP), intent(in) :: f_sub
integer(IK), intent(in) :: nf_sub
integer(IK), intent(in) :: tr
real(RP), intent(in), optional :: cstrv_sub
real(RP), intent(in), optional :: nlconstr_sub(:)

! Outputs
logical, intent(out), optional :: terminate

! Local variables
procedure(CCALLBACK), pointer :: cb_ptr
integer(C_INT) :: m_nlconstr
integer(C_INT) :: n_sub_loc
integer(C_INT) :: nf_sub_loc
integer(C_INT) :: tr_loc
logical(C_BOOL) :: terminate_loc
real(C_DOUBLE) :: cstrv_sub_loc
real(C_DOUBLE) :: f_sub_loc
real(C_DOUBLE), allocatable :: x_sub_loc(:)
real(C_DOUBLE), allocatable :: nlconstr_sub_loc(:)
! zuprima: allocatable, not automatic, so that flang keeps them off the C stack (tools/patches/0004).
allocate (x_sub_loc(size(x_sub)))

! Read the inputs and convert them to the types specified in CCALLBACK
n_sub_loc = size(x_sub)
x_sub_loc = real(x_sub, kind(x_sub_loc))
f_sub_loc = real(f_sub, kind(f_sub_loc))
nf_sub_loc = int(nf_sub, kind(nf_sub_loc))
tr_loc = int(tr, kind(tr_loc))

! Set the constraint violation to a sensible default value if it is not provided.
if (present(cstrv_sub)) then
    cstrv_sub_loc = real(cstrv_sub, kind(cstrv_sub_loc))
else
    cstrv_sub_loc = 0.0_C_DOUBLE
end if

! Set the nonlinear constraints to a sensible default value if it is not provided.
if (present(nlconstr_sub)) then
    m_nlconstr = int(size(nlconstr_sub), C_INT)
    call safealloc(nlconstr_sub_loc, int(m_nlconstr, IK))
    nlconstr_sub_loc = real(nlconstr_sub, kind(nlconstr_sub_loc))
else
    m_nlconstr = 0_C_INT
    nlconstr_sub_loc = [real(C_DOUBLE) ::]
end if

! Call the C callback function
call c_f_procpointer(cb_fun, cb_ptr)
call cb_ptr(n_sub_loc, x_sub_loc, f_sub_loc, nf_sub_loc, tr_loc, cstrv_sub_loc, m_nlconstr, nlconstr_sub_loc, terminate_loc)

! Write the output
if (present(terminate)) then
    terminate = logical(terminate_loc, kind(terminate))
end if

! Deallocate variables not needed any more. We prefer explicit deallocation to the automatic one.
if (allocated(nlconstr_sub_loc)) deallocate (nlconstr_sub_loc)

end subroutine callback_fcn



end module cobyla_c_mod
