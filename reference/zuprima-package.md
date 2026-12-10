# zuprima: Powell's Derivative-Free Optimisation Solvers Through 'PRIMA'

Minimises a function of several variables from its values alone, without
derivatives, through 'PRIMA' <https://github.com/libprima/prima>, Zaikun
Zhang's modern 'Fortran' implementation of M. J. D. Powell's five
solvers: UOBYQA (unconstrained optimisation by quadratic approximation,
Powell (2002)
[doi:10.1007/s101070100290](https://doi.org/10.1007/s101070100290) ),
NEWUOA (new unconstrained optimisation algorithm, Powell (2006)
[doi:10.1007/0-387-30065-1_16](https://doi.org/10.1007/0-387-30065-1_16)
), BOBYQA (bound optimisation by quadratic approximation, Powell (2009)
<https://www.damtp.cam.ac.uk/user/na/NA_papers/NA2009_06.pdf>), LINCOA
(linearly constrained optimisation algorithm, Powell (2015)
[doi:10.1007/s12532-015-0084-4](https://doi.org/10.1007/s12532-015-0084-4)
) and COBYLA (constrained optimisation by linear approximations, Powell
(1994)
[doi:10.1007/978-94-015-8330-5_4](https://doi.org/10.1007/978-94-015-8330-5_4)
). One entry point handles bounds and linear and nonlinear constraints,
with front ends compatible with 'minqa' and an optimiser for 'lme4'.

## Details

[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
is the entry point: it takes a function and a starting point, chooses
the solver from the constraints given, and returns a `zuprima_result`.
[`prima_control()`](https://pedrobtz.github.io/zuprima/reference/prima_control.md)
sets its options.
[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
[`newuoa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md) and
[`uobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md)
take `minqa`'s arguments and return its shape, and
[`prima_lme4_bobyqa()`](https://pedrobtz.github.io/zuprima/reference/prima_lme4_bobyqa.md)
is an optimiser for `lme4`.

## Which objectives these solvers are for

They suit smooth functions of up to a few hundred variables whose
evaluations are costly (a simulation, a likelihood with an inner loop),
where the number of evaluations is what matters. On the
More-Garbow-Hillstrom problems zuprima needs about the same evaluations
as `minqa` (a median 0.89 to 0.94 of `minqa`'s, for BOBYQA, NEWUOA and
UOBYQA). Its time for each evaluation is higher: on an objective that
takes 20 microseconds a call a run takes 3.6 to 5 times as long as
`minqa`'s, and from about 250 microseconds a call the two are within a
factor of 1.5. For a cheap objective with a gradient available, use a
gradient-based method. These solvers never use gradients and find no
global minimum.

## Differences from minqa

[`bobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md),
[`newuoa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md) and
[`uobyqa()`](https://pedrobtz.github.io/zuprima/reference/bobyqa.md) use
`minqa`'s defaults, so that code written for `minqa` runs unchanged:
`npt = n + 2` and `rhobeg = min(0.95, 0.2 * max(abs(par)))`.
[`prima_minimize()`](https://pedrobtz.github.io/zuprima/reference/prima_minimize.md)
uses PRIMA's: `npt = 2 * n + 1` and `rhobeg = 1`. The two differ in the
number of evaluations, and may differ in the minimum they reach on a
hard problem; to compare them, give both the same `npt` and `rhobeg`.
PRIMA also takes `NaN`, `NA` and any value at or above \\10^{30}\\ as
\\10^{30}\\, where `minqa` passes them to its solver: a run that sees
only such values ends with `ierr` 7, where `minqa` may minimise.

## See also

Useful links:

- <https://pedrobtz.github.io/zuprima/>

- <https://github.com/pedrobtz/zuprima>

- Report bugs at <https://github.com/pedrobtz/zuprima/issues>

## Author

**Maintainer**: Pedro Baltazar <pedrobtz@gmail.com> \[copyright holder\]

Authors:

- Pedro Baltazar <pedrobtz@gmail.com> \[copyright holder\]

Other contributors:

- Zaikun Zhang (Author of PRIMA, the bundled Fortran and C code in
  src/prima; see inst/COPYRIGHTS) \[contributor, copyright holder\]
