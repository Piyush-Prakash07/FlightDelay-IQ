# ==============================================================================
# FlightDelayIQ - Application Configuration & Backend Asset Loader
# Loads models, precomputed statistical artifacts, cleaned flight dataset,
# and backend inference engines safely on application startup.
# ==============================================================================

suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
  library(ggplot2)
  library(dplyr)
  library(tidyr)
  library(DT)
  library(scales)
  library(plotly)
  library(ranger)
})

# Path resolution helper to support execution from project root or /app directory
resolve_proj_path <- function(rel_path) {
  if (file.exists(rel_path)) {
    return(rel_path)
  }
  parent_rel <- file.path("..", rel_path)
  if (file.exists(parent_rel)) {
    return(parent_rel)
  }
  stop("Cannot resolve path: ", rel_path, " from current working directory: ", getwd())
}

# 1. Source Authoritative Backend Pipelines
source(resolve_proj_path("R/models/leakage_control.R"))
source(resolve_proj_path("R/predict_delay_probability.R"))
source(resolve_proj_path("R/monte_carlo.R"))

# 2. Global Application Constants & Styling Palette
APP_NAME <- "FlightDelayIQ"
APP_SUBTITLE <- "Probabilistic Aviation Delay Intelligence Platform"
APP_DESCRIPTION <- "Pre-flight delay probability • Statistical inference • Monte Carlo simulation • Explainable ML"
BROWSER_TITLE <- "FlightDelayIQ — Aviation Delay Intelligence"

# Presentation Risk Category Thresholds (Step 5 Standard)
RISK_THRESHOLDS <- list(
  very_low = 0.15,
  low = 0.25,
  moderate = 0.40,
  high = 0.60
)

# Color Tokens
APP_COLORS <- list(
  navy_dark   = "#0f172a",
  navy_light  = "#1e293b",
  blue_accent = "#2563eb",
  blue_light  = "#3b82f6",
  green_vlow  = "#10b981",
  green_low   = "#34d399",
  amber_mod   = "#f59e0b",
  orange_high = "#f97316",
  red_vhigh   = "#ef4444",
  slate_gray  = "#64748b",
  light_bg    = "#f8fafc"
)

# 3. Load Processed Dataset (Completed Flights Only)
CLEAN_DATA_PATH <- resolve_proj_path("data/processed/flight_delay_clean.csv")
RAW_FLIGHTS_DATA <- read.csv(CLEAN_DATA_PATH, stringsAsFactors = FALSE) %>%
  filter(Is_Cancelled == 0, !is.na(Is_Delayed))

# Feature domain values for dropdowns and sliders
AVAILABLE_AIRLINES <- sort(unique(RAW_FLIGHTS_DATA$Airline))
AVAILABLE_ORIGINS  <- sort(unique(RAW_FLIGHTS_DATA$From))
AVAILABLE_DESTS    <- sort(unique(RAW_FLIGHTS_DATA$To))
AVAILABLE_ROUTES   <- sort(unique(RAW_FLIGHTS_DATA$Route))
AVAILABLE_SEASONS  <- c("Winter", "Pre-Monsoon", "Monsoon", "Post-Monsoon")
AVAILABLE_DAYS     <- c("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
AVAILABLE_TIME_SLOTS <- c("Early Morning", "Morning", "Afternoon", "Evening", "Night", "Late Night")

# 4. Load Models & Metadata
MODEL_PACKAGE <- readRDS(resolve_proj_path("models/calibrated_model.rds"))
FEATURE_META  <- readRDS(resolve_proj_path("models/feature_metadata.rds"))

# 5. Load Precomputed Modeling Artifacts
MODEL_COMPARISON_DF <- read.csv(resolve_proj_path("reports/modeling/model_comparison.csv"), stringsAsFactors = FALSE)
CALIBRATION_METRICS_DF <- read.csv(resolve_proj_path("reports/modeling/calibration/calibration_metrics.csv"), stringsAsFactors = FALSE)
GLOBAL_IMPORTANCE_DF <- read.csv(resolve_proj_path("reports/modeling/explainability/global_feature_importance.csv"), stringsAsFactors = FALSE)
SIMULATION_SUMMARY_DF <- read.csv(resolve_proj_path("reports/modeling/simulation/simulation_summary.csv"), stringsAsFactors = FALSE)
SCENARIO_COMPARISON_DF <- read.csv(resolve_proj_path("reports/modeling/simulation/scenario_comparison.csv"), stringsAsFactors = FALSE)
CONVERGENCE_DF <- read.csv(resolve_proj_path("reports/modeling/simulation/convergence_analysis.csv"), stringsAsFactors = FALSE)
SENSITIVITY_DF <- read.csv(resolve_proj_path("reports/modeling/simulation/sensitivity_analysis.csv"), stringsAsFactors = FALSE)

# 6. Load Precomputed Statistical EDA Artifacts
MARGINAL_PROBS_DF <- read.csv(resolve_proj_path("reports/eda/marginal_conditional_probabilities.csv"), stringsAsFactors = FALSE)
BAYESIAN_AIRLINE_DF <- read.csv(resolve_proj_path("reports/eda/bayesian_airline_analysis.csv"), stringsAsFactors = FALSE)
HYPOTHESIS_TESTS_DF <- read.csv(resolve_proj_path("reports/eda/hypothesis_testing_suite.csv"), stringsAsFactors = FALSE)
DESCRIPTIVE_STATS_DF <- read.csv(resolve_proj_path("reports/eda/descriptive_statistics.csv"), stringsAsFactors = FALSE)
FEATURE_SCREENING_DF <- read.csv(resolve_proj_path("reports/eda/statistical_feature_screening.csv"), stringsAsFactors = FALSE)

# 7. Default Demo Flight Observation (Monsoon IndiGo DEL->BOM)
DEFAULT_DEMO_FLIGHT <- data.frame(
  Airline = "IndiGo",
  From = "DEL",
  To = "BOM",
  Distance = 1148,
  Route = if ("DEL_BOM" %in% levels(MODEL_PACKAGE$training_background_sample$Route)) "DEL_BOM" else "DEL-BOM",
  Month = 7,
  DayOfWeek = "Friday",
  Is_Weekend = 0,
  Season = "Monsoon",
  Scheduled_Departure_Hour = 19,
  Scheduled_Departure_Minutes = 1140,
  Departure_Time_Slot = "Evening",
  Scheduled_Arrival_Hour = 21,
  Scheduled_Duration_Minutes = 135,
  Day = 15,
  Passenger.Load.Factor = 85.5,
  Airline.Rating = 4.2,
  Airport.Rating = 4.5,
  Market.Share = 55.2,
  OTP.Index = 86.4,
  weather__hourly__windspeedKmph = 18,
  weather__hourly__weatherDesc__value = "Light rain",
  weather__hourly__precipMM = 4,
  weather__hourly__humidity = 82,
  weather__hourly__visibility = 5,
  weather__hourly__pressure = 1008,
  weather__hourly__cloudcover = 75,
  Rain_Flag = 1,
  Heavy_Rain_Flag = 0,
  Low_Visibility_Flag = 0,
  High_Wind_Flag = 0,
  Adverse_Weather_Flag = 0,
  stringsAsFactors = FALSE
)
