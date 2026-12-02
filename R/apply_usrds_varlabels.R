#' Apply USRDS variable labels to a data frame
#'
#' Adds descriptive variable labels using Appendix B of the USRDS Researcher's Guide.
#' Variable labels are applied using the `labelled` package.
#'
#' @param df A data frame loaded from a USRDS file.
#' @param file_key Character. The canonical file key (e.g., "PATIENTS").
#' @param verbose Logical. If TRUE, prints each variable being labeled.
#'
#' @return A data frame with variable labels added (invisible via print, viewable via `labelled::var_label()`).
#' @export
#'
#'
#' @examples
#' # Made-up payer history
#' payer_history <- data.frame(
#'   USRDS_ID = c(1, 2),
#'   PAYER = c("MPAB", "MPO"),
#'   BEGDATE = as.Date(c("2010-01-01", "2011-01-01"))
#' )
#' labelled_history <- apply_usrds_varlabels(payer_history, file_key = "PAYHIST")
#' labelled::var_label(labelled_history)
#'
#' \dontrun{
#' df <- load_usrds_file("PATIENTS", var_labels = TRUE)
#' labelled::var_label(df$CDEATH)
#' }
apply_usrds_varlabels <- function(df, file_key, verbose = FALSE) {
  df_names_upper <- toupper(names(df))

  vars_to_label <- metadata_b |>
    dplyr::filter(.data$file == toupper(.env$file_key)) |>
    dplyr::mutate(
      variable_upper = toupper(.data$variable)
    ) |>
    dplyr::filter(.data$variable_upper %in% .env$df_names_upper)

  if (nrow(vars_to_label) == 0) {
    if (verbose) {
      cli::cli_inform("No variable labels applied for {.val {file_key}}.")
    }
    return(df)
  }

  for (i in seq_len(nrow(vars_to_label))) {
    var_upper <- vars_to_label$variable_upper[i]
    label_text <- vars_to_label$description[i]
    var_match <- names(df)[toupper(names(df)) == var_upper][1]

    labelled::var_label(df[[var_match]]) <- label_text

    if (verbose) {
      cli::cli_inform("Labeled variable {.var {var_match}}: {label_text}")
    }
  }

  return(df)
}
