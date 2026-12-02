# Skips a test unless Arrow can write Parquet: the package is installed, is
# not an empty stub, and its C++ library was built with Parquet support.
skip_if_no_arrow <- function() {
  has_parquet <- requireNamespace("arrow", quietly = TRUE) &&
    exists("write_parquet", envir = asNamespace("arrow"), inherits = FALSE) &&
    exists("arrow_with_parquet", envir = asNamespace("arrow"), inherits = FALSE) &&
    isTRUE(arrow::arrow_with_parquet())
  testthat::skip_if_not(has_parquet, "arrow is not installed with Parquet support")
}
