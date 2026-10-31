# ==============================================================================
# FlightDelayIQ - Explainability Utilities Module
# Global feature attribution with directional signs & local single-flight decompositions
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(ggplot2)
})

#' Generate unified global feature importance with directional signs
#' @param consensus_imp Consensus feature importance data frame from Step 4
#' @param log_coefs Logistic regression coefficients data frame
#' @return Enriched global feature importance table
build_global_explainability <- function(consensus_imp, log_coefs) {
  # Extract directional signs from logistic regression
  log_clean <- log_coefs %>%
    filter(Term != "(Intercept)") %>%
    mutate(Parent_Feature = case_when(
      grepl("^Airline", Term) ~ "Airline",
      grepl("^From", Term) ~ "From",
      grepl("^To", Term) ~ "To",
      grepl("^DayOfWeek", Term) ~ "DayOfWeek",
      grepl("^weather__hourly", Term) ~ Term,
      TRUE ~ Term
    )) %>%
    group_by(Parent_Feature) %>%
    summarise(
      Mean_Logit_Beta = mean(Estimate),
      Net_Direction = case_when(
        mean(Estimate) > 0.1 ~ "Increases Delay Risk (+)",
        mean(Estimate) < -0.1 ~ "Protects / Reduces Risk (-)",
        TRUE ~ "Mixed / Context Dependent (~)"
      ),
      .groups = "drop"
    ) %>%
    rename(Feature = Parent_Feature)
  
  global_df <- consensus_imp %>%
    left_join(log_clean, by = "Feature") %>%
    mutate(
      Net_Direction = ifelse(is.na(Net_Direction), "Non-linear / Contextual (~)", Net_Direction),
      Domain = case_when(
        Feature %in% c("Airline", "From", "To", "Route", "Distance") ~ "Flight / Route Geometry",
        Feature %in% c("Scheduled_Departure_Hour", "Scheduled_Duration_Minutes", "Day", "DayOfWeek", "Month", "Season", "Is_Weekend") ~ "Temporal & Diurnal",
        Feature %in% c("Passenger.Load.Factor", "Airline.Rating", "Airport.Rating", "Market.Share", "OTP.Index") ~ "Operational / Network Buffer",
        TRUE ~ "Meteorological Environment"
      )
    ) %>%
    select(Feature, Domain, Consensus_Score, Importance_Tier, RF_Relative_Pct, XGB_Gain_Pct, Net_Direction) %>%
    arrange(desc(Consensus_Score))
  
  dir.create("reports/modeling/explainability", recursive = TRUE, showWarnings = FALSE)
  write.csv(global_df, "reports/modeling/explainability/global_feature_importance.csv", row.names = FALSE)
  message("[GLOBAL EXPLAINABILITY] Saved report to reports/modeling/explainability/global_feature_importance.csv")
  
  return(global_df)
}

#' Compute local feature contributions for an individual flight using model attribution
#' @param flight_row 1-row data frame of pre-flight characteristics
#' @param background_df Training set background sample (e.g. 500 rows)
#' @param rf_model Fitted Random Forest model object
#' @param predictor_cols Vector of candidate feature names
#' @return Data frame of individual feature contributions
compute_local_flight_attribution <- function(flight_row, background_df, rf_model, predictor_cols) {
  # Baseline average prediction on background
  base_data <- background_df[, predictor_cols, drop = FALSE]
  for (col in predictor_cols) {
    if (is.character(base_data[[col]])) base_data[[col]] <- as.factor(base_data[[col]])
  }
  base_prob <- mean(predict(rf_model, data = base_data)$predictions[, "1"])
  
  # Flight actual prediction
  flight_data <- flight_row[, predictor_cols, drop = FALSE]
  for (col in predictor_cols) {
    if (is.character(flight_data[[col]])) {
      flight_data[[col]] <- factor(flight_data[[col]], levels = levels(base_data[[col]]))
    }
  }
  flight_prob <- predict(rf_model, data = flight_data)$predictions[, "1"]
  total_delta <- flight_prob - base_prob
  
  # Marginal perturbation attribution for each feature
  n_sample <- min(100, nrow(base_data))
  sample_indices <- sample(seq_len(nrow(base_data)), n_sample)
  
  contributions <- numeric(length(predictor_cols))
  names(contributions) <- predictor_cols
  
  for (col in predictor_cols) {
    perturbed_df <- base_data[sample_indices, , drop = FALSE]
    perturbed_df[[col]] <- flight_data[[col]]
    
    pert_prob <- mean(predict(rf_model, data = perturbed_df)$predictions[, "1"])
    contributions[col] <- pert_prob - base_prob
  }
  
  # Normalize contributions so sum equals total delta
  sum_contrib <- sum(contributions)
  if (abs(sum_contrib) > 1e-6) {
    norm_contrib <- contributions * (total_delta / sum_contrib)
  } else {
    norm_contrib <- contributions
  }
  
  attrib_df <- data.frame(
    Feature = names(norm_contrib),
    Feature_Value = as.character(sapply(predictor_cols, function(col) as.character(flight_row[[col]]))),
    Contribution = round(as.numeric(norm_contrib), 4),
    Direction = ifelse(norm_contrib >= 0, "Pushes Probability UP (+)", "Pushes Probability DOWN (-)"),
    Abs_Impact = abs(norm_contrib),
    stringsAsFactors = FALSE
  ) %>%
    arrange(desc(Abs_Impact))
  
  return(list(
    base_prob = round(base_prob, 4),
    flight_prob = round(flight_prob, 4),
    total_delta = round(total_delta, 4),
    attributions = attrib_df
  ))
}

#' Generate local explanation records for representative test flights
#' @param test_df Test dataset
#' @param raw_probs Raw model predictions vector
#' @param cal_probs Calibrated predictions vector
#' @param rf_model Fitted RF model
#' @param background_df Background training dataset
#' @param predictor_cols Candidate features
#' @return Data frame of example explanations
build_example_explanations <- function(test_df, raw_probs, cal_probs, rf_model, background_df, predictor_cols) {
  test_eval <- test_df %>%
    mutate(
      Test_Index = row_number(),
      Raw_Prob = as.numeric(raw_probs),
      Cal_Prob = as.numeric(cal_probs),
      Actual_Outcome = as.numeric(Is_Delayed)
    )
  
  # Select 3 distinct representative flights:
  # 1. Low Risk (Cal_Prob < 0.15)
  # 2. Moderate Risk (0.25 <= Cal_Prob <= 0.40)
  # 3. High Risk (Cal_Prob >= 0.60)
  low_flight_idx <- test_eval %>% filter(Cal_Prob < 0.15, Actual_Outcome == 0) %>% slice_min(Cal_Prob, n = 1) %>% pull(Test_Index)
  med_flight_idx <- test_eval %>% filter(Cal_Prob >= 0.28, Cal_Prob <= 0.38) %>% slice_head(n = 1) %>% pull(Test_Index)
  high_flight_idx <- test_eval %>% filter(Cal_Prob >= 0.60, Actual_Outcome == 1) %>% slice_max(Cal_Prob, n = 1) %>% pull(Test_Index)
  
  selected_indices <- c(Low_Risk = low_flight_idx[1], Moderate_Risk = med_flight_idx[1], High_Risk = high_flight_idx[1])
  
  explanation_rows <- list()
  
  for (risk_type in names(selected_indices)) {
    idx <- selected_indices[[risk_type]]
    f_row <- test_eval[idx, ]
    
    attr_res <- compute_local_flight_attribution(f_row, background_df, rf_model, predictor_cols)
    top_attribs <- attr_res$attributions %>% head(4)
    
    top_push_up <- attr_res$attributions %>% filter(Contribution > 0) %>% head(2)
    top_push_down <- attr_res$attributions %>% filter(Contribution < 0) %>% head(2)
    
    influential_summary <- paste0(
      "UP: ", paste(paste0(top_push_up$Feature, " (", top_push_up$Feature_Value, ", +", round(top_push_up$Contribution*100, 1), "%)"), collapse = "; "),
      " | DOWN: ", paste(paste0(top_push_down$Feature, " (", top_push_down$Feature_Value, ", ", round(top_push_down$Contribution*100, 1), "%)"), collapse = "; ")
    )
    
    explanation_rows[[risk_type]] <- data.frame(
      Flight_Risk_Profile = risk_type,
      Flight_Summary = paste0(f_row$Airline, " (", f_row$From, "->", f_row$To, ") @ ", sprintf("%02d:00", f_row$Scheduled_Departure_Hour), " on ", f_row$DayOfWeek),
      Raw_Delay_Probability = round(f_row$Raw_Prob, 4),
      Calibrated_Delay_Probability = round(f_row$Cal_Prob, 4),
      Risk_Category = case_when(
        f_row$Cal_Prob < 0.15 ~ "Very Low",
        f_row$Cal_Prob < 0.25 ~ "Low",
        f_row$Cal_Prob < 0.40 ~ "Moderate",
        f_row$Cal_Prob < 0.60 ~ "High",
        TRUE ~ "Very High"
      ),
      Top_Influential_Factors = influential_summary,
      Ground_Truth_Outcome = ifelse(f_row$Actual_Outcome == 1, "Delayed (>=15 min)", "On-Time"),
      stringsAsFactors = FALSE
    )
  }
  
  explanations_df <- do.call(rbind, explanation_rows)
  dir.create("reports/modeling/explainability", recursive = TRUE, showWarnings = FALSE)
  write.csv(explanations_df, "reports/modeling/explainability/example_explanations.csv", row.names = FALSE)
  message("[LOCAL EXPLANATIONS] Saved 3 representative flight audits.")
  
  return(list(
    table = explanations_df,
    selected_indices = selected_indices
  ))
}
