# Assurance

How this package meets the shared `assurance.md` rules. CI checks this
file (r-actions `assurance.yml`), so keep the headings and table
columns as they are.

- **Statuses:** a cell is a fact, `gap #<issue>` or `n/a: <reason>`.
- **Kinds:** `compiled` (PRIMA's Fortran and C, and zuprima's C) and
  `spec` (Powell's five published algorithms, through PRIMA). Not
  `untrusted-input`: the package reads R vectors and functions, no bytes.
  Not `lifecycle`: nothing it returns outlives the call. Not `emits`.
- **Gaps:** each points at the roadmap stage issue that fills it.

## Kinds

`compiled` `spec`

## Required checks

`Where` names the workflow file under `.github/workflows/` that runs the
check. Add `(own)` when that workflow is the package's own rather than a
call to r-actions.

| Check         | Status  | Where              |
| ------------- | ------- | ------------------ |
| sanitizers    | done    | native-checks.yaml |
| valgrind      | done    | native-checks.yaml |
| rchk          | done    | native-checks.yaml |
| gctorture     | done    | gctorture.yaml     |
| analyzers     | done    | native-checks.yaml |
| alloc-failure | gap #4  |                    |
| mutation      | gap #4  |                    |

## Boundaries

One row per boundary the package crosses. An oracle knows the answer:

- a conformance suite or test vectors;
- a reference implementation;
- a round trip;
- equivalent inputs compared;
- the bytes the other side received.

"No crash" is not an oracle.

<!-- markdownlint-disable MD013 -->
| Boundary                          | Oracle                                                                    | Carried by |
| --------------------------------- | ------------------------------------------------------------------------- | ---------- |
| vendored PRIMA build              | fixtures from upstream PRIMA's own unpatched build at the same commit     | `ctest/` `make fixtures-check` (platforms.yaml) |
| R objective called from Fortran   | a wrapper `fn` logging every call: count, best value and point            | gap #4     |
| BOBYQA                            | upstream-build fixtures; `minqa::bobyqa()` reaching the same optimum      | gap #4     |
| NEWUOA, UOBYQA                    | upstream-build fixtures; `minqa` reaching the same optimum                | gap #5     |
| COBYLA                            | upstream-build fixtures; `nloptr`'s COBYLA reaching the same optimum      | gap #5     |
| LINCOA                            | upstream-build fixtures; problems with published constrained optima       | gap #5     |
| PRIMA's automatic solver choice   | the rule in upstream `python/prima/__init__.py`, one case per branch      | gap #5     |
| `minqa` interface                 | `minqa`'s own examples, same optimum and fields                           | gap #7     |
| `lme4` optimizer interface        | `lmer`/`glmer` fits matching `minqa::bobyqa` and lme4's default optimizer | gap #7     |
<!-- markdownlint-enable MD013 -->

## Limits

One row per limit the package enforces. "Straddled by" is the test of
`limit - 1`, `limit` and `limit + 1` on every path that reaches it.

| Limit     | Unit                                | Straddled by |
| --------- | ----------------------------------- | ------------ |
| `npt`     | interpolation points                | gap #4       |
| `rhobeg`  | half the smallest bound width       | gap #4       |
| `maxfun`  | evaluations                         | gap #4       |
| large `n` | variables (`zuprima_large_problem`) | gap #4       |
