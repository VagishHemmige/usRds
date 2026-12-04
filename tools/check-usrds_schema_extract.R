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
check(!.looks_like_column_names(c("USRDS_ID", "PAYER", "payer"), known),
      ".looks_like_column_names() rejects repeated names")
check(is.na(.sas_format_of(1:3)),
      ".sas_format_of() is NA for a column with no SAS format")

# ---- Whole extract on a made-up folder ----
folder <- file.path(tempdir(), "made-up-usrds-schema")
unlink(folder, recursive = TRUE)
for (sub in c("core", "claims", "copy", "other", "backup")) {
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
# A headerless CSV whose first row passes the name test: only known names
# may reach the extract.
writeLines(
  c(paste0("USRDS_ID,", sentinel), "1,2"),
  file.path(folder, "claims", "ps2010b.csv")
)
# A headerless CSV with a repeated value: nothing may reach the console.
writeLines(
  c(paste(sentinel, sentinel, "1", sep = ","), "2,3,4"),
  file.path(folder, "claims", "ps2010c.csv")
)
# Two copies of one file with different columns: two layouts, not a union.
utils::write.csv(data.frame(USRDS_ID = 1, FIRST_SE = "01JAN2010"),
                 file.path(folder, "core", "patients.csv"), row.names = FALSE)
utils::write.csv(data.frame(USRDS_ID = 1, SEX = "1"),
                 file.path(folder, "other", "patients.csv"), row.names = FALSE)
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
ran <- FALSE
console <- utils::capture.output(
  console_messages <- utils::capture.output(
    ran <- tryCatch({
      withCallingHandlers(
        usrds_schema_extract(
          folder,
          out_file = out_file,
          diagnostics_file = diagnostics_file,
          exclude = "backup"
        ),
        warning = function(w) {
          message("warning: ", conditionMessage(w))
          invokeRestart("muffleWarning")
        }
      )
      TRUE
    }, error = function(e) {
      message("usrds_schema_extract() stopped: ", conditionMessage(e))
      FALSE
    }),
    type = "message"
  )
)
console <- c(console, console_messages)
if (!ran) cat(console, sep = "\n")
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
  c("file", "format", "layout", "column", "storage_type", "sas_format",
    "withheld", "copies", "extracted")
), "extract: exactly the expected columns")
check(!any(grepl(sentinel, console, fixed = TRUE)),
      "console: no sentinel value printed while extracting")
check(!any(grepl(sentinel, raw, fixed = TRUE)),
      "extract: no sentinel value or unrecognised file name")
check(!any(grepl(basename(folder), raw, fixed = TRUE)),
      "extract: no folder path")
check(!any(extract$file %in% c("ps2010a", "ps2010c", "medevid", "rxhist")),
      "extract: no headerless CSV, excluded file or unreadable SAS file")
hl <- extract[extract$file == "ps2010b", ]
check(identical(hl$column, "USRDS_ID") && identical(hl$withheld, "1"),
      "extract: a CSV name that is not a known column is withheld and counted")
check(!any(grepl("01JAN2010|B451", raw)),
      "extract: no value from the headerless CSV")

pay <- extract[extract$file == "payhist", ]
check(identical(pay$column, c("USRDS_ID", "PAYER", "BEGDATE")) &&
        all(is.na(pay$storage_type)) && all(pay$copies == "2") &&
        all(pay$layout == "1"),
      "extract: CSV names, no type, two identical copies recorded once")
pc <- extract[extract$file == "patients" & extract$format == "csv", ]
check(identical(pc$layout, c("1", "1", "2", "2")) &&
        identical(pc$column, c("USRDS_ID", "FIRST_SE", "USRDS_ID", "SEX")) &&
        all(pc$copies == "1"),
      "extract: copies with different columns stay separate layouts")
layouts_at <- grep("^## Copies with different layouts", diagnostics)
check(length(layouts_at) == 1 &&
        any(grepl("other/patients.csv", diagnostics[layouts_at + 1:3], fixed = TRUE)),
      "diagnostics: copies whose layouts differ are listed")

pat <- extract[extract$file == "patients" & extract$format == "sas7bdat", ]
check(identical(pat$column, c("USRDS_ID", "FIRST_SE")) &&
        identical(pat$storage_type, c("numeric", "Date")) &&
        startsWith(pat$sas_format[2], "DATE"),
      "extract: SAS names, types and the date column's SAS format")

if (has_parquet) {
  pq <- extract[extract$file == "ps2011a", ]
  check(identical(pq$column, c("USRDS_ID", "HCFASAF")) &&
          identical(pq$storage_type, c("double", "string")),
        "extract: Parquet names and storage types")
} else if (nzchar(Sys.getenv("CI"))) {
  check(FALSE, "Parquet case runs in CI (arrow with Parquet support missing)")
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

# ---- One path for both outputs ----
same <- file.path(tempdir(), "schema-same-path.csv")
unlink(same)
stopped <- tryCatch({
  suppressMessages(usrds_schema_extract(folder, out_file = same,
                                        diagnostics_file = same, exclude = "backup"))
  FALSE
}, error = function(e) TRUE)
check(stopped && !file.exists(same),
      "the same path for the extract and the diagnostics stops before writing")

# Two spellings of one not-yet-existing file (ChatGPT, review of 03f6b92).
spelled <- file.path(tempdir(), "schema-spelled")
unlink(spelled, recursive = TRUE)
dir.create(spelled)
old_wd <- setwd(spelled)
stopped <- tryCatch({
  suppressMessages(usrds_schema_extract(folder, out_file = "new.csv",
                                        diagnostics_file = "./new.csv",
                                        exclude = "backup"))
  FALSE
}, error = function(e) TRUE, finally = setwd(old_wd))
check(stopped && length(list.files(spelled)) == 0,
      "two spellings of one path stop before either file is written")

# A folder with no differing copies has no differing-layouts section
# (Gemini, review of 03f6b92).
clean_diag <- file.path(tempdir(), "schema-clean-diagnostics.txt")
unlink(clean_diag)
suppressMessages(usrds_schema_extract(
  folder,
  out_file = file.path(tempdir(), "schema-clean.csv"),
  diagnostics_file = clean_diag,
  exclude = c("backup", "other")
))
check(!any(grepl("^## Copies with different layouts",
                 readLines(clean_diag))),
      "diagnostics: no differing-layouts section when no copies differ")

# Two names for one file (a hard link): each path must end with its own
# content (ChatGPT, review of 3dae64a). Each output is written to a new file
# and renamed into place, so the extract path is never written through, and
# a failed run cannot leave diagnostics there either.
linked <- file.path(tempdir(), "schema-linked")
unlink(linked, recursive = TRUE)
dir.create(linked)
link_out <- file.path(linked, "extract.csv")
link_diag <- file.path(linked, "diagnostics.txt")
writeLines("placeholder", link_out)
if (isTRUE(suppressWarnings(file.link(link_out, link_diag)))) {
  suppressMessages(usrds_schema_extract(folder, out_file = link_out,
                                        diagnostics_file = link_diag,
                                        exclude = "backup"))
  check(startsWith(readLines(link_out)[1], "\"file\",\"format\"") &&
          startsWith(readLines(link_diag)[1], "# usRds schema extract"),
        "linked outputs: each path ends with its own content")
  cat("changed\n", file = link_diag, append = TRUE)
  check(!any(grepl("changed", readLines(link_out), fixed = TRUE)),
        "linked outputs: the link is replaced, not written through")

  # A symlink at the extract path to the not-yet-existing diagnostics file,
  # and a run that stops at the extract's write: the extract path must never
  # show the diagnostics (ChatGPT and Gemini, reviews of 4fe8117).
  unlink(c(link_out, link_diag))
  if (isTRUE(suppressWarnings(file.symlink(basename(link_diag), link_out)))) {
    real_write <- .schema_write_replacing
    .schema_write_replacing <- function(path, write) {
      if (basename(path) == basename(link_out)) stop("simulated stop")
      real_write(path, write)
    }
    tryCatch(
      suppressMessages(usrds_schema_extract(folder, out_file = link_out,
                                            diagnostics_file = link_diag,
                                            exclude = "backup")),
      error = function(e) NULL,
      finally = .schema_write_replacing <- real_write
    )
    shown <- tryCatch(readLines(link_out), error = function(e) character())
    check(!any(grepl("usRds schema extract", shown, fixed = TRUE)),
          "symlinked extract: a stopped run never shows the diagnostics there")
  } else {
    cat("skip   symlinked extract (symbolic links not supported here)\n")
  }
} else {
  cat("skip   linked outputs (hard links not supported here)\n")
}

if (length(failures) > 0) {
  cat("\n", length(failures), "check(s) failed.\n")
  quit(status = 1)
}
cat("\nAll checks passed.\n")
