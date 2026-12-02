# check-usrds_schema_extract.R: check that tools/usrds_schema_extract.R
# writes only file names, column names and types, never values or paths.
#
# Builds a made-up USRDS-like folder in tempdir() (USRDS_ID 1, 2, 3; round
# dates; no real data), runs usrds_schema_extract() on it, and stops with an
# error if a planted sentinel value, an unrecognised file name, a file in an
# excluded folder or the folder path reaches the extract, or if the columns
# and types it records are wrong.
#
# Run from the package root:
#   Rscript tools/check-usrds_schema_extract.R
# CI runs it on pull requests that touch tools/ or R/
# (.github/workflows/tools-check.yaml).

stopifnot(file.exists("DESCRIPTION"), file.exists("tools/usrds_schema_extract.R"))
Sys.unsetenv("USRDS_WD")
Sys.setenv(USRDS_LIVE_TESTS = "false")
pkgload::load_all(".", quiet = TRUE)
source("tools/usrds_schema_extract.R")

failures <- character()
# `ok` is evaluated here, so a check that errors counts as failed.
check <- function(ok, what) {
  ok <- tryCatch(isTRUE(ok), error = function(e) FALSE)
  if (ok) {
    cat("ok    ", what, "\n")
  } else {
    cat("FAILED", what, "\n")
    failures <<- c(failures, what)
  }
}

sentinel <- "SYNTHETIC_PATIENT_123"
has_parquet <- requireNamespace("arrow", quietly = TRUE) &&
  isTRUE(tryCatch(arrow::arrow_with_parquet(), error = function(e) FALSE))

# ---- Helpers ----
known <- .schema_known_names()
check(.looks_like_column_names(c("USRDS_ID", "PAYER"), known),
      ".looks_like_column_names() accepts a real header")
check(!.looks_like_column_names(c("1", "MPAB", "01JAN2010"), known),
      ".looks_like_column_names() rejects a data row")
check(!.looks_like_column_names(c("X", "Y"), known),
      ".looks_like_column_names() rejects names with no known USRDS column")
check(is.na(.sas_format_of(1:3)),
      ".sas_format_of() is NA for a column with no SAS format")

# ---- Whole extract on a made-up folder ----
folder <- file.path(tempdir(), "made-up-usrds-schema")
unlink(folder, recursive = TRUE)
for (sub in c("core", "claims", "copy", "backup")) {
  dir.create(file.path(folder, sub), recursive = TRUE)
}

payhist <- data.frame(
  USRDS_ID = c(1, 2, 3),
  PAYER = c("MPAB", sentinel, "MPO"),
  BEGDATE = "01JAN2010"
)
utils::write.csv(payhist, file.path(folder, "core", "payhist.csv"), row.names = FALSE)
utils::write.csv(payhist, file.path(folder, "copy", "payhist.csv"), row.names = FALSE)
# A CSV exported without a header: its first row must not become names.
utils::write.table(
  data.frame(1, sentinel, "01JAN2010", "B451"),
  file.path(folder, "claims", "ps2010a.csv"),
  sep = ",", row.names = FALSE, col.names = FALSE
)
utils::write.csv(payhist, file.path(folder, "backup", "medevid.csv"), row.names = FALSE)
writeLines("x", file.path(folder, "core", paste0("patient_", sentinel, ".csv")))
writeLines("not a SAS file", file.path(folder, "core", "rxhist.sas7bdat"))
suppressWarnings(haven::write_sas(
  data.frame(USRDS_ID = c(1, 2, 3), FIRST_SE = as.Date("2010-01-01")),
  file.path(folder, "core", "patients.sas7bdat")
))
if (has_parquet) {
  arrow::write_parquet(
    data.frame(USRDS_ID = c(1, 2, 3), HCFASAF = c("P", "P", sentinel)),
    file.path(folder, "claims", "ps2011a.parquet")
  )
}

out_file <- file.path(tempdir(), "schema-extract.csv")
diagnostics_file <- file.path(tempdir(), "schema-diagnostics.txt")
unlink(c(out_file, diagnostics_file))
ran <- tryCatch({
  suppressMessages(usrds_schema_extract(
    folder,
    out_file = out_file,
    diagnostics_file = diagnostics_file,
    exclude = "backup"
  ))
  TRUE
}, error = function(e) {
  cat("usrds_schema_extract() stopped:", conditionMessage(e), "\n")
  FALSE
})
check(ran, "usrds_schema_extract() runs on the made-up folder")
raw <- if (file.exists(out_file)) readLines(out_file) else character()
extract <- if (file.exists(out_file)) {
  utils::read.csv(out_file, colClasses = "character", na.strings = "")
} else {
  data.frame()
}
diagnostics <- if (file.exists(diagnostics_file)) readLines(diagnostics_file) else character()

check(identical(
  names(extract),
  c("file", "format", "column", "storage_type", "sas_format", "copies", "extracted")
), "extract: exactly the expected columns")
check(!any(grepl(sentinel, raw, fixed = TRUE)),
      "extract: no sentinel value or unrecognised file name")
check(!any(grepl(basename(folder), raw, fixed = TRUE)),
      "extract: no folder path")
check(!any(extract$file %in% c("ps2010a", "medevid", "rxhist")),
      "extract: no headerless CSV, excluded file or unreadable SAS file")
check(!any(grepl("01JAN2010|B451", raw)),
      "extract: no value from the headerless CSV")

pay <- extract[extract$file == "payhist", ]
check(identical(pay$column, c("USRDS_ID", "PAYER", "BEGDATE")) &&
        all(is.na(pay$storage_type)) && all(pay$copies == "2"),
      "extract: CSV names, no type, two copies recorded once")

pat <- extract[extract$file == "patients", ]
check(identical(pat$column, c("USRDS_ID", "FIRST_SE")) &&
        identical(pat$storage_type, c("numeric", "Date")) &&
        startsWith(pat$sas_format[2], "DATE"),
      "extract: SAS names, types and the date column's SAS format")

if (has_parquet) {
  pq <- extract[extract$file == "ps2011a", ]
  check(identical(pq$column, c("USRDS_ID", "HCFASAF")) &&
          identical(pq$storage_type, c("double", "string")),
        "extract: Parquet names and storage types")
} else {
  cat("skip   Parquet case (arrow with Parquet support not installed)\n")
}

check(any(grepl("ps2010a.csv", diagnostics, fixed = TRUE)) &&
        any(grepl("rxhist.sas7bdat", diagnostics, fixed = TRUE)) &&
        any(grepl(sentinel, diagnostics, fixed = TRUE)) &&
        any(grepl("medevid.csv", diagnostics, fixed = TRUE)),
      "diagnostics: left-out files are listed locally")
check(!any(grepl(sentinel, diagnostics[!grepl("patient_", diagnostics)], fixed = TRUE)),
      "diagnostics: the headerless CSV's values are not copied there either")

if (length(failures) > 0) {
  cat("\n", length(failures), "check(s) failed.\n")
  quit(status = 1)
}
cat("\nAll checks passed.\n")
