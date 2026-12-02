# claim readers say which file they read and stop on an unknown type

    Code
      cat(reader, "\n")
    Output
      .load_individual_file_IN_CLM_costs 
    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file 'usrds/claims/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/claims/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

---

    Code
      cat(reader, "\n")
    Output
      .load_individual_file_IN_HCPCS 
    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file 'usrds/claims/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/claims/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

---

    Code
      cat(reader, "\n")
    Output
      .load_individual_file_IN_ICD 
    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file 'usrds/claims/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/claims/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

---

    Code
      cat(reader, "\n")
    Output
      .load_individual_file_IN_REV_costs 
    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file 'usrds/claims/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/claims/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

---

    Code
      cat(reader, "\n")
    Output
      .load_individual_file_PS_CLM_costs 
    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file 'usrds/claims/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/claims/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

---

    Code
      cat(reader, "\n")
    Output
      .load_individual_file_PS_HCPCS 
    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file 'usrds/claims/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/claims/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

---

    Code
      cat(reader, "\n")
    Output
      .load_individual_file_PS_ICD 
    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file 'usrds/claims/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/claims/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

---

    Code
      cat(reader, "\n")
    Output
      .load_individual_file_PS_REV_costs 
    Code
      do.call(reader, c(args, readers[[reader]]))
    Message
      Reading file 'usrds/claims/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/claims/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

# a brace in a file path prints as it is

    Code
      do.call(".load_individual_file_PS_ICD", args)
    Message
      Reading file 'usrds/{2010}/ps2010a.xlsx'
    Condition
      Error:
      ! Unsupported file type "xlsx" for
        'usrds/{2010}/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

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

# a reader's error names the extractor the user called

    Code
      get_PS_ICD(icd_codes = "B451", years = 2010)
    Message
      Reading file 'usrds/ps2010a.xlsx'
    Condition
      Error in `purrr::pmap()`:
      i In index: 1.
      Caused by error in `get_PS_ICD()`:
      ! Unsupported file type "xlsx" for
        'usrds/ps2010a.xlsx'
      i Claim files are read as Parquet, CSV or SAS ('.sas7bdat').

