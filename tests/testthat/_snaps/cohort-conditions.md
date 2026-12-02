# create_usrds_cohort() conditions

    Code
      create_usrds_cohort(df[, -1], "start", "end")
    Condition
      Error:
      ! Data set must have a variable named 'USRDS_ID'

---

    Code
      create_usrds_cohort(df, "start", "end")
    Condition
      Error:
      ! USRDS_ID must be unique in df for cohort initialization

---

    Code
      create_usrds_cohort(df, 1, "end")
    Condition
      Error:
      ! `start_date` must be a Date or the name of a date column in `df`

---

    Code
      create_usrds_cohort(df, "begin", "end")
    Condition
      Error:
      ! Column 'begin' named in `start_date` is not in `df`

---

    Code
      create_usrds_cohort(df, "text", "end")
    Condition
      Error:
      ! Column used for `start_date` must be a Date or POSIXct variable

# add_cohort_covariate() conditions

    Code
      add_cohort_covariate(data.frame(USRDS_ID = 1), dates(), "when",
      covariate_variable_name = "dm")
    Condition
      Error:
      ! USRDS_cohort must be a USRDS cohort object

---

    Code
      add_cohort_covariate(cohort, dates()[, -1, drop = FALSE], "when",
      covariate_variable_name = "dm")
    Condition
      Error:
      ! Both data frames must contain 'USRDS_ID'

---

    Code
      add_cohort_covariate(cohort, dates(), "when", covariate_variable_name = 1)
    Condition
      Error:
      ! covariate_variable_name must be a single character string

---

    Code
      add_cohort_covariate(cohort, dates(), "when", covariate_variable_name = "tstart")
    Condition
      Error:
      ! Variable 'tstart' already exists in USRDS_cohort

---

    Code
      add_cohort_covariate(cohort, dates(), 1, covariate_variable_name = "dm")
    Condition
      Error:
      ! covariate_date must be a single column name (character string)

---

    Code
      add_cohort_covariate(cohort, dates(), "date", covariate_variable_name = "dm")
    Condition
      Error:
      ! Covariate date variable 'date' not found in covariate_data_frame

---

    Code
      add_cohort_covariate(cohort, dates(v = 1), "when", covariate_value = 1,
      covariate_variable_name = "dm")
    Condition
      Error:
      ! covariate_value must be a single character string naming a column in covariate_data_frame

---

    Code
      add_cohort_covariate(cohort, dates(v = 1), "when", covariate_value = "w",
      covariate_variable_name = "dm")
    Condition
      Error:
      ! covariate_value 'w' not found in covariate_data_frame

# add_cohort_event() conditions

    Code
      add_cohort_event(data.frame(USRDS_ID = 1), dates(), "when",
      event_variable_name = "died")
    Condition
      Error:
      ! USRDS_cohort must be a USRDS cohort object

---

    Code
      add_cohort_event(cohort, dates()[, -1, drop = FALSE], "when",
      event_variable_name = "died")
    Condition
      Error:
      ! Both data frames must contain 'USRDS_ID'

---

    Code
      add_cohort_event(cohort, dates(), "when", event_variable_name = 1)
    Condition
      Error:
      ! event_variable_name must be a single character string

---

    Code
      add_cohort_event(cohort, dates(), "when", event_variable_name = "tstart")
    Condition
      Error:
      ! Variable 'tstart' already exists in USRDS_cohort

---

    Code
      add_cohort_event(cohort, dates(), 1, event_variable_name = "died")
    Condition
      Error:
      ! event_date must be a single column name (character string)

---

    Code
      add_cohort_event(cohort, dates(), "date", event_variable_name = "died")
    Condition
      Error:
      ! Event date variable 'date' not found in event_data_frame

# finalize_usrds_cohort() conditions

    Code
      finalize_usrds_cohort(data.frame(USRDS_ID = 1))
    Condition
      Error:
      ! USRDS_cohort must be a USRDS cohort object

---

    Code
      finalize_usrds_cohort(broken)
    Condition
      Error:
      ! USRDS_cohort must contain USRDS_ID, tstart, and tstop

---

    Code
      finalize_usrds_cohort(cohort, baseline_date_variable = 1)
    Condition
      Error in `finalize_usrds_cohort()`:
      ! `baseline_date_variable` must be a single character string naming a column.

---

    Code
      finalize_usrds_cohort(cohort, baseline_date_variable = "begin")
    Condition
      Error in `finalize_usrds_cohort()`:
      ! Baseline date variable 'begin' not found in USRDS_cohort.

---

    Code
      finalize_usrds_cohort(cohort, baseline_date_variable = "text")
    Condition
      Error in `finalize_usrds_cohort()`:
      ! Baseline date variable 'text' must be of class Date or POSIXct.

---

    Code
      finalize_usrds_cohort(cohort, baseline_date_variable = "missing")
    Condition
      Error in `finalize_usrds_cohort()`:
      ! Baseline date variable 'missing' contains missing values.

---

    Code
      invisible(finalize_usrds_cohort(cohort, baseline_date_variable = "late"))
    Condition
      Warning:
      Negative tstart produced during finalization (1 rows affected)

# labelling functions' verbose messages

    Code
      invisible(apply_usrds_factors(df, "PATIENTS", verbose = TRUE))
    Message
      Labeled variable: CAN_REM_CD with format: REMCD
      Unmapped format for variable: USRDS_ID (BEST22)

---

    Code
      invisible(apply_usrds_factors(df["OTHER"], "PATIENTS", verbose = TRUE))
    Message
      No variables to label for PATIENTS

---

    Code
      invisible(apply_usrds_varlabels(df, "PATIENTS", verbose = TRUE))
    Message
      Labeled variable: CAN_REM_CD - Reason why candidate was removed from the waitlist the
      first time (removal code)
      Labeled variable: USRDS_ID - USRDS Assigned Patient ID Number

---

    Code
      invisible(apply_usrds_varlabels(df["OTHER"], "PATIENTS", verbose = TRUE))
    Message
      No variable labels applied for PATIENTS

# apply_usrds_factors() reports a format it cannot map

    Code
      invisible(apply_usrds_factors(df, "PATIENTS", verbose = TRUE))
    Message
      Unmapped format for variable: BORN (MMDDYY10)
      Unmapped format for variable: USRDS_ID (BEST22)

# apply_srtr_varlabels()' verbose messages

    Code
      invisible(apply_srtr_varlabels(df, "CAND_KIPA", verbose = TRUE))
    Message
      Labeled variable: can_abo - Blood type

---

    Code
      invisible(apply_srtr_varlabels(df["OTHER"], "CAND_KIPA", verbose = TRUE))
    Message
      No variable labels applied for CAND_KIPA

