# ==============================================================================
# FlightDelayIQ - Feature Ablation & Selection Curve Module
# Systematic incremental evaluation of feature blocks and feature cardinality curves
# ==============================================================================

suppressPackageStartupMessages({
  library(ranger)
  library(dplyr)
})

source("R/models/leakage_control.R")
source("R/models/metrics_helper.R")
source("R/models/random_forest_model.R")

#' Run feature ablation study across 5 defined feature groups
#' @param train_df Training data frame
#' @param test_df Held-out test data frame
#' @param cv_folds 5-fold CV splits
#' @return Data frame of ablation metrics
run_feature_ablation <- function(train_df, test_df, cv_folds) {
  # Define the 5 cumulative ablation feature sets
  set_A <- c("Airline", "From", "To", "Route", "Distance")
  set_B <- c(set_A, "Month", "DayOfWeek", "Is_Weekend", "Scheduled_Departure_Hour", 
             "Departure_Time_Slot", "Scheduled_Duration_Minutes")
  set_C <- c(set_B, "Passenger.Load.Factor", "Airline.Rating", "Airport.Rating", 
             "Market.Share", "OTP.Index")
  set_D <- c(set_C, "weather__hourly__windspeedKmph", "weather__hourly__weatherDesc__value", 
             "weather__hourly__precipMM", "weather__hourly__humidity", 
             "weather__hourly__visibility", "weather__hourly__pressure", 
             "weather__hourly__cloudcover", "Rain_Flag", "Heavy_Rain_Flag", 
             "Low_Visibility_Flag", "High_Wind_Flag", "Adverse_Weather_Flag")
  set_E <- c(set_D, "Day", "Season", "Scheduled_Departure_Minutes", "Scheduled_Arrival_Hour")
  
  feature_groups <- list(
    "Model A: Basic Flight Features" = set_A,
    "Model B: + Temporal Features" = set_B,
    "Model C: + Operational Features" = set_C,
    "Model D: + Weather Features" = set_D,
    "Model E: Full Candidate Set" = set_E
  )
  
  ablation_results <- list()
  
  for (grp_name in names(feature_groups)) {
    cols <- feature_groups[[grp_name]]
    verify_no_leakage(cols, stop_on_error = TRUE)
    
    message("[ABLATION EXPERIMENT] Training ", grp_name, " (", length(cols), " features)...")
    
    # Run Random Forest on this feature subset with fixed standard parameters for fair comparison
    train_tree <- prep_tree_data(train_df, cols)
    test_tree <- prep_tree_data(test_df, cols)
    
    p <- length(cols)
    mtry_val <- max(1, floor(sqrt(p)))
    
    # CV evaluation
    cv_metrics_list <- list()
    for (k in seq_along(cv_folds)) {
      val_idx <- cv_folds[[k]]$val_indices
      train_fold_idx <- cv_folds[[k]]$train_indices
      
      f_train <- train_tree[train_fold_idx, ]
      f_val <- train_tree[val_idx, ]
      
      fit_k <- ranger(
        formula = Is_Delayed ~ .,
        data = f_train,
        num.trees = 300,
        mtry = mtry_val,
        min.node.size = 10,
        probability = TRUE,
        seed = 42 + k
      )
      
      preds_k <- predict(fit_k, data = f_val)$predictions[, "1"]
      cv_metrics_list[[k]] <- compute_metrics(as.numeric(as.character(f_val$Is_Delayed)), preds_k)
    }
    
    cv_metrics_df <- do.call(rbind, cv_metrics_list)
    mean_cv <- colMeans(cv_metrics_df)
    
    # Full train fit & test evaluation
    fit_full <- ranger(
      formula = Is_Delayed ~ .,
      data = train_tree,
      num.trees = 300,
      mtry = mtry_val,
      min.node.size = 10,
      probability = TRUE,
      seed = 42
    )
    
    test_preds <- predict(fit_full, data = test_tree)$predictions[, "1"]
    test_metrics <- compute_metrics(as.numeric(as.character(test_tree$Is_Delayed)), test_preds)
    
    ablation_results[[grp_name]] <- data.frame(
      Model_Configuration = grp_name,
      Num_Features = length(cols),
      CV_ROC_AUC = round(mean_cv["ROC_AUC"], 4),
      CV_Brier_Score = round(mean_cv["Brier_Score"], 4),
      CV_Accuracy = round(mean_cv["Accuracy"], 4),
      Test_ROC_AUC = round(test_metrics["ROC_AUC"], 4),
      Test_Brier_Score = round(test_metrics["Brier_Score"], 4),
      Test_Accuracy = round(test_metrics["Accuracy"], 4),
      stringsAsFactors = FALSE
    )
  }
  
  res_df <- do.call(rbind, ablation_results)
  dir.create("reports/modeling", recursive = TRUE, showWarnings = FALSE)
  write.csv(res_df, "reports/modeling/feature_ablation_results.csv", row.names = FALSE)
  message("[ABLATION STUDY COMPLETED] Saved results table.")
  
  return(res_df)
}

#' Run feature selection curve across top N features
#' @param train_df Training data frame
#' @param test_df Test data frame
#' @param cv_folds CV splits
#' @param ranked_features Vector of candidate feature names sorted by importance
#' @return Data frame of metrics for top k feature subsets
run_feature_selection_curve <- function(train_df, test_df, cv_folds, ranked_features) {
  k_steps <- c(5, 10, 15, 20, 25, length(ranked_features))
  k_steps <- sort(unique(pmin(k_steps, length(ranked_features))))
  
  curve_results <- list()
  
  for (k in k_steps) {
    top_cols <- ranked_features[seq_len(k)]
    verify_no_leakage(top_cols, stop_on_error = TRUE)
    
    train_tree <- prep_tree_data(train_df, top_cols)
    test_tree <- prep_tree_data(test_df, top_cols)
    
    mtry_val <- max(1, floor(sqrt(k)))
    
    # CV
    cv_metrics_list <- list()
    for (f_idx in seq_along(cv_folds)) {
      val_idx <- cv_folds[[f_idx]]$val_indices
      train_fold_idx <- cv_folds[[f_idx]]$train_indices
      
      fit_k <- ranger(
        formula = Is_Delayed ~ .,
        data = train_tree[train_fold_idx, ],
        num.trees = 300,
        mtry = mtry_val,
        min.node.size = 10,
        probability = TRUE,
        seed = 42 + f_idx
      )
      
      preds_k <- predict(fit_k, data = train_tree[val_idx, ])$predictions[, "1"]
      cv_metrics_list[[f_idx]] <- compute_metrics(as.numeric(as.character(train_tree$Is_Delayed[val_idx])), preds_k)
    }
    
    mean_cv <- colMeans(do.call(rbind, cv_metrics_list))
    
    # Test
    fit_full <- ranger(
      formula = Is_Delayed ~ .,
      data = train_tree,
      num.trees = 300,
      mtry = mtry_val,
      min.node.size = 10,
      probability = TRUE,
      seed = 42
    )
    test_preds <- predict(fit_full, data = test_tree)$predictions[, "1"]
    test_metrics <- compute_metrics(as.numeric(as.character(test_tree$Is_Delayed)), test_preds)
    
    curve_results[[as.character(k)]] <- data.frame(
      K_Features = k,
      CV_ROC_AUC = round(mean_cv["ROC_AUC"], 4),
      CV_Brier_Score = round(mean_cv["Brier_Score"], 4),
      CV_Accuracy = round(mean_cv["Accuracy"], 4),
      Test_ROC_AUC = round(test_metrics["ROC_AUC"], 4),
      Test_Brier_Score = round(test_metrics["Brier_Score"], 4),
      Test_Accuracy = round(test_metrics["Accuracy"], 4),
      stringsAsFactors = FALSE
    )
  }
  
  curve_df <- do.call(rbind, curve_results)
  return(curve_df)
}
