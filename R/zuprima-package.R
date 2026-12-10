#' @details
#' [prima_minimize()] is the entry point: it takes a function and a starting
#' point, chooses the solver from the constraints given, and returns a
#' `zuprima_result`. [prima_control()] sets its options. [bobyqa()],
#' [newuoa()] and [uobyqa()] take `minqa`'s arguments and return its
#' shape, and [prima_lme4_bobyqa()] is an optimiser for `lme4`.
#'
#' @section Which objectives these solvers are for:
#' They suit smooth functions of up to a few hundred variables whose
#' evaluations are costly (a simulation, a likelihood with an inner
#' loop), where the number of evaluations is what matters. On the
#' More-Garbow-Hillstrom problems zuprima needs about the same evaluations
#' as `minqa` (a median 0.89 to 0.94 of `minqa`'s, for BOBYQA, NEWUOA and
#' UOBYQA). Its time for each evaluation is higher: on an objective that
#' takes 20 microseconds a call a run takes 3.6 to 5 times as long as
#' `minqa`'s, and from about 250 microseconds a call the two are within a
#' factor of 1.5. For a cheap objective with a gradient available, use a
#' gradient-based method. These solvers never use gradients and find no
#' global minimum.
#'
#' @section Differences from minqa:
#' [bobyqa()], [newuoa()] and [uobyqa()] use `minqa`'s defaults, so that
#' code written for `minqa` runs unchanged: `npt = n + 2` and
#' `rhobeg = min(0.95, 0.2 * max(abs(par)))`. [prima_minimize()] uses
#' PRIMA's: `npt = 2 * n + 1` and `rhobeg = 1`. The two differ in
#' the number of evaluations, and may differ in the minimum they reach on a
#' hard problem; to compare them, give both the same `npt` and `rhobeg`.
#' PRIMA also takes `NaN`, `NA` and any value at or above \eqn{10^{30}} as
#' \eqn{10^{30}}, where `minqa` passes them to its solver: a run that sees
#' only such values ends with `ierr` 7, where `minqa` may minimise.
#'
#' @keywords internal
"_PACKAGE"

## usethis namespace: start
#' @useDynLib zuprima, .registration = TRUE
## usethis namespace: end

## mockable bindings: start
## mockable bindings: end
NULL
