# Automatic data-safety checks: when the package is attached, in
# set_USRDS_wd() and in convert_usrds_to_parquet(). Each one is read-only and
# reports paths only, using check_repo_for_usrds_data() for the rules. Turn
# them all off with options(usRds.safety_check = FALSE).

# TRUE unless the user has set the option to FALSE.
.safety_check_on <- function() {
  !isFALSE(getOption("usRds.safety_check", TRUE))
}

# The top folder of the git work tree containing `path`, or NULL when `path`
# is not inside one or git is not installed.
.git_toplevel <- function(path) {
  git <- Sys.which("git")
  if (!nzchar(git) || !dir.exists(path)) {
    return(NULL)
  }
  # Forward slashes and no trailing separator, so the quoted path survives
  # the Windows command line (a trailing backslash would escape the quote).
  path <- normalizePath(path, winslash = "/", mustWork = TRUE)
  top <- suppressWarnings(system2(
    git,
    c("-C", shQuote(path), "rev-parse", "--show-toplevel"),
    stdout = TRUE,
    stderr = FALSE
  ))
  status <- attr(top, "status")
  if (!is.null(status) || length(top) != 1 || !nzchar(top)) {
    return(NULL)
  }
  top
}

# Bullet lines "path: reason" for cli, at most `max` of them, with braces
# doubled so file names print as they are.
.usrds_data_lines <- function(result, max = Inf) {
  shown <- utils::head(result, max)
  lines <- gsub("([{}])", "\\1\\1", paste0(shown$path, ": ", shown$reason))
  names(lines) <- rep("*", length(lines))
  more <- nrow(result) - nrow(shown)
  if (more > 0) {
    lines <- c(lines, "*" = paste0("... and ", more, " more."))
  }
  lines
}

# The advice every automatic check ends with. It refers to `advice_call`,
# which the caller defines with .advice_call(), so the path is interpolated
# as a value and quotes, backslashes or braces in it cannot break the
# template.
.safety_check_advice <- c(
  "i" = "Move these files outside the repository, or list them in {.file .gitignore}; a file git already tracks also needs {.code git rm --cached}.",
  "i" = "{.code {advice_call}} lists every file and its reason.",
  "i" = "Turn these checks off with {.code options(usRds.safety_check = FALSE)}."
)

# The call that lists every file, as R code a user can paste.
.advice_call <- function(path) {
  paste0("check_repo_for_usrds_data(", encodeString(path, quote = "\""), ")")
}

# The check run by .onAttach(): the git repository containing the working
# directory. Never fails: a problem with the check itself becomes a message.
# Skipped when the option is FALSE and during R CMD check.
.usrds_attach_check <- function(path = getwd()) {
  if (!.safety_check_on() || nzchar(Sys.getenv("_R_CHECK_PACKAGE_NAME_"))) {
    return(invisible(NULL))
  }
  # Only the check itself is guarded; a finding is an ordinary warning, so
  # options(warn = 2) turns it into an error as the user asked.
  found <- tryCatch(
    {
      top <- .git_toplevel(path)
      if (is.null(top)) {
        NULL
      } else {
        list(top = top, result = .scan_for_usrds_data(top, "USRDS_ID", git_only = TRUE))
      }
    },
    error = .report_check_failure
  )
  if (is.null(found) || nrow(found$result) == 0) {
    return(invisible(NULL))
  }
  top <- found$top
  result <- found$result
  advice_call <- .advice_call(top)
  cli::cli_warn(c(
    "usRds data-safety check: git would commit {nrow(result)} file{?s} that may be USRDS data, in the repository at",
    " " = "{.path {top}}",
    .usrds_data_lines(result, max = 10),
    .safety_check_advice
  ))
  invisible(NULL)
}

# A failure of an automatic check is reported, never raised, so the work
# the check accompanies (attaching, setting the folder, converting) goes on.
.report_check_failure <- function(e) {
  msg <- conditionMessage(e)
  cli::cli_inform("usRds data-safety check could not run: {msg}")
  invisible(NULL)
}

# The check run by set_USRDS_wd() and convert_usrds_to_parquet() on a folder
# they read or write: a warning when the folder is inside a git repository
# and git would commit files in it that look like USRDS data. `what` names
# the folder in the message. With `after_error = TRUE` (an exit hook running
# after its caller failed) a finding is printed at once rather than raised,
# whatever options(warn = ) says.
.check_folder_not_committed <- function(path, what, after_error = FALSE) {
  # A path that is not a single existing folder is left to the calling
  # function to report; the check must not raise an error of its own.
  if (
    !.safety_check_on() || !is.character(path) || length(path) != 1 ||
      is.na(path) || !dir.exists(path)
  ) {
    return(invisible(NULL))
  }
  found <- tryCatch(
    {
      path <- normalizePath(path, winslash = "/", mustWork = TRUE)
      if (is.null(.git_toplevel(path))) {
        NULL
      } else {
        list(path = path, result = .scan_for_usrds_data(path, "USRDS_ID", git_only = TRUE))
      }
    },
    error = .report_check_failure
  )
  if (is.null(found) || nrow(found$result) == 0) {
    return(invisible(NULL))
  }
  path <- found$path
  result <- found$result
  advice_call <- .advice_call(path)
  if (after_error && isTRUE(getOption("warn", 0) > 1)) {
    old_warn <- options(warn = 1)
    on.exit(options(old_warn), add = TRUE)
  }
  cli::cli_warn(c(
    "The {what} is inside a git repository, and git would commit {nrow(result)} file{?s} in it that may be USRDS data:",
    " " = "{.path {path}}",
    .usrds_data_lines(result, max = 10),
    .safety_check_advice
  ))
  invisible(NULL)
}
