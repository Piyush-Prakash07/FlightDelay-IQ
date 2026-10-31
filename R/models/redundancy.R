# ==============================================================================
# FlightDelayIQ - Redundancy Analysis Module
# Systematic audit and documentation of collinear/redundant candidate predictors
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
})

#' Generate and save redundancy analysis documentation
#' @param output_path File path to save the redundancy CSV report
#' @return Data frame of redundancy records
analyze_redundancy <- function(output_path = "reports/modeling/redundancy_analysis.csv") {
  redundancy_records <- data.frame(
    Variables = c(
      "SDEP vs Scheduled_Departure_Hour + Scheduled_Departure_Minute + Scheduled_Departure_Minutes",
      "SARR vs Scheduled_Arrival_Hour + Scheduled_Arrival_Minute + Scheduled_Arrival_Minutes",
      "Scheduled.Departure / Scheduled.Arrival vs Extracted Hour/Minute",
      "Month vs Month_Name",
      "DayOfWeek vs DayOfWeek_Num",
      "From + To vs Route",
      "Departure_Time_Slot vs Scheduled_Departure_Hour",
      "Adverse_Weather_Flag vs Individual Weather Threshold Flags",
      "Rain_Flag / Heavy_Rain_Flag vs precipMM",
      "High_Wind_Flag vs windspeedKmph",
      "Low_Visibility_Flag vs visibility",
      "Scheduled_Duration_Minutes vs Distance",
      "Season vs Month",
      "Year vs Cross-Sectional Training"
    ),
    Relationship = c(
      "SDEP is HHMM encoded integer format (e.g., 1430 for 14:30), creating an artificial discontinuous jump between 59 min and 00 min of the next hour. Scheduled_Departure_Hour (0-23) and Scheduled_Departure_Minutes (0-1439 from midnight) provide clean linear/continuous time representations.",
      "SARR is HHMM integer format with identical non-linear hour/minute scaling discontinuities as SDEP. Scheduled_Arrival_Hour and Scheduled_Arrival_Minutes provide continuous linear representations.",
      "Scheduled.Departure / Scheduled.Arrival are raw string timestamps ('14:30', '18:15'). Completely redundant with extracted numerical hour and minute integers.",
      "Month (1-12 integer) is an exact 1-to-1 deterministic mapping to Month_Name ('January' - 'December').",
      "DayOfWeek ('Monday'-'Sunday') is an exact 1-to-1 deterministic mapping to DayOfWeek_Num (1-7).",
      "Route is the exact concatenation of From and To separated by '_' (e.g., 'DEL_BOM'). Knowing From + To perfectly determines Route.",
      "Departure_Time_Slot ('Morning', 'Afternoon', 'Evening', 'Night', 'Late Night') is a deterministic binned discretization of Scheduled_Departure_Hour.",
      "Adverse_Weather_Flag is a composite logical OR over Heavy_Rain_Flag, High_Wind_Flag, and Low_Visibility_Flag.",
      "Rain_Flag (precipMM > 0) and Heavy_Rain_Flag (precipMM >= 5) are step functions derived directly from continuous precipMM.",
      "High_Wind_Flag (windspeedKmph >= 25) is a binary step function derived directly from continuous windspeedKmph.",
      "Low_Visibility_Flag (visibility <= 4) is a binary step function derived directly from continuous visibility.",
      "Flight duration is strongly physically constrained by route flight distance (r > 0.85).",
      "Season ('Winter', 'Summer', 'Monsoon', 'Post-Monsoon') is a 4-level seasonal aggregation of Month (1-12).",
      "Year (2021, 2022) indicates recording period. In a static pre-flight classifier, Year cannot serve as a reliable future predictor without explicit time-series drift modeling."
    ),
    Recommendation = c(
      "Drop SDEP. Retain Scheduled_Departure_Hour and Scheduled_Departure_Minutes for linear models; use Hour and cyclic/binned encodings.",
      "Drop SARR. Retain Scheduled_Arrival_Hour and Scheduled_Arrival_Minutes.",
      "Drop raw string timestamp columns (Scheduled.Departure, Scheduled.Arrival).",
      "Retain Month as an integer/factor; drop Month_Name to avoid duplicate categorical columns.",
      "Retain DayOfWeek as a nominal factor (allows distinct weekend/weekday modeling) and drop redundant DayOfWeek_Num in linear models.",
      "For linear models: use From and To main effects or Route with regularization. For trees: Route captures non-additive route interactions directly.",
      "Retain Scheduled_Departure_Hour as numeric/factor; use Departure_Time_Slot in ablation studies for low-cardinality representations.",
      "Include continuous weather measurements alongside binary flags in non-parametric tree models; drop redundant composite flag in unregularized logistic regression to avoid collinearity.",
      "Tree models can split on continuous precipMM; flags provide clear rule-based interpretability.",
      "Tree models utilize continuous windspeed; flag useful for linear threshold testing.",
      "Tree models utilize continuous visibility; flag useful for linear threshold testing.",
      "Retain both in tree models (captures scheduled speed/buffer efficiency); monitor VIF in linear models.",
      "Retain Month as granular seasonal factor; Season can be used in parsimonious models.",
      "Exclude Year from generalizable pre-flight predictive features."
    ),
    Reason = c(
      "SDEP introduces artificial discontinuities in gradient calculations (e.g. 0159 to 0200 is a jump of +41 units instead of +1 minute).",
      "SARR has identical numeric discontinuity flaws.",
      "Strings cannot be consumed natively without conversion and add zero novel information.",
      "Duplicate categorical representations inflate design matrix columns and cause singular covariance matrices in GLM.",
      "Duplicate encodings cause exact multicollinearity (rank deficiency) in regression.",
      "Perfect collinearity (Route = paste(From, To)) creates rank deficiency if all three are dummy-encoded simultaneously in unpenalized GLM.",
      "Binning continuous hours loses intra-period resolution; keep hour numeric for continuous modeling.",
      "Linear regression coefficients become unidentifiable if an exact linear combination of flags is included.",
      "Nonlinear trees can discover natural cutoffs; continuous data preserves variance for rare extreme events.",
      "Preserves granularity for moderate wind turbulence below the 25 km/h arbitrary cutoff.",
      "Preserves fine-grained visibility gradients (e.g. 1 km fog vs 4 km haze).",
      "Duration-to-distance ratio reflects scheduling buffer / congestion allowance.",
      "Month captures month-specific festival travel and weather regimes (e.g., December fog vs July monsoon).",
      "Prevents models from learning spurious period-specific intercepts that fail to generalize to future operational years."
    ),
    stringsAsFactors = FALSE
  )
  
  dir.create(dirname(output_path), recursive = TRUE, showWarnings = FALSE)
  write.csv(redundancy_records, output_path, row.names = FALSE)
  message("[REDUNDANCY ANALYSIS COMPLETED] Saved report to: ", output_path)
  return(redundancy_records)
}
