# ==============================================================================
# FlightDelayIQ - Feature Selection Module
# Statistical bivariate testing & unified model-based feature importance
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
})

source("R/models/leakage_control.R")

#' Run comprehensive statistical feature evaluation on training set
#' @param train_df Training dataset
#' @param candidate_cols Vector of valid pre-flight candidate features
#' @return Data frame saved to reports/modeling/statistical_feature_selection.csv
run_statistical_feature_selection <- function(train_df, candidate_cols) {
  verify_no_leakage(candidate_cols, stop_on_error = TRUE)
  
  y <- train_df$Is_Delayed
  n_total <- nrow(train_df)
  
  results_list <- list()
  
  for (feat in candidate_cols) {
    val <- train_df[[feat]]
    is_cat <- is.character(val) || is.factor(val) || length(unique(val)) <= 5
    
    if (is_cat) {
      tbl <- table(as.factor(val), y)
      chi_res <- suppressWarnings(chisq.test(tbl))
      pval <- chi_res$p.value
      stat_test <- "Chi-Square Test of Independence"
      
      # Cramer's V effect size
      chisq_val <- chi_res$statistic
      k <- min(nrow(tbl), ncol(tbl))
      cramers_v <- as.numeric(sqrt(chisq_val / (n_total * max(1, k - 1))))
      effect_size_str <- sprintf("Cramer's V = %.4f", cramers_v)
      effect_val <- cramers_v
    } else {
      # Continuous: Welch two-sample t-test / ANOVA
      t_res <- t.test(val ~ y)
      pval <- t_res$p.value
      stat_test <- "Welch Two-Sample t-test"
      
      # Cohen's d effect size
      m0 <- mean(val[y == 0], na.rm = TRUE)
      m1 <- mean(val[y == 1], na.rm = TRUE)
      s0 <- sd(val[y == 0], na.rm = TRUE)
      s1 <- sd(val[y == 1], na.rm = TRUE)
      n0 <- sum(y == 0)
      n1 <- sum(y == 1)
      s_pooled <- sqrt(((n0 - 1) * s0^2 + (n1 - 1) * s1^2) / (n0 + n1 - 2))
      cohen_d <- abs(m1 - m0) / max(1e-6, s_pooled)
      effect_size_str <- sprintf("Cohen's d = %.4f", cohen_d)
      effect_val <- cohen_d
    }
    
    # Multicollinearity & redundancy notes
    multi_concern <- "Low"
    rec <- "Keep"
    reason <- "Statistically significant bivariate predictor."
    
    if (feat %in% c("Route")) {
      multi_concern <- "High (Collinear with From + To)"
      rec <- "Keep for Trees / Select Route for Interactions"
      reason <- "Directly encapsulates airport pair interaction."
    } else if (feat %in% c("Scheduled_Departure_Minutes")) {
      multi_concern <- "High (Collinear with Scheduled_Departure_Hour)"
      rec <- "Optional in Linear / Useful for Continuous Time"
      reason <- "Redundant with Scheduled_Departure_Hour."
    } else if (feat %in% c("DayOfWeek_Num", "Month_Name")) {
      multi_concern <- "Exact Duplicate"
      rec <- "Drop"
      reason <- "Exact mathematical duplicate of nominal factor."
    } else if (feat %in% c("Adverse_Weather_Flag")) {
      multi_concern <- "Composite (Collinear with individual flags)"
      rec <- "Drop in GLM / Keep for Rule Baseline"
      reason <- "Linear combination of component flags."
    } else if (feat %in% c("Distance")) {
      multi_concern <- "Moderate (Correlated with Scheduled_Duration_Minutes)"
      rec <- "Keep"
      reason <- "Core flight operational characteristic."
    }
    
    results_list[[feat]] <- data.frame(
      Feature = feat,
      Statistical_Test = stat_test,
      P_Value = pval,
      Effect_Size = effect_size_str,
      Effect_Magnitude = effect_val,
      Multicollinearity_Concern = multi_concern,
      Recommendation = rec,
      Reason = reason,
      stringsAsFactors = FALSE
    )
  }
  
  res_df <- do.call(rbind, results_list)
  # Benjamini-Hochberg False Discovery Rate adjustment
  res_df$Adjusted_P_Value <- p.adjust(res_df$P_Value, method = "BH")
  
  res_df$P_Value_Formatted <- ifelse(res_df$P_Value < 0.0001, "<0.0001", sprintf("%.4f", res_df$P_Value))
  res_df$Adj_P_Value_Formatted <- ifelse(res_df$Adjusted_P_Value < 0.0001, "<0.0001", sprintf("%.4f", res_df$Adjusted_P_Value))
  
  # Reorder columns
  final_stat_df <- res_df %>%
    select(Feature, Statistical_Test, P_Value = P_Value_Formatted, 
           Adjusted_P_Value = Adj_P_Value_Formatted, Effect_Size, 
           Multicollinearity_Concern, Recommendation, Reason) %>%
    arrange(res_df$P_Value, desc(res_df$Effect_Magnitude))
  
  dir.create("reports/modeling", recursive = TRUE, showWarnings = FALSE)
  write.csv(final_stat_df, "reports/modeling/statistical_feature_selection.csv", row.names = FALSE)
  message("[STATISTICAL FEATURE SELECTION] Saved report for ", nrow(final_stat_df), " candidate features.")
  
  return(final_stat_df)
}

#' Merge and compare model-based feature importance from Random Forest and XGBoost
#' @param rf_imp Data frame of Random Forest importance
#' @param xgb_imp Data frame of XGBoost importance
#' @param candidate_cols Vector of original candidate predictors
#' @return Unified feature importance data frame
run_model_feature_importance <- function(rf_imp, xgb_imp, candidate_cols) {
  # Map dummy XGBoost features back to parent variables if one-hot encoded
  xgb_mapped <- xgb_imp %>%
    mutate(Parent_Feature = sapply(Feature, function(f) {
      matched <- candidate_cols[sapply(candidate_cols, function(c) grepl(paste0("^", c), f))]
      if (length(matched) > 0) matched[which.max(nchar(matched))] else f
    })) %>%
    group_by(Parent_Feature) %>%
    summarise(
      XGB_Gain = sum(Gain),
      XGB_Cover = sum(Cover),
      XGB_Frequency = sum(Frequency),
      .groups = "drop"
    ) %>%
    rename(Feature = Parent_Feature) %>%
    mutate(XGB_Gain_Pct = round((XGB_Gain / sum(XGB_Gain)) * 100, 2))
  
  # Merge with RF
  rf_clean <- rf_imp %>%
    select(Feature, RF_Gini_Importance = Gini_Importance, RF_Relative_Pct = Relative_Importance)
  
  merged_imp <- full_join(rf_clean, xgb_mapped, by = "Feature") %>%
    mutate(
      RF_Gini_Importance = ifelse(is.na(RF_Gini_Importance), 0, RF_Gini_Importance),
      RF_Relative_Pct = ifelse(is.na(RF_Relative_Pct), 0, RF_Relative_Pct),
      XGB_Gain_Pct = ifelse(is.na(XGB_Gain_Pct), 0, XGB_Gain_Pct),
      RF_Rank = rank(-RF_Gini_Importance, ties.method = "min"),
      XGB_Rank = rank(-XGB_Gain_Pct, ties.method = "min"),
      Consensus_Score = round((RF_Relative_Pct + XGB_Gain_Pct) / 2, 2)
    ) %>%
    arrange(desc(Consensus_Score)) %>%
    mutate(
      Importance_Tier = case_when(
        Consensus_Score >= 40 ~ "Tier 1: Dominant Drivers",
        Consensus_Score >= 15 ~ "Tier 2: Strong Predictors",
        Consensus_Score >= 5  ~ "Tier 3: Moderate Predictors",
        TRUE                  ~ "Tier 4: Marginal / Low Impact"
      )
    )
  
  dir.create("reports/modeling", recursive = TRUE, showWarnings = FALSE)
  write.csv(merged_imp, "reports/modeling/model_feature_importance.csv", row.names = FALSE)
  message("[MODEL FEATURE IMPORTANCE] Merged RF & XGBoost importance saved.")
  
  return(merged_imp)
}
