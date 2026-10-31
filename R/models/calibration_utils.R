# ==============================================================================
# FlightDelayIQ - Calibration Utilities Module
# Calibration fitting (Platt Scaling, Isotonic Regression), ECE/MCE metrics,
# reliability diagram data generation, and calibration curves.
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(ggplot2)
})

#' Compute comprehensive probability calibration metrics
#' @param actual Binary 0/1 outcome vector
#' @param prob Predicted probability vector in [0, 1]
#' @param n_bins Number of equal-width probability bins (default 10)
#' @return Named numeric vector of calibration metrics
compute_calibration_metrics <- function(actual, prob, n_bins = 10) {
  actual <- as.numeric(actual)
  prob <- as.numeric(prob)
  prob <- pmin(pmax(prob, 1e-15), 1 - 1e-15)
  n <- length(actual)
  
  # 1. Brier Score
  brier <- mean((prob - actual)^2)
  
  # 2. Log Loss (Binary Cross Entropy)
  log_loss <- -mean(actual * log(prob) + (1 - actual) * log(1 - prob))
  
  # 3. Binning for ECE and MCE
  bin_breaks <- seq(0, 1, length.out = n_bins + 1)
  bin_ids <- cut(prob, breaks = bin_breaks, include.lowest = TRUE, labels = FALSE)
  
  bin_df <- data.frame(actual = actual, prob = prob, bin = bin_ids) %>%
    group_by(bin) %>%
    summarise(
      count = n(),
      mean_prob = mean(prob),
      obs_rate = mean(actual),
      .groups = "drop"
    ) %>%
    mutate(
      abs_diff = abs(obs_rate - mean_prob),
      weighted_diff = (count / n) * abs_diff
    )
  
  ece <- sum(bin_df$weighted_diff)
  mce <- max(bin_df$abs_diff)
  
  # 4. Calibration Slope and Intercept
  # Using logistic calibration model: logit(actual) ~ logit(prob)
  logit_p <- qlogis(prob)
  
  cal_fit <- tryCatch({
    glm(actual ~ logit_p, family = binomial(link = "logit"))
  }, error = function(e) NULL)
  
  if (!is.null(cal_fit)) {
    cal_intercept <- coef(cal_fit)[1]
    cal_slope <- coef(cal_fit)[2]
  } else {
    cal_intercept <- NA
    cal_slope <- NA
  }
  
  # 5. ROC-AUC for discrimination preservation
  roc_obj <- tryCatch({
    pROC::roc(actual, prob, quiet = TRUE)
  }, error = function(e) NULL)
  auc_val <- if (!is.null(roc_obj)) as.numeric(pROC::auc(roc_obj)) else 0.5
  
  return(c(
    ROC_AUC = round(auc_val, 4),
    Brier_Score = round(brier, 4),
    Log_Loss = round(log_loss, 4),
    ECE = round(ece, 4),
    MCE = round(mce, 4),
    Cal_Intercept = round(as.numeric(cal_intercept), 4),
    Cal_Slope = round(as.numeric(cal_slope), 4)
  ))
}

#' Generate bin statistics for Reliability Diagrams
#' @param actual Binary 0/1 outcomes
#' @param prob Predicted probabilities
#' @param model_name Label for the model
#' @param n_bins Number of bins
#' @return Data frame of bin statistics
get_reliability_bins <- function(actual, prob, model_name, n_bins = 10) {
  actual <- as.numeric(actual)
  prob <- as.numeric(prob)
  prob <- pmin(pmax(prob, 1e-15), 1 - 1e-15)
  n <- length(actual)
  
  bin_breaks <- seq(0, 1, length.out = n_bins + 1)
  bin_labels <- sprintf("%.1f-%.1f", bin_breaks[-length(bin_breaks)], bin_breaks[-1])
  bin_ids <- cut(prob, breaks = bin_breaks, include.lowest = TRUE, labels = FALSE)
  
  bin_df <- data.frame(actual = actual, prob = prob, bin = bin_ids) %>%
    group_by(bin) %>%
    summarise(
      Count = n(),
      Mean_Predicted = mean(prob),
      Observed_Frequency = mean(actual),
      .groups = "drop"
    ) %>%
    mutate(
      Model = model_name,
      Bin_Label = bin_labels[bin],
      Bin_Midpoint = (bin_breaks[bin] + bin_breaks[bin + 1]) / 2,
      Weight = Count / n
    )
  
  return(bin_df)
}

#' Fit Platt Scaling calibration model on out-of-fold predictions
#' @param oof_actual Ground truth vector
#' @param oof_prob Out-of-fold uncalibrated probabilities
#' @return Fitted Platt scaling model object
fit_platt_scaler <- function(oof_actual, oof_prob) {
  oof_prob <- pmin(pmax(oof_prob, 1e-12), 1 - 1e-12)
  logit_p <- qlogis(oof_prob)
  df_cal <- data.frame(actual = as.numeric(oof_actual), logit_p = logit_p)
  platt_glm <- glm(actual ~ logit_p, data = df_cal, family = binomial(link = "logit"))
  
  scaler <- list(
    method = "Platt Scaling",
    model = platt_glm,
    coef_a = coef(platt_glm)["logit_p"],
    coef_b = coef(platt_glm)["(Intercept)"]
  )
  return(scaler)
}

#' Apply Platt Scaling to new probabilities
#' @param platt_scaler Fitted Platt scaler
#' @param prob New probabilities
#' @return Calibrated probabilities
predict_platt <- function(platt_scaler, prob) {
  prob <- pmin(pmax(prob, 1e-12), 1 - 1e-12)
  logit_p <- qlogis(prob)
  cal_prob <- predict(platt_scaler$model, newdata = data.frame(logit_p = logit_p), type = "response")
  return(as.numeric(pmin(pmax(cal_prob, 0), 1)))
}

#' Fit Isotonic Regression calibration model on out-of-fold predictions
#' @param oof_actual Ground truth vector
#' @param oof_prob Out-of-fold uncalibrated probabilities
#' @return Fitted Isotonic regression object
fit_isotonic_regressor <- function(oof_actual, oof_prob) {
  oof_prob <- pmin(pmax(oof_prob, 1e-12), 1 - 1e-12)
  ord <- order(oof_prob)
  x_sorted <- oof_prob[ord]
  y_sorted <- as.numeric(oof_actual)[ord]
  
  iso_fit <- isoreg(x = x_sorted, y = y_sorted)
  
  # Create step function interpolator with bounded extrapolation
  step_fun <- approxfun(iso_fit$x, iso_fit$yf, method = "linear", rule = 2, ties = "ordered")
  
  iso_model <- list(
    method = "Isotonic Regression",
    iso_fit = iso_fit,
    step_fun = step_fun
  )
  return(iso_model)
}

#' Apply Isotonic Regression to new probabilities
#' @param iso_model Fitted isotonic model
#' @param prob New probabilities
#' @return Calibrated probabilities
predict_isotonic <- function(iso_model, prob) {
  prob <- pmin(pmax(prob, 1e-12), 1 - 1e-12)
  cal_prob <- iso_model$step_fun(prob)
  return(as.numeric(pmin(pmax(cal_prob, 0), 1)))
}
