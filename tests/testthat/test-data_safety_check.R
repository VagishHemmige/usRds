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
    .scan_for_usrds_data = function(...) stop("simulated {failure}")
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

# Review fixes (ChatGPT on #151) -------------------------------------------

test_that("automatic checks never fall back to scanning the whole folder", {
  # If git cannot list the files, a folder scan would include ignored
  # files, so the automatic checks report that they could not run instead.
  dir <- local_safety_project(list(
    ".gitignore" = "private/",
    "private/cohort.csv" = c("USRDS_ID,age", "1,50")
  ))
  local_mocked_bindings(.git_file_list = function(path) NULL)
  headers <- 0
  local_mocked_bindings(.header_columns = function(file) {
    headers <<- headers + 1
    character()
  })

  expect_message(.usrds_attach_check(dir), "could not run")
  expect_message(
    .check_folder_not_committed(dir, "USRDS data folder"),
    "could not run"
  )
  expect_equal(headers, 0)
})

test_that("check_repo_for_usrds_data() still falls back to a folder scan", {
  dir <- local_safety_project(list("cohort.parquet" = "x"))
  local_mocked_bindings(.git_file_list = function(path) NULL)

  result <- check_repo_for_usrds_data(dir, quiet = TRUE)

  expect_equal(result$path, "cohort.parquet")
  expect_equal(attr(result, "scan"), "folder")
})

test_that("header lines are not read through symbolic links", {
  skip_on_os("windows")
  outside <- withr::local_tempdir()
  writeLines(c("USRDS_ID,age", "1,50"), file.path(outside, "target.csv"))
  dir <- local_safety_project(list("analysis.R" = "x <- 1"))
  file.symlink(file.path(outside, "target.csv"), file.path(dir, "link.csv"))
  headers <- 0
  local_mocked_bindings(.header_columns = function(file) {
    headers <<- headers + 1
    character()
  })

  result <- check_repo_for_usrds_data(dir, quiet = TRUE)

  expect_equal(nrow(result), 0)
  expect_equal(headers, 0)
})

test_that("a failing check does not stop set_USRDS_wd()", {
  dir <- local_safety_project(list("usrds/patients.parquet" = "x"))
  local_usrds_session()
  local_mocked_bindings(.git_file_list = function(path) stop("simulated"))

  expect_message(
    suppressWarnings(set_USRDS_wd(file.path(dir, "usrds"))),
    "could not run: simulated"
  )
  expect_equal(.usrds_env$file_list$file_name, "patients.parquet")
})

test_that("a failing check keeps the converter's own error", {
  source_dir <- withr::local_tempdir()
  file.create(file.path(source_dir, "a.sas7bdat"))
  dir <- local_safety_project(list("analysis.R" = "x <- 1"))
  local_mocked_bindings(
    .parquetize_usrds_file = function(input_path, output_path, overwrite = FALSE) {
      dir.create(dirname(output_path), recursive = TRUE, showWarnings = FALSE)
      stop("simulated read failure")
    },
    .git_file_list = function(path) stop("simulated check failure")
  )

  expect_message(
    expect_error(
      convert_usrds_to_parquet(source_dir, file.path(dir, "parquet")),
      "simulated read failure"
    ),
    "could not run"
  )
})

# Review fixes, round 2 (ChatGPT on d3a3a70, Gemini on e609169) ----------

local_header_spy <- function(env = parent.frame()) {
  calls <- new.env()
  calls$n <- 0
  local_mocked_bindings(
    .header_columns = function(file) {
      calls$n <- calls$n + 1
      character()
    },
    .env = env
  )
  calls
}

test_that("header lines are not read through a linked folder", {
  skip_on_os("windows")
  outside <- withr::local_tempdir()
  writeLines(c("USRDS_ID,age", "1,50"), file.path(outside, "target.csv"))
  dir <- local_safety_project(list("analysis.R" = "x <- 1"), git = FALSE)
  expect_true(file.symlink(outside, file.path(dir, "linked")))
  spy <- local_header_spy()

  result <- check_repo_for_usrds_data(dir, quiet = TRUE)

  expect_equal(attr(result, "scan"), "folder")
  expect_equal(nrow(result), 0)
  expect_equal(spy$n, 0)
})

test_that("header lines are still read from regular files in the folder", {
  dir <- local_safety_project(
    list("out/cohort.csv" = c("USRDS_ID,age", "1,50")),
    git = FALSE
  )

  result <- check_repo_for_usrds_data(dir, quiet = TRUE)

  expect_equal(result$reason, "identifier column (USRDS_ID)")
})

test_that("the folder checks handle quotes and a trailing slash in the path", {
  skip_on_os("windows")
  dir <- local_safety_project(list('odd "name"/patients.parquet' = "x"))
  folder <- paste0(file.path(dir, 'odd "name"'), "/")

  expect_warning(
    .check_folder_not_committed(folder, "USRDS data folder"),
    'check_repo_for_usrds_data\\(".*odd \\\\"name\\\\""\\)'
  )
})

test_that("the folder checks ignore a path that is not a single folder", {
  expect_silent(.check_folder_not_committed(NULL, "Parquet output folder"))
  expect_silent(.check_folder_not_committed(c("a", "b"), "Parquet output folder"))
  expect_silent(.check_folder_not_committed(NA_character_, "Parquet output folder"))
})

test_that("a finding is a warning even with options(warn = 2), not a failed check", {
  dir <- local_safety_project(list("usrds/patients.parquet" = "x"))
  withr::local_options(warn = 2)

  # The user asked for warnings to stop the call; the finding must not be
  # reported as a check that "could not run".
  expect_no_message(expect_error(
    .check_folder_not_committed(file.path(dir, "usrds"), "USRDS data folder"),
    "may be USRDS data"
  ))
})

test_that(".onAttach() runs the attach check on the working directory", {
  dir <- local_safety_project(list("cohort.parquet" = "x"))
  withr::local_dir(dir)

  expect_warning(.onAttach(NULL, "usRds"), "cohort.parquet")
})

# Review fixes, round 3 (ChatGPT on c64e9bb) --------------------------------

test_that("set_USRDS_wd() checks before changing anything", {
  # With warnings promoted to errors, a finding must stop set_USRDS_wd()
  # before it changes USRDS_WD or the file map.
  dir <- local_safety_project(list(
    "old/patients.parquet" = "x",
    "new/patients.parquet" = "x",
    ".gitignore" = "old/"
  ))
  local_usrds_session()
  suppressMessages(set_USRDS_wd(file.path(dir, "old")))
  before_wd <- Sys.getenv("USRDS_WD")
  before_map <- .usrds_env$file_list
  withr::local_options(warn = 2)

  expect_error(
    suppressMessages(set_USRDS_wd(file.path(dir, "new"))),
    "may be USRDS data"
  )
  expect_equal(Sys.getenv("USRDS_WD"), before_wd)
  expect_equal(.usrds_env$file_list, before_map)
})

test_that("with warn = 2, the converter keeps its own error", {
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
  withr::local_options(warn = 2)

  # A plain error handler, with no warning handler in between, as a user's
  # tryCatch() would be (ChatGPT on a8af431): it must see the conversion's
  # own error, not the finding promoted to an error during cleanup.
  # The warning handler (Gemini on 2cd1094) muffles only while warn is below
  # 2, as it is during the converter's check after the fix. Without the fix
  # warn stays 2, the handler leaves the finding alone, and R promotes it.
  warned <- NULL
  err <- withCallingHandlers(
    tryCatch(
      convert_usrds_to_parquet(source_dir, file.path(dir, "parquet")),
      error = identity
    ),
    warning = function(w) {
      if (getOption("warn", 0) < 2) {
        warned <<- conditionMessage(w)
        invokeRestart("muffleWarning")
      }
    }
  )
  expect_match(conditionMessage(err), "simulated read failure")
  expect_match(warned, "a.parquet")
})

test_that("the converter's own error is kept when target_dir is missing", {
  source_dir <- withr::local_tempdir()

  expect_error(convert_usrds_to_parquet(source_dir), "target_dir")
})

test_that("a folder scan leaves out files reached through a linked folder", {
  skip_on_os("windows")
  outside <- withr::local_tempdir()
  writeLines("x", file.path(outside, "patients.parquet"))
  dir <- local_safety_project(list("analysis.R" = "x <- 1"), git = FALSE)
  expect_true(file.symlink(outside, file.path(dir, "linked")))

  result <- check_repo_for_usrds_data(dir, quiet = TRUE)

  expect_equal(attr(result, "scan"), "folder")
  expect_equal(nrow(result), 0)
})

test_that("on Windows, a path with a space and a trailing backslash still uses git's list", {
  # Runs on the Windows CI runner only (ChatGPT on ba06b98).
  skip_if_not(.Platform$OS.type == "windows", "Windows only")
  dir <- local_safety_project(list("with space/cohort.parquet" = "x"))
  folder <- paste0(gsub("/", "\\\\", file.path(dir, "with space")), "\\")

  result <- check_repo_for_usrds_data(folder, quiet = TRUE)

  expect_equal(attr(result, "scan"), "git")
  expect_equal(result$path, "cohort.parquet")
})
