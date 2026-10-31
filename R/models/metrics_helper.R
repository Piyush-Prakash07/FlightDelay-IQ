# ==============================================================================
# FlightDelayIQ - Metrics Calculation Helper Module
# Standardized metric computation for classification & probability assessment
# ==============================================================================

suppressPackageStartupMessages({
  library(pROC)
})

#' Calculate full suite of classification and probability metrics
#' @param actual Integer/Numeric vector of true binary outcomes (0 or 1)
#' @param prob Numeric vector of predicted probabilities for class 1
#' @param threshold Decision threshold for binary classification (default 0.5)
#' @return Named numeric vector of metrics
compute_metrics <- function(actual, prob, threshold = 0.5) {
  actual <- as.numeric(actual)
  prob <- as.numeric(prob)
  prob <- pmin(pmax(prob, 1e-15), 1 - 1e-15) # numerical stability
  
  pred_class <- as.numeric(prob >= threshold)
  
  tp <- sum(actual == 1 & pred_class == 1)
  tn <- sum(actual == 0 & pred_class == 0)
  fp <- sum(actual == 0 & pred_class == 1)
  fn <- sum(actual == 1 & pred_class == 0)
  
  total <- length(actual)
  accuracy <- (tp + tn) / total
  sensitivity <- if ((tp + fn) > 0) tp / (tp + fn) else 0 # Recall
  specificity <- if ((tn + fp) > 0) tn / (tn + fp) else 0
  precision <- if ((tp + fp) > 0) tp / (tp + fp) else 0
  f1 <- if ((precision + sensitivity) > 0) 2 * (precision * sensitivity) / (precision + sensitivity) else 0
  
  # Brier Score = mean squared probability error
  brier <- mean((prob - actual)^2)
  
  # ROC-AUC
  roc_obj <- tryCatch({
    pROC::roc(actual, prob, levels = c(0, 1), direction = "<", quiet = TRUE)
  }, error = function(e) NULL)
  
  auc_val <- if (!is.null(roc_obj)) as.numeric(pROC::auc(roc_obj)) else 0.5
  
  return(c(
    ROC_AUC = round(auc_val, 4),
    Brier_Score = round(brier, 4),
    Accuracy = round(accuracy, 4),
    Sensitivity = round(sensitivity, 4),
    Specificity = round(specificity, 4),
    Precision = round(precision, 4),
    Recall = round(sensitivity, 4),
    F1 = round(f1, 4)
  ))
}
