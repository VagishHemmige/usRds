#' Load and filter a single PS line-item (revenue) cost file
#'
#' Internal helper function to load and filter a single Physician/Supplier file with line-item costs
#' Optionally limit by USRDS_IDs.
#'
#' For Parquet files, filtering is pushed down before collection.
#' If `USRDS_IDs` is `NULL`, all costs for all patients are returned.
#'
#' @noRd
.load_individual_file_PS_REV_costs <- function(
  file_path,
  file_root,
  file_suffix,
  Year,
  file_directory,
  variablelist,
  usrds_ids = NULL,
  call = rlang::caller_env()
) {
  cli::cli_inform("Reading file {.file {file_path}}")

  if (file_suffix == "parquet") {
    arrow::read_parquet(file_path) |>
      dplyr::rename_with(toupper) |>
      dplyr::select(dplyr::all_of(variablelist)) |>
      .filter_in("USRDS_ID", usrds_ids) |>
      dplyr::mutate(CLM_FROM = lubridate::as_date(.data$CLM_FROM)) |>
      dplyr::mutate(CLM_THRU = lubridate::as_date(.data$CLM_THRU)) |>
      dplyr::collect()
  } else if (file_suffix == "csv") {
    # Amounts are read as numbers, with "." (SAS missing) as NA, as in
    # get_PS_CLM_costs(), so a missing payment is NA and an unreadable one is
    # reported by readr.
    header <- names(readr::read_csv(file_path, n_max = 0, show_col_types = FALSE))
    amount_cols <- header[
      toupper(header) %in%
        setdiff(variablelist, c("USRDS_ID", "HCFASAF", "CLM_FROM", "CLM_THRU"))
    ]
    col_types <- readr::cols(.default = readr::col_guess())
    col_types$cols[amount_cols] <- rep(list(readr::col_double()), length(amount_cols))
    readr::read_csv(
      file_path,
      col_types = col_types,
      na = c("", "NA", "."),
      show_col_types = FALSE
    ) |>
      dplyr::rename_with(toupper) |>
      .filter_in("USRDS_ID", usrds_ids) |>
      dplyr::select(dplyr::all_of(variablelist)) |>
      dplyr::mutate(
        CLM_FROM = suppressWarnings(lubridate::dmy(.data$CLM_FROM))
      ) |>
      dplyr::mutate(CLM_THRU = suppressWarnings(lubridate::dmy(.data$CLM_THRU)))
  } else if (file_suffix == "sas7bdat") {
    haven::read_sas(file_path, col_select = variablelist) |>
      dplyr::rename_with(toupper) |>
      .filter_in("USRDS_ID", usrds_ids)
  } else {
    cli::cli_abort(
      c(
        "Unsupported file type {.val {file_suffix}} for",
        " " = "{.file {file_path}}",
        "i" = "Claim files are read as Parquet, CSV or SAS ({.file .sas7bdat})."
      ),
      call = call
    )
  }
}


#' Retrieve line item costs from Physician/Supplier claims
#'
#' Extracts all line-item costs from physician/supplier billing data for the selected years,
#' optionally filtering by USRDS_IDs.
#' Option to `remove_missing_values` defaults to TRUE
#'
#'
#' @param years Integer vector of calendar years to include.
#' @param usrds_ids Optional. Vector of USRDS_IDs to restrict results to.
#' @param remove_missing_values If `TRUE` (the default), drop line items whose
#'   `PMTAMT` is missing.
#' @param report_dropped If `TRUE`, print a message giving how many line items
#'   were dropped for a missing `PMTAMT`, out of how many were selected by
#'   `years` and `usrds_ids` (both counts, even when none is dropped). `FALSE`
#'   (the default) prints nothing. Has no effect when `remove_missing_values`
#'   is `FALSE`.
#'
#' @return A data frame with one row per Physician/Supplier claim line.
#'   Column descriptions are from Appendix B of the 2025 Researcher's Guide
#'   (table `PS_LINE_2023`):
#'   \describe{
#'     \item{USRDS_ID}{Patient ID}
#'     \item{HCFASAF}{Claim type (labelled factor)}
#'     \item{CLM_FROM, CLM_THRU}{From and through dates of service of the
#'       claim (Date)}
#'     \item{SBMTCH}{Submitted charges}
#'     \item{ALOWCH}{Allowed charges}
#'     \item{PMTAMT}{Claim payment amount (for the line)}
#'   }
#'   These are line-item amounts: do not add them to claim totals from
#'   [get_PS_CLM_costs()] for the same claims.
#' @export
#'
#' @examples
#' \dontrun{
#' get_PS_REV_costs(years = 2006:2008, usrds_ids=1:1000)
#' get_PS_REV_costs(years = 2006:2008, usrds_ids=2000:4100)
#' }
get_PS_REV_costs <- function(
  years,
  usrds_ids = NULL,
  remove_missing_values = TRUE,
  report_dropped = FALSE
) {
  .check_flag(report_dropped, "report_dropped")
  .local_arrow_options()
  # Errors from the file readers name this function, not the reader.
  call <- rlang::current_env()
  variablelist <- c(
    "USRDS_ID",
    "HCFASAF",
    "CLM_FROM",
    "CLM_THRU",
    "SBMTCH",
    "ALOWCH",
    "PMTAMT"
  )

  .check_valid_years(
    years = years,
    file_keys = PS_REV_COSTS$file_root,
    label = "Physician/Supplier line-item cost files"
  )

  .usrds_env$file_list |>
    dplyr::inner_join(PS_REV_COSTS, by = c("file_root", "Year")) |>
    dplyr::filter(.data$Year %in% .env$years) |>
    dplyr::select(-"file_name") |>
    purrr::pmap(.f = function(...) {
      .load_individual_file_PS_REV_costs(
        ...,
        call = call,
        variablelist = variablelist,
        usrds_ids = usrds_ids
      )
    }) |>
    dplyr::bind_rows() |>
    (\(df) {
      if (remove_missing_values == TRUE) {
        .drop_missing_payments(df, "PMTAMT", "line item", report_dropped)
      } else {
        df
      }
    })() |>
    dplyr::mutate(
      HCFASAF = .hcfasaf_factor(.data$HCFASAF)
    ) |>
    labelled::set_variable_labels(
      USRDS_ID = "USRDS patient ID number",
      HCFASAF = "HCFA SAF source of this bill",
      CLM_FROM = "From date of service",
      CLM_THRU = "Thru date of service",
      SBMTCH = "Submitted charges",
      ALOWCH = "Allowed charges",
      PMTAMT = "Claim payment amount"
    )
}
