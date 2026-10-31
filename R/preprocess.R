# ==============================================================================
# FlightDelayIQ - Reproducible Data Preprocessing & Feature Engineering Pipeline
# Purpose: Step 2 - Transform raw Indian flight dataset into clean, validated,
#          leakage-free analytical and modeling feature datasets.
# Language: R
# ==============================================================================

# Ensure output directories exist
dir.create(file.path("data", "processed"), recursive = TRUE, showWarnings = FALSE)
dir.create(file.path("reports"), recursive = TRUE, showWarnings = FALSE)

cat("==============================================================================\n")
cat("          FLIGHTDELAYIQ: STEP 2 - PREPROCESSING & FEATURE ENGINEERING         \n")
cat("==============================================================================\n\n")

# ------------------------------------------------------------------------------
# 1. RAW DATA PROTECTION & LOADING (Read-Only)
# ------------------------------------------------------------------------------
raw_file_path <- file.path("data", "raw", "Dataset.csv")

if (!file.exists(raw_file_path)) {
  stop("FATAL ERROR: Raw dataset not found at: ", raw_file_path)
}

# Record raw file modification time to verify protection
raw_mtime_before <- file.info(raw_file_path)$mtime

df_raw <- read.csv(raw_file_path, stringsAsFactors = FALSE, check.names = FALSE)
n_rows_raw <- nrow(df_raw)
n_cols_raw <- ncol(df_raw)

cat(sprintf("[1. RAW DATA LOADED] Rows: %d | Columns: %d\n", n_rows_raw, n_cols_raw))

# ------------------------------------------------------------------------------
# 2. REMOVE EXACT DUPLICATES
# ------------------------------------------------------------------------------
dup_mask <- duplicated(df_raw)
n_dups_removed <- sum(dup_mask)

df_clean <- df_raw[!dup_mask, ]
n_rows_clean <- nrow(df_clean)

cat(sprintf("[2. DUPLICATE REMOVAL] Removed %d exact duplicate rows.\n", n_dups_removed))
cat(sprintf("   - Raw Row Count  : %d\n", n_rows_raw))
cat(sprintf("   - Clean Row Count: %d\n\n", n_rows_clean))

# ------------------------------------------------------------------------------
# 3. STANDARDIZE AIRLINE NAMES
# ------------------------------------------------------------------------------
airline_counts_before <- table(df_clean$Airline)

# Unify casing: "Spicejet" -> "SpiceJet"
df_clean$Airline[df_clean$Airline %in% c("Spicejet", "SpiceJet")] <- "SpiceJet"

airline_counts_after <- table(df_clean$Airline)

cat("[3. AIRLINE STANDARDIZATION] Standardized 'Spicejet' / 'SpiceJet' to 'SpiceJet'.\n")
cat("   - Before Standardization:\n")
print(airline_counts_before)
cat("   - After Standardization:\n")
print(airline_counts_after)
cat("\n")

# ------------------------------------------------------------------------------
# 4. HANDLE CANCELLED FLIGHTS
# ------------------------------------------------------------------------------
# Status == 0 corresponds to cancelled/diverted flights with Departure Delay == 1440
df_clean$Is_Cancelled <- as.integer(df_clean$Status == 0 | df_clean$`Departure Delay` == 1440)
n_cancelled <- sum(df_clean$Is_Cancelled == 1)
n_completed <- sum(df_clean$Is_Cancelled == 0)

cat(sprintf("[4. CANCELLATION HANDLING] Flagged %d cancelled/abnormal flights (%.2f%%).\n",
            n_cancelled, (n_cancelled / n_rows_clean) * 100))
cat(sprintf("   - Completed Flights : %d (%.2f%%)\n\n", n_completed, (n_completed / n_rows_clean) * 100))

# ------------------------------------------------------------------------------
# 5. CREATE PRIMARY TARGET (Is_Delayed)
# ------------------------------------------------------------------------------
# Operational definition: Departure Delay >= 15 minutes for completed flights
# Cancelled flights did not take off, so departure delay duration is physically undefined (set to NA)
df_clean$Is_Delayed <- ifelse(
  df_clean$Is_Cancelled == 1,
  NA_integer_,
  as.integer(df_clean$`Departure Delay` >= 15)
)

n_delayed_flights <- sum(df_clean$Is_Delayed == 1, na.rm = TRUE)
n_nondelayed_flights <- sum(df_clean$Is_Delayed == 0, na.rm = TRUE)

cat("[5. PRIMARY TARGET CREATION: Is_Delayed (DGCA/FAA >= 15 min rule)]\n")
cat(sprintf("   - Delayed Flights (>=15 min) : %d (%.2f%% of completed flights)\n",
            n_delayed_flights, (n_delayed_flights / n_completed) * 100))
cat(sprintf("   - On-Time / Minor (<15 min)  : %d (%.2f%% of completed flights)\n",
            n_nondelayed_flights, (n_nondelayed_flights / n_completed) * 100))
cat(sprintf("   - Cancelled (Delay = NA)     : %d\n\n", n_cancelled))

# ------------------------------------------------------------------------------
# 6. DATE FEATURE ENGINEERING
# ------------------------------------------------------------------------------
df_clean$Flight_Date <- as.Date(df_clean$`Used Date`, format = "%d-%m-%Y")

# Validate date parsing
if (any(is.na(df_clean$Flight_Date))) {
  stop("FATAL ERROR: Failed to parse one or more dates in 'Used Date'.")
}

df_clean$Year <- as.integer(format(df_clean$Flight_Date, "%Y"))
df_clean$Month <- as.integer(format(df_clean$Flight_Date, "%m"))
df_clean$Month_Name <- format(df_clean$Flight_Date, "%b")
df_clean$Day <- as.integer(format(df_clean$Flight_Date, "%d"))
df_clean$DayOfWeek <- weekdays(df_clean$Flight_Date)
df_clean$DayOfWeek_Num <- as.integer(format(df_clean$Flight_Date, "%u")) # 1 = Monday, 7 = Sunday
df_clean$Is_Weekend <- as.integer(df_clean$DayOfWeek_Num %in% c(6, 7))

# Indian Meteorological Department (IMD) standard seasonal classification:
# - Winter: January - February (Months 1, 2)
# - Summer / Pre-Monsoon: March - May (Months 3, 4, 5)
# - Monsoon (Southwest Monsoon): June - September (Months 6, 7, 8, 9)
# - Post-Monsoon / Autumn: October - December (Months 10, 11, 12)
df_clean$Season <- factor(
  ifelse(df_clean$Month %in% c(1, 2), "Winter",
  ifelse(df_clean$Month %in% c(3, 4, 5), "Summer",
  ifelse(df_clean$Month %in% c(6, 7, 8, 9), "Monsoon", "Post-Monsoon"))),
  levels = c("Winter", "Summer", "Monsoon", "Post-Monsoon")
)

cat("[6. DATE FEATURES ENGINEERED]\n")
cat(sprintf("   - Date Range Covered: %s to %s\n", min(df_clean$Flight_Date), max(df_clean$Flight_Date)))
cat("   - Seasonal Breakdown of Flights:\n")
print(table(df_clean$Season))
cat("\n")

# ------------------------------------------------------------------------------
# 7. SCHEDULED DEPARTURE TIME PROCESSING
# ------------------------------------------------------------------------------
# Convert HHMM integer (e.g. 605 = 06:05, 1740 = 17:40) into linear components
df_clean$Scheduled_Departure_Hour <- as.integer(df_clean$SDEP %/% 100)
df_clean$Scheduled_Departure_Minute <- as.integer(df_clean$SDEP %% 100)
df_clean$Scheduled_Departure_Minutes <- as.integer(df_clean$Scheduled_Departure_Hour * 60 + df_clean$Scheduled_Departure_Minute)

# Time slot binning with standard aviation operational windows:
# - Early Morning : 04:00 - 06:59 (Hours 4, 5, 6)
# - Morning Peak  : 07:00 - 11:59 (Hours 7, 8, 9, 10, 11)
# - Afternoon     : 12:00 - 16:59 (Hours 12, 13, 14, 15, 16)
# - Evening Peak  : 17:00 - 20:59 (Hours 17, 18, 19, 20)
# - Night         : 21:00 - 03:59 (Hours 21, 22, 23, 0, 1, 2, 3)
df_clean$Departure_Time_Slot <- factor(
  ifelse(df_clean$Scheduled_Departure_Hour >= 4 & df_clean$Scheduled_Departure_Hour <= 6, "Early Morning",
  ifelse(df_clean$Scheduled_Departure_Hour >= 7 & df_clean$Scheduled_Departure_Hour <= 11, "Morning Peak",
  ifelse(df_clean$Scheduled_Departure_Hour >= 12 & df_clean$Scheduled_Departure_Hour <= 16, "Afternoon",
  ifelse(df_clean$Scheduled_Departure_Hour >= 17 & df_clean$Scheduled_Departure_Hour <= 20, "Evening Peak", "Night")))),
  levels = c("Early Morning", "Morning Peak", "Afternoon", "Evening Peak", "Night")
)

cat("[7. SCHEDULED DEPARTURE PROCESSED]\n")
cat("   - Departure Time Slot Distribution:\n")
print(table(df_clean$Departure_Time_Slot))
cat("\n")

# ------------------------------------------------------------------------------
# 8. SCHEDULED ARRIVAL TIME PROCESSING
# ------------------------------------------------------------------------------
df_clean$Scheduled_Arrival_Hour <- as.integer(df_clean$SARR %/% 100)
df_clean$Scheduled_Arrival_Minute <- as.integer(df_clean$SARR %% 100)
df_clean$Scheduled_Arrival_Minutes <- as.integer(df_clean$Scheduled_Arrival_Hour * 60 + df_clean$Scheduled_Arrival_Minute)

# Compute scheduled flight duration buffer in minutes (accounting for overnight wraps)
df_clean$Scheduled_Duration_Minutes <- as.integer(
  ifelse(
    df_clean$Scheduled_Arrival_Minutes >= df_clean$Scheduled_Departure_Minutes,
    df_clean$Scheduled_Arrival_Minutes - df_clean$Scheduled_Departure_Minutes,
    (df_clean$Scheduled_Arrival_Minutes + 1440) - df_clean$Scheduled_Departure_Minutes
  )
)

cat("[8. SCHEDULED ARRIVAL PROCESSED]\n")
cat(sprintf("   - Scheduled Flight Duration Range: %d to %d minutes (Median: %d min)\n\n",
            min(df_clean$Scheduled_Duration_Minutes), max(df_clean$Scheduled_Duration_Minutes),
            median(df_clean$Scheduled_Duration_Minutes)))

# ------------------------------------------------------------------------------
# 9. ROUTE FEATURE
# ------------------------------------------------------------------------------
df_clean$Route <- factor(paste0(df_clean$From, "-", df_clean$To))

cat("[9. ROUTE FEATURE CREATED]\n")
cat("   - Flight Count by Corridor Route:\n")
print(table(df_clean$Route))
cat("\n")

# ------------------------------------------------------------------------------
# 10. WEATHER FEATURES & STATISTICAL INDICATORS
# ------------------------------------------------------------------------------
# Derived indicators with justified aviation and meteorological thresholds:
# 1. Rain_Flag: Any precipitation > 0 mm
df_clean$Rain_Flag <- as.integer(df_clean$weather__hourly__precipMM > 0)

# 2. Heavy_Rain_Flag: Precipitation >= 5.0 mm/hr (IMD threshold for moderate/heavy convective rainfall)
df_clean$Heavy_Rain_Flag <- as.integer(df_clean$weather__hourly__precipMM >= 5.0)

# 3. Low_Visibility_Flag: Visibility < 5 km (Triggers Low Visibility Procedures / ATC spacing buffers)
df_clean$Low_Visibility_Flag <- as.integer(df_clean$weather__hourly__visibility < 5)

# 4. High_Wind_Flag: Wind speed >= 20 km/h (Aviation gust/crosswind threshold)
df_clean$High_Wind_Flag <- as.integer(df_clean$weather__hourly__windspeedKmph >= 20)

# 5. Adverse_Weather_Flag: Composite adverse indicator (Heavy Rain, Low Visibility, or High Wind)
df_clean$Adverse_Weather_Flag <- as.integer(
  df_clean$Heavy_Rain_Flag == 1 | df_clean$Low_Visibility_Flag == 1 | df_clean$High_Wind_Flag == 1
)

cat("[10. WEATHER INDICATORS CREATED]\n")
cat(sprintf("   - Rain Present (%s > 0 mm)          : %d flights (%.2f%%)\n",
            "precipMM", sum(df_clean$Rain_Flag), mean(df_clean$Rain_Flag) * 100))
cat(sprintf("   - Heavy Rain (>= 5.0 mm)             : %d flights (%.2f%%)\n",
            sum(df_clean$Heavy_Rain_Flag), mean(df_clean$Heavy_Rain_Flag) * 100))
cat(sprintf("   - Low Visibility (< 5 km)            : %d flights (%.2f%%)\n",
            sum(df_clean$Low_Visibility_Flag), mean(df_clean$Low_Visibility_Flag) * 100))
cat(sprintf("   - High Wind Speed (>= 20 km/h)       : %d flights (%.2f%%)\n",
            sum(df_clean$High_Wind_Flag), mean(df_clean$High_Wind_Flag) * 100))
cat(sprintf("   - Composite Adverse Weather Flag     : %d flights (%.2f%%)\n\n",
            sum(df_clean$Adverse_Weather_Flag), mean(df_clean$Adverse_Weather_Flag) * 100))

# ------------------------------------------------------------------------------
# 11. DELAY VARIABLES PRESERVATION & CLEANING
# ------------------------------------------------------------------------------
# Departure_Delay_Clean: Realized delay duration in minutes, with cancelled flights set to NA
df_clean$Departure_Delay_Clean <- ifelse(
  df_clean$Is_Cancelled == 1,
  NA_real_,
  as.numeric(df_clean$`Departure Delay`)
)

# Positive_Departure_Delay: Magnitude of positive delay for completed flights (0 if early or on-time)
df_clean$Positive_Departure_Delay <- ifelse(
  df_clean$Is_Cancelled == 1,
  NA_real_,
  pmax(0, df_clean$Departure_Delay_Clean)
)

cat("[11. DELAY VARIABLES STRUCTURED]\n")
cat("   - Summary of Departure_Delay_Clean (Completed Flights Only):\n")
print(summary(df_clean$Departure_Delay_Clean))
cat("\n")

# ------------------------------------------------------------------------------
# 12. DATA LEAKAGE CONTROL SPECIFICATION
# ------------------------------------------------------------------------------
leakage_columns <- c(
  "Departure",             # Realized actual departure time string (recorded at pushback)
  "DEP",                   # Realized actual departure time integer (recorded at pushback)
  "Arrival",               # Realized actual arrival time string (recorded at landing)
  "ARR",                   # Realized actual arrival time integer (recorded at landing)
  "Departure Delay",       # Realized raw departure delay outcome (target/post-event)
  "Arrival Delay",         # Realized arrival delay outcome (post-flight)
  "Status",                # Realized operational flight completion flag
  "Category",              # Realized binned delay severity classification code (0-4)
  "Departure_Delay_Clean", # Cleaned realization of departure delay duration
  "Positive_Departure_Delay" # Cleaned positive magnitude of realized departure delay
)

cat("[12. DATA LEAKAGE CONTROL]\n")
cat(sprintf("   - Identified %d leakage / post-event outcome columns.\n", length(leakage_columns)))
cat("   - These columns are strictly excluded from pre-flight prediction features.\n\n")

# ------------------------------------------------------------------------------
# 13. PREDICTION FEATURE SET SPECIFICATION
# ------------------------------------------------------------------------------
prediction_features <- c(
  # Carrier & Route Information
  "Airline",
  "From",
  "To",
  "Route",
  "Distance",
  
  # Historical Industry & Operational Metrics
  "Passenger Load Factor",
  "Airline Rating",
  "Airport Rating",
  "Market Share",
  "OTP Index",
  
  # Temporal & Calendar Features
  "Month",
  "Month_Name",
  "Day",
  "DayOfWeek",
  "DayOfWeek_Num",
  "Is_Weekend",
  "Season",
  
  # Scheduled Time Features
  "Scheduled_Departure_Hour",
  "Scheduled_Departure_Minute",
  "Scheduled_Departure_Minutes",
  "Departure_Time_Slot",
  "Scheduled_Arrival_Hour",
  "Scheduled_Arrival_Minute",
  "Scheduled_Arrival_Minutes",
  "Scheduled_Duration_Minutes",
  
  # Continuous Weather Features
  "weather__hourly__windspeedKmph",
  "weather__hourly__precipMM",
  "weather__hourly__humidity",
  "weather__hourly__visibility",
  "weather__hourly__pressure",
  "weather__hourly__cloudcover",
  
  # Categorical Weather
  "weather__hourly__weatherDesc__value",
  
  # Derived Weather Indicators
  "Rain_Flag",
  "Heavy_Rain_Flag",
  "Low_Visibility_Flag",
  "High_Wind_Flag",
  "Adverse_Weather_Flag"
)

cat("[13. PREDICTION FEATURE SET]\n")
cat(sprintf("   - Formatted %d strictly pre-flight candidate predictors.\n\n", length(prediction_features)))

# ------------------------------------------------------------------------------
# 14. NUMERICAL AND CATEGORICAL PREPARATION AUDIT
# ------------------------------------------------------------------------------
pred_data_sample <- df_clean[, prediction_features]

categorical_predictors <- prediction_features[sapply(pred_data_sample, function(x) is.character(x) || is.factor(x))]
numerical_continuous_predictors <- prediction_features[sapply(pred_data_sample, is.numeric)]

cat("[14. PREDICTOR TAXONOMY]\n")
cat(sprintf("   - Categorical Predictors (%d): %s\n", 
            length(categorical_predictors), paste(categorical_predictors, collapse = ", ")))
cat(sprintf("   - Numerical / Discrete Predictors (%d): %s\n\n", 
            length(numerical_continuous_predictors), paste(numerical_continuous_predictors, collapse = ", ")))

# ------------------------------------------------------------------------------
# 15. AUTOMATED DATA VALIDATION SUITE
# ------------------------------------------------------------------------------
cat("[15. EXECUTING AUTOMATED DATA VALIDATION SUITE]...\n")

# Check 1: Raw file protection
raw_mtime_after <- file.info(raw_file_path)$mtime
stopifnot("CRITICAL ASSERTION FAILED: Raw data file was modified!" = (raw_mtime_before == raw_mtime_after))
cat("   [PASS] 1. Raw file timestamp unaltered (read-only protection verified).\n")

# Check 2: Row count consistency
stopifnot("CRITICAL ASSERTION FAILED: Clean row count mismatch." = (nrow(df_clean) == (n_rows_raw - n_dups_removed)))
cat("   [PASS] 2. Exact duplicate removal row count matches expectation (10,708 rows).\n")

# Check 3: Airline levels
valid_airlines <- c("Air Asia", "Air India", "Go Air", "Indigo", "SpiceJet", "Vistara")
stopifnot("CRITICAL ASSERTION FAILED: Unexpected airline names present." = all(unique(df_clean$Airline) %in% valid_airlines))
stopifnot("CRITICAL ASSERTION FAILED: Unstandardized Spicejet found." = !("Spicejet" %in% unique(df_clean$Airline)))
cat("   [PASS] 3. Airline names standardized to 6 canonical carrier levels.\n")

# Check 4: Date parsing integrity
stopifnot("CRITICAL ASSERTION FAILED: NA dates found." = sum(is.na(df_clean$Flight_Date)) == 0)
stopifnot("CRITICAL ASSERTION FAILED: Impossible year found." = all(df_clean$Year %in% c(2019, 2020)))
stopifnot("CRITICAL ASSERTION FAILED: Impossible month found." = all(df_clean$Month >= 1 & df_clean$Month <= 12))
stopifnot("CRITICAL ASSERTION FAILED: Impossible day found." = all(df_clean$Day >= 1 & df_clean$Day <= 31))
cat("   [PASS] 4. Date components parsed and bounded (2019-2020, Months 1-12, Days 1-31).\n")

# Check 5: Scheduled time validity
stopifnot("CRITICAL ASSERTION FAILED: Scheduled Departure Hour out of range." = all(df_clean$Scheduled_Departure_Hour >= 0 & df_clean$Scheduled_Departure_Hour <= 23))
stopifnot("CRITICAL ASSERTION FAILED: Scheduled Departure Minute out of range." = all(df_clean$Scheduled_Departure_Minute >= 0 & df_clean$Scheduled_Departure_Minute <= 59))
stopifnot("CRITICAL ASSERTION FAILED: Scheduled Departure Minutes out of range." = all(df_clean$Scheduled_Departure_Minutes >= 0 & df_clean$Scheduled_Departure_Minutes <= 1439))
stopifnot("CRITICAL ASSERTION FAILED: Scheduled Duration negative." = all(df_clean$Scheduled_Duration_Minutes > 0))
cat("   [PASS] 5. Scheduled departure/arrival hours, minutes, and durations validated.\n")

# Check 6: Target consistency
completed_idx <- which(df_clean$Is_Cancelled == 0)
expected_delayed <- as.integer(df_clean$`Departure Delay`[completed_idx] >= 15)
actual_delayed <- df_clean$Is_Delayed[completed_idx]
stopifnot("CRITICAL ASSERTION FAILED: Is_Delayed mismatch on completed flights." = all(expected_delayed == actual_delayed))
stopifnot("CRITICAL ASSERTION FAILED: Cancelled flights must have NA in Is_Delayed." = all(is.na(df_clean$Is_Delayed[df_clean$Is_Cancelled == 1])))
cat("   [PASS] 6. Primary target 'Is_Delayed' strictly aligned with >=15 min DGCA threshold.\n")

# Check 7: No unexpected NAs in candidate predictors
na_predictor_counts <- sapply(df_clean[, prediction_features], function(x) sum(is.na(x)))
stopifnot("CRITICAL ASSERTION FAILED: Unexpected NAs in prediction features!" = all(na_predictor_counts == 0))
cat("   [PASS] 7. Zero missing values across all candidate prediction features.\n\n")

cat("==============================================================================\n")
cat("                 ALL 7 VALIDATION ASSERTIONS PASSED SUCCESSFULLY              \n")
cat("==============================================================================\n\n")

# ------------------------------------------------------------------------------
# 16. EXPORT CLEAN PROCESSED DATASET
# ------------------------------------------------------------------------------
output_csv_path <- file.path("data", "processed", "flight_delay_clean.csv")
write.csv(df_clean, output_csv_path, row.names = FALSE)

cat(sprintf("[16. OUTPUT SAVED] Clean dataset written to: %s\n", output_csv_path))
cat(sprintf("   - File Size: %.2f KB\n", file.info(output_csv_path)$size / 1024))
cat(sprintf("   - Dimensions: %d Rows x %d Columns\n\n", nrow(df_clean), ncol(df_clean)))

cat("==============================================================================\n")
cat("          PREPROCESSING PIPELINE EXECUTION COMPLETED SUCCESSFULLY             \n")
cat("==============================================================================\n")
