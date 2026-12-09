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
