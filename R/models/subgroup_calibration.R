# ==============================================================================
# FlightDelayIQ - Subgroup Calibration Analysis Module
# Evaluates calibration fidelity across Airline, Route, Time Slot, Season, and Weather Risk
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
})

#' Analyze calibration performance by subgroup
#' @param test_df Held-out test dataset with metadata and actual outcomes
#' @param pred_prob Calibrated predicted probability vector
#' @param group_col Column name to group by
#' @param group_name Label for subgroup category
#' @return Data frame of subgroup calibration metrics
analyze_subgroup_calibration <- function(test_df, pred_prob, group_col, group_name) {
  df_eval <- test_df
  df_eval$Pred_Prob <- as.numeric(pred_prob)
  df_eval$Actual <- as.numeric(test_df$Is_Delayed)
  
  subgroup_res <- df_eval %>%
    group_by(.data[[group_col]]) %>%
    summarise(
      Num_Flights = n(),
      Mean_Predicted_Prob = round(mean(Pred_Prob), 4),
      Observed_Delay_Rate = round(mean(Actual), 4),
      Brier_Score = round(mean((Pred_Prob - Actual)^2), 4),
      .groups = "drop"
    ) %>%
    mutate(
      Calibration_Bias = round(Observed_Delay_Rate - Mean_Predicted_Prob, 4),
      Bias_Direction = case_when(
        Calibration_Bias > 0.03  ~ "Underestimates Risk",
        Calibration_Bias < -0.03 ~ "Overestimates Risk",
        TRUE                     ~ "Well-Calibrated (±3%)"
      )
    ) %>%
    rename(Subgroup = .data[[group_col]]) %>%
    arrange(desc(Num_Flights))
  
  return(subgroup_res)
}

#' Run full suite of subgroup calibration audits and save CSV reports
#' @param test_df Test dataset
#' @param calibrated_prob Final calibrated probabilities on test set
#' @return List of subgroup results
run_all_subgroup_calibrations <- function(test_df, calibrated_prob) {
  dir.create("reports/modeling/calibration", recursive = TRUE, showWarnings = FALSE)
  
  # 1. Airline Subgroup
  airline_res <- analyze_subgroup_calibration(test_df, calibrated_prob, "Airline", "Airline")
  write.csv(airline_res, "reports/modeling/calibration/calibration_by_airline.csv", row.names = FALSE)
  
  # 2. Route Subgroup
  route_res <- analyze_subgroup_calibration(test_df, calibrated_prob, "Route", "Route")
  write.csv(route_res, "reports/modeling/calibration/calibration_by_route.csv", row.names = FALSE)
  
  # 3. Departure Time Slot
  slot_res <- analyze_subgroup_calibration(test_df, calibrated_prob, "Departure_Time_Slot", "Departure Time Slot")
  write.csv(slot_res, "reports/modeling/calibration/calibration_by_time_slot.csv", row.names = FALSE)
  
  # 4. Season
  season_res <- analyze_subgroup_calibration(test_df, calibrated_prob, "Season", "Season")
  write.csv(season_res, "reports/modeling/calibration/calibration_by_season.csv", row.names = FALSE)
  
  # 5. Weather Risk Group (Adverse Weather vs Normal Weather)
  test_df_weather <- test_df %>%
    mutate(Weather_Risk_Group = case_when(
      Adverse_Weather_Flag == 1 ~ "High Adverse Weather",
      Rain_Flag == 1 | High_Wind_Flag == 1 | Low_Visibility_Flag == 1 ~ "Moderate Weather Risk",
      TRUE ~ "Clear / Low Weather Risk"
    ))
  weather_res <- analyze_subgroup_calibration(test_df_weather, calibrated_prob, "Weather_Risk_Group", "Weather Risk Group")
  write.csv(weather_res, "reports/modeling/calibration/calibration_by_weather.csv", row.names = FALSE)
  
  message("[SUBGROUP CALIBRATION COMPLETED] Saved reports for Airline, Route, Time Slot, Season, Weather.")
  
  return(list(
    airline = airline_res,
    route = route_res,
    time_slot = slot_res,
    season = season_res,
    weather = weather_res
  ))
}
