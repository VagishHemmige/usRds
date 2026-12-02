# The errors, warnings and messages of the cohort and labelling functions,
# as snapshots, so a change to their wording shows in review. Made-up
# cohorts of one or two patients.

cohort_one <- function() {
  create_usrds_cohort(
    data.frame(
      USRDS_ID = 1,
      start = as.Date("2010-01-01"),
      end = as.Date("2010-12-31")
    ),
    start_date = "start",
    end_date = "end"
  )
}

dates <- function(...) {
  data.frame(USRDS_ID = 1, when = as.Date("2010-06-01"), ...)
}

test_that("create_usrds_cohort() conditions", {
  df <- data.frame(
    USRDS_ID = c(1, 1),
    start = as.Date("2010-01-01"),
    end = as.Date("2010-12-31"),
    text = "x"
  )

  expect_snapshot(error = TRUE, create_usrds_cohort(df[, -1], "start", "end"))
  expect_snapshot(error = TRUE, create_usrds_cohort(df, "start", "end"))
  df <- df[1, ]
  expect_snapshot(error = TRUE, create_usrds_cohort(df, 1, "end"))
  expect_snapshot(error = TRUE, create_usrds_cohort(df, "begin", "end"))
  expect_snapshot(error = TRUE, create_usrds_cohort(df, "text", "end"))
})

test_that("add_cohort_covariate() conditions", {
  cohort <- cohort_one()

  expect_snapshot(error = TRUE, add_cohort_covariate(data.frame(USRDS_ID = 1), dates(), "when", covariate_variable_name = "dm"))
  expect_snapshot(error = TRUE, add_cohort_covariate(cohort, dates()[, -1, drop = FALSE], "when", covariate_variable_name = "dm"))
  expect_snapshot(error = TRUE, add_cohort_covariate(cohort, dates(), "when", covariate_variable_name = 1))
  expect_snapshot(error = TRUE, add_cohort_covariate(cohort, dates(), "when", covariate_variable_name = "tstart"))
  expect_snapshot(error = TRUE, add_cohort_covariate(cohort, dates(), 1, covariate_variable_name = "dm"))
  expect_snapshot(error = TRUE, add_cohort_covariate(cohort, dates(), "date", covariate_variable_name = "dm"))
  expect_snapshot(error = TRUE, add_cohort_covariate(cohort, dates(v = 1), "when", covariate_value = 1, covariate_variable_name = "dm"))
  expect_snapshot(error = TRUE, add_cohort_covariate(cohort, dates(v = 1), "when", covariate_value = "w", covariate_variable_name = "dm"))
})

test_that("add_cohort_event() conditions", {
  cohort <- cohort_one()

  expect_snapshot(error = TRUE, add_cohort_event(data.frame(USRDS_ID = 1), dates(), "when", event_variable_name = "died"))
  expect_snapshot(error = TRUE, add_cohort_event(cohort, dates()[, -1, drop = FALSE], "when", event_variable_name = "died"))
  expect_snapshot(error = TRUE, add_cohort_event(cohort, dates(), "when", event_variable_name = 1))
  expect_snapshot(error = TRUE, add_cohort_event(cohort, dates(), "when", event_variable_name = "tstart"))
  expect_snapshot(error = TRUE, add_cohort_event(cohort, dates(), 1, event_variable_name = "died"))
  expect_snapshot(error = TRUE, add_cohort_event(cohort, dates(), "date", event_variable_name = "died"))
})

test_that("finalize_usrds_cohort() conditions", {
  cohort <- cohort_one()
  cohort$text <- "x"
  cohort$missing <- as.Date(NA)
  cohort$late <- as.Date("2011-01-01")

  expect_snapshot(error = TRUE, finalize_usrds_cohort(data.frame(USRDS_ID = 1)))
  broken <- cohort
  broken$tstop <- NULL
  expect_snapshot(error = TRUE, finalize_usrds_cohort(broken))
  expect_snapshot(error = TRUE, finalize_usrds_cohort(cohort, baseline_date_variable = 1))
  expect_snapshot(error = TRUE, finalize_usrds_cohort(cohort, baseline_date_variable = "begin"))
  expect_snapshot(error = TRUE, finalize_usrds_cohort(cohort, baseline_date_variable = "text"))
  expect_snapshot(error = TRUE, finalize_usrds_cohort(cohort, baseline_date_variable = "missing"))
  expect_snapshot(invisible(finalize_usrds_cohort(cohort, baseline_date_variable = "late")))

  # Two rows before the baseline: the plural form of the warning.
  two <- create_usrds_cohort(
    data.frame(
      USRDS_ID = c(1, 2),
      start = as.Date("2010-01-01"),
      end = as.Date("2010-12-31"),
      late = as.Date("2011-01-01")
    ),
    start_date = "start",
    end_date = "end"
  )
  expect_snapshot(invisible(finalize_usrds_cohort(two, baseline_date_variable = "late")))
})

test_that("labelling functions' verbose messages", {
  # No USRDS_ID column: its numeric display format (BEST22) is reported as
  # unmapped, a separate wrinkle these snapshots should not depend on.
  codes <- metadata_c[["REMCD"]]
  df <- data.frame(CAN_REM_CD = codes$value[1], OTHER = 1)

  expect_snapshot(invisible(apply_usrds_factors(df, "PATIENTS", verbose = TRUE)))
  expect_snapshot(invisible(apply_usrds_factors(df["OTHER"], "PATIENTS", verbose = TRUE)))
  expect_snapshot(invisible(apply_usrds_varlabels(df, "PATIENTS", verbose = TRUE)))
  expect_snapshot(invisible(apply_usrds_varlabels(df["OTHER"], "PATIENTS", verbose = TRUE)))
})

test_that("apply_usrds_factors() reports a format it cannot map", {
  local_mocked_bindings(.known_nonfactor_formats = function() character())
  df <- data.frame(BORN = as.Date("1950-01-01"))

  expect_snapshot(invisible(apply_usrds_factors(df, "PATIENTS", verbose = TRUE)))
})

test_that("apply_srtr_varlabels()' verbose messages", {
  local_mocked_bindings(
    .srtr_dictionary = function() {
      data.frame(Dataset = "CAND_KIPA", Variable = "CAN_ABO", Label = "Blood type")
    }
  )
  df <- data.frame(can_abo = "A", OTHER = 1)

  expect_snapshot(invisible(apply_srtr_varlabels(df, "CAND_KIPA", verbose = TRUE)))
  expect_snapshot(invisible(apply_srtr_varlabels(df["OTHER"], "CAND_KIPA", verbose = TRUE)))
})
