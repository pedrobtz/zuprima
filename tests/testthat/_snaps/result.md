# a result prints its solver, status, point and counts

    Code
      print(hand_result())
    Output
      <zuprima_result> NEWUOA: small_trust_region (success)
        x            1 1
        value        2.011e-14
        evaluations  186
        message      Return from NEWUOA because the trust region radius reaches its lower bound

---

    Code
      print(hand_result(x = c(alpha = 0.123456789, beta = -12345.6789), status = "maxfun_reached",
      success = FALSE, message = "Return from BOBYQA because the objective function has been evaluated MAXFUN times",
      method = "bobyqa"))
    Output
      <zuprima_result> BOBYQA: maxfun_reached
        x            alpha = 0.1235, beta = -12346
        value        2.011e-14
        evaluations  186
        message      Return from BOBYQA because the objective function has been evaluated MAXFUN times

# a constrained result prints its violation and constraint values

    Code
      print(hand_result(x = c(0.5, 0.6), value = 3.1, status = "small_trust_region",
      success = FALSE, constraint_violation = 0.25, nonlinear = c(0.25, -1e-12),
      method = "cobyla", message = "Return from COBYLA because the trust region radius reaches its lower bound",
      evaluations = 2L, history = history))
    Output
      <zuprima_result> COBYLA: small_trust_region
        x                     0.5 0.6
        value                 3.1
        evaluations           2
        constraint_violation  0.25
        nonlinear             0.25 -1e-12
        history               2 rows
        message               Return from COBYLA because the trust region radius reaches its lower bound

# a result with no evaluation prints NA, and long vectors are cut

    Code
      print(hand_result(x = c(1, 2), value = NA_real_, status = "terminated",
      success = FALSE, message = "`fn` signalled an error at evaluation 1.",
      evaluations = 1L, constraint_violation = NA_real_, nonlinear = NULL, method = "cobyla"))
    Output
      <zuprima_result> COBYLA: terminated
        x                     1 2
        value                 NA
        evaluations           1
        constraint_violation  NA
        message               `fn` signalled an error at evaluation 1.

---

    Code
      print(hand_result(x = seq(0.5, 6, by = 0.5)))
    Output
      <zuprima_result> NEWUOA: small_trust_region (success)
        x            0.5 1 1.5 2 2.5 3 ... (12 values)
        value        2.011e-14
        evaluations  186
        message      Return from NEWUOA because the trust region radius reaches its lower bound

# a result prints with R's options for numbers

    Code
      print(hand_result(x = c(a = 1.5e+00, b = 1e-03)))
    Output
      <zuprima_result> NEWUOA: small_trust_region (success)
        x            a = 1,5e+00, b = 1e-03
        value        2,01e-14
        evaluations  186
        message      Return from NEWUOA because the trust region radius reaches its lower bound

