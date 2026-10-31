# ==============================================================================
# FlightDelayIQ - Data Preparation & Partitioning Module
# Loads clean data, verifies target integrity, performs stratified 80/20 train/test split
# and creates 5-fold stratified cross-validation folds on training data.
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
})

source("R/models/leakage_control.R")

#' Load and audit the modeling dataset (completed flights only)
#' @param file_path Path to clean CSV dataset
#' @return Clean data frame of completed flights
load_modeling_data <- function(file_path = "data/processed/flight_delay_clean.csv") {
  if (!file.exists(file_path)) {
    stop("Clean dataset not found at: ", file_path)
  }
  
  df_raw <- read.csv(file_path, stringsAsFactors = FALSE)
  
  # Filter only completed flights
  modeling_df <- df_raw %>%
    filter(Is_Cancelled == 0, !is.na(Is_Delayed))
  
  # Target verification
  target_vals <- unique(modeling_df$Is_Delayed)
  if (!all(target_vals %in% c(0, 1))) {
    stop("Target Is_Delayed contains invalid values: ", paste(target_vals, collapse = ", "))
  }
  if (sum(is.na(modeling_df$Is_Delayed)) > 0) {
    stop("Target Is_Delayed contains missing values!")
  }
  
  n_total <- nrow(modeling_df)
  n_ontime <- sum(modeling_df$Is_Delayed == 0)
  n_delayed <- sum(modeling_df$Is_Delayed == 1)
  pct_delayed <- (n_delayed / n_total) * 100
  pct_ontime <- (n_ontime / n_total) * 100
  
  # Summary record
  summary_df <- data.frame(
    Metric = c(
      "Total Raw Records",
      "Total Completed Flights (Modeling N)",
      "Cancelled Flights Excluded",
      "Target Variable",
      "Target Classes",
      "Class 0 (On-Time / Early) Count",
      "Class 0 Proportion (%)",
      "Class 1 (Delayed >= 15 min) Count",
      "Class 1 Proportion (%)",
      "Missing Target Count",
      "Total Raw Columns"
    ),
    Value = c(
      as.character(nrow(df_raw)),
      as.character(n_total),
      as.character(nrow(df_raw) - n_total),
      "Is_Delayed",
      "0 = On-Time, 1 = Delayed",
      as.character(n_ontime),
      sprintf("%.2f%%", pct_ontime),
      as.character(n_delayed),
      sprintf("%.2f%%", pct_delayed),
      "0",
      as.character(ncol(modeling_df))
    ),
    stringsAsFactors = FALSE
  )
  
  dir.create("reports/modeling", recursive = TRUE, showWarnings = FALSE)
  write.csv(summary_df, "reports/modeling/modeling_dataset_summary.csv", row.names = FALSE)
  message("[DATA PREPARATION] Modeling dataset loaded successfully: N = ", n_total)
  message("[DATA SUMMARY] On-time: ", n_ontime, " (", sprintf("%.2f", pct_ontime), "%), Delayed: ", n_delayed, " (", sprintf("%.2f", pct_delayed), "%)")
  
  return(modeling_df)
}

#' Create stratified 80/20 train/test split and 5-fold CV indices
#' @param df Modeling data frame
#' @param seed Random seed for reproducibility (default 42)
#' @return List containing train_df, test_df, and cv_folds
create_stratified_partitions <- function(df, seed = 42) {
  set.seed(seed)
  
  n <- nrow(df)
  # Stratification by target
  idx_0 <- which(df$Is_Delayed == 0)
  idx_1 <- which(df$Is_Delayed == 1)
  
  train_idx_0 <- sample(idx_0, size = floor(0.80 * length(idx_0)), replace = FALSE)
  train_idx_1 <- sample(idx_1, size = floor(0.80 * length(idx_1)), replace = FALSE)
  
  train_indices <- sort(c(train_idx_0, train_idx_1))
  test_indices <- setdiff(seq_len(n), train_indices)
  
  train_df <- df[train_indices, ]
  test_df <- df[test_indices, ]
  
  # Create 5 stratified folds on train_df
  set.seed(seed + 1)
  train_0_local <- which(train_df$Is_Delayed == 0)
  train_1_local <- which(train_df$Is_Delayed == 1)
  
  folds_0 <- sample(rep(1:5, length.out = length(train_0_local)))
  folds_1 <- sample(rep(1:5, length.out = length(train_1_local)))
  
  cv_fold_ids <- integer(nrow(train_df))
  cv_fold_ids[train_0_local] <- folds_0
  cv_fold_ids[train_1_local] <- folds_1
  
  cv_folds <- lapply(1:5, function(k) {
    list(
      train_indices = which(cv_fold_ids != k),
      val_indices = which(cv_fold_ids == k)
    )
  })
  
  message("[SPLIT CREATED] Train N = ", nrow(train_df), " (", sum(train_df$Is_Delayed == 1), " delayed), ",
          "Test N = ", nrow(test_df), " (", sum(test_df$Is_Delayed == 1), " delayed)")
  
  return(list(
    train_df = train_df,
    test_df = test_df,
    cv_folds = cv_folds,
    train_indices = train_indices,
    test_indices = test_indices
  ))
}

#' Define valid candidate pre-flight predictors
#' @return List of feature names partitioned by domain
get_candidate_features <- function() {
  candidate_features <- list(
    basic = c("Airline", "From", "To", "Route", "Distance"),
    temporal = c("Month", "DayOfWeek", "Is_Weekend", "Season", "Scheduled_Departure_Hour", 
                 "Scheduled_Departure_Minutes", "Departure_Time_Slot", "Scheduled_Arrival_Hour", 
                 "Scheduled_Duration_Minutes", "Day"),
    operational = c("Passenger.Load.Factor", "Airline.Rating", "Airport.Rating", 
                    "Market.Share", "OTP.Index"),
    weather = c("weather__hourly__windspeedKmph", "weather__hourly__weatherDesc__value", 
                "weather__hourly__precipMM", "weather__hourly__humidity", 
                "weather__hourly__visibility", "weather__hourly__pressure", 
                "weather__hourly__cloudcover", "Rain_Flag", "Heavy_Rain_Flag", 
                "Low_Visibility_Flag", "High_Wind_Flag", "Adverse_Weather_Flag")
  )
  
  all_features <- unlist(candidate_features, use.names = FALSE)
  # Verify no leakage
  verify_no_leakage(all_features, stop_on_error = TRUE)
  
  return(candidate_features)
}
