#' Print a result of prima_minimize()
#'
#' A `zuprima_result` prints as a summary: the solver and the status, then
#' the point, its value, the number of evaluations, for LINCOA and COBYLA
#' the constraint violation and the nonlinear constraint values, the
#' number of rows of the history, if it was kept, and PRIMA's message.
#' Numbers are formatted with [format()], so R's `digits` and `OutDec`
#' options apply. The result itself is the list [prima_minimize()]
#' describes.
#'
#' @param x A `zuprima_result`, from [prima_minimize()].
#' @param digits The significant digits for numbers.
#' @param ... For `print()`, passed on to `format()`, so that
#'   `print(x, digits = 3)` shows three digits; any other argument is
#'   ignored.
#'
#' @returns `format()`: a character vector, one element per line.
#'   `print()`: `x`, invisibly.
#' @export
#' @examples
#' fit <- prima_minimize(function(x) sum((x - 1)^2), c(0, 0))
#' fit
#' format(fit)
format.zuprima_result <- function(
  x,
  digits = max(3L, getOption("digits") - 3L),
  ...
) {
  number <- function(v) zpr_format_numbers(v, digits)
  constrained <- x$method %in% c("lincoa", "cobyla")
  fields <- c(
    x = number(x$x),
    value = number(x$value),
    evaluations = format(x$evaluations),
    constraint_violation = if (constrained) number(x$constraint_violation),
    nonlinear = if (length(x$nonlinear) > 0) number(x$nonlinear),
    history = if (!is.null(x$history)) {
      paste(nrow(x$history), if (nrow(x$history) == 1) "row" else "rows")
    },
    message = x$message
  )
  labels <- formatC(names(fields), width = -max(nchar(names(fields))))
  c(
    paste0(
      "<zuprima_result> ",
      toupper(x$method),
      ": ",
      x$status,
      if (isTRUE(x$success)) " (success)"
    ),
    paste0("  ", labels, "  ", fields)
  )
}

#' @rdname format.zuprima_result
#' @export
print.zuprima_result <- function(x, ...) {
  cat(format(x, ...), sep = "\n")
  invisible(x)
}

# Numbers for a summary line: at most 8 of them, else the first 6 and how
# many there are; with their names, if they have any.
zpr_format_numbers <- function(v, digits) {
  n <- length(v)
  shown <- if (n > 8) v[1:6] else v
  # One at a time, so that one large or small value does not put the
  # others in scientific notation too.
  text <- vapply(
    unname(shown),
    function(value) format(value, digits = digits),
    character(1)
  )
  if (!is.null(names(shown))) {
    text <- paste0(names(shown), " = ", text)
  }
  paste0(
    paste(text, collapse = if (is.null(names(shown))) " " else ", "),
    if (n > 8) paste0(" ... (", n, " values)")
  )
}
