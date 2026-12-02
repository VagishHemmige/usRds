# The errors, warnings and messages of the file, folder and Parquet
# functions, as snapshots, so a change to their wording shows in review.
# Made-up files in a temporary folder, named by relative paths so the
# snapshots do not depend on the machine.

local_relative_dir <- function(env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  withr::local_dir(dir, .local_envir = env)
  dir
}

local_mapped_file <- function(file_path, file_root, file_suffix, env = parent.frame()) {
  old <- .usrds_env$file_list
  .usrds_env$file_list <- data.frame(
    file_path = file_path,
    file_name = basename(file_path),
    file_root = file_root,
    file_suffix = file_suffix,
    Year = NA,
    file_directory = "Core"
  )
  withr::defer(.usrds_env$file_list <- old, envir = env)
}

test_that("set_USRDS_wd() stops on a missing folder", {
  local_relative_dir()

  expect_snapshot(error = TRUE, set_USRDS_wd("no-such-folder"))
})

test_that("load_usrds_file() conditions", {
  local_relative_dir()
  dir.create("usrds")
  utils::write.csv(data.frame(PAYER = "MPAB"), "usrds/payhist.csv", row.names = FALSE)
  writeLines("x", "usrds/payhist.xlsx")

  local_mapped_file("usrds/gone.csv", "payhist", "csv")
  expect_snapshot(error = TRUE, load_usrds_file("PAYHIST"))

  local_mapped_file("usrds/payhist.xlsx", "payhist", "xlsx")
  expect_snapshot(error = TRUE, load_usrds_file("PAYHIST"))

  local_mapped_file("usrds/payhist.csv", "payhist", "csv")
  expect_snapshot(invisible(load_usrds_file(
    "PAYHIST",
    factor_labels = FALSE,
    usrds_ids = 1,
    show_col_types = FALSE
  )))
})

test_that(".check_valid_years() conditions", {
  local_mapped_file("usrds/ps2010a.csv", "ps2010a", "csv")
  .usrds_env$file_list$Year <- 2010

  expect_snapshot(error = TRUE, .check_valid_years(2010, character()))
  expect_snapshot(
    error = TRUE,
    .check_valid_years(2009:2011, "ps2010a", label = "Physician/Supplier ICD files")
  )
})

test_that("convert_usrds_to_parquet() conditions that need no Arrow", {
  local_relative_dir()
  dir.create("source")
  writeLines("x", "source/ps2010a.txt")
  writeLines("x", "existing.parquet")

  expect_snapshot(error = TRUE, convert_usrds_to_parquet("no-such-folder", "out"))
  expect_snapshot(error = TRUE, .parquetize_usrds_file("source/missing.csv", "out/x.parquet"))
  expect_snapshot(.parquetize_usrds_file("source/ps2010a.txt", "existing.parquet"))
  expect_snapshot(error = TRUE, .parquetize_usrds_file("source/ps2010a.txt", "out/ps2010a.parquet"))
})

test_that(".check_valid_years() lists every unavailable year, however many", {
  # cli shortens long interpolated vectors; a coverage check must not.
  local_mapped_file("usrds/ps2030a.csv", "ps2030a", "csv")
  .usrds_env$file_list$Year <- 2030

  message <- tryCatch(
    .check_valid_years(2000:2024, "ps2030a"),
    error = conditionMessage
  )

  for (year in 2000:2024) expect_match(message, as.character(year))
})

test_that(".check_valid_years() names the caller and uses the singular for one year", {
  local_mapped_file("usrds/ps2010a.csv", "ps2010a", "csv")
  .usrds_env$file_list$Year <- 2010
  get_claims <- function() .check_valid_years(2009, "ps2010a", label = "claims")

  expect_snapshot(error = TRUE, get_claims())
})

test_that("convert_usrds_to_parquet() reports converting a CSV file", {
  # Runs only where Arrow can write Parquet (CI); skipped where it is a stub.
  has_writer <- requireNamespace("arrow", quietly = TRUE) &&
    exists("write_parquet", envir = asNamespace("arrow"), inherits = FALSE)
  skip_if_not(has_writer, "arrow is not installed with Parquet support")
  local_relative_dir()
  dir.create("source")
  writeLines(c("USRDS_ID,CLM_FROM", "1,01JAN2020"), "source/ps2020a.csv")

  messages <- character()
  withCallingHandlers(
    convert_usrds_to_parquet("source", "out"),
    message = function(m) {
      messages <<- c(messages, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )

  expect_match(paste(messages, collapse = "\n"), "Parsing dates: .*CLM_FROM")
  expect_match(paste(messages, collapse = "\n"), "Converted CSV using Arrow: .*ps2020a.csv")
  expect_true(file.exists("out/ps2020a.parquet"))
})
