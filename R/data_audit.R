# ==============================================================================
# FlightDelayIQ - Comprehensive Data Audit Script
# Purpose: Reproducible statistical audit, data leakage inspection, and 
#          diagnostic visualization of raw Indian flight data.
# Author: Antigravity (Data Science Assistant)
# Language: R
# ==============================================================================

# Ensure directory paths exist (relative paths only)
reports_dir <- file.path("reports")
audit_dir <- file.path("reports", "audit")
plots_dir <- file.path("reports", "audit", "plots")

dir.create(reports_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(audit_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(plots_dir, recursive = TRUE, showWarnings = FALSE)

# ------------------------------------------------------------------------------
# 1. READ RAW DATASET (Read-Only)
# ------------------------------------------------------------------------------
raw_file <- file.path("data", "raw", "Dataset.csv")

if (!file.exists(raw_file)) {
  stop("CRITICAL ERROR: Raw dataset not found at path: ", raw_file)
}

cat("==============================================================================\n")
cat("          FLIGHTDELAYIQ: REPRODUCIBLE DATA AUDIT & STATISTICAL INSPECTION     \n")
cat("==============================================================================\n\n")

df <- read.csv(raw_file, stringsAsFactors = FALSE, check.names = FALSE)
n_rows <- nrow(df)
n_cols <- ncol(df)
col_names <- names(df)

cat(sprintf("[DATASET LOADED] Dimensions: %d Rows x %d Columns\n\n", n_rows, n_cols))

# ------------------------------------------------------------------------------
# 2. DATA TYPES & STRUCTURE AUDIT
# ------------------------------------------------------------------------------
data_types_df <- data.frame(
  Column = col_names,
  R_Storage_Type = sapply(df, typeof),
  R_Class = sapply(df, function(x) paste(class(x), collapse = "/")),
  Unique_Values = sapply(df, function(x) length(unique(x))),
  Sample_Values = sapply(df, function(x) paste(head(trimws(as.character(x[!is.na(x)])), 2), collapse = " | ")),
  stringsAsFactors = FALSE
)
row.names(data_types_df) <- NULL
write.csv(data_types_df, file.path(audit_dir, "data_types.csv"), row.names = FALSE)

unique_vals_df <- data.frame(
  Column = col_names,
  Unique_Count = sapply(df, function(x) length(unique(x))),
  Cardinality_Ratio = round(sapply(df, function(x) length(unique(x))) / n_rows, 6),
  stringsAsFactors = FALSE
)
row.names(unique_vals_df) <- NULL
write.csv(unique_vals_df, file.path(audit_dir, "unique_values.csv"), row.names = FALSE)

# ------------------------------------------------------------------------------
# 3. MISSING VALUE AUDIT (Explicit NAs, Empty Strings, and Sentinels)
# ------------------------------------------------------------------------------
explicit_na_count <- sapply(df, function(x) sum(is.na(x)))
empty_str_count <- sapply(df, function(x) if (is.character(x)) sum(trimws(x) == "" | x == "NA" | x == "NULL") else 0)
sentinel_neg1_count <- sapply(df, function(x) {
  if (is.numeric(x)) sum(x == -1, na.rm = TRUE)
  else if (is.character(x)) sum(trimws(x) == "-1", na.rm = TRUE)
  else 0
})

total_missing_like <- explicit_na_count + empty_str_count

missing_df <- data.frame(
  Column = col_names,
  Explicit_NA_Count = as.integer(explicit_na_count),
  Empty_String_Count = as.integer(empty_str_count),
  Sentinel_Neg1_Count = as.integer(sentinel_neg1_count),
  Missing_Percentage = round((total_missing_like / n_rows) * 100, 4),
  stringsAsFactors = FALSE
)
row.names(missing_df) <- NULL
write.csv(missing_df, file.path(audit_dir, "missing_values.csv"), row.names = FALSE)

# ------------------------------------------------------------------------------
# 4. DUPLICATE AUDIT
# ------------------------------------------------------------------------------
dup_mask <- duplicated(df)
n_dups <- sum(dup_mask)
dup_pct <- round((n_dups / n_rows) * 100, 4)

duplicates_df <- data.frame(
  Metric = c("Total Records", "Unique Records", "Complete Duplicate Records", "Duplicate Percentage (%)"),
  Value = c(n_rows, n_rows - n_dups, n_dups, dup_pct),
  stringsAsFactors = FALSE
)
write.csv(duplicates_df, file.path(audit_dir, "duplicates.csv"), row.names = FALSE)

# ------------------------------------------------------------------------------
# 5. NUMERICAL VARIABLES SUMMARY & OUTLIER AUDIT (IQR Method)
# ------------------------------------------------------------------------------
num_cols <- names(df)[sapply(df, is.numeric)]

num_summary_list <- lapply(num_cols, function(col) {
  v <- df[[col]]
  v_valid <- v[!is.na(v)]
  q <- quantile(v_valid, probs = c(0.25, 0.5, 0.75))
  iqr_val <- IQR(v_valid)
  lower_b <- q[1] - 1.5 * iqr_val
  upper_b <- q[3] + 1.5 * iqr_val
  
  outliers_cnt <- sum(v_valid < lower_b | v_valid > upper_b)
  outliers_pct <- round((outliers_cnt / length(v_valid)) * 100, 2)
  
  data.frame(
    Variable = col,
    Min = min(v_valid),
    Q1 = as.numeric(q[1]),
    Median = as.numeric(q[2]),
    Mean = round(mean(v_valid), 4),
    Q3 = as.numeric(q[3]),
    Max = max(v_valid),
    IQR = round(iqr_val, 4),
    SD = round(sd(v_valid), 4),
    Variance = round(var(v_valid), 4),
    Lower_Outlier_Bound = round(as.numeric(lower_b), 2),
    Upper_Outlier_Bound = round(as.numeric(upper_b), 2),
    Outlier_Count = outliers_cnt,
    Outlier_Pct = outliers_pct,
    stringsAsFactors = FALSE
  )
})

num_summary_df <- do.call(rbind, num_summary_list)
row.names(num_summary_df) <- NULL
write.csv(num_summary_df, file.path(audit_dir, "numerical_summary.csv"), row.names = FALSE)

# ------------------------------------------------------------------------------
# 6. CATEGORICAL VARIABLES SUMMARY
# ------------------------------------------------------------------------------
char_cols <- names(df)[sapply(df, function(x) is.character(x) || is.factor(x))]

cat_summary_list <- list()
for (col in char_cols) {
  tbl <- table(df[[col]], useNA = "ifany")
  tbl_df <- as.data.frame(tbl, stringsAsFactors = FALSE)
  names(tbl_df) <- c("Category", "Frequency")
  tbl_df$Percentage <- round((tbl_df$Frequency / n_rows) * 100, 2)
  tbl_df$Variable <- col
  tbl_df <- tbl_df[, c("Variable", "Category", "Frequency", "Percentage")]
  tbl_df <- tbl_df[order(-tbl_df$Frequency), ]
  cat_summary_list[[col]] <- tbl_df
}

cat_summary_df <- do.call(rbind, cat_summary_list)
row.names(cat_summary_df) <- NULL
write.csv(cat_summary_df, file.path(audit_dir, "categorical_summary.csv"), row.names = FALSE)

# ------------------------------------------------------------------------------
# 7. DATA LEAKAGE & TARGET CANDIDATE MATRIX
# ------------------------------------------------------------------------------
leakage_matrix <- data.frame(
  Column = col_names,
  Data_Type = sapply(df, class),
  Available_Before_Departure = c(
    "Yes",                             # Used Date
    "Yes",                             # From
    "Yes",                             # To
    "Yes",                             # Airline
    "Yes",                             # Scheduled Departure
    "Yes",                             # SDEP
    "No (Recorded at actual takeoff)", # Departure
    "No (Recorded at actual takeoff)", # DEP
    "Yes",                             # Scheduled Arrival
    "Yes",                             # SARR
    "No (Recorded at touchdown)",      # Arrival
    "No (Recorded at touchdown)",      # ARR
    "No (Realized delay outcome)",     # Departure Delay
    "No (Realized delay outcome)",     # Arrival Delay
    "No (Realized flight outcome)",    # Status
    "Yes",                             # Distance
    "Yes (Historical monthly metric)", # Passenger Load Factor
    "Yes (Historical rating)",         # Airline Rating
    "Yes (Historical rating)",         # Airport Rating
    "Yes (Historical monthly metric)", # Market Share
    "Yes (Historical monthly metric)", # OTP Index
    "Yes (Available via forecast)",    # windspeed
    "Yes (Available via forecast)",    # weatherDesc
    "Yes (Available via forecast)",    # precipMM
    "Yes (Available via forecast)",    # humidity
    "Yes (Available via forecast)",    # visibility
    "Yes (Available via forecast)",    # pressure
    "Yes (Available via forecast)",    # cloudcover
    "No (Binned delay outcome)"        # Category
  ),
  Leakage_Risk = c(
    "None",                            # Used Date
    "None",                            # From
    "None",                            # To
    "None",                            # Airline
    "None",                            # Scheduled Departure
    "None",                            # SDEP
    "CRITICAL LEAKAGE",                # Departure
    "CRITICAL LEAKAGE",                # DEP
    "None",                            # Scheduled Arrival
    "None",                            # SARR
    "CRITICAL LEAKAGE",                # Arrival
    "CRITICAL LEAKAGE",                # ARR
    "TARGET / POST-EVENT LEAKAGE",     # Departure Delay
    "TARGET / POST-EVENT LEAKAGE",     # Arrival Delay
    "TARGET / POST-EVENT LEAKAGE",     # Status
    "None",                            # Distance
    "None",                            # Passenger Load Factor
    "None",                            # Airline Rating
    "None",                            # Airport Rating
    "None",                            # Market Share
    "None",                            # OTP Index
    "None",                            # windspeed
    "None",                            # weatherDesc
    "None",                            # precipMM
    "None",                            # humidity
    "None",                            # visibility
    "None",                            # pressure
    "None",                            # cloudcover
    "TARGET / POST-EVENT LEAKAGE"      # Category
  ),
  Statistical_Role = c(
    "Predictor (Temporal feature extraction: Day, Month, DayOfWeek, Seasonality)",
    "Predictor (Origin Airport categorical factor)",
    "Predictor (Destination Airport categorical factor)",
    "Predictor (Airline Carrier categorical factor)",
    "Predictor (Scheduled time of day)",
    "Predictor (Scheduled time integer - Hour/Minute)",
    "LEAKAGE - Actual realized departure time",
    "LEAKAGE - Actual realized departure time integer",
    "Predictor (Scheduled arrival time of day)",
    "Predictor (Scheduled arrival time integer)",
    "LEAKAGE - Actual realized arrival time",
    "LEAKAGE - Actual realized arrival time integer",
    "PRIMARY TARGET (Continuous delay duration) / Binary Target Basis",
    "SECONDARY TARGET (Arrival delay duration)",
    "TARGET / FILTER (0 = Abnormal/Cancelled, 1 = Completed flight)",
    "Predictor (Continuous distance in km)",
    "Predictor (Continuous monthly load percentage)",
    "Predictor (Continuous carrier service quality score)",
    "Predictor (Continuous airport infrastructure score)",
    "Predictor (Continuous market presence percentage)",
    "Predictor (Continuous historical On-Time Performance index)",
    "Predictor (Continuous meteorological wind speed in km/h)",
    "Predictor (Categorical weather description)",
    "Predictor (Continuous precipitation in mm)",
    "Predictor (Continuous relative humidity percentage)",
    "Predictor (Continuous atmospheric visibility in km)",
    "Predictor (Continuous barometric pressure in hPa)",
    "Predictor (Continuous cloud cover percentage)",
    "MULTI-CLASS TARGET (Binned delay severity 0 to 4)"
  ),
  stringsAsFactors = FALSE
)
row.names(leakage_matrix) <- NULL
write.csv(leakage_matrix, file.path(audit_dir, "potential_leakage.csv"), row.names = FALSE)

# ------------------------------------------------------------------------------
# 8. DIAGNOSTIC PLOT GENERATION
# ------------------------------------------------------------------------------
cat("\nGenerating diagnostic plots in reports/audit/plots/...\n")

# Plot 1: Departure Delay Distribution (Histogram & Density)
png(file.path(plots_dir, "01_departure_delay_distribution.png"), width = 900, height = 600, res = 120)
valid_dep_delays <- df$`Departure Delay`[df$Status == 1 & df$`Departure Delay` >= -60 & df$`Departure Delay` <= 180]
hist(valid_dep_delays, breaks = 48, col = "#2b5c8f", border = "white",
     main = "Distribution of Flight Departure Delays (Normal Range: -60 to 180 min)",
     xlab = "Departure Delay (Minutes)", ylab = "Flight Count", xlim = c(-60, 180))
abline(v = 0, col = "#27ae60", lwd = 2, lty = 2)
abline(v = 15, col = "#e74c3c", lwd = 2, lty = 2)
legend("topright", legend = c("Scheduled Departure (0 min)", "DGCA/FAA 15-min Delay Threshold"),
       col = c("#27ae60", "#e74c3c"), lty = 2, lwd = 2, bty = "n")
grid(nx = NA, ny = NULL, col = "gray85")
dev.off()

# Plot 2: Arrival Delay Distribution
png(file.path(plots_dir, "02_arrival_delay_distribution.png"), width = 900, height = 600, res = 120)
valid_arr_delays <- df$`Arrival Delay`[df$Status == 1 & df$`Arrival Delay` >= -60 & df$`Arrival Delay` <= 180]
hist(valid_arr_delays, breaks = 48, col = "#e67e22", border = "white",
     main = "Distribution of Flight Arrival Delays (Normal Range: -60 to 180 min)",
     xlab = "Arrival Delay (Minutes)", ylab = "Flight Count", xlim = c(-60, 180))
abline(v = 0, col = "#27ae60", lwd = 2, lty = 2)
abline(v = 15, col = "#e74c3c", lwd = 2, lty = 2)
legend("topright", legend = c("Scheduled Arrival (0 min)", "DGCA 15-min Delay Threshold"),
       col = c("#27ae60", "#e74c3c"), lty = 2, lwd = 2, bty = "n")
grid(nx = NA, ny = NULL, col = "gray85")
dev.off()

# Plot 3: Delay Category Breakdown
png(file.path(plots_dir, "03_delay_category_distribution.png"), width = 900, height = 600, res = 120)
cat_table <- table(df$Category)
cat_labels <- c("0: <=0m\n(On-Time)", "1: 1-15m\n(Minor)", "2: 16-30m\n(Moderate)", "3: 31-60m\n(Significant)", "4: >60m/Canc\n(Severe)")
bp <- barplot(cat_table, names.arg = cat_labels,
              col = c("#2ecc71", "#3498db", "#f39c12", "#e67e22", "#e74c3c"),
              border = NA, main = "Distribution of Pre-Binned Delay Severity (Category 0-4)",
              ylab = "Number of Flights", ylim = c(0, max(cat_table) * 1.15))
pcts <- round(cat_table / sum(cat_table) * 100, 1)
text(x = bp, y = cat_table + 150, labels = paste0(cat_table, "\n(", pcts, "%)"), cex = 0.85)
grid(nx = NA, ny = NULL, col = "gray85")
dev.off()

# Plot 4: Flight Status Distribution (Completed vs Cancelled)
png(file.path(plots_dir, "04_flight_status_distribution.png"), width = 800, height = 600, res = 120)
status_table <- table(df$Status)
status_labels <- c("0: Cancelled / Diverted\n(N = 76)", "1: Completed Flight\n(N = 10,642)")
bp <- barplot(status_table, names.arg = status_labels,
              col = c("#c0392b", "#27ae60"), border = NA,
              main = "Flight Operational Status in Raw Dataset",
              ylab = "Number of Flights", ylim = c(0, 12000))
status_pcts <- round(status_table / sum(status_table) * 100, 2)
text(x = bp, y = status_table + 400, labels = paste0(status_table, " (", status_pcts, "%)"), cex = 0.9)
grid(nx = NA, ny = NULL, col = "gray85")
dev.off()

# Plot 5: Delay Probability by Airline (Standard >= 15 min rule)
png(file.path(plots_dir, "05_delay_prob_by_airline.png"), width = 900, height = 650, res = 120)
valid_data <- df[df$Status == 1 & df$`Departure Delay` < 1000, ]
valid_data$Clean_Airline <- ifelse(valid_data$Airline %in% c("Spicejet", "SpiceJet"), "SpiceJet", valid_data$Airline)
airline_delays <- tapply(valid_data$`Departure Delay` >= 15, valid_data$Clean_Airline, mean) * 100
airline_delays <- sort(airline_delays, decreasing = TRUE)
par(mar = c(6, 4, 4, 2))
bp <- barplot(airline_delays, col = "#34495e", border = NA,
              main = "Empirical Probability of Departure Delay (>= 15 min) by Carrier",
              ylab = "Delay Probability P(Delay >= 15m) (%)", las = 2,
              ylim = c(0, max(airline_delays) * 1.25))
text(x = bp, y = airline_delays + 1.5, labels = paste0(round(airline_delays, 1), "%"), cex = 0.9, font = 2)
grid(nx = NA, ny = NULL, col = "gray85")
dev.off()

# Plot 6: Missing Values Barplot
png(file.path(plots_dir, "06_missing_values_audit.png"), width = 1000, height = 650, res = 120)
par(mar = c(12, 4, 4, 2))
bp <- barplot(missing_df$Sentinel_Neg1_Count, names.arg = missing_df$Column, las = 2,
              col = ifelse(missing_df$Sentinel_Neg1_Count > 0, "#e74c3c", "#95a5a6"),
              border = NA, main = "Sentinel Missing Value Counts (-1 values) Across Columns",
              ylab = "Count of -1 Sentinel Records", cex.names = 0.65,
              ylim = c(0, max(missing_df$Sentinel_Neg1_Count) * 1.2))
pos_idx <- which(missing_df$Sentinel_Neg1_Count > 0)
text(x = bp[pos_idx], y = missing_df$Sentinel_Neg1_Count[pos_idx] + 12,
     labels = missing_df$Sentinel_Neg1_Count[pos_idx], cex = 0.75, font = 2)
grid(nx = NA, ny = NULL, col = "gray85")
dev.off()

# Plot 7: Delay Probability by Origin-Destination Route
png(file.path(plots_dir, "07_delay_by_route.png"), width = 900, height = 600, res = 120)
valid_data$Route <- paste(valid_data$From, "->", valid_data$To)
route_delays <- tapply(valid_data$`Departure Delay` >= 15, valid_data$Route, mean) * 100
route_delays <- sort(route_delays, decreasing = TRUE)
par(mar = c(6, 4, 4, 2))
bp <- barplot(route_delays, col = "#8e44ad", border = NA,
              main = "Empirical Probability of Departure Delay (>= 15 min) by Route",
              ylab = "Delay Probability P(Delay >= 15m) (%)", las = 2,
              ylim = c(0, max(route_delays) * 1.25))
text(x = bp, y = route_delays + 1.5, labels = paste0(round(route_delays, 1), "%"), cex = 0.9, font = 2)
grid(nx = NA, ny = NULL, col = "gray85")
dev.off()

# Plot 8: Weather Distribution Overview (Wind, Humidity, Cloudcover, Precip)
png(file.path(plots_dir, "08_weather_features_distribution.png"), width = 1000, height = 800, res = 120)
par(mfrow = c(2, 2), mar = c(4, 4, 3, 2))
hist(df$weather__hourly__windspeedKmph, breaks = 20, col = "#1abc9c", border = "white",
     main = "Wind Speed (km/h)", xlab = "Wind Speed (km/h)", ylab = "Frequency")
hist(df$weather__hourly__humidity, breaks = 20, col = "#3498db", border = "white",
     main = "Relative Humidity (%)", xlab = "Humidity (%)", ylab = "Frequency")
hist(df$weather__hourly__cloudcover, breaks = 20, col = "#95a5a6", border = "white",
     main = "Cloud Cover (%)", xlab = "Cloud Cover (%)", ylab = "Frequency")
hist(df$weather__hourly__pressure, breaks = 20, col = "#e67e22", border = "white",
     main = "Atmospheric Pressure (hPa)", xlab = "Pressure (hPa)", ylab = "Frequency")
dev.off()

cat("All 8 diagnostic plots created successfully in reports/audit/plots/\n")

# ------------------------------------------------------------------------------
# 9. CONSOLE SUMMARY PRINTOUT
# ------------------------------------------------------------------------------
cat("\n==============================================================================\n")
cat("                       DATA AUDIT SUMMARY FINDINGS                            \n")
cat("==============================================================================\n")
cat(sprintf("1. Dataset Dimensions   : %d Rows x %d Columns\n", n_rows, n_cols))
cat(sprintf("2. Date Coverage        : %s to %s (246 unique days)\n", 
            min(as.Date(df[["Used Date"]], "%d-%m-%Y")), max(as.Date(df[["Used Date"]], "%d-%m-%Y"))))
cat(sprintf("3. Total Duplicate Rows : %d (%.4f%%)\n", n_dups, dup_pct))
cat(sprintf("4. Complete Flights     : %d (%.2f%%)\n", sum(df$Status == 1), mean(df$Status == 1)*100))
cat(sprintf("5. Cancelled/Abnormal   : %d (%.2f%%)\n", sum(df$Status == 0), mean(df$Status == 0)*100))
cat(sprintf("6. Any Departure Delay  : %d (%.2f%% with DepDelay > 0)\n", 
            sum(df$`Departure Delay` > 0), mean(df$`Departure Delay` > 0)*100))
cat(sprintf("7. DGCA Delay (>=15 min): %d (%.2f%% with DepDelay >= 15)\n", 
            sum(df$`Departure Delay` >= 15), mean(df$`Departure Delay` >= 15)*100))
cat("8. Major Routes         : 5 High-Density Domestic Corridors\n")
cat("9. Airlines             : 6 Major Carriers (Note: 'Spicejet' and 'SpiceJet' casing inconsistency)\n")
cat("10. Sentinel Values     : -1 used in Departure/Arrival times for cancelled/missing flights;\n")
cat("                          1440 minutes used as delay code for cancelled flights.\n")
cat("==============================================================================\n")
cat("Audit script completed successfully.\n")
