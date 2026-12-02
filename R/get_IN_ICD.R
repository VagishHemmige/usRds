#' Load and filter a single IN ICD file
#'
#' Internal helper function to load and filter a single Institutional file
#' by ICD diagnosis codes and optionally by USRDS_IDs.
#'
#' For Parquet files, filtering is pushed down before collection for performance.
#' For CSV and SAS files, filtering occurs after reading into memory.
#'
#' @noRd
.load_individual_file_IN_ICD <- function(
  file_path,
  file_root,
  file_suffix,
  Year,
  file_directory,
  icd_codes = NULL,
  usrds_ids = NULL,
  call = rlang::caller_env()
) {
  cli::cli_inform("Reading file {.file {file_path}}")

  if (file_suffix == "parquet") {
    temp <- arrow::read_parquet(file_path) |>
      dplyr::rename_with(toupper) |>
      .filter_in("CODE", icd_codes) |>
      .filter_in("USRDS_ID", usrds_ids) |>
      dplyr::select("USRDS_ID", "CODE", "CLM_FROM", "HCFASAF") |>
      dplyr::collect() |>
      dplyr::mutate(CLM_FROM = as.Date(.data$CLM_FROM))
  } else if (file_suffix == "csv") {
    temp <- readr::read_csv(file_path, show_col_types = FALSE) |>
      dplyr::rename_with(toupper) |>
      dplyr::mutate(
        CLM_FROM = suppressWarnings(lubridate::dmy(.data$CLM_FROM))
      ) |>
      .filter_in("CODE", icd_codes) |>
      .filter_in("USRDS_ID", usrds_ids) |>
      dplyr::select("USRDS_ID", "CODE", "CLM_FROM", "HCFASAF")
  } else if (file_suffix == "sas7bdat") {
    temp <- haven::read_sas(
      file_path,
      col_select = c("USRDS_ID", "CLM_FROM", "CODE", "HCFASAF")
    ) |>
      dplyr::rename_with(toupper) |>
      .filter_in("CODE", icd_codes) |>
      .filter_in("USRDS_ID", usrds_ids) |>
      dplyr::select("USRDS_ID", "CODE", "CLM_FROM", "HCFASAF")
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

  return(temp)
}


#' Retrieve diagnosis codes from Institutional claims
#'
#' Extracts all claims containing specified ICD-9 or ICD-10 diagnosis codes from
#' institutional billing data for the selected years. The data may be stored
#' in CSV, SAS, or Parquet format. The function automatically loads and combines
#' matching files and can optionally filter to a subset of USRDS_IDs.
#'
#' @param icd_codes Optional. Character vector of ICD diagnosis codes (without periods).
#' If NULL (default), returns all diagnosis claims for the selected years (and USRDS_IDs, if specified).
#' @param years Integer vector of calendar years to include.
#' @param usrds_ids Optional. Vector of USRDS_IDs to restrict the output to specific patients.
#'
#' @return A data frame with columns: `USRDS_ID`, `CODE`, `CLM_FROM`, and
#'   `HCFASAF` (claim type, as a labelled factor).
#' @export
#'
#' @examples
#' \dontrun{
#' # Codes are matched exactly, so list every billable code (#3):
#' # ICD-9 117.5 and ICD-10-CM B45.0-B45.3, B45.7-B45.9, without periods
#' cryptococcus_icd <- c(
#'   "1175", "B450", "B451", "B452", "B453", "B457", "B458", "B459"
#' )
#'
#' # Retrieve claims for all patients in selected years
#' result <- get_IN_ICD(icd_codes = cryptococcus_icd, years = 2013:2018)
#'
#' # Retrieve all diagnosis claims for selected patients
#' result_all <- get_IN_ICD(icd_codes = NULL, years = 2015, usrds_ids = c(1, 2))
#' }
get_IN_ICD <- function(icd_codes = NULL, years, usrds_ids = NULL) {
  .local_arrow_options()
  # Errors from the file readers name this function, not the reader.
  call <- rlang::current_env()
  .check_valid_years(
    years = years,
    file_keys = IN_ICD$file_root,
    label = "Institutional ICD files"
  )

  if (is.null(icd_codes)) {
    cli::cli_inform(
      "No ICD codes specified; returning all institutional diagnosis claims."
    )
  }

  .usrds_env$file_list |>
    dplyr::inner_join(IN_ICD, by = c("file_root", "Year")) |>
    dplyr::filter(.data$Year %in% .env$years) |>
    dplyr::select(-"file_name") |>
    purrr::pmap(.f = function(...) {
      .load_individual_file_IN_ICD(
        ...,
        call = call,
        icd_codes = icd_codes,
        usrds_ids = usrds_ids
      )
    }) |>
    dplyr::bind_rows() |>
    dplyr::mutate(
      HCFASAF = .hcfasaf_factor(.data$HCFASAF)
    ) |>
    labelled::set_variable_labels(
      USRDS_ID = "USRDS patient ID number",
      HCFASAF = "HCFA SAF source of this bill",
      CLM_FROM = "From date of service",
      CODE = "ICD code"
    )
}
