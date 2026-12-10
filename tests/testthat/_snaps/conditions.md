# zuprima_invalid_argument names the call as written

    Code
      prima_minimize(f, c(0, 0), control = list(maxfun = 0))
    Condition
      Error in `prima_minimize()`:
      ! `maxfun` must be NULL or one positive whole number.
    Code
      prima_minimize(f, c(0.5, 0.5), control = prima_control)
    Condition
      Error in `prima_minimize()`:
      ! `control` must be options, not a function: call prima_control(), or give a list of its arguments.
    Code
      prima_minimize(f, c(0, 0), lower = c(1, 0), upper = c(0, 1))
    Condition
      Error in `prima_minimize()`:
      ! `lower` exceeds `upper` for variable 1.
    Code
      prima_minimize(f, "a")
    Condition
      Error in `prima_minimize()`:
      ! `x0` must be a numeric vector with at least one value.
    Code
      prima_minimize(f, c(0, 0), method = "simplex")
    Condition
      Error in `prima_minimize()`:
      ! `method` must be NULL or one of "uobyqa", "newuoa", "bobyqa", "lincoa", "cobyla".
    Code
      prima_minimize(f, c(0, 0), A_ineq = matrix(1e+154, 1, 2), b_ineq = 1)
    Condition
      Error in `prima_minimize()`:
      ! Row 1 of `A_ineq` has entries so large that the sum of their squares overflows (above about 1e154); divide the row and its value of `b_ineq` by a common factor.
    Code
      do.call(prima_minimize, list(f, c(0, 0), control = list(maxfun = 0)))
    Condition
      Error in `prima_minimize()`:
      ! `maxfun` must be NULL or one positive whole number.
    Code
      bobyqa(c(1, 2), f, control = list(maxfun = "many"))
    Condition
      Error in `bobyqa()`:
      ! `maxfun` must be NULL or one positive whole number.

# zuprima_invalid_value says what fn and nonlinear returned

    Code
      prima_minimize(function(x) "a", c(0, 0))
    Condition
      Error in `prima_minimize()`:
      ! `fn` must return one number; at evaluation 1 it returned a character.
    Code
      prima_minimize(function(x) sum(x^2), c(0, 0), nonlinear = function(x) if (all(
        x == 0)) 1 else c(1, 2))
    Condition
      Error in `prima_minimize()`:
      ! `nonlinear` must return 1 number, as it did at x0; at evaluation 2 it returned a double of length 2.

# zuprima_cannot_allocate gives the bytes asked for

    Code
      prima_minimize(function(x) sum(x^2), c(1, 1))
    Condition
      Error in `prima_minimize()`:
      ! NEWUOA's work arrays may need 70.7 kB for this problem, and zuprima cannot allocate that much; the run was not started.

---

    Code
      prima_minimize(function(x) sum(x^2), c(1, 1), control = prima_control(history = TRUE))
    Condition
      Error in `prima_minimize()`:
      ! The history of evaluations needs 2.05 kB, and zuprima cannot allocate that much; the run stopped after 0 evaluations.

# zuprima_internal_error says what PRIMA reported

    Code
      prima_minimize(fn, c(1, 1), control = list(maxfun = 10))
    Condition
      Error in `prima_minimize()`:
      ! PRIMA stopped with an error: NEWUOA: VALIDATE: X is finite

# each warning reads as it should

    Code
      x <- prima_minimize(function(x) sum((x - 1e+06)^2), 1e+06 + 0.2, lower = 1e+06,
      upper = 1e+06 + 1, control = prima_control(rhobeg = 0.2))
    Condition
      Warning in `prima_minimize()`:
      BOBYQA: RHOBEG is revised from  2.0000000000000001E-001 to  1.9999999995343387E-001 and RHOEND from  1.9999999999999999E-007 to  1.9999999995343385E-007 so that the distance between X0 and the inactive bounds is at least RHOBEG
    Code
      overflow(33)
    Condition
      Warning in `prima_minimize()`:
      PRIMA gave 1 more warning than zuprima keeps.
    Code
      overflow(34)
    Condition
      Warning in `prima_minimize()`:
      PRIMA gave 2 more warnings than zuprima keeps.
    Code
      x <- prima_minimize(fr, c(0.1, 1), lower = c(0, 0), upper = c(4, 4))
    Condition
      Warning in `prima_minimize()`:
      BOBYQA starts at x0 with coordinate 1 moved onto or 1 (rhobeg) away from a bound.
    Code
      x <- bobyqa(c(1, 1), fr, lower = 0, upper = 2, control = list(rhobeg = 1.5))
    Condition
      Warning in `bobyqa()`:
      `rhobeg` (1.5) is more than half the smallest distance between the bounds; it is cut to a fifth of that (0.4), as minqa cuts it.
    Code
      x <- bobyqa(c(1, 2), fr, lower = 0, upper = 4, control = list(trace = 1))
    Condition
      Warning in `bobyqa()`:
      `control` has an option bobyqa() does not use, ignored: `trace`.
    Code
      x <- do.call(prima_lme4_bobyqa, list(fn = fr, par = c(1, 2), lower = 0, upper = 4,
      control = list(trace = 1)))
    Condition
      Warning in `prima_lme4_bobyqa()`:
      `control` has an option prima_lme4_bobyqa() does not use, ignored: `trace`.

---

    Code
      prima_minimize(fr, rep(0, 2001), lower = 1, upper = 0)
    Condition
      Warning in `prima_minimize()`:
      2001 variables is more than these methods are designed for (2000): each iteration needs memory and time that grow with the square of the number of variables.
      Error in `prima_minimize()`:
      ! `lower` exceeds `upper` for variable 1.

