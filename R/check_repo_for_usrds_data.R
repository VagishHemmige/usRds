#' Check a project folder for files that look like USRDS data
#'
#' Scans a project folder, usually a git repository, for files that look
#' like patient-level USRDS data, so they can be removed or ignored before
#' they are committed or shared. USRDS data are covered by a data use
#' agreement: a private repository is still a disclosure.
#'
#' A file is reported when it is:
#' * a data file type: `.sas7bdat`, `.sas7bcat`, `.xpt`, `.parquet`,
#'   `.feather`, `.arrow`, `.dta` or `.sav`;
#' * named like a USRDS file (an Appendix B file name, with any year, or a
#'   claim file the package reads), with a `.csv`, `.tsv`, `.txt`, `.rds`,
#'   `.rda`, `.rdata`, `.xls` or `.xlsx` extension; or
#' * a `.csv`, `.tsv` or `.txt` file whose header line has a column in
#'   `id_columns` (case ignored).
#'
#' Inside a git repository, the files checked are those git would commit:
#' tracked files, and untracked files that `.gitignore` does not exclude. A
#' file git already tracks is checked even if `.gitignore` lists it.
#' Outside one, or when git is not installed, every file under `path` is
#' checked, apart from the `.git` folder. Files under
#' `tests/testthat/fixtures/` whose names start with `synthetic-` are
#' skipped, as made-up test data.
#'
#' The check is read-only. It reads file names, and the first line of
#' `.csv`, `.tsv` and `.txt` files to find column names. It does not read
#' any other content, and reports paths only. It opens only files that are
#' inside `path` once links are resolved, so a link, or a file in a linked
#' folder, is not opened, and a folder scan leaves out files reached through
#' a linked folder. On Windows, R cannot always resolve links (see
#' [normalizePath()]), so there this boundary is not guaranteed.
#'
#' usRds also runs this check by itself, and warns about what it finds:
#' when the package is attached (on the git repository containing the working
#' directory), in [set_USRDS_wd()] (on the data folder) and in
#' [convert_usrds_to_parquet()] (on the output folder). Each warning lists at
#' most ten files. These checks only run inside a git repository and only
#' look at the files git would commit; if git cannot list them, the check
#' says so rather than scanning the folder. The check at attach is skipped
#' during `R CMD check`. All three are turned off with
#' `options(usRds.safety_check = FALSE)`.
#'
#' A clean result does not make a folder safe: data can sit in files with
#' other names or formats. See the article "Data protection and security"
#' on the package website.
#'
#' @param path The project folder to check. Defaults to the working
#'   directory.
#' @param id_columns Column names that identify a patient. A text file whose
#'   header has any of them is reported. The default is `"USRDS_ID"`; add
#'   SRTR identifiers such as `"PX_ID"` or `"PERS_ID"` when the project also
#'   uses SRTR data.
#' @param quiet If `TRUE`, nothing is printed.
#'
#' @return A data frame with one row per file reported and columns `path`
#'   (relative to `path`) and `reason`, invisibly. Its `scan` attribute is
#'   `"git"` or `"folder"`, saying which list of files was checked.
#' @export
#'
#' @examples
#' project <- tempfile("project")
#' dir.create(project)
#' writeLines(c("USRDS_ID,age", "1,50"), file.path(project, "cohort.csv"))
#' writeLines("x <- 1", file.path(project, "analysis.R"))
#' check_repo_for_usrds_data(project)
#' unlink(project, recursive = TRUE)
check_repo_for_usrds_data <- function(
  path = ".",
  id_columns = "USRDS_ID",
  quiet = FALSE
) {
  if (!is.character(path) || length(path) != 1 || is.na(path)) {
    cli::cli_abort("{.arg path} must be a single folder path.")
  }
  if (!dir.exists(path)) {
    cli::cli_abort(c(
      "Folder {.path {path}} does not exist.",
      "i" = "Give the project folder to check."
    ))
  }
  if (!is.character(id_columns) || length(id_columns) == 0 || anyNA(id_columns)) {
    cli::cli_abort("{.arg id_columns} must be a character vector of column names.")
  }
  if (!is.logical(quiet) || length(quiet) != 1 || is.na(quiet)) {
    cli::cli_abort("{.arg quiet} must be TRUE or FALSE.")
  }

  result <- .scan_for_usrds_data(path, id_columns)

  if (!quiet) {
    .report_usrds_data(result, path)
  }

  invisible(result)
}

# The scan behind check_repo_for_usrds_data() and the automatic checks: a
# data frame of files that look like USRDS data, with a `scan` attribute.
# With `git_only = TRUE` (the automatic checks) it never falls back to a
# folder scan, which would include ignored files: if git cannot list the
# files, it stops.
.scan_for_usrds_data <- function(path, id_columns, git_only = FALSE) {
  if (git_only) {
    files <- .git_file_list(path)
    if (is.null(files)) {
      cli::cli_abort("git could not list the files in {.path {path}}.")
    }
    listing <- list(files = files, scan = "git")
  } else {
    listing <- .project_files(path)
  }
  files <- listing$files
  files <- files[!grepl(
    "^tests/testthat/fixtures/(.*/)?synthetic-[^/]*$",
    files
  )]

  # Name matching is vectorised: done file by file it took about 1 ms per
  # file, which the check at attach repeats on every library() call.
  usrds_name <- .is_usrds_file(
    tolower(tools::file_path_sans_ext(basename(files)))
  )
  root <- normalizePath(path, winslash = "/", mustWork = TRUE)
  reasons <- vapply(
    seq_along(files),
    function(i) {
      .usrds_data_reason(files[i], path, id_columns, usrds_name[i], root)
    },
    character(1)
  )
  found <- !is.na(reasons)
  result <- data.frame(
    path = files[found],
    reason = reasons[found],
    stringsAsFactors = FALSE
  )
  result <- result[order(result$path), , drop = FALSE]
  rownames(result) <- NULL
  attr(result, "scan") <- listing$scan
  attr(result, "n_checked") <- length(files)
  result
}

# What check_repo_for_usrds_data() prints.
.report_usrds_data <- function(result, path) {
  n_checked <- attr(result, "n_checked")
  scope <- if (attr(result, "scan") == "git") {
    "files git would commit"
  } else {
    "all files (not a git repository, or git not found)"
  }
  if (nrow(result) == 0) {
    cli::cli_inform(c(
      "v" = "No files that look like USRDS data in {.path {path}}.",
      "i" = "Checked {n_checked} file{?s}: {scope}."
    ))
  } else {
    lines <- .usrds_data_lines(result)
    cli::cli_warn(c(
      "{nrow(result)} file{?s} in {.path {path}} may be USRDS data:",
      lines,
      "i" = "Checked {scope}.",
      "i" = "Move these files outside the project, or list untracked ones in {.file .gitignore}.",
      "i" = "{.file .gitignore} does not stop git tracking a file it already tracks; remove such files from git with {.code git rm --cached <file>}. Data already pushed needs separate remediation."
    ))
  }
  invisible(NULL)
}

# Files to check, relative to `path`, and which listing produced them: git's
# list when it gives one, otherwise every file in the folder.
.project_files <- function(path) {
  files <- .git_file_list(path)
  if (!is.null(files)) {
    return(list(files = files, scan = "git"))
  }
  files <- list.files(path, recursive = TRUE, all.files = TRUE, no.. = TRUE)
  files <- files[!grepl("(^|/)\\.git/", files)]
  # list.files() follows linked folders; leave out what they reach, so files
  # outside the folder are neither reported nor opened.
  root <- normalizePath(path, winslash = "/", mustWork = TRUE)
  inside <- vapply(
    files,
    function(f) .resolves_inside(file.path(path, f), root, allow_link = TRUE),
    logical(1),
    USE.NAMES = FALSE
  )
  list(files = files[inside], scan = "folder")
}

# The files git would commit under `path`, relative to it: tracked files and
# untracked files that .gitignore does not exclude. NULL when git is not
# installed, `path` is not in a work tree, or the listing fails.
.git_file_list <- function(path) {
  git <- Sys.which("git")
  if (!nzchar(git)) {
    return(NULL)
  }
  # Forward slashes and no trailing separator, so the quoted path survives
  # the Windows command line (a trailing backslash would escape the quote).
  path <- normalizePath(path, winslash = "/", mustWork = TRUE)
  inside <- suppressWarnings(system2(
    git,
    c("-C", shQuote(path), "rev-parse", "--is-inside-work-tree"),
    stdout = TRUE,
    stderr = FALSE
  ))
  if (!identical(inside, "true")) {
    return(NULL)
  }
  # -z gives each path exactly, separated by NUL bytes; without it, git
  # quotes paths with unusual characters. Paths are relative to `path`.
  listing <- tempfile("usrds-ls-files-")
  on.exit(unlink(listing), add = TRUE)
  status <- suppressWarnings(system2(
    git,
    c(
      "-C", shQuote(path), "ls-files", "-z", "--cached", "--others",
      "--exclude-standard", "--", "."
    ),
    stdout = listing,
    stderr = FALSE
  ))
  if (!identical(as.integer(status), 0L)) {
    return(NULL)
  }
  .split_nul(listing)
}

# The NUL-separated UTF-8 paths in `file`.
.split_nul <- function(file) {
  bytes <- readBin(file, "raw", n = file.size(file))
  if (length(bytes) == 0) {
    return(character())
  }
  ends <- which(bytes == as.raw(0))
  starts <- c(1L, utils::head(ends, -1L) + 1L)
  paths <- mapply(
    function(from, to) rawToChar(bytes[seq.int(from, length.out = to - from)]),
    starts,
    ends,
    USE.NAMES = FALSE
  )
  Encoding(paths) <- "UTF-8"
  unique(paths)
}

.usrds_data_types <- c(
  "sas7bdat", "sas7bcat", "xpt", "parquet", "feather", "arrow", "dta", "sav"
)
.usrds_named_types <- c(
  "csv", "tsv", "txt", "rds", "rda", "rdata", "xls", "xlsx"
)
.usrds_header_types <- c("csv", "tsv", "txt")

# Why `file` looks like USRDS data, or NA. `usrds_name` says whether its
# name, without extension, is a USRDS file name; `root` is `path` resolved.
.usrds_data_reason <- function(file, path, id_columns, usrds_name, root) {
  extension <- tolower(tools::file_ext(file))
  if (extension %in% .usrds_data_types) {
    return(paste0("data file type (.", extension, ")"))
  }
  if (extension %in% .usrds_named_types && usrds_name) {
    return("USRDS file name")
  }
  # Only files that resolve to a place inside the folder are opened. A link,
  # or a file under a linked folder, can point anywhere; git commits the
  # link, not its target.
  if (extension %in% .usrds_header_types &&
    .resolves_inside(file.path(path, file), root)) {
    header <- .header_columns(file.path(path, file))
    hit <- id_columns[toupper(id_columns) %in% toupper(header)]
    if (length(hit) > 0) {
      return(paste0("identifier column (", paste(hit, collapse = ", "), ")"))
    }
  }
  NA_character_
}

# TRUE when `file` resolves to a path inside `root` (already resolved) and,
# unless `allow_link`, is not itself a link. normalizePath() resolves links
# in every folder of the path, so a file reached through a linked folder
# resolves outside `root`. Anything that cannot be resolved is FALSE. On
# Windows, normalizePath() can fall back to a path it has not resolved
# (see its help page), so a link it cannot resolve may still pass.
.resolves_inside <- function(file, root, allow_link = FALSE) {
  if (!allow_link && isTRUE(nzchar(Sys.readlink(file)))) {
    return(FALSE)
  }
  resolved <- tryCatch(
    normalizePath(file, winslash = "/", mustWork = TRUE),
    error = function(e) NA_character_,
    warning = function(w) NA_character_
  )
  if (is.na(resolved)) {
    return(FALSE)
  }
  prefix <- paste0(sub("/$", "", root), "/")
  if (.Platform$OS.type == "windows") {
    startsWith(tolower(resolved), tolower(prefix))
  } else {
    startsWith(resolved, prefix)
  }
}

# Column names from the first line of a delimited text file.
.header_columns <- function(file) {
  # Unreadable files (deleted but still tracked, locked, no permission) have
  # no header to check.
  first <- tryCatch(
    suppressWarnings(readLines(file, n = 1, warn = FALSE, encoding = "UTF-8")),
    error = function(e) character()
  )
  if (length(first) == 0) {
    return(character())
  }
  first <- sub("^\ufeff", "", first)
  columns <- strsplit(first, "[,\t;|]")[[1]]
  trimws(gsub("[\"']", "", columns))
}
