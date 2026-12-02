# usrds_schema_extract.R: list the columns and storage types of the USRDS
# files on this machine, without reading any data rows.
#
# For the maintainer to run on his own USRDS folder. It writes a CSV with one
# row per file, format and column, to be committed to data-raw/ and used to
# build the column reference table (.usrds_columns). It reads schemas only:
#   - Parquet: the file's schema (arrow::open_dataset()$schema);
#   - SAS: the header, with haven::read_sas(n_max = 0) (from haven 2.6.0
#     this stops after the header), retried with encoding = "latin1" if the
#     default fails;
#   - CSV: the header line only, every column read as text, so CSV rows get
#     column names but no storage type.
#
# The CSV holds, for each file usRds recognises: its name without folder or
# extension, its format, each column name, the storage type and, for SAS,
# the SAS format. Nothing else: no values, no row counts, no folder paths.
#
# A file whose column names do not look like column names (for example a
# CSV exported without a header, whose first row would otherwise be read as
# names) is left out of the CSV; it is listed, with its path, only in the
# local diagnostics file. So are unrecognised files, files in excluded
# folders, same-name copies and the text of any error. Read the diagnostics
# file before sharing anything from it.
#
# Use:
#   source("tools/usrds_schema_extract.R")
#   usrds_schema_extract("<your USRDS folder>", exclude = c("backup"))
# Both files are written to tempdir() unless you give `out_file` and
# `diagnostics_file`. Copy the CSV to data-raw/ once you have checked it.
#
# Needs usRds (this branch or later), arrow, haven and readr.

usrds_schema_extract <- function(
  usrds_dir,
  out_file = file.path(tempdir(), "usrds-schema-extract.csv"),
  diagnostics_file = file.path(tempdir(), "usrds-schema-extract-diagnostics.txt"),
  exclude = getOption("usRds.exclude", character())
) {
  stopifnot(dir.exists(usrds_dir))
  usrds_dir <- normalizePath(usrds_dir, winslash = "/")
  check_exclude <- utils::getFromNamespace(".check_exclude", "usRds")
  in_excluded_folder <- utils::getFromNamespace(".in_excluded_folder", "usRds")
  is_usrds_file <- utils::getFromNamespace(".is_usrds_file", "usRds")
  exclude <- check_exclude(exclude)

  diagnostics <- c(
    "# usRds schema extract: local diagnostics (do not share as is)",
    paste0("Generated: ", format(Sys.time(), "%Y-%m-%d %H:%M %Z")),
    paste0("Folder: ", usrds_dir)
  )
  note <- function(heading, text) {
    if (length(text) > 0) {
      diagnostics <<- c(diagnostics, "", paste0("## ", heading), text)
    }
  }

  relative <- list.files(
    usrds_dir,
    pattern = "\\.(csv|sas7bdat|parquet)$",
    recursive = TRUE,
    ignore.case = TRUE
  )
  relative <- relative[!grepl("_chunks(/|$)", dirname(relative), ignore.case = TRUE)]
  excluded <- in_excluded_folder(relative, exclude)
  note("Files in excluded folders (not read)", relative[excluded])
  relative <- relative[!excluded]

  files <- data.frame(
    relative = relative,
    file = tolower(tools::file_path_sans_ext(basename(relative))),
    format = tolower(tools::file_ext(relative)),
    stringsAsFactors = FALSE
  )
  recognised <- is_usrds_file(files$file)
  note("Files usRds does not recognise (not read)", files$relative[!recognised])
  files <- files[recognised, , drop = FALSE]
  files <- files[order(files$file, files$format, files$relative), , drop = FALSE]

  copies <- duplicated(files[c("file", "format")]) |
    duplicated(files[c("file", "format")], fromLast = TRUE)
  note(
    "Same name and format in more than one folder (all read; see 'copies')",
    files$relative[copies]
  )

  known_names <- .schema_known_names()
  rows <- vector("list", nrow(files))
  for (i in seq_len(nrow(files))) {
    path <- file.path(usrds_dir, files$relative[i])
    schema <- tryCatch(
      .schema_of(path, files$format[i]),
      error = function(e) e
    )
    if (inherits(schema, "error")) {
      note(paste("Could not read the schema of", files$relative[i]),
           conditionMessage(schema))
      next
    }
    if (!.looks_like_column_names(schema$column, known_names)) {
      note(
        paste("Left out: column names do not look like names in", files$relative[i]),
        "Check whether this file has a header row. Its names are not shown here."
      )
      next
    }
    if (!is.null(schema$note)) {
      note(paste("Note on", files$relative[i]), schema$note)
    }
    rows[[i]] <- data.frame(
      file = files$file[i],
      format = files$format[i],
      column = schema$column,
      storage_type = schema$storage_type,
      sas_format = schema$sas_format,
      stringsAsFactors = FALSE
    )
  }
  extract <- do.call(rbind, rows)
  if (is.null(extract)) {
    extract <- data.frame(
      file = character(), format = character(), column = character(),
      storage_type = character(), sas_format = character()
    )
  }
  # Identical copies add nothing; copies that differ keep their own rows.
  # `copies` says how many files of that name and format were found.
  extract <- unique(extract)
  n_copies <- table(paste(files$file, files$format))
  extract$copies <- as.integer(n_copies[paste(extract$file, extract$format)])
  extract$extracted <- rep(format(Sys.Date()), nrow(extract))
  rownames(extract) <- NULL

  utils::write.csv(extract, out_file, row.names = FALSE, na = "")
  diagnostics <- c(
    diagnostics, "",
    paste0(
      "R ", getRversion(), "; usRds ", .schema_pkg_version("usRds"),
      "; haven ", .schema_pkg_version("haven"),
      "; arrow ", .schema_pkg_version("arrow"),
      "; readr ", .schema_pkg_version("readr")
    )
  )
  writeLines(diagnostics, diagnostics_file)

  read <- unique(extract[c("file", "format")])
  message(
    "Schemas of ", nrow(read), " file(s) written to ", out_file, "\n",
    "Local diagnostics (paths and error text; do not share as is) written to ",
    diagnostics_file
  )
  invisible(c(extract = out_file, diagnostics = diagnostics_file))
}

# Column names, storage types and SAS formats of one file, without data rows.
.schema_of <- function(path, format) {
  note <- NULL
  if (format == "parquet") {
    schema <- arrow::open_dataset(path)$schema
    return(list(
      column = schema$names,
      storage_type = vapply(schema$fields, function(x) x$type$ToString(), character(1)),
      sas_format = rep(NA_character_, length(schema$names)),
      note = note
    ))
  }
  if (format == "sas7bdat") {
    header <- tryCatch(haven::read_sas(path, n_max = 0), error = function(e) e)
    if (inherits(header, "error")) {
      first_error <- conditionMessage(header)
      header <- tryCatch(
        haven::read_sas(path, n_max = 0, encoding = "latin1"),
        error = function(e) e
      )
      if (inherits(header, "error")) {
        stop(
          "haven could not open it. Default: ", first_error,
          " | encoding = 'latin1': ", conditionMessage(header)
        )
      }
      note <- "haven opened it only with encoding = 'latin1'."
    }
    return(list(
      column = names(header),
      storage_type = vapply(header, function(x) class(x)[1], character(1)),
      sas_format = vapply(header, .sas_format_of, character(1)),
      note = note
    ))
  }
  header <- readr::read_csv(
    path,
    n_max = 0,
    col_types = readr::cols(.default = readr::col_character()),
    progress = FALSE
  )
  list(
    column = names(header),
    storage_type = rep(NA_character_, ncol(header)),
    sas_format = rep(NA_character_, ncol(header)),
    note = note
  )
}

# The SAS format of a column read by haven. haven 2.6.0 and later keep it in
# haven::meta() and no longer set the format.sas attribute; older haven sets
# only the attribute. NA when neither has one. (Same as in
# tools/usrds_data_facts.R; each script is sourced on its own.)
.sas_format_of <- function(x) {
  if (exists("meta", envir = asNamespace("haven"), inherits = FALSE)) {
    format <- tryCatch(S7::prop(haven::meta(x), "format"), error = function(e) NULL)
  } else {
    format <- attr(x, "format.sas", exact = TRUE)
  }
  if (is.character(format) && length(format) == 1 && !is.na(format) && nzchar(format)) {
    format
  } else {
    NA_character_
  }
}

# Names a header row should have: every name a valid SAS variable name, and
# at least one a known USRDS column (USRDS_ID or an Appendix B variable).
# A data row read as a header (dates, amounts, IDs as numbers) fails this.
.looks_like_column_names <- function(column, known_names) {
  length(column) > 0 &&
    all(grepl("^[A-Za-z_][A-Za-z0-9_]{0,31}$", column)) &&
    any(toupper(column) %in% known_names)
}

.schema_known_names <- function() {
  metadata_b <- utils::getFromNamespace("metadata_b", "usRds")
  unique(c("USRDS_ID", toupper(metadata_b$variable)))
}

.schema_pkg_version <- function(pkg) {
  if (requireNamespace(pkg, quietly = TRUE)) {
    as.character(utils::packageVersion(pkg))
  } else {
    "not installed"
  }
}
