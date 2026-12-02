#' Add an event variable to a USRDS cohort
#'
#' This function accepts two data frames.  One is a USRDS longitudinal cohort.  The second is a data frame with
#' dates representing an event.  The resulting output is a USRDS longitudinal cohort with the events added to
#' the data frame
#'
#' @param USRDS_cohort is a USRDS cohort created using the `create_usrds_cohort()` function.
#'   It must not yet have been passed to `finalize_usrds_cohort()`.
#'
#' @param event_data_frame is a data frame with a date variable (delineated via the `event_date` option).
#'
#' @param event_date is a character string naming a date variable in
#'   `event_data_frame` that specifies when each patient experiences the event
#'
#' @param event_variable_name is a string with the variable name for the new event variable created
#'
#' @return A data frame with columns `cohort_start_date` and `cohort_end_date` for each row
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
#' admissions <- data.frame(USRDS_ID = 2, admit_date = as.Date("2020-06-01"))
#' cohort <- add_cohort_event(
#'   cohort,
#'   admissions,
#'   event_date = "admit_date",
#'   event_variable_name = "hospitalized"
#' )
#' cohort

add_cohort_event <- function(
  USRDS_cohort,
  event_data_frame,
  event_date,
  event_variable_name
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
  # event dates could not be placed on the same time scale (#34).
  if (isTRUE(attr(USRDS_cohort, "finalized", exact = TRUE))) {
    cli::cli_abort(c(
      "{.arg USRDS_cohort} has already been finalized, so events can no longer be added.",
      "i" = "Call {.fn add_cohort_event} before {.fn finalize_usrds_cohort}."
    ))
  }

  # Check ID exists in both data frames
  if (
    !"USRDS_ID" %in% names(USRDS_cohort) ||
      !"USRDS_ID" %in% names(event_data_frame)
  ) {
    cli::cli_abort(
      "Both {.arg USRDS_cohort} and {.arg event_data_frame} must contain {.var USRDS_ID}."
    )
  }

  # Validate event_variable_name
  if (!is.character(event_variable_name) || length(event_variable_name) != 1) {
    cli::cli_abort("{.arg event_variable_name} must be a single character string.")
  }

  if (event_variable_name %in% names(USRDS_cohort)) {
    cli::cli_abort(
      "Variable {.var {event_variable_name}} already exists in {.arg USRDS_cohort}."
    )
  }

  # Validate event_date (must be a column name)
  if (!is.character(event_date) || length(event_date) != 1) {
    cli::cli_abort(
      "{.arg event_date} must be a single column name (a character string)."
    )
  }

  if (!event_date %in% names(event_data_frame)) {
    cli::cli_abort(
      "Event date variable {.var {event_date}} not found in {.arg event_data_frame}."
    )
  }

  ## ---- Time setup ----------------------------------------------------------

  origin_date <- as.Date("1970-01-01")

  ## ---- Event time conversion ----------------------------------------------

  event_temp_data_frame <- event_data_frame |>
    dplyr::mutate(
      tevent = as.numeric(.data[[event_date]] - .env$origin_date)
    )

  ## ---- tmerge --------------------------------------------------------------

  event_call <- stats::setNames(
    list(quote(cumevent(tevent))),
    event_variable_name
  )

  result <- do.call(
    survival::tmerge,
    c(
      list(
        USRDS_cohort,
        event_temp_data_frame,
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
  attr(result, "event_variables") <- c(
    event_variable_name,
    attr(result, "event_variables")
  )

  #Potentially replace cumulative sum of events with a 1/0 marker of whether event happened?
  #cohort$event1<-ifelse(cohort$event1>0,1,0)

  return(result)
}
