# ==============================================================================
# FlightDelayIQ - Baseline Model Module
# Majority class & empirical prior delay probability baseline
# ==============================================================================

source("R/models/metrics_helper.R")

#' Run baseline model cross-validation and test set evaluation
#' @param train_df Training data frame
#' @param test_df Held-out test data frame
#' @param cv_folds Stratified CV fold splits
#' @return List with cv_metrics, test_metrics, predictions, and model object
run_baseline_model <- function(train_df, test_df, cv_folds) {
  # Empirical delay rate on full training set
  p_train <- mean(train_df$Is_Delayed)
  
  # Cross-validation
  cv_metrics_list <- list()
  for (k in seq_along(cv_folds)) {
    val_idx <- cv_folds[[k]]$val_indices
    train_fold_idx <- cv_folds[[k]]$train_indices
    
    p_fold <- mean(train_df$Is_Delayed[train_fold_idx])
    val_actual <- train_df$Is_Delayed[val_idx]
    val_prob <- rep(p_fold, length(val_idx))
    
    cv_metrics_list[[k]] <- compute_metrics(val_actual, val_prob)
  }
  
  cv_metrics_df <- do.call(rbind, cv_metrics_list)
  mean_cv_metrics <- colMeans(cv_metrics_df)
  
  # Test set evaluation
  test_actual <- test_df$Is_Delayed
  test_prob <- rep(p_train, length(test_actual))
  test_metrics <- compute_metrics(test_actual, test_prob)
  
  # Baseline predictions data frame
  predictions_df <- data.frame(
    Flight_Index = seq_len(nrow(test_df)),
    Actual_Outcome = test_actual,
    Predicted_Class = as.numeric(test_prob >= 0.5),
    Predicted_Delay_Probability = round(test_prob, 4)
  )
  
  dir.create("reports/modeling/predictions", recursive = TRUE, showWarnings = FALSE)
  write.csv(predictions_df, "reports/modeling/predictions/baseline_predictions.csv", row.names = FALSE)
  
  baseline_model <- list(
    model_type = "Baseline Empirical Probability",
    prior_probability = p_train,
    mean_cv_metrics = mean_cv_metrics,
    test_metrics = test_metrics
  )
  
  saveRDS(baseline_model, "models/baseline_model.rds")
  message("[BASELINE MODEL EVALUATED] Test ROC-AUC: ", test_metrics["ROC_AUC"], 
          ", Brier Score: ", test_metrics["Brier_Score"], 
          ", Accuracy: ", test_metrics["Accuracy"])
  
  return(list(
    model = baseline_model,
    cv_metrics = mean_cv_metrics,
    test_metrics = test_metrics,
    predictions = predictions_df
  ))
}
