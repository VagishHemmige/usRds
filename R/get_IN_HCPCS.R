#' Load and filter a single Institutional HCPCS file
#'
#' Internal helper function to load and filter a single IN file by HCPCS codes
#' and optionally by USRDS_IDs. File format can be CSV, SAS, or Parquet.
#'
#' If `hcpcs_codes` is `NULL`, all codes are returned.
#'
#' @noRd
.load_individual_file_IN_HCPCS <- function(
  file_path,
  file_root,
  file_suffix,
  Year,
  file_directory,
  hcpcs_codes,
  variablelist,
  usrds_ids = NULL,
  call = rlang::caller_env()
) {
  cli::cli_inform("Reading file {.file {file_path}}")

  if (file_suffix == "parquet") {
    arrow::read_parquet(file_path) |>
      dplyr::rename_with(toupper) |>
      dplyr::select(dplyr::any_of(variablelist)) |>
      .filter_in("HCPCS", hcpcs_codes) |>
      .filter_in("USRDS_ID", usrds_ids) |>
      dplyr::mutate(CLM_FROM = lubridate::as_date(.data$CLM_FROM)) |>
      dplyr::collect()
  } else if (file_suffix == "csv") {
    readr::read_csv(file_path, show_col_types = FALSE) |>
      dplyr::rename_with(toupper) |>
      .filter_in("HCPCS", hcpcs_codes) |>
      .filter_in("USRDS_ID", usrds_ids) |>
      dplyr::select(dplyr::any_of(variablelist)) |>
      dplyr::mutate(CLM_FROM = suppressWarnings(lubridate::dmy(.data$CLM_FROM)))
  } else if (file_suffix == "sas7bdat") {
    haven::read_sas(file_path) |>
      dplyr::rename_with(toupper) |>
      dplyr::select(dplyr::any_of(variablelist)) |> # <-- safe even if some variables are missing
      .filter_in("HCPCS", hcpcs_codes) |>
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


#' Retrieve Institutional HCPCS Claims
#'
#' Searches institutional claim files for specified HCPCS codes in specified years.
#' Supports filtering by HCPCS and optionally by USRDS_IDs. Handles CSV, SAS, and Parquet formats.
#'
#' If `hcpcs_codes` is `NULL`, all HCPCS-coded claims are returned.
#'
#' @param hcpcs_codes Optional character vector of HCPCS codes to search for. If `NULL`, all codes are returned.
#' @param years Integer vector of years to include.
#' @param usrds_ids Optional vector of USRDS_IDs to filter to specific patients.
#'
#' @return A data frame with columns: `USRDS_ID`, `CLM_FROM`, `HCPCS`, `REV_CH`, `REVPMT`, `HCFASAF`
#' @export
#'
#' @examples
#' \dontrun{
#' get_IN_HCPCS(c("J1234", "A4567"), years = 2012:2016)
#' get_IN_HCPCS(NULL, years = 2012:2016)  # All HCPCS claims
#' }
get_IN_HCPCS <- function(hcpcs_codes = NULL, years, usrds_ids = NULL) {
  .local_arrow_options()
  # Errors from the file readers name this function, not the reader.
  call <- rlang::current_env()
  variablelist <- c(
    "USRDS_ID",
    "CLM_FROM",
    "HCPCS",
    "REV_CH",
    "REVPMT",
    "HCFASAF"
  )

  .check_valid_years(
    years = years,
    file_keys = IN_HCPCS$file_root,
    label = "Institutional HCPCS files"
  )

  .usrds_env$file_list |>
    dplyr::inner_join(IN_HCPCS, by = c("file_root", "Year")) |>
    dplyr::filter(.data$Year %in% .env$years) |>
    dplyr::select(-"file_name") |>
    purrr::pmap(.f = function(...) {
      .load_individual_file_IN_HCPCS(
        ...,
        call = call,
        hcpcs_codes = hcpcs_codes,
        variablelist = variablelist,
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
      HCPCS = "HCPCS code",
      REVPMT = "Revenue Center Payment Amount Amount",
      REV_CH = "Revenue center total charge"
    )
}
