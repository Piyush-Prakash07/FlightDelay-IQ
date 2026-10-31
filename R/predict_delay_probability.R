# ==============================================================================
# FlightDelayIQ - Real-Time Pre-Flight Delay Probability & What-If Engine
# Reusable functions for single-flight inference, probability calibration,
# and counterfactual what-if sensitivity analysis.
# ==============================================================================

suppressPackageStartupMessages({
  library(ranger)
  library(dplyr)
})

# Source leakage sentinel
if (!exists("verify_no_leakage")) {
  source("R/models/leakage_control.R")
}

# Lazy loader for calibrated model package
.get_calibrated_model_pkg <- function() {
  candidates <- c(
    file.path("models", "calibrated_model.rds"),
    file.path("..", "models", "calibrated_model.rds")
  )
  for (pkg_path in candidates) {
    if (file.exists(pkg_path)) {
      return(readRDS(pkg_path))
    }
  }
  stop("Calibrated model object not found at models/calibrated_model.rds or ../models/calibrated_model.rds. Please run R/calibration.R first.")
}

#' Predict calibrated delay probability for a single flight observation
#' @param new_flight 1-row data frame or named list containing pre-flight features
#' @param explain Logical indicating whether to compute local feature attributions (default TRUE)
#' @return Structured list containing raw prob, calibrated prob, risk category, and key factors
predict_delay_probability <- function(new_flight, explain = TRUE) {
  # 1. Convert list to data frame if necessary
  if (is.list(new_flight) && !is.data.frame(new_flight)) {
    new_flight <- as.data.frame(new_flight, stringsAsFactors = FALSE)
  }
  
  # 2. Strict pre-flight leakage verification
  verify_no_leakage(colnames(new_flight), stop_on_error = TRUE)
  
  # 3. Load calibrated model package
  pkg <- .get_calibrated_model_pkg()
  predictor_cols <- pkg$predictor_cols
  base_model <- pkg$base_model
  iso_model <- pkg$calibration_model
  bg_sample <- pkg$training_background_sample
  
  # Check for missing required features
  missing_features <- setdiff(predictor_cols, colnames(new_flight))
  if (length(missing_features) > 0) {
    stop("Missing required pre-flight features: ", paste(missing_features, collapse = ", "))
  }
  
  # Format input data
  input_df <- new_flight[, predictor_cols, drop = FALSE]
  for (col in predictor_cols) {
    if (is.character(bg_sample[[col]]) || is.factor(bg_sample[[col]])) {
      valid_levels <- if (is.factor(bg_sample[[col]])) levels(bg_sample[[col]]) else unique(as.character(bg_sample[[col]]))
      val_raw <- as.character(input_df[[col]])
      # Case-insensitive match if not exact
      if (!val_raw %in% valid_levels) {
        matched_idx <- which(tolower(valid_levels) == tolower(val_raw))
        if (length(matched_idx) > 0) {
          val_raw <- valid_levels[matched_idx[1]]
        }
      }
      input_df[[col]] <- factor(val_raw, levels = valid_levels)
    } else {
      input_df[[col]] <- as.numeric(input_df[[col]])
    }
  }
  
  # 4. Generate Raw Tree Probability
  raw_prob <- as.numeric(predict(base_model, data = input_df)$predictions[, "1"])
  
  # 5. Apply Isotonic Calibration
  cal_prob <- as.numeric(pmin(pmax(iso_model$step_fun(raw_prob), 0), 1))
  
  # 6. Assign Presentation Risk Category
  risk_category <- case_when(
    cal_prob < 0.15 ~ "Very Low",
    cal_prob < 0.25 ~ "Low",
    cal_prob < 0.40 ~ "Moderate",
    cal_prob < 0.60 ~ "High",
    TRUE            ~ "Very High"
  )
  
  result <- list(
    Flight_Summary = paste0(input_df$Airline, " (", input_df$From, "->", input_df$To, ") @ ", 
                            sprintf("%02d:00", as.integer(input_df$Scheduled_Departure_Hour)), " on ", input_df$DayOfWeek),
    Raw_Probability = round(raw_prob, 4),
    Calibrated_Probability = round(cal_prob, 4),
    Calibrated_Percentage = sprintf("%.1f%%", cal_prob * 100),
    Risk_Category = risk_category,
    Calibration_Method = pkg$calibration_method
  )
  
  # 7. Local Explainability Decomposition
  if (explain) {
    # Baseline average prediction on background
    base_data <- bg_sample[, predictor_cols, drop = FALSE]
    for (col in predictor_cols) {
      if (is.character(base_data[[col]]) || is.factor(base_data[[col]])) {
        base_data[[col]] <- factor(base_data[[col]], levels = levels(input_df[[col]]))
      }
    }
    bg_prob <- mean(predict(base_model, data = base_data)$predictions[, "1"])
    total_delta <- raw_prob - bg_prob
    
    n_sample <- min(60, nrow(base_data))
    sample_indices <- seq_len(n_sample)
    
    contributions <- numeric(length(predictor_cols))
    names(contributions) <- predictor_cols
    
    for (col in predictor_cols) {
      pert_df <- base_data[sample_indices, , drop = FALSE]
      pert_df[[col]] <- input_df[[col]]
      p_pert <- mean(predict(base_model, data = pert_df)$predictions[, "1"])
      contributions[col] <- p_pert - bg_prob
    }
    
    sum_c <- sum(contributions)
    if (abs(sum_c) > 1e-6) contributions <- contributions * (total_delta / sum_c)
    
    attr_df <- data.frame(
      Feature = names(contributions),
      Value = as.character(sapply(predictor_cols, function(c) as.character(input_df[[c]]))),
      Impact_Pct = round(as.numeric(contributions) * 100, 2),
      Direction = ifelse(contributions >= 0, "Pushes Probability UP (+)", "Pushes Probability DOWN (-)"),
      stringsAsFactors = FALSE
    ) %>%
      arrange(desc(abs(Impact_Pct)))
    
    result$Top_Upward_Drivers <- attr_df %>% filter(Impact_Pct > 0) %>% head(3)
    result$Top_Protective_Drivers <- attr_df %>% filter(Impact_Pct < 0) %>% head(3)
  }
  
  return(result)
}

#' Perform counterfactual what-if sensitivity analysis by modifying specific pre-flight variables
#' @param base_flight 1-row data frame of original flight characteristics
#' @param changes Named list of feature modifications (e.g. list(Airline = 'IndiGo', Scheduled_Departure_Hour = 8))
#' @return Comparison list showing base vs modified calibrated probabilities and shift
what_if_probability <- function(base_flight, changes) {
  # Verify changes contain only valid pre-flight features
  verify_no_leakage(names(changes), stop_on_error = TRUE)
  
  # Base prediction
  base_pred <- predict_delay_probability(base_flight, explain = FALSE)
  
  # Modified flight
  modified_flight <- base_flight
  for (feat in names(changes)) {
    if (!feat %in% colnames(modified_flight)) {
      stop("Feature '", feat, "' does not exist in the candidate feature set.")
    }
    modified_flight[[feat]] <- changes[[feat]]
  }
  
  # Modified prediction
  mod_pred <- predict_delay_probability(modified_flight, explain = FALSE)
  
  prob_diff <- mod_pred$Calibrated_Probability - base_pred$Calibrated_Probability
  pct_diff <- (prob_diff / base_pred$Calibrated_Probability) * 100
  
  comparison <- list(
    Base_Flight = base_pred$Flight_Summary,
    Modified_Flight = mod_pred$Flight_Summary,
    Modifications_Applied = changes,
    Base_Calibrated_Probability = base_pred$Calibrated_Probability,
    Modified_Calibrated_Probability = mod_pred$Calibrated_Probability,
    Absolute_Probability_Shift = round(prob_diff, 4),
    Percentage_Change = sprintf("%+.1f%%", pct_diff),
    Directional_Impact = case_when(
      prob_diff > 0.02  ~ "Risk Increased",
      prob_diff < -0.02 ~ "Risk Decreased (Protective)",
      TRUE              ~ "Minimal Change"
    ),
    Base_Risk_Category = base_pred$Risk_Category,
    Modified_Risk_Category = mod_pred$Risk_Category
  )
  
  return(comparison)
}
