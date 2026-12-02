# usRds 0.1.0.9000

* `NEWS.md` added to record user-facing changes from here on. Earlier changes
  are described in the pull requests on GitHub
  (<https://github.com/VagishHemmige/usRds/pulls?q=is%3Apr+is%3Amerged>).

* Claim extractors label `HCFASAF` code `E` as "Durable Medical Equipment";
  it used to become `NA`, and `establish_dx_date()` then dropped those
  claims. Code `Q` is now "Quarterly dialysis (PMMIS)", as in Appendix C,
  and unknown codes give a warning (#27).

* `adjust_costs_for_inflation()` now finds the CPI for each claim's month in
  any locale; in a non-English session every `_ADJUSTED` amount used to be
  `NA` (#105).

* New `check_repo_for_usrds_data()` lists files in a project folder that look
  like USRDS data (data file types, USRDS file names, `USRDS_ID` columns), by
  path only, checking the files git would commit (#49).

* usRds now runs that check by itself inside a git repository and warns,
  by path only, about files git would commit that look like USRDS data:
  when the package is attached (the repository containing the working
  directory), in `set_USRDS_wd()` (the data folder) and in
  `convert_usrds_to_parquet()` (the output folder). Turn it off with
  `options(usRds.safety_check = FALSE)` (#49).

* Errors, warnings and messages from the claim extractors, the cohort and
  labeling functions, and the file functions now come from cli, with the
  same meaning as before. Errors from shared checks now name the usRds
  function you called; for example, an invalid year passed to a claim
  extractor names that extractor (#145).

* New `claims_followup_end()` finds the last day of claims-based follow-up:
  the earliest of death, the end of Medicare-primary coverage, the date the
  claims are complete to, a study end date and a maximum length (#23).

* `establish_dx_date()` now needs two non-inpatient claims on different days:
  several rows from one day count once. `count_by = "rows"` restores the old
  count. Claim rows with a missing `CLM_FROM` are left out with a warning
  that counts them and the patients they affect (`on_missing_date`) (#4).

* `establish_dx_date()` gains `date_as` (date the diagnosis at the
  confirming claim, as before, or at the first claim), `window_days` (largest
  gap between two non-inpatient claims) and `inpatient_types`. REBUS
  inpatient stays (`HCFASAF` code `M`) now count as inpatient claims (#4).

* `get_IN_REV_costs()` returns `CLM_THRU`, `REV_DT` and the revenue center
  `CODE`, so its output can be prorated, and drops revenue center `0001`
  total lines by default (`drop_total_lines`), which counted each claim twice
  (#112, #66).

* `get_PS_CLM_costs(remove_missing_values = TRUE)` now drops claims with a
  missing `CLM_PMT_AMT`; the argument had no effect before (#54).

* `get_PS_CLM_costs()` and `get_PS_REV_costs()` gain `report_dropped`: when
  `TRUE`, a message says how many claims or line items were dropped for a
  missing payment, out of how many were selected (#54).

* `get_PS_REV_costs()` reads CSV amounts (`SBMTCH`, `ALOWCH`, `PMTAMT`) as
  numbers, with SAS's `"."` as missing, as `get_PS_CLM_costs()` does. Before,
  a `"."` in the rows readr sampled to guess the column's type made the
  column text, so `"."` payments were kept instead of dropped as missing
  (#54).

* New `prepare_medicare_coverage()` builds the Medicare-primary coverage
  spells from the payer history once. Passing its result to
  `verify_medicare_primary()` skips rebuilding them on every call, which made
  checks inside a matching loop slow (#5).

* `set_USRDS_wd()` gains `exclude`, folder names to skip (default
  `getOption("usRds.exclude")`, also used when usRds maps the folder on
  loading), and its help explains which copy of a file is read.
  `usrds_files()` gains `"duplicates"` (every same-format copy that stops the
  map) and `"excluded"`; these and `"unrecognised"` are available even after
  a failed scan (#125).

* `verify_medicare_primary()` gains `payers`, the payers that count as
  Medicare primary, as codes or labels; the default is still `MPAB` and
  `MPO` (#5).

* `verify_medicare_primary()` accepts payer codes (`MPAB`, `MPO`) as well as
  their labels, merges coverage spans nested inside earlier ones, stops when
  coverage dates are not `Date`s, and warns about patients missing from the
  payer history it loads (#5).

* `verify_medicare_primary()` now works with dplyr 1.1.1 to 1.1.3, which
  DESCRIPTION allows: its coverage join no longer passes `dplyr::between()`
  to `join_by()`, which accepts namespaced helpers only from dplyr 1.1.4.
  Results are unchanged (#5).
