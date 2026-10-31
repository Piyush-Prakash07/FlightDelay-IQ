# ==============================================================================
# FlightDelayIQ - Random Forest Classification Module
# Ensemble tree learning using ranger with hyperparameter tuning & variable importance
# ==============================================================================

suppressPackageStartupMessages({
  library(ranger)
  library(dplyr)
})

source("R/models/leakage_control.R")
source("R/models/metrics_helper.R")

#' Prepare dataset for tree-based models (convert strings to factors)
#' @param df Data frame
#' @param predictor_cols Selected candidate features
#' @return Formatted data frame
prep_tree_data <- function(df, predictor_cols) {
  verify_no_leakage(predictor_cols, stop_on_error = TRUE)
  sub_df <- df[, c("Is_Delayed", predictor_cols), drop = FALSE]
  
  for (col in predictor_cols) {
    if (is.character(sub_df[[col]])) {
      sub_df[[col]] <- as.factor(sub_df[[col]])
    }
  }
  sub_df$Is_Delayed <- as.factor(sub_df$Is_Delayed)
  return(sub_df)
}

#' Run Random Forest model with 5-fold CV tuning and test evaluation
#' @param train_df Training data frame
#' @param test_df Held-out test data frame
#' @param cv_folds 5-fold CV splits
#' @param predictor_cols Candidate features
#' @param tune Logical indicating whether to run grid search
#' @return Results list
run_random_forest_model <- function(train_df, test_df, cv_folds, predictor_cols, tune = TRUE) {
  train_tree <- prep_tree_data(train_df, predictor_cols)
  test_tree <- prep_tree_data(test_df, predictor_cols)
  
  p <- length(predictor_cols)
  
  # Hyperparameter Grid
  if (tune) {
    param_grid <- expand.grid(
      num_trees = c(300, 500),
      mtry = unique(pmax(1, pmin(p, c(floor(sqrt(p)), floor(p / 3), floor(p / 2))))),
      min_node_size = c(5, 15, 30),
      stringsAsFactors = FALSE
    )
    
    grid_scores <- numeric(nrow(param_grid))
    
    for (i in seq_len(nrow(param_grid))) {
      ntree <- param_grid$num_trees[i]
      mtry_val <- param_grid$mtry[i]
      node_sz <- param_grid$min_node_size[i]
      
      fold_aucs <- numeric(length(cv_folds))
      for (k in seq_along(cv_folds)) {
        val_idx <- cv_folds[[k]]$val_indices
        train_fold_idx <- cv_folds[[k]]$train_indices
        
        f_train <- train_tree[train_fold_idx, ]
        f_val <- train_tree[val_idx, ]
        
        fit_k <- ranger(
          formula = Is_Delayed ~ .,
          data = f_train,
          num.trees = ntree,
          mtry = mtry_val,
          min.node.size = node_sz,
          probability = TRUE,
          seed = 42 + k
        )
        
        preds_k <- predict(fit_k, data = f_val)$predictions[, "1"]
        m_k <- compute_metrics(as.numeric(as.character(f_val$Is_Delayed)), preds_k)
        fold_aucs[k] <- m_k["ROC_AUC"]
      }
      grid_scores[i] <- mean(fold_aucs)
    }
    
    best_idx <- which.max(grid_scores)
    best_params <- param_grid[best_idx, ]
    message("[RF TUNING] Best CV ROC-AUC: ", round(grid_scores[best_idx], 4),
            " (trees = ", best_params$num_trees, ", mtry = ", best_params$mtry, 
            ", min.node.size = ", best_params$min_node_size, ")")
  } else {
    best_params <- list(num_trees = 500, mtry = floor(sqrt(p)), min_node_size = 10)
  }
  
  # Final CV evaluation using best parameters
  cv_metrics_list <- list()
  for (k in seq_along(cv_folds)) {
    val_idx <- cv_folds[[k]]$val_indices
    train_fold_idx <- cv_folds[[k]]$train_indices
    
    f_train <- train_tree[train_fold_idx, ]
    f_val <- train_tree[val_idx, ]
    
    fit_k <- ranger(
      formula = Is_Delayed ~ .,
      data = f_train,
      num.trees = best_params$num_trees,
      mtry = best_params$mtry,
      min.node.size = best_params$min_node_size,
      probability = TRUE,
      seed = 42 + k
    )
    
    preds_k <- predict(fit_k, data = f_val)$predictions[, "1"]
    cv_metrics_list[[k]] <- compute_metrics(as.numeric(as.character(f_val$Is_Delayed)), preds_k)
  }
  
  cv_metrics_df <- do.call(rbind, cv_metrics_list)
  mean_cv_metrics <- colMeans(cv_metrics_df)
  
  # Fit final model on full training set with importance
  final_rf <- ranger(
    formula = Is_Delayed ~ .,
    data = train_tree,
    num.trees = best_params$num_trees,
    mtry = best_params$mtry,
    min.node.size = best_params$min_node_size,
    importance = "impurity",
    probability = TRUE,
    seed = 42
  )
  
  # Extract importance
  imp_raw <- importance(final_rf)
  imp_df <- data.frame(
    Feature = names(imp_raw),
    Gini_Importance = as.numeric(imp_raw),
    stringsAsFactors = FALSE
  ) %>%
    mutate(Relative_Importance = round((Gini_Importance / max(Gini_Importance)) * 100, 2)) %>%
    arrange(desc(Gini_Importance))
  
  dir.create("reports/modeling", recursive = TRUE, showWarnings = FALSE)
  write.csv(imp_df, "reports/modeling/random_forest_importance.csv", row.names = FALSE)
  
  # Out-of-sample Test Evaluation
  test_preds_prob <- predict(final_rf, data = test_tree)$predictions[, "1"]
  test_actual <- as.numeric(as.character(test_tree$Is_Delayed))
  test_metrics <- compute_metrics(test_actual, test_preds_prob)
  
  predictions_df <- data.frame(
    Flight_Index = seq_len(nrow(test_df)),
    Actual_Outcome = test_actual,
    Predicted_Class = as.numeric(test_preds_prob >= 0.5),
    Predicted_Delay_Probability = round(test_preds_prob, 4)
  )
  
  dir.create("reports/modeling/predictions", recursive = TRUE, showWarnings = FALSE)
  write.csv(predictions_df, "reports/modeling/predictions/random_forest_predictions.csv", row.names = FALSE)
  
  saveRDS(list(model = final_rf, best_params = best_params, predictor_cols = predictor_cols), "models/random_forest_model.rds")
  
  message("[RANDOM FOREST COMPLETED] Test ROC-AUC: ", test_metrics["ROC_AUC"], 
          ", Brier Score: ", test_metrics["Brier_Score"], 
          ", Accuracy: ", test_metrics["Accuracy"])
  
  return(list(
    model = final_rf,
    best_params = best_params,
    importance = imp_df,
    cv_metrics = mean_cv_metrics,
    test_metrics = test_metrics,
    predictions = predictions_df
  ))
}
