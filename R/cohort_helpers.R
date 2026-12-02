#' Resolve date inputs for cohort functions
#'
#' @param df Data frame
#' @param x Fixed Date or date column
#' @param arg_name Name of argument (for error messages)
#' @param call The function named in errors: the caller, so users see
#'   [create_usrds_cohort()] rather than this helper.
#'
#' @keywords internal
#' @noRd

.resolve_date <- function(df, x, arg_name, call = rlang::caller_env()) {
  # Fixed Date
  if (inherits(x, c("Date", "POSIXct", "POSIXt"))) {
    return(as.Date(x))
  }

  # Column name, given as a string
  if (!is.character(x) || length(x) != 1 || is.na(x)) {
    cli::cli_abort(
      "{.arg {arg_name}} must be a date ({.cls Date} or {.cls POSIXct}) or the name of a date column in {.arg df}.",
      call = call
    )
  }

  if (!x %in% names(df)) {
    cli::cli_abort(
      "Column {.var {x}} named in {.arg {arg_name}} is not in {.arg df}.",
      call = call
    )
  }

  col <- df[[x]]

  if (!inherits(col, c("Date", "POSIXct", "POSIXt"))) {
    cli::cli_abort(
      "Column {.var {x}} used for {.arg {arg_name}} must be a {.cls Date} or {.cls POSIXct} variable.",
      call = call
    )
  }

  as.Date(col)
}
