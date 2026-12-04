# usrds_schema_extract.R: list the columns and storage types of the USRDS
# files on this machine. It returns schemas only; see below for what each
# format reads.
#
# For the maintainer to run on his own USRDS folder. It writes a CSV with one
# row per file, format and column, to be committed to data-raw/ and used to
# build the column reference table (.usrds_columns). It returns schemas only:
#   - Parquet: the file's schema (arrow::open_dataset()$schema);
#   - SAS: the header, with haven::read_sas(n_max = 0), retried with
#     encoding = "latin1" if the default fails. From haven 2.6.0 this stops
#     after the header; older haven parses the first row and drops it, so
#     no value reaches either output file;
#   - CSV: the header line only, every column read as text, so CSV rows get
#     column names but no storage type.
#
# The CSV holds, for each file usRds recognises: its name without folder or
# extension, its format, a layout number, each column name, the storage type
# and, for SAS, the SAS format. Nothing else: no values, no row counts, no
# folder paths. Copies of one file (same name and format, different folders)
# with identical schemas are one layout; copies that differ get one layout
# each, and `copies` counts the files sharing that layout.
#
# For CSV, the one format where a data row can be read as the header, only
# USRDS_ID and Appendix B variable names are written; `withheld` counts the
# other names, which are not written anywhere.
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
  if (identical(.schema_output_path(out_file), .schema_output_path(diagnostics_file))) {
    stop("`out_file` and `diagnostics_file` must be different files.", call. = FALSE)
  }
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
  schemas <- vector("list", nrow(files))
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
    schemas[[i]] <- data.frame(
      column = schema$column,
      storage_type = schema$storage_type,
      sas_format = schema$sas_format,
      stringsAsFactors = FALSE
    )
  }

  # One layout per distinct schema of a file name and format, numbered in
  # path order; `copies` counts the readable files with that layout.
  read_ok <- !vapply(schemas, is.null, logical(1))
  files <- files[read_ok, , drop = FALSE]
  schemas <- schemas[read_ok]
  files$signature <- vapply(schemas, function(x) {
    paste(x$column, x$storage_type, x$sas_format, sep = "\x1f", collapse = "\x1e")
  }, character(1))
  files$key <- paste(files$file, files$format)
  files$layout <- stats::ave(
    files$signature, files$key,
    FUN = function(x) as.character(match(x, unique(x)))
  )
  files$layout <- as.integer(files$layout)
  differing <- files$key %in% files$key[files$layout > 1]
  if (any(differing)) {
    note(
      "Copies with different layouts (each kept as its own layout)",
      paste0(files$relative[differing], " (layout ", files$layout[differing], ")")
    )
  }

  first <- !duplicated(files[c("key", "layout")])
  n_copies <- table(paste(files$key, files$layout))
  rows <- lapply(which(first), function(i) {
    x <- schemas[[i]]
    withheld <- 0L
    if (files$format[i] == "csv") {
      known <- toupper(x$column) %in% known_names
      withheld <- sum(!known)
      x <- x[known, , drop = FALSE]
    }
    if (nrow(x) == 0) {
      return(NULL)
    }
    data.frame(
      file = files$file[i],
      format = files$format[i],
      layout = files$layout[i],
      column = x$column,
      storage_type = x$storage_type,
      sas_format = x$sas_format,
      withheld = withheld,
      copies = as.integer(n_copies[paste(files$key[i], files$layout[i])]),
      stringsAsFactors = FALSE
    )
  })
  extract <- do.call(rbind, rows)
  if (is.null(extract)) {
    extract <- data.frame(
      file = character(), format = character(), layout = integer(),
      column = character(), storage_type = character(),
      sas_format = character(), withheld = integer(), copies = integer()
    )
  }
  extract$extracted <- rep(format(Sys.Date()), nrow(extract))
  rownames(extract) <- NULL

  # Each output is written under a temporary name and renamed into place,
  # so a path that is a link to the other output is replaced, not written
  # through. The extract goes first, so a link at its path is gone before
  # the diagnostics exist; the extract path never shows the diagnostics.
  diagnostics <- c(
    diagnostics, "",
    paste0(
      "R ", getRversion(), "; usRds ", .schema_pkg_version("usRds"),
      "; haven ", .schema_pkg_version("haven"),
      "; arrow ", .schema_pkg_version("arrow"),
      "; readr ", .schema_pkg_version("readr")
    )
  )
  .schema_write_replacing(out_file, function(path) {
    utils::write.csv(extract, path, row.names = FALSE, na = "")
  })
  .schema_write_replacing(diagnostics_file, function(path) writeLines(diagnostics, path))

  read <- unique(extract[c("file", "format")])
  message(
    "Schemas of ", nrow(read), " file(s) written to ", out_file, "\n",
    "Local diagnostics (paths and error text; do not share as is) written to ",
    diagnostics_file
  )
  invisible(c(extract = out_file, diagnostics = diagnostics_file))
}

# An output path as one file: its folder resolved (the folder must exist for
# writing anyway), plus the file name; case-folded on Windows, where file
# names are not case-sensitive.
.schema_output_path <- function(path) {
  resolved <- file.path(
    normalizePath(dirname(path), winslash = "/", mustWork = FALSE),
    basename(path)
  )
  if (.Platform$OS.type == "windows") tolower(resolved) else resolved
}

# Write a file under a temporary name in its destination folder, then rename
# it into place. The rename replaces the destination's folder entry, so a
# destination that is a link is replaced, not written through. If writing
# fails, the temporary file is removed and the destination is left as it was.
.schema_write_replacing <- function(path, write) {
  temporary <- tempfile(".schema-", tmpdir = dirname(path))
  on.exit(unlink(temporary), add = TRUE)
  write(temporary)
  if (!file.rename(temporary, path)) {
    stop("Could not write ", path, call. = FALSE)
  }
  invisible(path)
}

# Column names, storage types and SAS formats of one file. Returns no
# values; for SAS on haven before 2.6.0, one row is parsed and dropped.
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
    name_repair = "minimal",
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
    meta <- haven::meta(x)
    format <- if (is.null(meta)) NULL else S7::prop(meta, "format")
  } else {
    format <- attr(x, "format.sas", exact = TRUE)
  }
  if (is.character(format) && length(format) == 1 && !is.na(format) && nzchar(format)) {
    format
  } else {
    NA_character_
  }
}

# Names a header row should have: every name a valid SAS variable name, no
# name repeated, and at least one a known USRDS column (USRDS_ID or an
# Appendix B variable).
# A data row read as a header (dates, amounts, IDs as numbers) fails this.
.looks_like_column_names <- function(column, known_names) {
  length(column) > 0 &&
    all(grepl("^[A-Za-z_][A-Za-z0-9_]{0,31}$", column)) &&
    !anyDuplicated(toupper(column)) &&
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
