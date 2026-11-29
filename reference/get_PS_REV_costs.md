# Retrieve line item costs from Physician/Supplier claims

Extracts all line-item costs from physician/supplier billing data for
the selected years, optionally filtering by USRDS_IDs. Option to
`remove_missing_values` defaults to TRUE

## Usage

``` r
get_PS_REV_costs(
  years,
  usrds_ids = NULL,
  remove_missing_values = TRUE,
  report_dropped = FALSE
)
```

## Arguments

- years:

  Integer vector of calendar years to include.

- usrds_ids:

  Optional. Vector of USRDS_IDs to restrict results to.

- remove_missing_values:

  If `TRUE` (the default), drop line items whose `PMTAMT` is missing.

- report_dropped:

  If `TRUE`, print a message giving how many line items were dropped for
  a missing `PMTAMT`, out of how many were selected by `years` and
  `usrds_ids` (both counts, even when none is dropped). `FALSE` (the
  default) prints nothing. Has no effect when `remove_missing_values` is
  `FALSE`. The count uses values read as missing (`NA`). The CSV reader
  has no rule yet for SAS's `"."`: if readr reads `PMTAMT` as text, a
  `"."` is kept and not counted; if it reads the column as numbers, a
  `"."` becomes `NA` with a parsing warning and is dropped and counted.
  Check readr's warnings when matching the count to the raw file.

## Value

A data frame with one row per Physician/Supplier claim line. Column
descriptions are from Appendix B of the 2025 Researcher's Guide (table
`PS_LINE_2023`):

- USRDS_ID:

  Patient ID

- HCFASAF:

  Claim type (labelled factor)

- CLM_FROM, CLM_THRU:

  From and through dates of service of the claim (Date)

- SBMTCH:

  Submitted charges

- ALOWCH:

  Allowed charges

- PMTAMT:

  Claim payment amount (for the line)

These are line-item amounts: do not add them to claim totals from
[`get_PS_CLM_costs()`](https://vagishhemmige.github.io/usRds/reference/get_PS_CLM_costs.md)
for the same claims.

## Examples

``` r
if (FALSE) { # \dontrun{
get_PS_REV_costs(years = 2006:2008, usrds_ids=1:1000)
get_PS_REV_costs(years = 2006:2008, usrds_ids=2000:4100)
} # }
```
