# The automatic data-safety checks: at attach, in set_USRDS_wd() and in
# convert_usrds_to_parquet(). Made-up files in temporary folders; only names
# and header lines matter.

local_safety_project <- function(files, git = TRUE, env = parent.frame()) {
  if (git) skip_if(Sys.which("git") == "", "git not available")
  dir <- withr::local_tempdir(.local_envir = env)
  # Keep git from finding a repository above the temporary folder, and
  # unset R CMD check's variable, which turns the attach check off.
  withr::local_envvar(
    GIT_CEILING_DIRECTORIES = dirname(dir),
    "_R_CHECK_PACKAGE_NAME_" = NA,
    .local_envir = env
  )
  for (f in names(files)) {
    path <- file.path(dir, f)
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
    writeLines(files[[f]], path)
  }
  if (git) system2("git", c("-C", shQuote(dir), "init", "-q"))
  dir
}

# At attach --------------------------------------------------------------

test_that("the attach check warns about data-like files git would commit, by path", {
  dir <- local_safety_project(list(
    "analysis.R" = "x <- 1",
    "out/cohort.parquet" = "x"
  ))

  expect_warning(
    .usrds_attach_check(dir),
    "out/cohort.parquet: data file type \\(.parquet\\)"
  )
  expect_warning(
    .usrds_attach_check(dir),
    "usRds.safety_check = FALSE"
  )
})

test_that("the attach check scans the whole repository from a subfolder", {
  dir <- local_safety_project(list(
    "cohort.parquet" = "x",
    "analysis/run.R" = "x <- 1"
  ))

  expect_warning(
    .usrds_attach_check(file.path(dir, "analysis")),
    "cohort.parquet"
  )
})

test_that("the attach check is silent in a clean repository", {
  dir <- local_safety_project(list(
    ".gitignore" = "private/",
    "private/cohort.parquet" = "x",
    "analysis.R" = "x <- 1"
  ))

  expect_silent(.usrds_attach_check(dir))
})

test_that("the attach check prints nothing outside a git repository", {
  dir <- local_safety_project(list("cohort.parquet" = "x"), git = FALSE)

  expect_silent(.usrds_attach_check(dir))
})

test_that("the attach check is off with the option, and during R CMD check", {
  dir <- local_safety_project(list("cohort.parquet" = "x"))

  withr::with_options(
    list(usRds.safety_check = FALSE),
    expect_silent(.usrds_attach_check(dir))
  )
  withr::with_envvar(
    c("_R_CHECK_PACKAGE_NAME_" = "usRds"),
    expect_silent(.usrds_attach_check(dir))
  )
})

test_that("the attach check reports its own failure as a message, never an error", {
  dir <- local_safety_project(list("cohort.parquet" = "x"))
  local_mocked_bindings(
    check_repo_for_usrds_data = function(...) stop("simulated {failure}")
  )

  expect_message(
    .usrds_attach_check(dir),
    "could not run: simulated \\{failure\\}"
  )
})

test_that("the attach check lists at most ten files", {
  files <- stats::setNames(
    as.list(rep("x", 12)),
    sprintf("f%02d.parquet", 1:12)
  )
  dir <- local_safety_project(files)

  warning <- tryCatch(
    .usrds_attach_check(dir),
    warning = function(w) conditionMessage(w)
  )

  expect_match(warning, "f10.parquet")
  expect_no_match(warning, "f11.parquet")
  expect_match(warning, "and 2 more")
  expect_match(warning, "check_repo_for_usrds_data")
})

# In set_USRDS_wd() --------------------------------------------------------

# set_USRDS_wd() sets USRDS_WD and the session's file map; put both back.
local_usrds_session <- function(env = parent.frame()) {
  withr::local_envvar(USRDS_WD = NA, .local_envir = env)
  withr::local_options(usRds.exclude = NULL, .local_envir = env)
  old <- as.list(.usrds_env)
  withr::defer(
    {
      rm(list = ls(.usrds_env, all.names = TRUE), envir = .usrds_env)
      list2env(old, .usrds_env)
    },
    envir = env
  )
}

test_that("set_USRDS_wd() warns when git would commit files in the data folder", {
  dir <- local_safety_project(list("usrds/patients.parquet" = "x"))
  local_usrds_session()

  expect_warning(
    suppressMessages(set_USRDS_wd(file.path(dir, "usrds"))),
    "USRDS data folder is inside a git repository"
  )
})

test_that("set_USRDS_wd() is silent about a data folder git ignores", {
  dir <- local_safety_project(list(
    ".gitignore" = "usrds/",
    "usrds/patients.parquet" = "x"
  ))
  local_usrds_session()

  expect_no_warning(suppressMessages(set_USRDS_wd(file.path(dir, "usrds"))))
})

test_that("set_USRDS_wd() does not check with the option off", {
  dir <- local_safety_project(list("usrds/patients.parquet" = "x"))
  local_usrds_session()
  withr::local_options(usRds.safety_check = FALSE)

  expect_no_warning(suppressMessages(set_USRDS_wd(file.path(dir, "usrds"))))
})

# In convert_usrds_to_parquet() --------------------------------------------

local_fake_parquetize <- function(env = parent.frame()) {
  local_mocked_bindings(
    .parquetize_usrds_file = function(input_path, output_path, overwrite = FALSE) {
      dir.create(dirname(output_path), recursive = TRUE, showWarnings = FALSE)
      writeLines("x", output_path)
      invisible(output_path)
    },
    .env = env
  )
}

test_that("convert_usrds_to_parquet() warns when git would commit its output", {
  source_dir <- withr::local_tempdir()
  file.create(file.path(source_dir, "ps2010a.sas7bdat"))
  dir <- local_safety_project(list("analysis.R" = "x <- 1"))
  local_fake_parquetize()

  expect_warning(
    convert_usrds_to_parquet(source_dir, file.path(dir, "parquet")),
    "Parquet output folder is inside a git repository"
  )
})

test_that("convert_usrds_to_parquet() is silent when git ignores its output", {
  source_dir <- withr::local_tempdir()
  file.create(file.path(source_dir, "ps2010a.sas7bdat"))
  dir <- local_safety_project(list(".gitignore" = "parquet/"))
  local_fake_parquetize()

  expect_no_warning(
    convert_usrds_to_parquet(source_dir, file.path(dir, "parquet"))
  )
})

test_that("convert_usrds_to_parquet() checks the output even when a file fails", {
  source_dir <- withr::local_tempdir()
  file.create(file.path(source_dir, c("a.sas7bdat", "b.sas7bdat")))
  dir <- local_safety_project(list("analysis.R" = "x <- 1"))
  local_mocked_bindings(
    .parquetize_usrds_file = function(input_path, output_path, overwrite = FALSE) {
      if (grepl("b\\.sas7bdat$", input_path)) stop("simulated read failure")
      dir.create(dirname(output_path), recursive = TRUE, showWarnings = FALSE)
      writeLines("x", output_path)
    }
  )

  expect_warning(
    expect_error(
      convert_usrds_to_parquet(source_dir, file.path(dir, "parquet")),
      "simulated read failure"
    ),
    "a.parquet"
  )
})
