# ==============================================================================
# FlightDelayIQ - XGBoost Gradient Boosting Classification Module
# Gradient boosted decision trees with CV hyperparameter tuning & feature gain analysis
# ==============================================================================

suppressPackageStartupMessages({
  library(xgboost)
  library(Matrix)
  library(dplyr)
})

source("R/models/leakage_control.R")
source("R/models/metrics_helper.R")

#' Prepare design matrix for XGBoost (one-hot encoding)
#' @param train_df Training dataset
#' @param test_df Testing dataset
#' @param predictor_cols Selected candidate features
#' @return List containing dtrain, dtest, matrix feature names, etc.
prep_xgb_matrices <- function(train_df, test_df, predictor_cols) {
  verify_no_leakage(predictor_cols, stop_on_error = TRUE)
  
  train_sub <- train_df[, predictor_cols, drop = FALSE]
  test_sub <- test_df[, predictor_cols, drop = FALSE]
  
  # Ensure character variables are factors
  for (col in predictor_cols) {
    if (is.character(train_sub[[col]])) {
      train_sub[[col]] <- as.factor(train_sub[[col]])
      test_sub[[col]] <- factor(test_sub[[col]], levels = levels(train_sub[[col]]))
    }
  }
  
  # Create formula for one-hot encoding
  f <- as.formula(paste("~ . - 1"))
  
  # Sparse design matrix
  X_train <- sparse.model.matrix(f, data = train_sub)
  X_test <- sparse.model.matrix(f, data = test_sub)
  
  y_train <- as.numeric(train_df$Is_Delayed)
  y_test <- as.numeric(test_df$Is_Delayed)
  
  dtrain <- xgb.DMatrix(data = X_train, label = y_train)
  dtest <- xgb.DMatrix(data = X_test, label = y_test)
  
  return(list(
    X_train = X_train,
    X_test = X_test,
    y_train = y_train,
    y_test = y_test,
    dtrain = dtrain,
    dtest = dtest,
    feature_names = colnames(X_train)
  ))
}

#' Run XGBoost model with CV tuning and test evaluation
#' @param train_df Training data frame
#' @param test_df Held-out test data frame
#' @param cv_folds 5-fold CV splits
#' @param predictor_cols Candidate features
#' @param tune Logical indicating whether to run grid search
#' @return Results list
run_xgboost_model <- function(train_df, test_df, cv_folds, predictor_cols, tune = TRUE) {
  prep <- prep_xgb_matrices(train_df, test_df, predictor_cols)
  
  if (tune) {
    param_grid <- expand.grid(
      max_depth = c(3, 5, 7),
      eta = c(0.03, 0.1),
      subsample = c(0.8),
      colsample_bytree = c(0.8),
      min_child_weight = c(1, 3),
      nrounds = c(100, 200),
      stringsAsFactors = FALSE
    )
    
    grid_scores <- numeric(nrow(param_grid))
    
    for (i in seq_len(nrow(param_grid))) {
      p_row <- param_grid[i, ]
      params_i <- list(
        objective = "binary:logistic",
        eval_metric = "auc",
        max_depth = p_row$max_depth,
        eta = p_row$eta,
        subsample = p_row$subsample,
        colsample_bytree = p_row$colsample_bytree,
        min_child_weight = p_row$min_child_weight,
        nthread = 2
      )
      
      fold_aucs <- numeric(length(cv_folds))
      for (k in seq_along(cv_folds)) {
        val_idx <- cv_folds[[k]]$val_indices
        train_fold_idx <- cv_folds[[k]]$train_indices
        
        d_tr_k <- xgb.DMatrix(data = prep$X_train[train_fold_idx, ], label = prep$y_train[train_fold_idx])
        d_val_k <- xgb.DMatrix(data = prep$X_train[val_idx, ], label = prep$y_train[val_idx])
        
        fit_k <- xgb.train(
          params = params_i,
          data = d_tr_k,
          nrounds = p_row$nrounds,
          verbose = 0
        )
        
        preds_k <- predict(fit_k, d_val_k)
        m_k <- compute_metrics(prep$y_train[val_idx], preds_k)
        fold_aucs[k] <- m_k["ROC_AUC"]
      }
      grid_scores[i] <- mean(fold_aucs)
    }
    
    best_idx <- which.max(grid_scores)
    best_params <- param_grid[best_idx, ]
    message("[XGB TUNING] Best CV ROC-AUC: ", round(grid_scores[best_idx], 4),
            " (depth = ", best_params$max_depth, ", eta = ", best_params$eta, 
            ", nrounds = ", best_params$nrounds, ", min_child_weight = ", best_params$min_child_weight, ")")
  } else {
    best_params <- list(max_depth = 5, eta = 0.05, subsample = 0.8, colsample_bytree = 0.8, min_child_weight = 3, nrounds = 150)
  }
  
  final_params <- list(
    objective = "binary:logistic",
    eval_metric = "auc",
    max_depth = best_params$max_depth,
    eta = best_params$eta,
    subsample = best_params$subsample,
    colsample_bytree = best_params$colsample_bytree,
    min_child_weight = best_params$min_child_weight,
    nthread = 2
  )
  
  # Final CV evaluation with best hyperparameters
  cv_metrics_list <- list()
  for (k in seq_along(cv_folds)) {
    val_idx <- cv_folds[[k]]$val_indices
    train_fold_idx <- cv_folds[[k]]$train_indices
    
    d_tr_k <- xgb.DMatrix(data = prep$X_train[train_fold_idx, ], label = prep$y_train[train_fold_idx])
    d_val_k <- xgb.DMatrix(data = prep$X_train[val_idx, ], label = prep$y_train[val_idx])
    
    fit_k <- xgb.train(
      params = final_params,
      data = d_tr_k,
      nrounds = best_params$nrounds,
      verbose = 0
    )
    
    preds_k <- predict(fit_k, d_val_k)
    cv_metrics_list[[k]] <- compute_metrics(prep$y_train[val_idx], preds_k)
  }
  
  cv_metrics_df <- do.call(rbind, cv_metrics_list)
  mean_cv_metrics <- colMeans(cv_metrics_df)
  
  # Fit final model on full training set
  final_xgb <- xgb.train(
    params = final_params,
    data = prep$dtrain,
    nrounds = best_params$nrounds,
    verbose = 0
  )
  
  # Extract feature importance
  imp_raw <- xgb.importance(feature_names = prep$feature_names, model = final_xgb)
  imp_df <- as.data.frame(imp_raw) %>%
    mutate(
      Gain_Pct = round(Gain * 100, 2),
      Cover_Pct = round(Cover * 100, 2),
      Frequency_Pct = round(Frequency * 100, 2)
    )
  
  dir.create("reports/modeling", recursive = TRUE, showWarnings = FALSE)
  write.csv(imp_df, "reports/modeling/xgboost_importance.csv", row.names = FALSE)
  
  # Out-of-sample Test Evaluation
  test_preds_prob <- predict(final_xgb, prep$dtest)
  test_actual <- prep$y_test
  test_metrics <- compute_metrics(test_actual, test_preds_prob)
  
  predictions_df <- data.frame(
    Flight_Index = seq_len(nrow(test_df)),
    Actual_Outcome = test_actual,
    Predicted_Class = as.numeric(test_preds_prob >= 0.5),
    Predicted_Delay_Probability = round(test_preds_prob, 4)
  )
  
  dir.create("reports/modeling/predictions", recursive = TRUE, showWarnings = FALSE)
  write.csv(predictions_df, "reports/modeling/predictions/xgboost_predictions.csv", row.names = FALSE)
  
  saveRDS(list(model = final_xgb, best_params = best_params, prep = prep, predictor_cols = predictor_cols), "models/xgboost_model.rds")
  
  message("[XGBOOST COMPLETED] Test ROC-AUC: ", test_metrics["ROC_AUC"], 
          ", Brier Score: ", test_metrics["Brier_Score"], 
          ", Accuracy: ", test_metrics["Accuracy"])
  
  return(list(
    model = final_xgb,
    best_params = best_params,
    importance = imp_df,
    cv_metrics = mean_cv_metrics,
    test_metrics = test_metrics,
    predictions = predictions_df
  ))
}
