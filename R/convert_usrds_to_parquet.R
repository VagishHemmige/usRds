#' Make CODE and DIAG character, if present
#' @noRd
.codes_as_character <- function(df) {
  for (v in intersect(c("CODE", "DIAG"), names(df))) {
    df[[v]] <- as.character(df[[v]])
  }
  df
}

#' @keywords internal
.parquetize_usrds_file <- function(input_path, output_path, overwrite = FALSE) {
  if (!file.exists(input_path)) {
    cli::cli_abort(c(
      "Input file does not exist:",
      " " = "{.file {input_path}}"
    ))
  }

  if (file.exists(output_path) && !overwrite) {
    cli::cli_inform(c(
      "Output already exists, so it is not converted again:",
      " " = "{.file {output_path}}"
    ))
    return(invisible(output_path))
  }

  fs::dir_create(dirname(output_path))
  file_ext <- tolower(tools::file_ext(input_path))

  if (file_ext == "sas7bdat") {
    temp_dir <- paste0(output_path, "_chunks")

    # Cleanup stale chunk folder if it exists
    if (dir.exists(temp_dir)) {
      cli::cli_inform(c(
        "Stale chunk folder found. Cleaning up:",
        " " = "{.path {temp_dir}}"
      ))
      fs::dir_delete(temp_dir)
    }

    parquetize::table_to_parquet(
      path_to_file = input_path,
      path_to_parquet = temp_dir,
      max_memory = 1000
    )
    ds <- arrow::open_dataset(temp_dir)
    arrow::write_parquet(ds, output_path)
    fs::dir_delete(temp_dir)
    cli::cli_inform("Converted SAS to flat Parquet: {.file {basename(input_path)}}")
    return(invisible(output_path))
  }

  if (file_ext == "csv") {
    df <- tryCatch(
      {
        arrow::read_csv_arrow(input_path, as_data_frame = TRUE) |>
          dplyr::rename_with(toupper) |>
          .codes_as_character()
      },
      error = function(e) {
        cli::cli_inform(
          "Arrow failed. Falling back to {.fn readr::read_csv} for {.file {basename(input_path)}}."
        )
        tryCatch(
          {
            readr::read_csv(input_path, show_col_types = FALSE) |>
              dplyr::rename_with(toupper) |>
              .codes_as_character()
          },
          error = function(e2) {
            msg <- conditionMessage(e2)
            cli::cli_inform(c(
              "Fallback also failed for {.file {basename(input_path)}}:",
              " " = "{msg}"
            ))
            return(NULL)
          }
        )
      }
    )

    if (is.null(df)) {
      return(invisible(NULL))
    }

    known_date_fields <- c("CLM_FROM", "CLM_THRU", "REV_DT", "SRVC_DT")
    date_cols <- intersect(names(df), known_date_fields)
    if (length(date_cols) > 0) {
      cli::cli_inform("Parsing dates: {.var {date_cols}}")
      df <- dplyr::mutate(
        df,
        dplyr::across(
          dplyr::all_of(date_cols),
          ~ as.Date(lubridate::parse_date_time(
            .x,
            orders = c("d%b%y", "d%b%Y")
          ))
        )
      )
    }

    arrow::write_parquet(df, output_path)
    cli::cli_inform("Converted CSV using Arrow: {.file {basename(input_path)}}")
    return(invisible(output_path))
  }

  cli::cli_abort(c(
    "Unsupported file extension {.val {file_ext}} for",
    " " = "{.file {input_path}}",
    "i" = "Only {.file .csv} and {.file .sas7bdat} files are converted."
  ))
}

#' Convert all USRDS raw files in a directory to Parquet
#'
#' Converts all `.csv` and `.sas7bdat` files under a source directory into `.parquet`
#' files, preserving relative folder structure. Uses Arrow to read and convert data.
#'
#' If `target_dir` is inside a git repository, the function warns when git
#' would commit the files it wrote (see [check_repo_for_usrds_data()]). Turn
#' this off with `options(usRds.safety_check = FALSE)`.
#'
#' @param source_dir Root directory of raw USRDS files.
#' @param target_dir Root directory for `.parquet` output.
#' @param overwrite Logical. Overwrite existing output files?
#'
#' @return Invisibly returns a tibble with source and target file paths.
#' @export
#'
#' @examples
#' \dontrun{
#' # Needs USRDS files; writes only to target_dir
#' convert_usrds_to_parquet(
#'   source_dir = "path/to/usrds/sas_files",
#'   target_dir = "path/to/usrds/parquet"
#' )
#' }
convert_usrds_to_parquet <- function(
  source_dir,
  target_dir,
  overwrite = FALSE
) {
  .local_arrow_options()
  if (!dir.exists(source_dir)) {
    cli::cli_abort(c(
      "Source directory does not exist:",
      " " = "{.path {source_dir}}"
    ))
  }
  # Runs even if a file fails, so files already written are checked too.
  # A missing target_dir is left to the error the conversion itself raises.
  # After a failure, a finding is printed as a warning even under
  # options(warn = 2), so it cannot replace the conversion's own error.
  completed <- FALSE
  if (!missing(target_dir)) {
    on.exit(
      .check_folder_not_committed(
        target_dir,
        "Parquet output folder",
        after_error = !completed
      ),
      add = TRUE
    )
  }

  file_list <- list.files(source_dir, recursive = TRUE, full.names = TRUE)
  file_df <- tibble::tibble(
    input_path = file_list,
    ext = tolower(tools::file_ext(file_list))
  ) |>
    dplyr::filter(.data$ext %in% c("csv", "sas7bdat")) |>
    dplyr::mutate(
      relative_path = fs::path_rel(.data$input_path, start = .env$source_dir),
      output_path = fs::path(
        .env$target_dir,
        fs::path_ext_set(.data$relative_path, "parquet")
      )
    )

  purrr::walk2(
    file_df$input_path,
    file_df$output_path,
    ~ .parquetize_usrds_file(.x, .y, overwrite = overwrite)
  )
  completed <- TRUE

  invisible(file_df)
}
