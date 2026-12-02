# set_USRDS_wd() stops on a missing folder

    Code
      set_USRDS_wd("no-such-folder")
    Condition
      Error in `set_USRDS_wd()`:
      ! Directory does not exist:
        'no-such-folder'

# load_usrds_file() conditions

    Code
      load_usrds_file("PAYHIST")
    Condition
      Error in `load_usrds_file()`:
      ! File not found:
        'usrds/gone.csv'

---

    Code
      load_usrds_file("PAYHIST")
    Condition
      Error in `load_usrds_file()`:
      ! Unsupported file type "xlsx".

---

    Code
      invisible(load_usrds_file("PAYHIST", factor_labels = FALSE, usrds_ids = 1,
        show_col_types = FALSE))
    Condition
      Warning:
      `USRDS_ID` not found in "PAYHIST"; skipping the `usrds_ids` filter, so all rows are returned.

# .check_valid_years() conditions

    Code
      .check_valid_years(2010, character())
    Condition
      Error:
      ! `file_keys` must be a non-empty character vector of file_root values.

---

    Code
      .check_valid_years(2009:2011, "ps2010a", label = "Physician/Supplier ICD files")
    Condition
      Error:
      ! The following years are not available for Physician/Supplier ICD files: 2009, 2011.

# convert_usrds_to_parquet() conditions that need no Arrow

    Code
      convert_usrds_to_parquet("no-such-folder", "out")
    Condition
      Error in `convert_usrds_to_parquet()`:
      ! Source directory does not exist:
        'no-such-folder'

---

    Code
      .parquetize_usrds_file("source/missing.csv", "out/x.parquet")
    Condition
      Error in `.parquetize_usrds_file()`:
      ! Input file does not exist:
        'source/missing.csv'

---

    Code
      .parquetize_usrds_file("source/ps2010a.txt", "existing.parquet")
    Message
      Output already exists, so it is not converted again:
        'existing.parquet'

---

    Code
      .parquetize_usrds_file("source/ps2010a.txt", "out/ps2010a.parquet")
    Condition
      Error in `.parquetize_usrds_file()`:
      ! Unsupported file extension "txt" for
        'source/ps2010a.txt'
      i Only '.csv' and '.sas7bdat' files are converted.

# .check_valid_years() names the caller and uses the singular for one year

    Code
      get_claims()
    Condition
      Error in `get_claims()`:
      ! The following year is not available for claims: 2009.

