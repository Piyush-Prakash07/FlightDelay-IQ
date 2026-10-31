# ==============================================================================
# FlightDelayIQ - Logistic Regression Model Module
# Multi-feature binomial generalized linear model with odds ratios and standard errors
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
})

source("R/models/leakage_control.R")
source("R/models/metrics_helper.R")

#' Build formula and design matrices for Logistic Regression
#' @param train_df Training data frame
#' @param test_df Test data frame
#' @param predictor_cols Vector of predictor column names
#' @return List with formatted train and test data frames / formulas
prep_logistic_data <- function(train_df, test_df, predictor_cols) {
  # Strict leakage validation
  verify_no_leakage(predictor_cols, stop_on_error = TRUE)
  
  # Select columns
  train_sub <- as.data.frame(train_df)[, c("Is_Delayed", predictor_cols), drop = FALSE]
  test_sub <- as.data.frame(test_df)[, c("Is_Delayed", predictor_cols), drop = FALSE]
  
  # Identify categorical vs numeric
  cat_cols <- predictor_cols[sapply(train_sub[, predictor_cols, drop = FALSE], function(x) is.character(x) || is.factor(x))]
  num_cols <- setdiff(predictor_cols, cat_cols)
  
  # Convert categoricals to factors with consistent levels
  for (col in cat_cols) {
    train_sub[[col]] <- as.factor(train_sub[[col]])
    test_sub[[col]] <- factor(test_sub[[col]], levels = levels(train_sub[[col]]))
  }
  
  # Scale numeric predictors based strictly on training set statistics
  train_scaled <- train_sub
  test_scaled <- test_sub
  
  num_stats <- list()
  for (col in num_cols) {
    mu <- mean(train_sub[[col]], na.rm = TRUE)
    sigma <- sd(train_sub[[col]], na.rm = TRUE)
    if (is.na(sigma) || sigma == 0) sigma <- 1
    
    train_scaled[[col]] <- (train_sub[[col]] - mu) / sigma
    test_scaled[[col]] <- (test_sub[[col]] - mu) / sigma
    num_stats[[col]] <- list(mean = mu, sd = sigma)
  }
  
  return(list(
    train_scaled = train_scaled,
    test_scaled = test_scaled,
    cat_cols = cat_cols,
    num_cols = num_cols,
    num_stats = num_stats
  ))
}

#' Fit Logistic Regression, extract coefficients, and evaluate on CV and test set
#' @param train_df Training dataset
#' @param test_df Test dataset
#' @param cv_folds 5-fold CV splits
#' @param predictor_cols Selected predictors
#' @return Model results list
run_logistic_model <- function(train_df, test_df, cv_folds, predictor_cols) {
  prep <- prep_logistic_data(train_df, test_df, predictor_cols)
  train_scaled <- prep$train_scaled
  test_scaled <- prep$test_scaled
  
  formula_str <- paste("Is_Delayed ~", paste(predictor_cols, collapse = " + "))
  model_formula <- as.formula(formula_str)
  
  # Cross-validation
  cv_metrics_list <- list()
  for (k in seq_along(cv_folds)) {
    val_idx <- cv_folds[[k]]$val_indices
    train_fold_idx <- cv_folds[[k]]$train_indices
    
    fold_train <- as.data.frame(train_df)[train_fold_idx, , drop = FALSE]
    fold_val <- as.data.frame(train_df)[val_idx, , drop = FALSE]
    
    fold_prep <- prep_logistic_data(fold_train, fold_val, predictor_cols)
    
    fit_k <- glm(model_formula, data = fold_prep$train_scaled, family = binomial(link = "logit"))
    
    val_prob <- predict(fit_k, newdata = fold_prep$test_scaled, type = "response")
    val_actual <- fold_val$Is_Delayed
    
    cv_metrics_list[[k]] <- compute_metrics(val_actual, val_prob)
  }
  
  cv_metrics_df <- do.call(rbind, cv_metrics_list)
  mean_cv_metrics <- colMeans(cv_metrics_df)
  
  # Fit full training model
  final_glm <- glm(model_formula, data = train_scaled, family = binomial(link = "logit"))
  
  # Extract coefficients, p-values, odds ratios, Wald 95% CIs
  coef_summary <- summary(final_glm)$coefficients
  
  estimates <- coef_summary[, "Estimate"]
  se <- coef_summary[, "Std. Error"]
  ci_lower <- estimates - 1.96 * se
  ci_upper <- estimates + 1.96 * se
  
  coef_df <- data.frame(
    Term = rownames(coef_summary),
    Estimate = round(estimates, 4),
    Std_Error = round(se, 4),
    Z_Value = round(coef_summary[, "z value"], 4),
    P_Value = coef_summary[, "Pr(>|z|)"],
    Odds_Ratio = round(exp(estimates), 4),
    OR_CI_Lower = round(exp(ci_lower), 4),
    OR_CI_Upper = round(exp(ci_upper), 4),
    stringsAsFactors = FALSE
  )
  coef_df$P_Value_Formatted <- ifelse(coef_df$P_Value < 0.001, "<0.001", sprintf("%.4f", coef_df$P_Value))
  coef_df$Significance <- case_when(
    coef_df$P_Value < 0.001 ~ "***",
    coef_df$P_Value < 0.01  ~ "**",
    coef_df$P_Value < 0.05  ~ "*",
    coef_df$P_Value < 0.1   ~ ".",
    TRUE                    ~ "ns"
  )
  
  dir.create("reports/modeling", recursive = TRUE, showWarnings = FALSE)
  write.csv(coef_df, "reports/modeling/logistic_coefficients.csv", row.names = FALSE)
  
  # Out-of-sample Test Evaluation
  test_prob <- predict(final_glm, newdata = test_scaled, type = "response")
  test_actual <- test_df$Is_Delayed
  test_metrics <- compute_metrics(test_actual, test_prob)
  
  predictions_df <- data.frame(
    Flight_Index = seq_len(nrow(test_df)),
    Actual_Outcome = test_actual,
    Predicted_Class = as.numeric(test_prob >= 0.5),
    Predicted_Delay_Probability = round(test_prob, 4)
  )
  
  dir.create("reports/modeling/predictions", recursive = TRUE, showWarnings = FALSE)
  write.csv(predictions_df, "reports/modeling/predictions/logistic_predictions.csv", row.names = FALSE)
  
  saveRDS(list(model = final_glm, prep = prep, formula = model_formula), "models/logistic_model.rds")
  
  message("[LOGISTIC REGRESSION COMPLETED] Test ROC-AUC: ", test_metrics["ROC_AUC"], 
          ", Brier Score: ", test_metrics["Brier_Score"], 
          ", Accuracy: ", test_metrics["Accuracy"])
  
  return(list(
    model = final_glm,
    coefficients = coef_df,
    cv_metrics = mean_cv_metrics,
    test_metrics = test_metrics,
    predictions = predictions_df,
    prep = prep
  ))
}
