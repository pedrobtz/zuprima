# Conditions (design section 9). Errors inherit zuprima_error and warnings
# zuprima_warning, so a caller can catch either family; the specific class
# comes first.

zpr_condition <- function(class, message, ..., call = NULL, warning = FALSE) {
  family <- if (warning) {
    c("zuprima_warning", "warning")
  } else {
    c("zuprima_error", "error")
  }
  structure(
    class = c(class, family, "condition"),
    list(message = message, call = call, ...)
  )
}

zpr_abort <- function(class, message, ..., call = NULL) {
  stop(zpr_condition(class, message, ..., call = call))
}

zpr_invalid <- function(message, call = NULL) {
  zpr_abort("zuprima_invalid_argument", message, call = call)
}

zpr_warn <- function(class, message, ..., call = NULL) {
  warning(zpr_condition(class, message, ..., call = call, warning = TRUE))
}

# A number as text for a message: sprintf() always writes a full stop and
# needs no options.
zpr_num <- function(x) {
  sprintf("%.15g", x)
}

# The call a condition names: the caller's own, as written, unless the
# function was called through do.call() with the function itself (as lme4
# calls its optimiser), whose call would deparse as the whole function and
# the value of every argument (#28). Then the function's name, and each
# argument that is not a name or one number or string by its own name.
zpr_user_call <- function(call, name, fun) {
  if (!is.function(call[[1]])) {
    return(call)
  }
  call <- match.call(fun, call)
  call[[1]] <- as.name(name)
  tags <- names(call)
  for (i in seq_along(call)[-1]) {
    value <- call[[i]]
    simple <- is.name(value) ||
      ((is.numeric(value) || is.character(value) || is.logical(value)) &&
        length(value) == 1 &&
        is.null(attributes(value)))
    if (!simple) {
      call[[i]] <- as.name(if (nzchar(tags[[i]])) tags[[i]] else "...")
    }
  }
  call
}

# expr, with the call of a zuprima_invalid_argument it raises replaced by
# the caller's: prima_control()'s own, through do.call(), would print as
# the whole function.
zpr_with_call <- function(expr, call) {
  tryCatch(
    expr,
    zuprima_invalid_argument = function(cnd) {
      cnd$call <- call
      stop(cnd)
    }
  )
}
