# get_PS_CLM_costs(report_dropped = TRUE) counts the claims it drops (#54)

    Code
      result <- readr_quiet(get_PS_CLM_costs(years = 2013, report_dropped = TRUE))
    Message
      Dropped 1 of 3 claims with a missing CLM_PMT_AMT.

---

    Code
      get_PS_CLM_costs(years = 2013, report_dropped = "yes")
    Condition
      Error in `get_PS_CLM_costs()`:
      ! `report_dropped` must be `TRUE` or `FALSE`.

# get_PS_REV_costs(report_dropped = TRUE) counts the lines it drops (#54)

    Code
      result <- readr_quiet(get_PS_REV_costs(years = 2010, report_dropped = TRUE))
    Message
      Dropped 1 of 3 line items with a missing PMTAMT.

# report_dropped says so when no payment is missing (#54)

    Code
      result <- readr_quiet(get_PS_CLM_costs(years = 2013, report_dropped = TRUE))
    Message
      No claims had a missing CLM_PMT_AMT; none dropped.

