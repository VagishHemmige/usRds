# The messages and errors of the eight claim extractors' file readers, as
# snapshots, so a change to their wording shows in review. The readers are
# called with an unsupported file type: each says which file it is reading,
# then stops. No file is read.

local_reader_call <- function() {
  list(
    file_path = file.path("usrds", "claims", "ps2010a.xlsx"),
    file_root = "ps2010a",
    file_suffix = "xlsx",
    Year = 2010,
    file_directory = "claims"
  )
}

test_that("claim readers say which file they read and stop on an unknown type", {
  args <- local_reader_call()
  readers <- list(
    .load_individual_file_IN_CLM_costs = list(variablelist = "USRDS_ID"),
    .load_individual_file_IN_HCPCS = list(hcpcs_codes = "J0000", variablelist = "USRDS_ID"),
    .load_individual_file_IN_ICD = list(),
    .load_individual_file_IN_REV_costs = list(variablelist = "USRDS_ID"),
    .load_individual_file_PS_CLM_costs = list(variablelist = "USRDS_ID"),
    .load_individual_file_PS_HCPCS = list(hcpcs_codes = "J0000", variablelist = "USRDS_ID"),
    .load_individual_file_PS_ICD = list(),
    .load_individual_file_PS_REV_costs = list(variablelist = "USRDS_ID")
  )
  # Each snapshot starts with the reader's name, so a change shows which one.
  for (reader in names(readers)) {
    expect_snapshot(error = TRUE, {
      cat(reader, "\n")
      do.call(reader, c(args, readers[[reader]]))
    })
  }
})

test_that("a brace in a file path prints as it is", {
  # cli reads braces in a template as code; the path must be interpolated
  # as a value so a brace in a folder name cannot break the message.
  args <- local_reader_call()
  args$file_path <- file.path("usrds", "{2010}", "ps2010a.xlsx")

  expect_snapshot(
    error = TRUE,
    do.call(".load_individual_file_PS_ICD", args)
  )
})

test_that("ICD extractors say when no codes were given", {
  # Only the first message matters here; catch_cnd() stops the call there.
  local_mocked_bindings(.check_valid_years = function(...) invisible(TRUE))

  expect_snapshot({
    cat(conditionMessage(rlang::catch_cnd(
      get_IN_ICD(icd_codes = NULL, years = 2010),
      classes = "message"
    )))
    cat(conditionMessage(rlang::catch_cnd(
      get_PS_ICD(icd_codes = NULL, years = 2010),
      classes = "message"
    )))
  })
})

test_that("a reader's error names the extractor the user called", {
  local_mocked_bindings(.check_valid_years = function(...) invisible(TRUE))
  old <- .usrds_env$file_list
  .usrds_env$file_list <- data.frame(
    file_path = file.path("usrds", "ps2010a.xlsx"),
    file_name = "ps2010a.xlsx",
    file_root = "ps2010a",
    file_suffix = "xlsx",
    Year = 2010,
    file_directory = "claims"
  )
  withr::defer(.usrds_env$file_list <- old)

  expect_snapshot(error = TRUE, get_PS_ICD(icd_codes = "B451", years = 2010))
})
