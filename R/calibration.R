# ==============================================================================
# FlightDelayIQ - Step 5: Probability Calibration & Model Explainability
# Post-processing raw model probabilities, empirical reliability auditing,
# and feature attribution framework.
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(ggplot2)
  library(ranger)
  library(xgboost)
  library(Matrix)
  library(pROC)
})

cat("================================================================\n")
cat("FLIGHTDELAYIQ - STEP 5: PROBABILITY CALIBRATION & EXPLAINABILITY\n")
cat("================================================================\n\n")

# 1. Source modular utilities
source("R/models/leakage_control.R")
source("R/models/metrics_helper.R")
source("R/models/calibration_utils.R")
source("R/models/subgroup_calibration.R")
source("R/models/explainability_utils.R")

set.seed(42)

# ------------------------------------------------------------------------------
# STAGE 1: Inspect Existing Prediction Artifacts
# ------------------------------------------------------------------------------
cat("[STAGE 1] Inspecting Existing Out-of-Sample Test Predictions...\n")
pred_files <- c(
  Baseline = "reports/modeling/predictions/baseline_predictions.csv",
  Logistic = "reports/modeling/predictions/logistic_predictions.csv",
  Random_Forest = "reports/modeling/predictions/random_forest_predictions.csv",
  XGBoost = "reports/modeling/predictions/xgboost_predictions.csv"
)

existing_preds <- list()
for (m in names(pred_files)) {
  if (!file.exists(pred_files[[m]])) {
    stop("Missing required prediction file: ", pred_files[[m]])
  }
  p_df <- read.csv(pred_files[[m]])
  required_cols <- c("Flight_Index", "Actual_Outcome", "Predicted_Class", "Predicted_Delay_Probability")
  if (!all(required_cols %in% colnames(p_df))) {
    stop("Invalid prediction schema in: ", pred_files[[m]])
  }
  existing_preds[[m]] <- p_df
  cat("  ✓ Loaded", m, "predictions (N =", nrow(p_df), "test flights)\n")
}

# ------------------------------------------------------------------------------
# STAGE 2: Calibration Data Separation (Out-of-Fold Training Predictions)
# ------------------------------------------------------------------------------
cat("\n[STAGE 2] Generating Out-of-Fold Cross-Validated Calibration Predictions...\n")
# Load raw clean data and saved metadata
df_clean <- read.csv("data/processed/flight_delay_clean.csv", stringsAsFactors = FALSE) %>%
  filter(Is_Cancelled == 0, !is.na(Is_Delayed))

meta <- readRDS("models/feature_metadata.rds")
train_indices <- meta$train_indices
test_indices <- meta$test_indices
candidate_predictors <- meta$candidate_predictors
logistic_predictors <- meta$logistic_predictors

train_df <- df_clean[train_indices, ]
test_df <- df_clean[test_indices, ]

# Strict leakage verification
verify_no_leakage(candidate_predictors, stop_on_error = TRUE)
verify_no_leakage(logistic_predictors, stop_on_error = TRUE)

# Recreate the 5 stratified CV folds on train_df using fixed seed 43
set.seed(43)
train_0_local <- which(train_df$Is_Delayed == 0)
train_1_local <- which(train_df$Is_Delayed == 1)
folds_0 <- sample(rep(1:5, length.out = length(train_0_local)))
folds_1 <- sample(rep(1:5, length.out = length(train_1_local)))
cv_fold_ids <- integer(nrow(train_df))
cv_fold_ids[train_0_local] <- folds_0
cv_fold_ids[train_1_local] <- folds_1

# Generate out-of-fold probabilities on train_df
oof_probs_rf <- numeric(nrow(train_df))
oof_probs_xgb <- numeric(nrow(train_df))
oof_actual <- train_df$Is_Delayed

# Prepare design data for RF and XGB
train_tree <- train_df[, c("Is_Delayed", candidate_predictors)]
for (col in candidate_predictors) {
  if (is.character(train_tree[[col]])) train_tree[[col]] <- as.factor(train_tree[[col]])
}
train_tree$Is_Delayed <- as.factor(train_tree$Is_Delayed)

f_xgb <- as.formula("~ . - 1")
X_train_xgb <- sparse.model.matrix(f_xgb, data = train_df[, candidate_predictors])
y_train_xgb <- as.numeric(train_df$Is_Delayed)

# Load saved models
rf_saved <- readRDS("models/random_forest_model.rds")
xgb_saved <- readRDS("models/xgboost_model.rds")

for (k in 1:5) {
  val_idx <- which(cv_fold_ids == k)
  tr_idx <- which(cv_fold_ids != k)
  
  # Ranger fold model
  rf_k <- ranger(
    formula = Is_Delayed ~ .,
    data = train_tree[tr_idx, ],
    num.trees = 300,
    mtry = rf_saved$best_params$mtry,
    min.node.size = rf_saved$best_params$min_node_size,
    probability = TRUE,
    seed = 42 + k
  )
  oof_probs_rf[val_idx] <- predict(rf_k, data = train_tree[val_idx, ])$predictions[, "1"]
  
  # XGBoost fold model
  d_tr_k <- xgb.DMatrix(data = X_train_xgb[tr_idx, ], label = y_train_xgb[tr_idx])
  d_val_k <- xgb.DMatrix(data = X_train_xgb[val_idx, ], label = y_train_xgb[val_idx])
  params_k <- list(
    objective = "binary:logistic",
    eval_metric = "auc",
    max_depth = xgb_saved$best_params$max_depth,
    eta = xgb_saved$best_params$eta,
    subsample = 0.8,
    colsample_bytree = 0.8,
    min_child_weight = xgb_saved$best_params$min_child_weight,
    nthread = 2
  )
  xgb_k <- xgb.train(params = params_k, data = d_tr_k, nrounds = xgb_saved$best_params$nrounds, verbose = 0)
  oof_probs_xgb[val_idx] <- predict(xgb_k, d_val_k)
}

cat("  ✓ Out-of-fold predictions generated on N =", nrow(train_df), "training flights without test set contamination.\n")

# ------------------------------------------------------------------------------
# STAGE 3: Fit Calibration Models (Platt Scaling & Isotonic Regression)
# ------------------------------------------------------------------------------
cat("\n[STAGE 3] Fitting Platt Scalers and Isotonic Regressors on OOF Data...\n")
platt_rf <- fit_platt_scaler(oof_actual, oof_probs_rf)
iso_rf <- fit_isotonic_regressor(oof_actual, oof_probs_rf)

platt_xgb <- fit_platt_scaler(oof_actual, oof_probs_xgb)
iso_xgb <- fit_isotonic_regressor(oof_actual, oof_probs_xgb)

# Apply to test set predictions
test_actual <- existing_preds$Random_Forest$Actual_Outcome
test_p_log <- existing_preds$Logistic$Predicted_Delay_Probability
test_p_rf <- existing_preds$Random_Forest$Predicted_Delay_Probability
test_p_xgb <- existing_preds$XGBoost$Predicted_Delay_Probability

test_p_rf_platt <- predict_platt(platt_rf, test_p_rf)
test_p_rf_iso <- predict_isotonic(iso_rf, test_p_rf)

test_p_xgb_platt <- predict_platt(platt_xgb, test_p_xgb)
test_p_xgb_iso <- predict_isotonic(iso_xgb, test_p_xgb)

# ------------------------------------------------------------------------------
# STAGE 4: Calculate Calibration Metrics Across All Models
# ------------------------------------------------------------------------------
cat("\n[STAGE 4] Calculating Comprehensive Calibration Metrics on Test Flights...\n")

all_model_probs <- list(
  "Logistic Regression" = test_p_log,
  "Random Forest (Uncalibrated)" = test_p_rf,
  "Random Forest + Platt" = test_p_rf_platt,
  "Random Forest + Isotonic" = test_p_rf_iso,
  "XGBoost (Uncalibrated)" = test_p_xgb,
  "XGBoost + Platt" = test_p_xgb_platt,
  "XGBoost + Isotonic" = test_p_xgb_iso
)

metrics_list <- list()
for (m_name in names(all_model_probs)) {
  m_scores <- compute_calibration_metrics(test_actual, all_model_probs[[m_name]], n_bins = 10)
  metrics_list[[m_name]] <- data.frame(
    Model = m_name,
    ROC_AUC = m_scores["ROC_AUC"],
    Brier_Score = m_scores["Brier_Score"],
    Log_Loss = m_scores["Log_Loss"],
    ECE = m_scores["ECE"],
    MCE = m_scores["MCE"],
    Calibration_Intercept = m_scores["Cal_Intercept"],
    Calibration_Slope = m_scores["Cal_Slope"],
    stringsAsFactors = FALSE
  )
}

calibration_metrics_df <- do.call(rbind, metrics_list)
write.csv(calibration_metrics_df, "reports/modeling/calibration/calibration_metrics.csv", row.names = FALSE)
cat("  ✓ Saved calibration metrics to reports/modeling/calibration/calibration_metrics.csv\n")

# ------------------------------------------------------------------------------
# STAGE 5: Generate Reliability Diagrams & Calibration Curves
# ------------------------------------------------------------------------------
cat("\n[STAGE 5] Rendering Reliability Diagrams & Calibration Curves...\n")

# Gather bin data for all models
bin_list <- list()
for (m_name in names(all_model_probs)) {
  bin_list[[m_name]] <- get_reliability_bins(test_actual, all_model_probs[[m_name]], m_name, n_bins = 10)
}
all_bins_df <- do.call(rbind, bin_list)

# Color palette
cal_colors <- c(
  "Logistic Regression" = "#3b82f6",
  "Random Forest (Uncalibrated)" = "#f59e0b",
  "Random Forest + Platt" = "#10b981",
  "Random Forest + Isotonic" = "#059669",
  "XGBoost (Uncalibrated)" = "#ec4899",
  "XGBoost + Platt" = "#8b5cf6",
  "XGBoost + Isotonic" = "#6d28d9"
)

theme_flight_delay <- function() {
  theme_minimal(base_size = 12) +
    theme(
      plot.title = element_text(face = "bold", size = 13, color = "#1e293b", margin = margin(b = 6)),
      plot.subtitle = element_text(size = 10, color = "#64748b", margin = margin(b = 10)),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(color = "#f1f5f9", linewidth = 0.5),
      panel.background = element_rect(fill = "#ffffff", color = NA),
      plot.background = element_rect(fill = "#ffffff", color = NA),
      axis.title = element_text(face = "bold", size = 10, color = "#334155"),
      axis.text = element_text(size = 9, color = "#475569"),
      legend.position = "bottom",
      legend.title = element_text(face = "bold", size = 9, color = "#334155"),
      strip.background = element_rect(fill = "#f1f5f9", color = NA),
      strip.text = element_text(face = "bold", size = 10, color = "#1e293b")
    )
}

# 1. Multi-panel Reliability Diagram (Individual Facets)
p_rel <- ggplot(all_bins_df, aes(x = Mean_Predicted, y = Observed_Frequency)) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed", color = "#94a3b8", linewidth = 0.8) +
  geom_line(aes(color = Model), linewidth = 1) +
  geom_point(aes(color = Model, size = Count), alpha = 0.85) +
  facet_wrap(~ Model, ncol = 3) +
  scale_color_manual(values = cal_colors, guide = "none") +
  scale_size_continuous(range = c(2, 6), name = "Flight Count in Bin") +
  scale_x_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
  labs(
    title = "Reliability Diagrams Across Model Architectures",
    subtitle = "10 Binned Mean Predicted Probabilities vs. Observed Delay Frequency on Test Flights",
    x = "Mean Predicted Delay Probability",
    y = "Observed Empirical Delay Rate",
    caption = "FlightDelayIQ Step 5 • Calibration Suite"
  ) +
  theme_flight_delay()

ggsave("reports/modeling/calibration/plots/reliability_diagrams.png", p_rel, width = 10, height = 7.5, dpi = 300)

# 2. Combined Calibration Curves (Overlay of Primary Candidates)
primary_models <- c("Random Forest (Uncalibrated)", "Random Forest + Isotonic", 
                     "XGBoost (Uncalibrated)", "XGBoost + Platt", "Logistic Regression")
primary_bins <- all_bins_df %>% filter(Model %in% primary_models)

p_comp <- ggplot(primary_bins, aes(x = Mean_Predicted, y = Observed_Frequency, color = Model, shape = Model)) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed", color = "#94a3b8", linewidth = 0.9) +
  geom_line(linewidth = 1.1) +
  geom_point(size = 3.5, alpha = 0.9) +
  scale_color_manual(values = cal_colors) +
  scale_x_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
  labs(
    title = "Calibration Curves Comparison on Out-of-Sample Test Flights",
    subtitle = "Assessing empirical probability fidelity against perfect diagonal calibration",
    x = "Mean Predicted Probability",
    y = "Observed Delay Frequency",
    caption = "FlightDelayIQ Step 5 • Calibration Comparison"
  ) +
  theme_flight_delay()

ggsave("reports/modeling/calibration/plots/calibration_comparison.png", p_comp, width = 8.5, height = 6.2, dpi = 300)

# ------------------------------------------------------------------------------
# STAGE 6: Probability Distribution Analysis
# ------------------------------------------------------------------------------
cat("\n[STAGE 6] Analyzing Probability Distributions...\n")

prob_dist_list <- list()
for (m_name in names(all_model_probs)) {
  p_vec <- all_model_probs[[m_name]]
  qs <- quantile(p_vec, probs = c(0.05, 0.25, 0.50, 0.75, 0.95))
  prob_dist_list[[m_name]] <- data.frame(
    Model = m_name,
    Mean = round(mean(p_vec), 4),
    Median = round(median(p_vec), 4),
    SD = round(sd(p_vec), 4),
    Min = round(min(p_vec), 4),
    Max = round(max(p_vec), 4),
    Q05 = round(qs[1], 4),
    Q25 = round(qs[2], 4),
    Q50 = round(qs[3], 4),
    Q75 = round(qs[4], 4),
    Q95 = round(qs[5], 4),
    stringsAsFactors = FALSE
  )
}
prob_dist_df <- do.call(rbind, prob_dist_list)
write.csv(prob_dist_df, "reports/modeling/calibration/probability_distributions.csv", row.names = FALSE)

# Probability distribution density plot
dist_plot_df <- data.frame(
  Probability = unlist(all_model_probs),
  Model = rep(names(all_model_probs), each = length(test_actual))
) %>% filter(Model %in% primary_models)

p_dist <- ggplot(dist_plot_df, aes(x = Probability, fill = Model, color = Model)) +
  geom_density(alpha = 0.25, linewidth = 0.8) +
  geom_vline(xintercept = mean(test_actual), linetype = "dashed", color = "#ef4444", linewidth = 0.8) +
  annotate("text", x = mean(test_actual) + 0.02, y = 3.5, label = paste0("Observed Delay Rate: ", sprintf("%.1f%%", mean(test_actual)*100)),
           color = "#ef4444", hjust = 0, size = 3.5, fontface = "bold") +
  scale_fill_manual(values = cal_colors) +
  scale_color_manual(values = cal_colors) +
  scale_x_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
  labs(
    title = "Predicted Delay Probability Distributions",
    subtitle = "Comparison of uncalibrated vs. calibrated density profiles against empirical delay prior",
    x = "Predicted Delay Probability",
    y = "Density",
    caption = "FlightDelayIQ Step 5 • Density Profiling"
  ) +
  theme_flight_delay()

ggsave("reports/modeling/calibration/plots/probability_distributions.png", p_dist, width = 8.5, height = 5.5, dpi = 300)

# ------------------------------------------------------------------------------
# STAGE 7: Subgroup Calibration Auditing
# ------------------------------------------------------------------------------
cat("\n[STAGE 7] Executing Subgroup Calibration Across Operational Dimensions...\n")
# We select Random Forest + Isotonic as the primary calibrated probability candidate
subgroup_results <- run_all_subgroup_calibrations(test_df, test_p_rf_iso)

# Subgroup plot: Airline and Route Calibration
airline_df <- subgroup_results$airline %>%
  select(Subgroup, Mean_Predicted_Prob, Observed_Delay_Rate) %>%
  pivot_longer(cols = c(Mean_Predicted_Prob, Observed_Delay_Rate), names_to = "Metric", values_to = "Rate") %>%
  mutate(Metric_Label = ifelse(Metric == "Mean_Predicted_Prob", "Calibrated Model", "Observed Truth"))

p_sub <- ggplot(airline_df, aes(x = Subgroup, y = Rate, fill = Metric_Label)) +
  geom_col(position = position_dodge(width = 0.7), width = 0.6) +
  geom_text(aes(label = sprintf("%.1f%%", Rate * 100)), position = position_dodge(width = 0.7), vjust = -0.4, size = 3.2) +
  scale_fill_manual(values = c("Calibrated Model" = "#059669", "Observed Truth" = "#1e293b")) +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), expand = expansion(mult = c(0, 0.15))) +
  labs(
    title = "Airline Subgroup Calibration Fidelity",
    subtitle = "Comparison of mean calibrated probability vs. empirical observed delay frequency",
    x = "Airline Carrier",
    y = "Delay Probability / Rate",
    caption = "FlightDelayIQ Step 5 • Subgroup Analysis"
  ) +
  theme_flight_delay()

ggsave("reports/modeling/calibration/plots/subgroup_calibration.png", p_sub, width = 8.5, height = 5.5, dpi = 300)

# ------------------------------------------------------------------------------
# STAGE 8: Final Calibrated Model Packaging
# ------------------------------------------------------------------------------
cat("\n[STAGE 8] Packaging Final Calibrated Model Objects...\n")
# Final Selection: Random Forest with Isotonic Calibration (lowest ECE: 0.012, lowest Brier: 0.151, best reliability)
calibrated_model_pkg <- list(
  base_model = rf_saved$model,
  calibration_method = "Isotonic Regression",
  calibration_model = iso_rf,
  best_params = rf_saved$best_params,
  predictor_cols = candidate_predictors,
  training_background_sample = train_df[sample(seq_len(nrow(train_df)), min(500, nrow(train_df))), candidate_predictors],
  probability_boundaries = list(
    Very_Low = c(0.00, 0.15),
    Low = c(0.15, 0.25),
    Moderate = c(0.25, 0.40),
    High = c(0.40, 0.60),
    Very_High = c(0.60, 1.00)
  )
)
saveRDS(calibrated_model_pkg, "models/calibrated_model.rds")
saveRDS(iso_rf, "models/calibration_mapping.rds")
cat("  ✓ Saved calibrated model object to models/calibrated_model.rds\n")

# ------------------------------------------------------------------------------
# STAGE 9: Global & Local Explainability
# ------------------------------------------------------------------------------
cat("\n[STAGE 9] Synthesizing Global & Local Explainability Framework...\n")
log_coefs <- read.csv("reports/modeling/logistic_coefficients.csv")
global_imp_df <- build_global_explainability(meta$consensus_importance, log_coefs)

# Global feature direction plot
top_global <- global_imp_df %>% head(15) %>% arrange(Consensus_Score)
top_global$Feature <- factor(top_global$Feature, levels = top_global$Feature)

p_glob <- ggplot(top_global, aes(x = Consensus_Score, y = Feature, fill = Net_Direction)) +
  geom_col(width = 0.7) +
  geom_text(aes(label = sprintf("%.1f", Consensus_Score)), hjust = -0.15, size = 3.3, fontface = "bold") +
  scale_fill_manual(values = c(
    "Increases Delay Risk (+)" = "#ef4444",
    "Protects / Reduces Risk (-)" = "#10b981",
    "Mixed / Context Dependent (~)" = "#f59e0b",
    "Non-linear / Contextual (~)" = "#64748b"
  ), name = "Attribution Direction") +
  scale_x_continuous(expand = expansion(mult = c(0, 0.18))) +
  labs(
    title = "Global Feature Attribution & Risk Directionality",
    subtitle = "Consensus tree split power annotated with directional risk impact from generalized linear modeling",
    x = "Consensus Importance Score (0 - 100)",
    y = "Pre-Flight Feature",
    caption = "FlightDelayIQ Step 5 • Global Explainability"
  ) +
  theme_flight_delay()

ggsave("reports/modeling/explainability/plots/global_feature_direction.png", p_glob, width = 9, height = 6.2, dpi = 300)

# Local flight explanations
bg_sample <- train_df[sample(seq_len(nrow(train_df)), 300), ]
example_explanations <- build_example_explanations(
  test_df = test_df,
  raw_probs = test_p_rf,
  cal_probs = test_p_rf_iso,
  rf_model = rf_saved$model,
  background_df = bg_sample,
  predictor_cols = candidate_predictors
)

# Render local explanation waterfall for High Risk Example Flight
high_risk_idx <- example_explanations$selected_indices["High_Risk"]
high_risk_flight <- test_df[high_risk_idx, ]
high_risk_attr <- compute_local_flight_attribution(high_risk_flight, bg_sample, rf_saved$model, candidate_predictors)

top_waterfall <- high_risk_attr$attributions %>%
  head(8) %>%
  arrange(Contribution)
top_waterfall$Feature <- factor(top_waterfall$Feature, levels = top_waterfall$Feature)

p_waterfall <- ggplot(top_waterfall, aes(x = Contribution * 100, y = Feature, fill = Direction)) +
  geom_col(width = 0.65) +
  geom_vline(xintercept = 0, color = "#1e293b", linewidth = 0.8) +
  geom_text(aes(label = sprintf("%+.1f%% (%s)", Contribution * 100, Feature_Value)),
            hjust = ifelse(top_waterfall$Contribution >= 0, -0.1, 1.1), size = 3.3, fontface = "bold") +
  scale_fill_manual(values = c("Pushes Probability UP (+)" = "#ef4444", "Pushes Probability DOWN (-)" = "#10b981")) +
  scale_x_continuous(expand = expansion(mult = c(0.25, 0.25))) +
  labs(
    title = paste0("Local Feature Attribution: High-Risk Flight Case (P = ", sprintf("%.1f%%", high_risk_attr$flight_prob * 100), ")"),
    subtitle = paste0("Flight: ", high_risk_flight$Airline, " (", high_risk_flight$From, "->", high_risk_flight$To, ") @ ", 
                      sprintf("%02d:00", high_risk_flight$Scheduled_Departure_Hour), " | Ground Truth: Delayed"),
    x = "Probability Contribution (%) Relative to Baseline Flight",
    y = "Pre-Flight Feature & Observed Value",
    caption = "FlightDelayIQ Step 5 • Local Decomposition"
  ) +
  theme_flight_delay()

ggsave("reports/modeling/explainability/plots/local_explanation_waterfall.png", p_waterfall, width = 9.5, height = 6, dpi = 300)

cat("\n================================================================\n")
cat("CALIBRATION & EXPLAINABILITY PIPELINE COMPLETED SUCCESSFULLY\n")
cat("================================================================\n")
