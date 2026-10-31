# ==============================================================================
# FlightDelayIQ - Evaluation Plots Module
# High-resolution ggplot2 visualizations for model comparison & diagnostics
# ==============================================================================

suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
  library(tidyr)
  library(pROC)
})

# Custom flight intelligence ggplot2 theme
theme_flight_delay <- function() {
  theme_minimal(base_size = 12) +
    theme(
      plot.title = element_text(face = "bold", size = 14, color = "#1e293b", margin = margin(b = 6)),
      plot.subtitle = element_text(size = 11, color = "#64748b", margin = margin(b = 10)),
      plot.caption = element_text(size = 9, color = "#94a3b8", hjust = 1, margin = margin(t = 8)),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(color = "#f1f5f9", linewidth = 0.5),
      panel.background = element_rect(fill = "#ffffff", color = NA),
      plot.background = element_rect(fill = "#ffffff", color = NA),
      axis.title = element_text(face = "bold", size = 11, color = "#334155"),
      axis.text = element_text(size = 10, color = "#475569"),
      legend.position = "bottom",
      legend.title = element_text(face = "bold", size = 10, color = "#334155"),
      legend.text = element_text(size = 10, color = "#475569"),
      legend.background = element_rect(fill = "#f8fafc", color = "#e2e8f0", linewidth = 0.3),
      strip.background = element_rect(fill = "#f1f5f9", color = NA),
      strip.text = element_text(face = "bold", size = 11, color = "#1e293b")
    )
}

#' Generate and save all 8 model evaluation and diagnostic plots
#' @param predictions_list Named list of predictions data frames for each model
#' @param rf_imp Random forest importance data frame
#' @param xgb_imp XGBoost importance data frame
#' @param log_coefs Logistic regression coefficients data frame
#' @param feature_curve_df Feature selection curve data frame
#' @param comparison_df Model comparison metrics data frame
generate_evaluation_plots <- function(predictions_list, rf_imp, xgb_imp, log_coefs, 
                                      feature_curve_df, comparison_df) {
  dir.create("reports/modeling/plots", recursive = TRUE, showWarnings = FALSE)
  
  # ----------------------------------------------------------------------------
  # 1. ROC Curve Comparison
  # ----------------------------------------------------------------------------
  roc_data_list <- list()
  for (m_name in names(predictions_list)) {
    p_df <- predictions_list[[m_name]]
    roc_obj <- pROC::roc(p_df$Actual_Outcome, p_df$Predicted_Delay_Probability, quiet = TRUE)
    auc_val <- round(as.numeric(pROC::auc(roc_obj)), 3)
    
    roc_coords <- data.frame(
      Model = paste0(m_name, " (AUC = ", auc_val, ")"),
      FPR = 1 - roc_obj$specificities,
      TPR = roc_obj$sensitivities,
      stringsAsFactors = FALSE
    )
    roc_data_list[[m_name]] <- roc_coords
  }
  roc_plot_df <- do.call(rbind, roc_data_list)
  
  p1 <- ggplot(roc_plot_df, aes(x = FPR, y = TPR, color = Model)) +
    geom_line(linewidth = 1.1) +
    geom_abline(slope = 1, intercept = 0, linetype = "dashed", color = "#94a3b8", linewidth = 0.8) +
    scale_color_manual(values = c(
      "#94a3b8", # Baseline
      "#3b82f6", # Logistic Regression
      "#10b981", # Random Forest
      "#8b5cf6"  # XGBoost
    )) +
    scale_x_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
    scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
    labs(
      title = "Out-of-Sample ROC Curves Across Models",
      subtitle = "Evaluated on Held-Out Test Set (N = 2,127 flights)",
      x = "False Positive Rate (1 - Specificity)",
      y = "True Positive Rate (Sensitivity / Recall)",
      caption = "FlightDelayIQ Model Lab • Step 4"
    ) +
    theme_flight_delay()
  
  ggsave("reports/modeling/plots/roc_curves.png", p1, width = 8, height = 6, dpi = 300)
  
  # ----------------------------------------------------------------------------
  # 2. Precision-Recall Curves
  # ----------------------------------------------------------------------------
  pr_data_list <- list()
  for (m_name in names(predictions_list)) {
    p_df <- predictions_list[[m_name]]
    thresholds <- seq(0.01, 0.99, by = 0.01)
    
    pr_rows <- lapply(thresholds, function(th) {
      preds <- as.numeric(p_df$Predicted_Delay_Probability >= th)
      tp <- sum(p_df$Actual_Outcome == 1 & preds == 1)
      fp <- sum(p_df$Actual_Outcome == 0 & preds == 1)
      fn <- sum(p_df$Actual_Outcome == 1 & preds == 0)
      
      rec <- if ((tp + fn) > 0) tp / (tp + fn) else 0
      prec <- if ((tp + fp) > 0) tp / (tp + fp) else 1
      data.frame(Model = m_name, Threshold = th, Recall = rec, Precision = prec)
    })
    pr_data_list[[m_name]] <- do.call(rbind, pr_rows)
  }
  pr_plot_df <- do.call(rbind, pr_data_list)
  
  p2 <- ggplot(pr_plot_df, aes(x = Recall, y = Precision, color = Model)) +
    geom_line(linewidth = 1.1) +
    scale_color_manual(values = c(
      "Baseline Empirical" = "#94a3b8",
      "Logistic Regression" = "#3b82f6",
      "Random Forest" = "#10b981",
      "XGBoost" = "#8b5cf6"
    )) +
    scale_x_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
    scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
    labs(
      title = "Out-of-Sample Precision-Recall Curves",
      subtitle = "Trade-off between positive predictive value and delay capture rate",
      x = "Recall (True Positive Rate)",
      y = "Precision (Positive Predictive Value)",
      caption = "FlightDelayIQ Model Lab • Step 4"
    ) +
    theme_flight_delay()
  
  ggsave("reports/modeling/plots/pr_curves.png", p2, width = 8, height = 6, dpi = 300)
  
  # ----------------------------------------------------------------------------
  # 3. Confusion Matrices Heatmaps
  # ----------------------------------------------------------------------------
  cm_data_list <- list()
  for (m_name in names(predictions_list)) {
    p_df <- predictions_list[[m_name]]
    cm_tbl <- table(
      Actual = factor(ifelse(p_df$Actual_Outcome == 1, "Delayed", "On-Time"), levels = c("Delayed", "On-Time")),
      Predicted = factor(ifelse(p_df$Predicted_Delay_Probability >= 0.5, "Pred: Delayed", "Pred: On-Time"), 
                         levels = c("Pred: Delayed", "Pred: On-Time"))
    )
    cm_df <- as.data.frame(cm_tbl) %>%
      mutate(
        Model = m_name,
        Total_Actual = ave(Freq, Actual, FUN = sum),
        Pct = round((Freq / Total_Actual) * 100, 1),
        Label = paste0(Freq, "\n(", Pct, "%)")
      )
    cm_data_list[[m_name]] <- cm_df
  }
  cm_plot_df <- do.call(rbind, cm_data_list)
  
  p3 <- ggplot(cm_plot_df, aes(x = Predicted, y = Actual, fill = Freq)) +
    geom_tile(color = "white", linewidth = 1.5) +
    geom_text(aes(label = Label), size = 4, fontface = "bold", color = "#1e293b") +
    facet_wrap(~ Model, ncol = 2) +
    scale_fill_gradient(low = "#eff6ff", high = "#93c5fd", guide = "none") +
    labs(
      title = "Out-of-Sample Confusion Matrices (0.50 Decision Threshold)",
      subtitle = "Actual vs. Predicted class counts with row-wise percentage accuracy",
      x = "Predicted Class",
      y = "Actual Ground Truth Outcome",
      caption = "FlightDelayIQ Model Lab • Step 4"
    ) +
    theme_flight_delay()
  
  ggsave("reports/modeling/plots/confusion_matrices.png", p3, width = 8, height = 7, dpi = 300)
  
  # ----------------------------------------------------------------------------
  # 4. Feature Importance - Random Forest
  # ----------------------------------------------------------------------------
  top_rf <- rf_imp %>% head(15) %>% arrange(Gini_Importance)
  top_rf$Feature <- factor(top_rf$Feature, levels = top_rf$Feature)
  
  p4 <- ggplot(top_rf, aes(x = Gini_Importance, y = Feature)) +
    geom_col(fill = "#10b981", width = 0.7) +
    geom_text(aes(label = sprintf("%.1f%% rel", Relative_Importance)), 
              hjust = -0.1, size = 3.5, color = "#334155") +
    scale_x_continuous(expand = expansion(mult = c(0, 0.2))) +
    labs(
      title = "Random Forest: Top 15 Feature Importances",
      subtitle = "Gini Impurity reduction and normalized relative importance",
      x = "Mean Decrease in Impurity (Gini)",
      y = "Feature Name",
      caption = "FlightDelayIQ Model Lab • Step 4"
    ) +
    theme_flight_delay()
  
  ggsave("reports/modeling/plots/rf_feature_importance.png", p4, width = 8, height = 6, dpi = 300)
  
  # ----------------------------------------------------------------------------
  # 5. Feature Importance - XGBoost
  # ----------------------------------------------------------------------------
  top_xgb <- xgb_imp %>% head(15) %>% arrange(Gain)
  top_xgb$Feature <- factor(top_xgb$Feature, levels = top_xgb$Feature)
  
  p5 <- ggplot(top_xgb, aes(x = Gain * 100, y = Feature)) +
    geom_col(fill = "#8b5cf6", width = 0.7) +
    geom_text(aes(label = sprintf("%.2f%%", Gain * 100)), 
              hjust = -0.1, size = 3.5, color = "#334155") +
    scale_x_continuous(expand = expansion(mult = c(0, 0.2))) +
    labs(
      title = "XGBoost: Top 15 Features by Fractional Gain",
      subtitle = "Contribution of each split feature to overall objective loss reduction",
      x = "Feature Gain Contribution (%)",
      y = "Encoded Feature",
      caption = "FlightDelayIQ Model Lab • Step 4"
    ) +
    theme_flight_delay()
  
  ggsave("reports/modeling/plots/xgb_feature_importance.png", p5, width = 8, height = 6, dpi = 300)
  
  # ----------------------------------------------------------------------------
  # 6. Logistic Regression Coefficient Odds Ratio Plot
  # ----------------------------------------------------------------------------
  top_coefs <- log_coefs %>%
    filter(Term != "(Intercept)") %>%
    arrange(P_Value) %>%
    head(15) %>%
    arrange(Odds_Ratio)
  top_coefs$Term <- factor(top_coefs$Term, levels = top_coefs$Term)
  
  p6 <- ggplot(top_coefs, aes(x = Odds_Ratio, y = Term)) +
    geom_vline(xintercept = 1, linetype = "dashed", color = "#ef4444", linewidth = 0.8) +
    geom_errorbarh(aes(xmin = OR_CI_Lower, xmax = OR_CI_Upper), height = 0.25, color = "#3b82f6", linewidth = 0.8) +
    geom_point(size = 3, color = "#1d4ed8") +
    geom_text(aes(label = sprintf("OR: %.2f (%s)", Odds_Ratio, Significance)), 
              vjust = -0.7, size = 3.2, color = "#1e293b") +
    scale_x_log10() +
    labs(
      title = "Logistic Regression: Statistically Top Odds Ratios",
      subtitle = "Point estimates with 95% Wald Confidence Intervals (Log scale)",
      x = "Odds Ratio (log scale, >1 increases delay risk, <1 protects)",
      y = "Model Term",
      caption = "FlightDelayIQ Model Lab • Step 4"
    ) +
    theme_flight_delay()
  
  ggsave("reports/modeling/plots/logistic_coefficients.png", p6, width = 8, height = 6, dpi = 300)
  
  # ----------------------------------------------------------------------------
  # 7. Feature Selection Curve
  # ----------------------------------------------------------------------------
  curve_long <- feature_curve_df %>%
    select(K_Features, CV_ROC_AUC, Test_ROC_AUC, CV_Brier_Score, Test_Brier_Score) %>%
    pivot_longer(cols = -K_Features, names_to = "Metric_Set", values_to = "Score") %>%
    mutate(
      Metric = ifelse(grepl("ROC_AUC", Metric_Set), "ROC-AUC (Discrimination)", "Brier Score (Prob Error)"),
      Split = ifelse(grepl("CV", Metric_Set), "5-Fold CV", "Held-out Test")
    )
  
  p7 <- ggplot(curve_long, aes(x = K_Features, y = Score, color = Split, linetype = Split)) +
    geom_line(linewidth = 1.1) +
    geom_point(size = 3) +
    facet_wrap(~ Metric, scales = "free_y", ncol = 2) +
    scale_color_manual(values = c("5-Fold CV" = "#3b82f6", "Held-out Test" = "#10b981")) +
    labs(
      title = "Feature Selection Learning Curve",
      subtitle = "Predictive performance trajectory across Top K features (Compact vs Full Set)",
      x = "Number of Included Top Candidate Features (K)",
      y = "Metric Score",
      caption = "FlightDelayIQ Model Lab • Step 4"
    ) +
    theme_flight_delay()
  
  ggsave("reports/modeling/plots/feature_selection_curve.png", p7, width = 9, height = 5, dpi = 300)
  
  # ----------------------------------------------------------------------------
  # 8. Model Performance Comparison
  # ----------------------------------------------------------------------------
  comp_long <- comparison_df %>%
    select(Model, ROC_AUC, Brier_Score, Accuracy, F1) %>%
    pivot_longer(cols = -Model, names_to = "Metric", values_to = "Score") %>%
    mutate(
      Metric_Label = case_when(
        Metric == "ROC_AUC"     ~ "ROC-AUC (Higher Better)",
        Metric == "Brier_Score" ~ "Brier Score (Lower Better)",
        Metric == "Accuracy"    ~ "Accuracy (Higher Better)",
        Metric == "F1"          ~ "F1 Score (Higher Better)"
      )
    )
  
  p8 <- ggplot(comp_long, aes(x = Model, y = Score, fill = Model)) +
    geom_col(width = 0.6) +
    geom_text(aes(label = sprintf("%.3f", Score)), vjust = -0.4, size = 3.3, fontface = "bold") +
    facet_wrap(~ Metric_Label, scales = "free_y", ncol = 2) +
    scale_fill_manual(values = c(
      "Baseline Empirical"  = "#94a3b8",
      "Logistic Regression" = "#3b82f6",
      "Random Forest"       = "#10b981",
      "XGBoost"             = "#8b5cf6"
    ), guide = "none") +
    scale_y_continuous(expand = expansion(mult = c(0, 0.15))) +
    labs(
      title = "Comprehensive Out-of-Sample Model Comparison",
      subtitle = "Benchmarking baseline, generalized linear, and ensemble learners on test flights",
      x = "Model Architecture",
      y = "Score",
      caption = "FlightDelayIQ Model Lab • Step 4"
    ) +
    theme_flight_delay() +
    theme(axis.text.x = element_text(angle = 15, hjust = 1))
  
  ggsave("reports/modeling/plots/model_comparison.png", p8, width = 9, height = 6.5, dpi = 300)
  
  message("[EVALUATION PLOTS GENERATED] 8 diagnostic figures successfully saved to reports/modeling/plots/")
}
