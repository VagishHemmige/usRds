# Establish date a diagnosis is made

Given a data frame of claims created with a `get_*_ICD` command, this
function finds, for each patient, the claim that establishes the
diagnosis: the first inpatient claim, or a claim of any other type on a
second, later day, using the `HCFASAF` variable to classify claims as
inpatient or not. Patients whose claims never meet that rule are
dropped.

## Usage

``` r
establish_dx_date(
  df,
  diagnosis_established = "diagnosis",
  date_as = c("confirming", "first"),
  window_days = Inf,
  inpatient_types = c("Inpatient", "Inpatient (REBUS)"),
  count_by = c("days", "rows"),
  on_missing_date = c("warn", "error", "ignore")
)
```

## Arguments

- df:

  data frame of claims created by a `get_*_ICD` function, with
  `USRDS_ID`, `CLM_FROM` (class `Date`) and `HCFASAF`

- diagnosis_established:

  A string stored in the `diagnosis` column of the result, naming the
  diagnosis being dated (for example `"cryptococcus"`).

- date_as:

  Which date to return. `"confirming"` (the default) is the date of the
  claim that establishes the diagnosis: the inpatient claim, or the
  second other claim. `"first"` is the date of the patient's earliest
  claim within `window_days` before that confirming claim, so with the
  default window it is the patient's first claim with the code.

- window_days:

  The largest number of days between a claim of another type and the
  claim before it for the pair to establish the diagnosis. `Inf` (the
  default) sets no limit. An inpatient claim establishes the diagnosis
  on its own, whatever the window. With `count_by = "days"`, two days
  are at least 1 day apart, so `window_days = 0` lets only inpatient
  claims establish the diagnosis.

- inpatient_types:

  Values of `HCFASAF` that count as inpatient claims. The default
  includes `"Inpatient (REBUS)"`, code `M` in older files, which
  Appendix C 2025 (`$HCFASAF.`) describes as an inpatient stay.

- count_by:

  How claims of other types are counted. `"days"` (the default) counts
  distinct `CLM_FROM` dates, so the second claim must be on a later day,
  and `window_days` is the gap between two consecutive days with a
  claim. `"rows"` counts every row, so two rows on the same day
  establish the diagnosis.

- on_missing_date:

  What to do with claim rows whose `CLM_FROM` is missing. They are
  always left out, because they cannot be placed in time. `"warn"` (the
  default) says how many rows were left out and how many patients with
  such a row got no diagnosis date; `"error"` stops instead; `"ignore"`
  leaves them out silently. One claim can give several rows (one per
  diagnosis position or line item), so the count is of rows, not claims.

## Value

A data frame filtered to keep the claim which establishes that a
diagnosis has been made

## Details

By default, rows on the same day count once, so several rows from one
visit (diagnosis positions or line items) cannot meet the two-claim rule
on their own. The separate-dates criterion is drawn from Naik et al.
2016 ([doi:10.1111/tri.12711](https://doi.org/10.1111/tri.12711) ,
Methods, "Infection event definitions"), who required one inpatient
claim or outpatient claims on two distinct dates. Here every row whose
`HCFASAF` is not in `inpatient_types` counts towards the two days,
including rows with a missing `HCFASAF`; to reproduce a published
definition that limits the claim settings, filter `df` first.
`count_by = "rows"` counts every row, as this function did before the
option was added.

With `date_as = "first"` and the default `window_days = Inf`, the date
returned can be a claim recorded years before the claim that confirms
the diagnosis. Set a finite `window_days` when dating the diagnosis at
the first claim.

## Examples

``` r
# Made-up claims: patient 1 has two outpatient claims, patient 2 one
# inpatient claim, and patient 3 a single outpatient claim, which is not
# enough to establish the diagnosis.
claims <- data.frame(
  USRDS_ID = c(1, 1, 2, 3),
  CLM_FROM = as.Date(c("2015-01-01", "2015-03-01", "2015-02-01", "2015-04-01")),
  HCFASAF = c("Outpatient", "Outpatient", "Inpatient", "Outpatient")
)
establish_dx_date(claims, diagnosis_established = "cryptococcus")
#> # A tibble: 2 × 3
#>   USRDS_ID diagnosis    date_established
#>      <dbl> <chr>        <date>          
#> 1        1 cryptococcus 2015-03-01      
#> 2        2 cryptococcus 2015-02-01      

if (FALSE) { # \dontrun{
# Codes are matched exactly, so list every billable code (#3):
# ICD-9 117.5 and ICD-10-CM B45.0-B45.3, B45.7-B45.9, without periods
cryptococcus_icd <- c(
  "1175", "B450", "B451", "B452", "B453", "B457", "B458", "B459"
)

# Retrieve claims for all patients in selected years
result <- get_IN_ICD(icd_codes = cryptococcus_icd, years = 2013:2018)

establish_dx_date(result)
} # }
```
