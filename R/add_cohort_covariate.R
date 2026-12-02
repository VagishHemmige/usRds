#' Add a covariate variable to a USRDS cohort
#'
#' This function accepts two data frames.  One is a USRDS longitudinal cohort.  The second is a data frame with
#' dates representing covariates.  The resulting output is a USRDS longitudinal cohort with the covariates added to
#' the data frame as time-varying covariates.
#'
#' Both `USRDS_cohort` and `condition_data_frame` must contain `USRDS_ID`.
#'
#' Examples of characteristics
#'
#'   - That a patient has developed a specific medical condition
#'   - That a patient has, in the past, experienced an event of interest
#'   - Patient ZIP code
#'
#'
#' @param USRDS_cohort is a USRDS cohort created using the `create_usrds_cohort()` function.
#'   It must not yet have been passed to `finalize_usrds_cohort()`.
#'
#' @param covariate_data_frame is a data frame with a date variable (delineated via the `covariate_date` option).
#'
#' @param covariate_date is a character string naming a date variable in
#'   `covariate_data_frame` that specifies the date of onset of the covariate
#'
#' @param covariate_value is an optional variable which encodes the value taken
#'   by the time-dependent covariate on the date encoded in `covariate_date`.  If
#'   `covariate_value` is not specified,
#'
#' @param covariate_variable_name is a string with the variable name for the new covariate variable created
#'
#' @return A USRDS longitudinal cohort with additional rows created as needed
#'   and a new time-varying covariate column named `covariate_variable_name`.
#'
#' @export
#'
#' @examples
#' # Made-up patients; real cohorts usually start from a USRDS file
#' patients <- data.frame(
#'   USRDS_ID = c(1, 2),
#'   start = as.Date(c("2020-01-01", "2020-03-01")),
#'   end = as.Date(c("2020-12-31", "2020-12-31"))
#' )
#' cohort <- create_usrds_cohort(patients, start_date = "start", end_date = "end")
#' diagnoses <- data.frame(USRDS_ID = 1, dx_date = as.Date("2020-04-01"))
#' cohort <- add_cohort_covariate(
#'   cohort,
#'   diagnoses,
#'   covariate_date = "dx_date",
#'   covariate_variable_name = "diabetes"
#' )
#' cohort
#'
add_cohort_covariate <- function(
  USRDS_cohort,
  covariate_data_frame,
  covariate_date,
  covariate_value = NULL,
  covariate_variable_name
) {
  ## ---- Guards -------------------------------------------------------------

  # Confirm USRDS cohort
  if (
    !identical(attr(USRDS_cohort, "cohort_type", exact = TRUE), "USRDS_cohort")
  ) {
    cli::cli_abort(c(
      "{.arg USRDS_cohort} must be a USRDS cohort object.",
      "i" = "Create one with {.fn create_usrds_cohort}."
    ))
  }

  # tstart and tstop are relative to the baseline after finalization, so new
  # covariate dates could not be placed on the same time scale (#34).
  if (isTRUE(attr(USRDS_cohort, "finalized", exact = TRUE))) {
    cli::cli_abort(c(
      "{.arg USRDS_cohort} has already been finalized, so covariates can no longer be added.",
      "i" = "Call {.fn add_cohort_covariate} before {.fn finalize_usrds_cohort}."
    ))
  }

  # Check ID exists in both data frames
  if (
    !"USRDS_ID" %in% names(USRDS_cohort) ||
      !"USRDS_ID" %in% names(covariate_data_frame)
  ) {
    cli::cli_abort(
      "Both {.arg USRDS_cohort} and {.arg covariate_data_frame} must contain {.var USRDS_ID}."
    )
  }

  # Validate event_variable_name
  if (
    !is.character(covariate_variable_name) ||
      length(covariate_variable_name) != 1
  ) {
    cli::cli_abort(
      "{.arg covariate_variable_name} must be a single character string."
    )
  }

  if (covariate_variable_name %in% names(USRDS_cohort)) {
    cli::cli_abort(
      "Variable {.var {covariate_variable_name}} already exists in {.arg USRDS_cohort}."
    )
  }

  # Validate covariate_date (must be a column name)
  if (!is.character(covariate_date) || length(covariate_date) != 1) {
    cli::cli_abort(
      "{.arg covariate_date} must be a single column name (a character string)."
    )
  }

  if (!covariate_date %in% names(covariate_data_frame)) {
    cli::cli_abort(
      "Covariate date variable {.var {covariate_date}} not found in {.arg covariate_data_frame}."
    )
  }

  if (!is.null(covariate_value)) {
    # Must be a single character string
    if (!is.character(covariate_value) || length(covariate_value) != 1) {
      cli::cli_abort(
        "{.arg covariate_value} must be a single character string naming a column in {.arg covariate_data_frame}."
      )
    }

    # Must exist in covariate_data_frame
    if (!covariate_value %in% names(covariate_data_frame)) {
      cli::cli_abort(
        "Column {.var {covariate_value}} named in {.arg covariate_value} is not in {.arg covariate_data_frame}."
      )
    }
  }

  ## ---- Time setup ----------------------------------------------------------

  origin_date <- as.Date("1970-01-01")

  ## ---- Event time conversion ----------------------------------------------

  covariate_temp_data_frame <- covariate_data_frame |>
    dplyr::mutate(
      tcovariate = as.numeric(.data[[covariate_date]] - .env$origin_date)
    )

  ## ---- tmerge --------------------------------------------------------------

  if (is.null(covariate_value)) {
    event_call <- stats::setNames(
      list(quote(tdc(tcovariate))),
      covariate_variable_name
    )
  } else {
    event_call <- stats::setNames(
      list(
        as.call(list(
          quote(tdc),
          quote(tcovariate),
          as.name(covariate_value)
        ))
      ),
      covariate_variable_name
    )
  }

  result <- do.call(
    survival::tmerge,
    c(
      list(
        USRDS_cohort,
        covariate_temp_data_frame,
        id = quote(USRDS_ID)
      ),
      event_call
    )
  )

  #Update cohort variables
  result$cohort_start_date <- origin_date + result$tstart
  result$cohort_stop_date <- origin_date + result$tstop

  #Restore cohort attribute
  attr(result, "cohort_type") <- "USRDS_cohort"
  attr(result, "covariate_variables") <- c(
    covariate_variable_name,
    attr(result, "covariate_variables")
  )

  return(result)
}
