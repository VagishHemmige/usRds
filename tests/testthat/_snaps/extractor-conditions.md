# claim readers say which file they read and stop on an unknown type

    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file: usrds/claims/ps2010a.xlsx
    Condition
      Error in `.load_individual_file_IN_CLM_costs()`:
      ! Unsupported file type: xlsx

---

    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file: usrds/claims/ps2010a.xlsx
    Condition
      Error in `.load_individual_file_IN_HCPCS()`:
      ! Unsupported file type: xlsx

---

    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file: usrds/claims/ps2010a.xlsx
    Condition
      Error in `.load_individual_file_IN_ICD()`:
      ! Unsupported file type: xlsx

---

    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file: usrds/claims/ps2010a.xlsx
    Condition
      Error in `.load_individual_file_IN_REV_costs()`:
      ! Unsupported file type: xlsx

---

    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file: usrds/claims/ps2010a.xlsx
    Condition
      Error in `.load_individual_file_PS_CLM_costs()`:
      ! Unsupported file type: xlsx

---

    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file: usrds/claims/ps2010a.xlsx
    Condition
      Error in `.load_individual_file_PS_HCPCS()`:
      ! Unsupported file type: xlsx

---

    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file: usrds/claims/ps2010a.xlsx
    Condition
      Error in `.load_individual_file_PS_ICD()`:
      ! Unsupported file type: xlsx

---

    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file: usrds/claims/ps2010a.xlsx
    Condition
      Error in `.load_individual_file_PS_REV_costs()`:
      ! Unsupported file type: xlsx

# ICD extractors say when no codes were given

    Code
      cat(conditionMessage(rlang::catch_cnd(get_IN_ICD(icd_codes = NULL, years = 2010),
      classes = "message")))
    Output
      No ICD codes specified; returning all institutional diagnosis claims.
    Code
      cat(conditionMessage(rlang::catch_cnd(get_PS_ICD(icd_codes = NULL, years = 2010),
      classes = "message")))
    Output
      No ICD codes specified; returning all diagnosis claims.

