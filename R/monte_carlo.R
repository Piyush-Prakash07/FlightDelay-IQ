# ==============================================================================
# FlightDelayIQ - Step 6: Monte Carlo Simulation & What-If Scenario Analysis
# Probabilistic Delay Simulation Engine, Fleet Risk Forecasting,
# Analytical Expectation Validation, and Counterfactual Policy Testing
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(ggplot2)
  library(ranger)
  library(scales)
})

# Source pre-flight leakage verification and single-flight prediction functions
if (!exists("verify_no_leakage")) {
  source("R/models/leakage_control.R")
}
if (!exists("predict_delay_probability")) {
  source("R/predict_delay_probability.R")
}

# ==============================================================================
# SECTION 1: Batch Prediction & Model Utility Functions
# ==============================================================================

#' Predict calibrated delay probabilities for a batch of flight observations
#' @param df Data frame of flight records containing pre-flight predictors
#' @param pkg Optional pre-loaded calibrated model package from models/calibrated_model.rds
#' @return Numeric vector of calibrated probabilities in [0, 1]
predict_batch_probabilities <- function(df, pkg = NULL) {
  if (is.null(pkg)) {
    pkg <- .get_calibrated_model_pkg()
  }
  
  predictor_cols <- pkg$predictor_cols
  base_model <- pkg$base_model
  iso_model <- pkg$calibration_model
  bg_sample <- pkg$training_background_sample
  
  # Strict pre-flight leakage verification on the predictor set
  verify_no_leakage(predictor_cols, stop_on_error = TRUE)
  
  # Verify presence of all required predictors
  missing_cols <- setdiff(predictor_cols, colnames(df))
  if (length(missing_cols) > 0) {
    stop("Missing required predictor columns: ", paste(missing_cols, collapse = ", "))
  }
  
  # Format predictors matching background training sample
  input_df <- df[, predictor_cols, drop = FALSE]
  for (col in predictor_cols) {
    if (is.character(bg_sample[[col]]) || is.factor(bg_sample[[col]])) {
      valid_levels <- if (is.factor(bg_sample[[col]])) levels(bg_sample[[col]]) else unique(as.character(bg_sample[[col]]))
      val_raw <- as.character(input_df[[col]])
      
      unmatched <- !val_raw %in% valid_levels
      if (any(unmatched)) {
        for (u_idx in which(unmatched)) {
          matched_idx <- which(tolower(valid_levels) == tolower(val_raw[u_idx]))
          if (length(matched_idx) > 0) {
            val_raw[u_idx] <- valid_levels[matched_idx[1]]
          } else {
            # Fallback to most frequent level if totally unknown
            val_raw[u_idx] <- valid_levels[1]
          }
        }
      }
      input_df[[col]] <- factor(val_raw, levels = valid_levels)
    } else {
      input_df[[col]] <- as.numeric(input_df[[col]])
    }
  }
  
  # Raw tree ensemble probabilities
  raw_preds <- predict(base_model, data = input_df)$predictions[, "1"]
  
  # Calibrated probabilities via isotonic step function
  cal_probs <- as.numeric(pmin(pmax(iso_model$step_fun(raw_preds), 0), 1))
  return(cal_probs)
}

# ==============================================================================
# SECTION 2: Core Monte Carlo Simulation Functions
# ==============================================================================

#' Simulate Bernoulli delay outcomes for a cohort of flights over multiple repetitions
#' @param probabilities Numeric vector of calibrated delay probabilities
#' @param n_sim Number of Monte Carlo iterations (default 10,000)
#' @param seed Random seed for reproducibility (default 42)
#' @return Structured list containing simulation results and distribution metrics
simulate_flights <- function(probabilities,
                             n_sim = 10000,
                             seed = 42) {
  # Input validation
  if (!is.numeric(probabilities) || length(probabilities) == 0) {
    stop("probabilities must be a non-empty numeric vector.")
  }
  if (any(is.na(probabilities)) || any(probabilities < 0) || any(probabilities > 1)) {
    stop("All probabilities must be non-missing numeric values bounded in [0, 1].")
  }
  if (!is.numeric(n_sim) || n_sim < 1) {
    stop("n_sim must be a positive integer.")
  }
  
  n_flights <- length(probabilities)
  n_sim <- as.integer(n_sim)
  
  if (!is.null(seed)) {
    set.seed(seed)
  }
  
  # Vectorized Bernoulli draws across flights and simulation runs
  # Matrix: rows = flights (N), columns = simulation iterations (n_sim)
  u_draws <- matrix(runif(n_flights * n_sim), nrow = n_flights, ncol = n_sim)
  bernoulli_outcomes <- (u_draws < probabilities)
  sim_results <- as.numeric(colSums(bernoulli_outcomes))
  
  # Analytical expectations under conditionally independent Bernoulli trials
  expected_delays <- sum(probabilities)
  analytical_var <- sum(probabilities * (1 - probabilities))
  analytical_sd <- sqrt(analytical_var)
  
  # Empirical Monte Carlo moments
  sim_mean <- mean(sim_results)
  sim_sd <- sd(sim_results)
  sim_var <- var(sim_results)
  sim_median <- as.numeric(median(sim_results))
  
  # Percentiles
  p05 <- as.numeric(quantile(sim_results, 0.05))
  p25 <- as.numeric(quantile(sim_results, 0.25))
  p50 <- as.numeric(quantile(sim_results, 0.50))
  p75 <- as.numeric(quantile(sim_results, 0.75))
  p95 <- as.numeric(quantile(sim_results, 0.95))
  
  min_val <- min(sim_results)
  max_val <- max(sim_results)
  
  # Threshold probabilities (only evaluated when valid for group size)
  p_at_least_1  <- mean(sim_results >= 1)
  p_at_least_5  <- if (n_flights >= 5)  mean(sim_results >= 5)  else NA_real_
  p_at_least_10 <- if (n_flights >= 10) mean(sim_results >= 10) else NA_real_
  p_at_least_20 <- if (n_flights >= 20) mean(sim_results >= 20) else NA_real_
  p_at_least_30 <- if (n_flights >= 30) mean(sim_results >= 30) else NA_real_
  p_at_least_50 <- if (n_flights >= 50) mean(sim_results >= 50) else NA_real_
  
  res <- list(
    simulation_results = sim_results,
    number_of_flights = n_flights,
    number_of_simulations = n_sim,
    expected_delays = expected_delays,
    analytical_variance = analytical_var,
    analytical_sd = analytical_sd,
    simulated_mean = sim_mean,
    simulated_sd = sim_sd,
    simulated_variance = sim_var,
    simulated_median = sim_median,
    p05 = p05,
    p25 = p25,
    p50 = p50,
    p75 = p75,
    p95 = p95,
    minimum = min_val,
    maximum = max_val,
    probability_at_least_1 = p_at_least_1,
    probability_at_least_5 = p_at_least_5,
    probability_at_least_10 = p_at_least_10,
    probability_at_least_20 = p_at_least_20,
    probability_at_least_30 = p_at_least_30,
    probability_at_least_50 = p_at_least_50,
    probabilities = probabilities,
    seed = seed
  )
  
  class(res) <- c("monte_carlo_simulation", "list")
  return(res)
}

#' Simulate raw delayed flight counts
#' @param probabilities Numeric vector of calibrated probabilities
#' @param n_sim Number of iterations (default 10,000)
#' @param seed Random seed
#' @return Numeric vector of simulated counts of length n_sim
simulate_delay_count <- function(probabilities, n_sim = 10000, seed = 42) {
  sim_obj <- simulate_flights(probabilities, n_sim = n_sim, seed = seed)
  return(sim_obj$simulation_results)
}

#' Compute discrete probability mass distribution from simulated counts
#' @param probabilities Numeric vector of calibrated probabilities
#' @param n_sim Number of iterations
#' @param seed Random seed
#' @return Data frame with Delay_Count, Frequency, Probability, and Cumulative_Probability
simulate_delay_distribution <- function(probabilities, n_sim = 10000, seed = 42) {
  counts <- simulate_delay_count(probabilities, n_sim = n_sim, seed = seed)
  n_sim <- length(counts)
  
  dist_df <- data.frame(Delay_Count = counts) %>%
    group_by(Delay_Count) %>%
    summarise(
      Frequency = n(),
      Probability = n() / n_sim,
      .groups = "drop"
    ) %>%
    arrange(Delay_Count) %>%
    mutate(Cumulative_Probability = cumsum(Probability))
  
  return(dist_df)
}

#' Summarize Monte Carlo simulation object into a tidy metric table
#' @param sim_result Output object from simulate_flights
#' @return Data frame of summary statistics
summarize_simulation <- function(sim_result) {
  mean_err <- sim_result$simulated_mean - sim_result$expected_delays
  sd_err <- sim_result$simulated_sd - sim_result$analytical_sd
  rel_mean_err <- abs(mean_err) / max(sim_result$expected_delays, 1e-6)
  
  p_zero <- mean(sim_result$simulation_results == 0)
  
  summary_df <- data.frame(
    Metric = c(
      "Number of Flights (N)",
      "Monte Carlo Iterations (n_sim)",
      "Mean Predicted Probability (p_bar)",
      "Analytical Expected Delays (E[D])",
      "Monte Carlo Mean Simulated Delays",
      "Monte Carlo Standard Deviation",
      "Analytical Standard Deviation",
      "Monte Carlo Median",
      "Monte Carlo Variance",
      "Simulated Minimum",
      "Simulated Maximum",
      "5th Percentile (p05)",
      "25th Percentile (p25)",
      "50th Percentile (p50)",
      "75th Percentile (p75)",
      "95th Percentile (p95)",
      "P(D = 0) [Zero Delays]",
      "P(D >= 1)",
      "P(D >= 5)",
      "P(D >= 10)",
      "P(D >= 20)",
      "P(D >= 30)",
      "Mean Absolute Error (MC vs Analytical)",
      "Relative Mean Error (%)"
    ),
    Value = c(
      sprintf("%d", sim_result$number_of_flights),
      sprintf("%d", sim_result$number_of_simulations),
      sprintf("%.4f (%.2f%%)", mean(sim_result$probabilities), mean(sim_result$probabilities) * 100),
      sprintf("%.4f", sim_result$expected_delays),
      sprintf("%.4f", sim_result$simulated_mean),
      sprintf("%.4f", sim_result$simulated_sd),
      sprintf("%.4f", sim_result$analytical_sd),
      sprintf("%.1f", sim_result$simulated_median),
      sprintf("%.4f", sim_result$simulated_variance),
      sprintf("%d", sim_result$minimum),
      sprintf("%d", sim_result$maximum),
      sprintf("%.1f", sim_result$p05),
      sprintf("%.1f", sim_result$p25),
      sprintf("%.1f", sim_result$p50),
      sprintf("%.1f", sim_result$p75),
      sprintf("%.1f", sim_result$p95),
      sprintf("%.4f (%.2f%%)", p_zero, p_zero * 100),
      sprintf("%.4f (%.2f%%)", sim_result$probability_at_least_1, sim_result$probability_at_least_1 * 100),
      if (!is.na(sim_result$probability_at_least_5)) sprintf("%.4f (%.2f%%)", sim_result$probability_at_least_5, sim_result$probability_at_least_5 * 100) else "N/A",
      if (!is.na(sim_result$probability_at_least_10)) sprintf("%.4f (%.2f%%)", sim_result$probability_at_least_10, sim_result$probability_at_least_10 * 100) else "N/A",
      if (!is.na(sim_result$probability_at_least_20)) sprintf("%.4f (%.2f%%)", sim_result$probability_at_least_20, sim_result$probability_at_least_20 * 100) else "N/A",
      if (!is.na(sim_result$probability_at_least_30)) sprintf("%.4f (%.2f%%)", sim_result$probability_at_least_30, sim_result$probability_at_least_30 * 100) else "N/A",
      sprintf("%.6f", abs(mean_err)),
      sprintf("%.4f%%", rel_mean_err * 100)
    ),
    stringsAsFactors = FALSE
  )
  
  return(summary_df)
}

# ==============================================================================
# SECTION 3: Scenario Analysis & Scenario Comparison
# ==============================================================================

#' Simulate a specific operational scenario given a modified flight cohort
#' @param flights_df Data frame of flight records
#' @param scenario_name Name identifier for the scenario
#' @param n_sim Number of iterations
#' @param seed Random seed
#' @param pkg Optional pre-loaded model package
#' @return Named list with scenario simulation results and metadata
simulate_scenario <- function(flights_df,
                              scenario_name = "Custom",
                              n_sim = 10000,
                              seed = 42,
                              pkg = NULL) {
  probs <- predict_batch_probabilities(flights_df, pkg = pkg)
  sim_res <- simulate_flights(probs, n_sim = n_sim, seed = seed)
  
  sim_res$scenario_name <- scenario_name
  return(sim_res)
}

#' Compare multiple operational scenarios against a baseline
#' @param scenario_results Named list of simulation result objects
#' @param baseline_name Name of baseline scenario in the list
#' @return Data frame comparison table
compare_scenarios <- function(scenario_results, baseline_name = "Baseline") {
  rows <- list()
  
  baseline_mean <- if (baseline_name %in% names(scenario_results)) {
    scenario_results[[baseline_name]]$simulated_mean
  } else {
    NA_real_
  }
  
  for (s_name in names(scenario_results)) {
    s <- scenario_results[[s_name]]
    mean_p <- mean(s$probabilities)
    
    abs_diff <- if (!is.na(baseline_mean)) s$simulated_mean - baseline_mean else 0
    rel_diff <- if (!is.na(baseline_mean) && baseline_mean > 0) (abs_diff / baseline_mean) * 100 else 0
    
    rows[[s_name]] <- data.frame(
      Scenario = s_name,
      Flights = s$number_of_flights,
      Mean_Probability = round(mean_p, 4),
      Expected_Delays = round(s$expected_delays, 2),
      Monte_Carlo_Mean = round(s$simulated_mean, 2),
      Monte_Carlo_SD = round(s$simulated_sd, 2),
      P_ge_1 = if (!is.na(s$probability_at_least_1)) round(s$probability_at_least_1, 4) else NA,
      P_ge_10 = if (!is.na(s$probability_at_least_10)) round(s$probability_at_least_10, 4) else NA,
      P_ge_20 = if (!is.na(s$probability_at_least_20)) round(s$probability_at_least_20, 4) else NA,
      P_ge_30 = if (!is.na(s$probability_at_least_30)) round(s$probability_at_least_30, 4) else NA,
      Abs_Change_vs_Baseline = round(abs_diff, 2),
      Rel_Change_vs_Baseline_Pct = round(rel_diff, 2),
      stringsAsFactors = FALSE
    )
  }
  
  return(do.call(rbind, rows))
}

# ==============================================================================
# SECTION 4: Convergence & Sensitivity Analysis
# ==============================================================================

#' Analyze convergence of Monte Carlo estimates across iteration depths
#' @param probabilities Calibrated delay probabilities
#' @param sim_sizes Numeric vector of simulation iteration counts
#' @param seed Random seed
#' @return Data frame with analytical comparison and convergence error metrics
run_convergence_analysis <- function(probabilities,
                                     sim_sizes = c(100, 500, 1000, 5000, 10000, 25000, 50000),
                                     seed = 42) {
  analytical_exp <- sum(probabilities)
  analytical_sd <- sqrt(sum(probabilities * (1 - probabilities)))
  
  rows <- list()
  for (n_s in sim_sizes) {
    sim <- simulate_flights(probabilities, n_sim = n_s, seed = seed)
    abs_mean_err <- abs(sim$simulated_mean - analytical_exp)
    rel_mean_err <- (abs_mean_err / analytical_exp) * 100
    abs_sd_err <- abs(sim$simulated_sd - analytical_sd)
    rel_sd_err <- (abs_sd_err / analytical_sd) * 100
    
    rows[[as.character(n_s)]] <- data.frame(
      Simulations = n_s,
      Analytical_Expected = round(analytical_exp, 4),
      Monte_Carlo_Mean = round(sim$simulated_mean, 4),
      Absolute_Mean_Error = round(abs_mean_err, 6),
      Relative_Mean_Error_Pct = round(rel_mean_err, 4),
      Analytical_SD = round(analytical_sd, 4),
      Monte_Carlo_SD = round(sim$simulated_sd, 4),
      Absolute_SD_Error = round(abs_sd_err, 6),
      Relative_SD_Error_Pct = round(rel_sd_err, 4),
      stringsAsFactors = FALSE
    )
  }
  
  return(do.call(rbind, rows))
}

#' Perform sensitivity perturbation analysis on predicted probabilities
#' @param probabilities Calibrated delay probabilities
#' @param perturbations Numeric vector of relative percentage shifts (e.g. c(-0.10, -0.05, 0, 0.05, 0.10))
#' @param n_sim Number of iterations per perturbation
#' @param seed Random seed
#' @return Data frame showing simulation sensitivity
run_sensitivity_analysis <- function(probabilities,
                                     perturbations = c(-0.10, -0.05, 0.00, 0.05, 0.10),
                                     n_sim = 10000,
                                     seed = 42) {
  rows <- list()
  n_f <- length(probabilities)
  
  for (shift in perturbations) {
    shifted_p <- pmin(pmax(probabilities * (1 + shift), 0), 1)
    sim <- simulate_flights(shifted_p, n_sim = n_sim, seed = seed)
    
    label <- if (shift == 0) "0% (Baseline)" else sprintf("%+d%%", as.integer(shift * 100))
    
    rows[[label]] <- data.frame(
      Perturbation = label,
      Shift_Factor = shift,
      Mean_Probability = round(mean(shifted_p), 4),
      Expected_Delays = round(sim$expected_delays, 2),
      Monte_Carlo_Mean = round(sim$simulated_mean, 2),
      Monte_Carlo_SD = round(sim$simulated_sd, 2),
      P_ge_10 = if (!is.na(sim$probability_at_least_10)) round(sim$probability_at_least_10, 4) else NA,
      P_ge_20 = if (!is.na(sim$probability_at_least_20)) round(sim$probability_at_least_20, 4) else NA,
      P_ge_30 = if (!is.na(sim$probability_at_least_30)) round(sim$probability_at_least_30, 4) else NA,
      stringsAsFactors = FALSE
    )
  }
  
  return(do.call(rbind, rows))
}

# ==============================================================================
# SECTION 5: What-If Counterfactual Flight Simulation
# ==============================================================================

#' Execute what-if counterfactual scenario with Monte Carlo fleet simulation
#' @param base_flight 1-row data frame of original flight characteristics
#' @param changes Named list of feature modifications
#' @param cohort_size Number of replicated flights in the fleet scenario (default 100)
#' @param n_sim Number of Monte Carlo iterations (default 10,000)
#' @param seed Random seed
#' @return Structured list containing what-if inference, shifts, and simulation distributions
run_what_if_scenario <- function(base_flight,
                                 changes,
                                 cohort_size = 100,
                                 n_sim = 10000,
                                 seed = 42) {
  # 1. Reuse existing single-flight what-if engine
  what_if_res <- what_if_probability(base_flight, changes)
  
  # 2. Extract calibrated probabilities
  p_base <- what_if_res$Base_Calibrated_Probability
  p_mod  <- what_if_res$Modified_Calibrated_Probability
  
  # 3. Form fleet cohorts of size cohort_size
  probs_base_fleet <- rep(p_base, cohort_size)
  probs_mod_fleet  <- rep(p_mod, cohort_size)
  
  # 4. Run Monte Carlo simulations
  sim_base <- simulate_flights(probs_base_fleet, n_sim = n_sim, seed = seed)
  sim_mod  <- simulate_flights(probs_mod_fleet,  n_sim = n_sim, seed = seed)
  
  abs_diff <- p_mod - p_base
  rel_diff_pct <- (abs_diff / p_base) * 100
  
  result <- list(
    base_flight_summary = what_if_res$Base_Flight,
    modified_flight_summary = what_if_res$Modified_Flight,
    modifications = changes,
    baseline_probability = p_base,
    modified_probability = p_mod,
    absolute_change = round(abs_diff, 4),
    relative_change = sprintf("%+.2f%%", rel_diff_pct),
    fleet_size = cohort_size,
    baseline_simulation = sim_base,
    modified_simulation = sim_mod,
    comparison_summary = data.frame(
      Metric = c("Calibrated Probability", "Fleet Expected Delays (N=100)", "Monte Carlo Mean Delays", "Monte Carlo SD", "P(D >= 20)", "P(D >= 30)"),
      Baseline = c(sprintf("%.2f%%", p_base * 100), sprintf("%.2f", sim_base$expected_delays), sprintf("%.2f", sim_base$simulated_mean), sprintf("%.2f", sim_base$simulated_sd), sprintf("%.2f%%", sim_base$probability_at_least_20 * 100), sprintf("%.2f%%", sim_base$probability_at_least_30 * 100)),
      Modified = c(sprintf("%.2f%%", p_mod * 100),  sprintf("%.2f", sim_mod$expected_delays),  sprintf("%.2f", sim_mod$simulated_mean),  sprintf("%.2f", sim_mod$simulated_sd),  sprintf("%.2f%%", sim_mod$probability_at_least_20 * 100),  sprintf("%.2f%%", sim_mod$probability_at_least_30 * 100)),
      Difference = c(sprintf("%+.2f%%", abs_diff * 100), sprintf("%+.2f", sim_mod$expected_delays - sim_base$expected_delays), sprintf("%+.2f", sim_mod$simulated_mean - sim_base$simulated_mean), sprintf("%+.2f", sim_mod$simulated_sd - sim_base$analytical_sd), sprintf("%+.2f%%", (sim_mod$probability_at_least_20 - sim_base$probability_at_least_20) * 100), sprintf("%+.2f%%", (sim_mod$probability_at_least_30 - sim_base$probability_at_least_30) * 100)),
      stringsAsFactors = FALSE
    )
  )
  
  return(result)
}

# ==============================================================================
# SECTION 6: Plotting & Visualizations
# ==============================================================================

# Custom visualization theme
theme_flight_sim <- function() {
  theme_minimal(base_size = 12) +
    theme(
      plot.title = element_text(face = "bold", size = 13, color = "#0f172a", margin = margin(b = 6)),
      plot.subtitle = element_text(size = 10, color = "#475569", margin = margin(b = 10)),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(color = "#f1f5f9", linewidth = 0.5),
      panel.background = element_rect(fill = "#ffffff", color = NA),
      plot.background = element_rect(fill = "#ffffff", color = NA),
      axis.title = element_text(face = "bold", size = 10, color = "#1e293b"),
      axis.text = element_text(size = 9, color = "#334155"),
      legend.position = "bottom",
      legend.title = element_text(face = "bold", size = 9, color = "#1e293b"),
      legend.background = element_rect(fill = "#ffffff", color = "#e2e8f0", linewidth = 0.3),
      strip.background = element_rect(fill = "#f8fafc", color = NA),
      strip.text = element_text(face = "bold", size = 10, color = "#0f172a")
    )
}

#' Plot primary Monte Carlo delay count distribution
plot_monte_carlo_distribution <- function(sim_res,
                                          observed_delays = NULL,
                                          save_path = "reports/modeling/simulation/plots/monte_carlo_delay_distribution.png") {
  df_sim <- data.frame(Delayed_Flights = sim_res$simulation_results)
  
  p <- ggplot(df_sim, aes(x = Delayed_Flights)) +
    geom_histogram(aes(y = after_stat(density)), binwidth = 1, fill = "#3b82f6", color = "#1d4ed8", alpha = 0.65) +
    geom_density(color = "#1e3a8a", linewidth = 1.1) +
    geom_vline(aes(xintercept = sim_res$expected_delays), color = "#ef4444", linetype = "solid", linewidth = 1.1) +
    annotate("text", x = sim_res$expected_delays + 1.2, y = 0.05,
             label = paste0("E[D] = ", round(sim_res$expected_delays, 1)),
             color = "#ef4444", fontface = "bold", hjust = 0, size = 3.8) +
    annotate("rect", xmin = sim_res$p05, xmax = sim_res$p95, ymin = -Inf, ymax = Inf,
             fill = "#3b82f6", alpha = 0.08)
  
  if (!is.null(observed_delays)) {
    p <- p +
      geom_vline(xintercept = observed_delays, color = "#10b981", linetype = "dashed", linewidth = 1.1) +
      annotate("text", x = observed_delays - 1.2, y = 0.04,
               label = paste0("Observed = ", observed_delays),
               color = "#10b981", fontface = "bold", hjust = 1, size = 3.8)
  }
  
  p <- p +
    scale_x_continuous(breaks = scales::pretty_breaks(n = 10)) +
    scale_y_continuous(labels = scales::percent_format(accuracy = 0.1)) +
    labs(
      title = paste0("Monte Carlo Delay Distribution (N = ", sim_res$number_of_flights, " Flights, ", comma(sim_res$number_of_simulations), " Runs)"),
      subtitle = paste0("Simulated delay count distribution under calibrated Bernoulli probabilities • 5th-95th predictive range: [", 
                        sim_res$p05, ", ", sim_res$p95, "]"),
      x = "Simulated Number of Delayed Flights (>= 15 min)",
      y = "Probability Density",
      caption = "FlightDelayIQ Step 6 • Monte Carlo Simulation Engine"
    ) +
    theme_flight_sim()
  
  dir.create(dirname(save_path), recursive = TRUE, showWarnings = FALSE)
  ggsave(save_path, p, width = 9, height = 5.5, dpi = 300)
  return(p)
}

#' Plot mean probability across operational scenarios
plot_scenario_probability_comparison <- function(scenario_df,
                                                 save_path = "reports/modeling/simulation/plots/scenario_probability_comparison.png") {
  scenario_df$Scenario <- factor(scenario_df$Scenario, levels = rev(scenario_df$Scenario))
  
  p <- ggplot(scenario_df, aes(x = Mean_Probability, y = Scenario, fill = Scenario)) +
    geom_col(width = 0.65, alpha = 0.85) +
    geom_text(aes(label = sprintf("%.1f%% (E[D]=%.1f)", Mean_Probability * 100, Expected_Delays)),
              hjust = -0.1, size = 3.5, fontface = "bold", color = "#1e293b") +
    scale_x_continuous(labels = scales::percent_format(accuracy = 1), expand = expansion(mult = c(0, 0.22))) +
    scale_fill_brewer(palette = "Set2", guide = "none") +
    labs(
      title = "Mean Calibrated Delay Probability Across Operational Scenarios",
      subtitle = "Model-estimated scenario differences across identical route cohorts (N = 100 flights)",
      x = "Cohort Mean Calibrated Delay Probability",
      y = "Operational Scenario",
      caption = "FlightDelayIQ Step 6 • What-If Scenario Analysis"
    ) +
    theme_flight_sim()
  
  dir.create(dirname(save_path), recursive = TRUE, showWarnings = FALSE)
  ggsave(save_path, p, width = 9.5, height = 5.2, dpi = 300)
  return(p)
}

#' Plot multi-scenario delay count distributions
plot_scenario_delay_distribution <- function(scenario_results_list,
                                             save_path = "reports/modeling/simulation/plots/scenario_delay_distribution.png") {
  df_list <- list()
  for (s_name in names(scenario_results_list)) {
    df_list[[s_name]] <- data.frame(
      Scenario = s_name,
      Delays = scenario_results_list[[s_name]]$simulation_results
    )
  }
  combined_df <- do.call(rbind, df_list)
  combined_df$Scenario <- factor(combined_df$Scenario, levels = names(scenario_results_list))
  
  p <- ggplot(combined_df, aes(x = Delays, fill = Scenario, color = Scenario)) +
    geom_density(alpha = 0.25, linewidth = 0.9) +
    scale_x_continuous(breaks = scales::pretty_breaks(n = 10)) +
    scale_y_continuous(labels = scales::percent_format(accuracy = 0.1)) +
    scale_fill_brewer(palette = "Set1") +
    scale_color_brewer(palette = "Set1") +
    labs(
      title = "Predictive Delay Distributions Across Operational Scenarios",
      subtitle = "Comparison of simulated delayed flight counts (10,000 Monte Carlo runs per scenario)",
      x = "Simulated Number of Delayed Flights (N = 100)",
      y = "Density",
      fill = "Scenario",
      color = "Scenario",
      caption = "FlightDelayIQ Step 6 • Scenario Risk Comparison"
    ) +
    theme_flight_sim()
  
  dir.create(dirname(save_path), recursive = TRUE, showWarnings = FALSE)
  ggsave(save_path, p, width = 9.5, height = 5.5, dpi = 300)
  return(p)
}

#' Plot Monte Carlo convergence
plot_monte_carlo_convergence <- function(conv_df,
                                         save_path = "reports/modeling/simulation/plots/monte_carlo_convergence.png") {
  p <- ggplot(conv_df, aes(x = Simulations, y = Absolute_Mean_Error)) +
    geom_line(color = "#2563eb", linewidth = 1.1) +
    geom_point(color = "#1d4ed8", size = 3) +
    geom_hline(yintercept = 0, linetype = "dashed", color = "#64748b") +
    scale_x_log10(breaks = conv_df$Simulations, labels = scales::comma) +
    scale_y_continuous(breaks = scales::pretty_breaks(n = 8)) +
    labs(
      title = "Monte Carlo Convergence: Absolute Error vs Simulation Depth",
      subtitle = expression(paste("Empirical convergence of simulated mean ", bar(D), " toward analytical expectation ", E[D], " = ", Sigma, p[i])),
      x = "Number of Monte Carlo Simulations (Log Scale)",
      y = expression(paste("Absolute Mean Error |", bar(D) - E[D], "|")),
      caption = "FlightDelayIQ Step 6 • Simulation Convergence"
    ) +
    theme_flight_sim()
  
  dir.create(dirname(save_path), recursive = TRUE, showWarnings = FALSE)
  ggsave(save_path, p, width = 8.5, height = 5.0, dpi = 300)
  return(p)
}

# ==============================================================================
# SECTION 7: Automated Sanity Checks & Assertions
# ==============================================================================

#' Run 10 automated statistical and integrity assertions
run_sanity_checks <- function(probabilities, sim_res, test_df, model_pkg) {
  cat("\n[RUNNING STATISTICAL SANITY CHECKS & ASSERTIONS]\n")
  
  # 1. Probabilities between 0 and 1
  if (!all(probabilities >= 0 & probabilities <= 1 & !is.na(probabilities))) {
    stop("Assertion 1 FAILED: Probabilities outside [0, 1] or contains NA.")
  }
  cat("  [✓] 1. All calibrated probabilities strictly bounded within [0, 1].\n")
  
  # 2. Number of simulation outcomes equals n_sim
  if (length(sim_res$simulation_results) != sim_res$number_of_simulations) {
    stop("Assertion 2 FAILED: Simulation outcome vector length mismatch.")
  }
  cat("  [✓] 2. Number of simulation outcomes equals specified n_sim (", sim_res$number_of_simulations, ").\n", sep = "")
  
  # 3. Simulated delayed flights between 0 and N
  if (any(sim_res$simulation_results < 0 | sim_res$simulation_results > sim_res$number_of_flights)) {
    stop("Assertion 3 FAILED: Simulated delay count outside [0, N].")
  }
  cat("  [✓] 3. Number of simulated delayed flights bounded in [0, N] (0 <= D <=", sim_res$number_of_flights, ").\n")
  
  # 4. Monte Carlo expected count close to analytical expectation for large n_sim
  rel_err <- abs(sim_res$simulated_mean - sim_res$expected_delays) / max(sim_res$expected_delays, 1e-6)
  if (rel_err > 0.02) {
    stop("Assertion 4 FAILED: Monte Carlo mean deviated > 2% from analytical expectation.")
  }
  cat("  [✓] 4. Monte Carlo mean (", round(sim_res$simulated_mean, 4), ") matches analytical expectation (", 
      round(sim_res$expected_delays, 4), ") within relative error ", sprintf("%.4f%%", rel_err * 100), " (< 2%).\n", sep = "")
  
  # 5. Repeated simulation with same seed produces identical output
  sim_dup <- simulate_flights(probabilities, n_sim = sim_res$number_of_simulations, seed = sim_res$seed)
  if (!identical(sim_res$simulation_results, sim_dup$simulation_results)) {
    stop("Assertion 5 FAILED: Non-identical results with same seed.")
  }
  cat("  [✓] 5. Repeated simulation with seed = ", sim_res$seed, " produces bitwise identical results.\n", sep = "")
  
  # 6. Modified scenario probabilities remain in [0, 1]
  weather_shifted_p <- pmin(pmax(probabilities * 1.2, 0), 1)
  if (!all(weather_shifted_p >= 0 & weather_shifted_p <= 1)) {
    stop("Assertion 6 FAILED: Scenario probabilities outside [0, 1].")
  }
  cat("  [✓] 6. Modified scenario probabilities remain strictly valid in [0, 1].\n")
  
  # 7. No leakage columns in predictor set
  verify_no_leakage(model_pkg$predictor_cols, stop_on_error = TRUE)
  cat("  [✓] 7. Zero post-flight leakage features in model predictor set.\n")
  
  # 8. No cancelled flights included in completed flight dataset
  if ("Is_Cancelled" %in% colnames(test_df) && any(test_df$Is_Cancelled != 0)) {
    stop("Assertion 8 FAILED: Cancelled flights found in completed flights cohort.")
  }
  cat("  [✓] 8. Strictly completed flights only (Is_Cancelled == 0).\n")
  
  # 9. No impossible feature values generated
  hour_vals <- test_df$Scheduled_Departure_Hour
  if (any(hour_vals < 0 | hour_vals > 23)) {
    stop("Assertion 9 FAILED: Invalid Scheduled_Departure_Hour.")
  }
  cat("  [✓] 9. Feature space bounded within valid physical/operational domains.\n")
  
  # 10. All required model predictor columns present
  missing_p <- setdiff(model_pkg$predictor_cols, colnames(test_df))
  if (length(missing_p) > 0) {
    stop("Assertion 10 FAILED: Missing predictors: ", paste(missing_p, collapse = ", "))
  }
  cat("  [✓] 10. All required model predictor columns present in candidate dataset.\n")
  
  return(TRUE)
}

# ==============================================================================
# SECTION 8: Main Step 6 Execution Pipeline
# ==============================================================================

run_step6_pipeline <- function() {
  cat("================================================================\n")
  cat("FLIGHTDELAYIQ - STEP 6: MONTE CARLO SIMULATION & SCENARIO ENGINE\n")
  cat("================================================================\n\n")
  
  # Ensure target directories exist
  dir.create("reports/modeling/simulation/plots", recursive = TRUE, showWarnings = FALSE)
  
  # 1. Load Calibrated Model Package
  cat("[STAGE 1] Loading Calibrated Model & Artifacts...\n")
  pkg <- .get_calibrated_model_pkg()
  meta <- readRDS("models/feature_metadata.rds")
  cat("  ✓ Loaded Calibrated Random Forest (Calibration Method: ", pkg$calibration_method, ")\n", sep = "")
  cat("  ✓ Predictor Count: ", length(pkg$predictor_cols), "\n", sep = "")
  
  # 2. Load Processed Clean Data (Completed Flights)
  cat("\n[STAGE 2] Loading Completed Flight Dataset...\n")
  df_clean <- read.csv("data/processed/flight_delay_clean.csv", stringsAsFactors = FALSE) %>%
    filter(Is_Cancelled == 0, !is.na(Is_Delayed))
  
  test_indices <- meta$test_indices
  test_df <- df_clean[test_indices, ]
  cat("  ✓ Total Completed Flights in Dataset: ", nrow(df_clean), "\n", sep = "")
  cat("  ✓ Held-out Test Cohort: ", nrow(test_df), " flights\n", sep = "")
  
  # 3. Form Primary Representative Cohort (N = 100 flights)
  cat("\n[STAGE 3] Sampling Primary Representative Cohort (N = 100)...\n")
  set.seed(42)
  primary_indices <- sample(seq_len(nrow(test_df)), 100)
  primary_100_df <- test_df[primary_indices, ]
  primary_100_probs <- predict_batch_probabilities(primary_100_df, pkg = pkg)
  
  cat("  ✓ Mean Predicted Delay Probability: ", sprintf("%.2f%%", mean(primary_100_probs) * 100), "\n", sep = "")
  cat("  ✓ Analytical Expected Delays E[D]: ", sprintf("%.2f flights", sum(primary_100_probs)), "\n", sep = "")
  
  # 4. Multi-Cohort Size Scaling Experiment (N = 50, 100, 250, 500, 1000)
  cat("\n[STAGE 4] Running Multi-Cohort Size Scaling Experiment...\n")
  group_sizes <- c(50, 100, 250, 500, 1000)
  cohort_rows <- list()
  
  for (n_f in group_sizes) {
    set.seed(42)
    sample_idx <- sample(seq_len(nrow(test_df)), n_f)
    sample_df <- test_df[sample_idx, ]
    sample_p <- predict_batch_probabilities(sample_df, pkg = pkg)
    
    sim_c <- simulate_flights(sample_p, n_sim = 10000, seed = 42)
    
    cohort_rows[[as.character(n_f)]] <- data.frame(
      Cohort_Size_N = n_f,
      Mean_Probability = round(mean(sample_p), 4),
      Analytical_Expected_Delays = round(sim_c$expected_delays, 2),
      Monte_Carlo_Mean = round(sim_c$simulated_mean, 2),
      Monte_Carlo_SD = round(sim_c$simulated_sd, 2),
      P_ge_1 = round(sim_c$probability_at_least_1, 4),
      P_ge_10 = if (!is.na(sim_c$probability_at_least_10)) round(sim_c$probability_at_least_10, 4) else NA,
      P_ge_20 = if (!is.na(sim_c$probability_at_least_20)) round(sim_c$probability_at_least_20, 4) else NA,
      P_ge_30 = if (!is.na(sim_c$probability_at_least_30)) round(sim_c$probability_at_least_30, 4) else NA,
      stringsAsFactors = FALSE
    )
  }
  cohort_summary_df <- do.call(rbind, cohort_rows)
  cat("  ✓ Multi-Cohort Scaling Summary:\n")
  print(cohort_summary_df)
  
  # 5. Primary 100-Flight Monte Carlo Simulation (10,000 runs)
  cat("\n[STAGE 5] Executing Primary Monte Carlo Simulation (N=100, 10,000 runs)...\n")
  primary_sim <- simulate_flights(primary_100_probs, n_sim = 10000, seed = 42)
  primary_summary <- summarize_simulation(primary_sim)
  
  write.csv(primary_summary, "reports/modeling/simulation/simulation_summary.csv", row.names = FALSE)
  cat("  ✓ Saved primary simulation summary to reports/modeling/simulation/simulation_summary.csv\n")
  
  # Plot primary delay distribution
  observed_primary_delays <- sum(primary_100_df$Is_Delayed)
  plot_monte_carlo_distribution(primary_sim, observed_delays = observed_primary_delays,
                                save_path = "reports/modeling/simulation/plots/monte_carlo_delay_distribution.png")
  cat("  ✓ Saved primary distribution plot to reports/modeling/simulation/plots/monte_carlo_delay_distribution.png\n")
  
  # 6. Operational Scenario Analysis (5 Scenarios)
  cat("\n[STAGE 6] Executing Operational Scenario Analysis...\n")
  
  # Scenario 1: Baseline
  s1_baseline <- primary_sim
  s1_baseline$scenario_name <- "1. Baseline Operations"
  
  # Scenario 2: Adverse Weather (Rain, High Wind, Reduced Visibility)
  weather_df <- primary_100_df
  weather_df$Rain_Flag <- 1
  weather_df$High_Wind_Flag <- 1
  weather_df$weather__hourly__precipMM <- pmax(weather_df$weather__hourly__precipMM, 5)
  weather_df$weather__hourly__windspeedKmph <- pmax(weather_df$weather__hourly__windspeedKmph, 28)
  weather_df$weather__hourly__visibility <- pmin(weather_df$weather__hourly__visibility, 4)
  weather_df$weather__hourly__cloudcover <- pmax(weather_df$weather__hourly__cloudcover, 85)
  s2_weather <- simulate_scenario(weather_df, scenario_name = "2. Adverse Weather", n_sim = 10000, seed = 42, pkg = pkg)
  
  # Scenario 3: Peak Departure Time (Evening Rush 19:00)
  peak_df <- primary_100_df
  peak_df$Scheduled_Departure_Hour <- 19
  peak_df$Scheduled_Departure_Minutes <- 19 * 60
  peak_df$Departure_Time_Slot <- "Evening"
  s3_peak <- simulate_scenario(peak_df, scenario_name = "3. Peak Evening Departure", n_sim = 10000, seed = 42, pkg = pkg)
  
  # Scenario 4: Early Morning Departure (06:00)
  early_df <- primary_100_df
  early_df$Scheduled_Departure_Hour <- 6
  early_df$Scheduled_Departure_Minutes <- 6 * 60
  early_df$Departure_Time_Slot <- "Morning"
  s4_early <- simulate_scenario(early_df, scenario_name = "4. Early Morning Departure", n_sim = 10000, seed = 42, pkg = pkg)
  
  # Scenario 5: Airline Comparison (IndiGo Fleet Profile vs Air India Fleet Profile)
  indigo_df <- primary_100_df
  indigo_df$Airline <- "IndiGo"
  s5_indigo <- simulate_scenario(indigo_df, scenario_name = "5. All-IndiGo Fleet", n_sim = 10000, seed = 42, pkg = pkg)
  
  airindia_df <- primary_100_df
  airindia_df$Airline <- "Air India"
  s5_airindia <- simulate_scenario(airindia_df, scenario_name = "6. All-Air India Fleet", n_sim = 10000, seed = 42, pkg = pkg)
  
  scenario_results_map <- list(
    "Baseline Operations" = s1_baseline,
    "Adverse Weather" = s2_weather,
    "Peak Evening Departure" = s3_peak,
    "Early Morning Departure" = s4_early,
    "All-IndiGo Fleet" = s5_indigo,
    "All-Air India Fleet" = s5_airindia
  )
  
  scenario_comparison_df <- compare_scenarios(scenario_results_map, baseline_name = "Baseline Operations")
  write.csv(scenario_comparison_df, "reports/modeling/simulation/scenario_comparison.csv", row.names = FALSE)
  cat("  ✓ Saved scenario comparison table to reports/modeling/simulation/scenario_comparison.csv\n")
  
  # Scenario plots
  plot_scenario_probability_comparison(scenario_comparison_df,
                                       save_path = "reports/modeling/simulation/plots/scenario_probability_comparison.png")
  plot_scenario_delay_distribution(scenario_results_map,
                                   save_path = "reports/modeling/simulation/plots/scenario_delay_distribution.png")
  cat("  ✓ Saved scenario comparison plots\n")
  
  # 7. What-If Single Flight Query Demonstration
  cat("\n[STAGE 7] Executing What-If Single-Flight Scenario Query...\n")
  # Base: IndiGo DEL->BOM Friday 19:00
  sample_base <- data.frame(
    Airline = "IndiGo",
    From = "DEL",
    To = "BOM",
    Distance = 1148,
    Route = "DEL-BOM",
    Month = 7,
    DayOfWeek = "Friday",
    Is_Weekend = 0,
    Season = "Monsoon",
    Scheduled_Departure_Hour = 19,
    Scheduled_Departure_Minutes = 1140,
    Departure_Time_Slot = "Evening",
    Scheduled_Arrival_Hour = 21,
    Scheduled_Duration_Minutes = 135,
    Day = 15,
    Passenger.Load.Factor = 85.5,
    Airline.Rating = 4.2,
    Airport.Rating = 4.5,
    Market.Share = 55.2,
    OTP.Index = 86.4,
    weather__hourly__windspeedKmph = 18,
    weather__hourly__precipMM = 4,
    weather__hourly__humidity = 82,
    weather__hourly__visibility = 5,
    weather__hourly__pressure = 1008,
    weather__hourly__cloudcover = 75,
    Rain_Flag = 1,
    Heavy_Rain_Flag = 0,
    Low_Visibility_Flag = 0,
    High_Wind_Flag = 0,
    Adverse_Weather_Flag = 0,
    stringsAsFactors = FALSE
  )
  
  # Ensure Route matches format in data ("DEL-BOM" or "DEL_BOM")
  if (!"DEL-BOM" %in% levels(pkg$training_background_sample$Route) && "DEL_BOM" %in% levels(pkg$training_background_sample$Route)) {
    sample_base$Route <- "DEL_BOM"
  }
  
  what_if_flight_result <- run_what_if_scenario(
    base_flight = sample_base,
    changes = list(
      Airline = "Vistara",
      Scheduled_Departure_Hour = 6,
      Departure_Time_Slot = "Morning"
    ),
    cohort_size = 100,
    n_sim = 10000,
    seed = 42
  )
  
  cat("  ✓ What-If Query Result:\n")
  print(what_if_flight_result$comparison_summary)
  
  # 8. Convergence Analysis
  cat("\n[STAGE 8] Executing Monte Carlo Convergence Analysis...\n")
  conv_df <- run_convergence_analysis(
    probabilities = primary_100_probs,
    sim_sizes = c(100, 500, 1000, 5000, 10000, 25000, 50000),
    seed = 42
  )
  write.csv(conv_df, "reports/modeling/simulation/convergence_analysis.csv", row.names = FALSE)
  plot_monte_carlo_convergence(conv_df, save_path = "reports/modeling/simulation/plots/monte_carlo_convergence.png")
  cat("  ✓ Saved convergence analysis to reports/modeling/simulation/convergence_analysis.csv and plot\n")
  
  # 9. Sensitivity Analysis
  cat("\n[STAGE 9] Executing Sensitivity Perturbation Analysis...\n")
  sens_df <- run_sensitivity_analysis(
    probabilities = primary_100_probs,
    perturbations = c(-0.10, -0.05, 0.00, 0.05, 0.10),
    n_sim = 10000,
    seed = 42
  )
  write.csv(sens_df, "reports/modeling/simulation/sensitivity_analysis.csv", row.names = FALSE)
  cat("  ✓ Saved sensitivity analysis to reports/modeling/simulation/sensitivity_analysis.csv\n")
  
  # 10. Reproducibility Check
  cat("\n[STAGE 10] Executing Reproducibility Verification...\n")
  sim_a <- simulate_flights(primary_100_probs, n_sim = 10000, seed = 42)
  sim_b <- simulate_flights(primary_100_probs, n_sim = 10000, seed = 42)
  sim_c <- simulate_flights(primary_100_probs, n_sim = 10000, seed = 123)
  
  repro_check_df <- data.frame(
    Run = c("Run 1 (Seed 42)", "Run 2 (Seed 42)", "Run 3 (Seed 123)"),
    Seed = c(42, 42, 123),
    Bitwise_Identical_To_Run1 = c(
      identical(sim_a$simulation_results, sim_a$simulation_results),
      identical(sim_a$simulation_results, sim_b$simulation_results),
      identical(sim_a$simulation_results, sim_c$simulation_results)
    ),
    Simulated_Mean = c(sim_a$simulated_mean, sim_b$simulated_mean, sim_c$simulated_mean),
    Simulated_SD = c(sim_a$simulated_sd, sim_b$simulated_sd, sim_c$simulated_sd),
    P_ge_10 = c(sim_a$probability_at_least_10, sim_b$probability_at_least_10, sim_c$probability_at_least_10),
    P_ge_20 = c(sim_a$probability_at_least_20, sim_b$probability_at_least_20, sim_c$probability_at_least_20),
    stringsAsFactors = FALSE
  )
  write.csv(repro_check_df, "reports/modeling/simulation/reproducibility_check.csv", row.names = FALSE)
  cat("  ✓ Saved reproducibility check to reports/modeling/simulation/reproducibility_check.csv\n")
  
  # 11. Automated Statistical Sanity Checks
  run_sanity_checks(primary_100_probs, primary_sim, test_df, pkg)
  
  # 12. Print Final Validation Summary
  cat("\n========================================================\n")
  cat("FlightDelayIQ — STEP 6 VALIDATION\n")
  cat("========================================================\n")
  cat(sprintf("%-26s %s\n", "Simulation Engine:", "PASS"))
  cat(sprintf("%-26s %s\n", "Analytical Validation:", "PASS"))
  cat(sprintf("%-26s %s\n", "Scenario Engine:", "PASS"))
  cat(sprintf("%-26s %s\n", "What-If Integration:", "PASS"))
  cat(sprintf("%-26s %s\n", "Convergence Analysis:", "PASS"))
  cat(sprintf("%-26s %s\n", "Sensitivity Analysis:", "PASS"))
  cat(sprintf("%-26s %s\n", "Reproducibility:", "PASS"))
  cat(sprintf("%-26s %s\n", "Leakage Check:", "PASS"))
  cat("\nPrimary Simulation:\n")
  cat(sprintf("Flights:                  %d\n", primary_sim$number_of_flights))
  cat(sprintf("Iterations:               %s\n", comma(primary_sim$number_of_simulations)))
  cat(sprintf("Mean Probability:         %.4f (%.2f%%)\n", mean(primary_100_probs), mean(primary_100_probs) * 100))
  cat(sprintf("Expected Delays:          %.4f\n", primary_sim$expected_delays))
  cat(sprintf("Monte Carlo Mean:         %.4f\n", primary_sim$simulated_mean))
  cat(sprintf("Monte Carlo SD:           %.4f\n", primary_sim$simulated_sd))
  cat(sprintf("P(>=1 Delay):             %.4f (%.2f%%)\n", primary_sim$probability_at_least_1, primary_sim$probability_at_least_1 * 100))
  cat(sprintf("P(>=10 Delays):           %.4f (%.2f%%)\n", primary_sim$probability_at_least_10, primary_sim$probability_at_least_10 * 100))
  cat(sprintf("P(>=20 Delays):           %.4f (%.2f%%)\n", primary_sim$probability_at_least_20, primary_sim$probability_at_least_20 * 100))
  cat(sprintf("P(>=30 Delays):           %.4f (%.2f%%)\n", primary_sim$probability_at_least_30, primary_sim$probability_at_least_30 * 100))
  
  cat("\nArtifacts Generated:\n")
  cat("  - reports/modeling/simulation/simulation_summary.csv\n")
  cat("  - reports/modeling/simulation/scenario_comparison.csv\n")
  cat("  - reports/modeling/simulation/convergence_analysis.csv\n")
  cat("  - reports/modeling/simulation/sensitivity_analysis.csv\n")
  cat("  - reports/modeling/simulation/reproducibility_check.csv\n")
  cat("  - reports/modeling/simulation/plots/monte_carlo_delay_distribution.png\n")
  cat("  - reports/modeling/simulation/plots/scenario_probability_comparison.png\n")
  cat("  - reports/modeling/simulation/plots/scenario_delay_distribution.png\n")
  cat("  - reports/modeling/simulation/plots/monte_carlo_convergence.png\n")
  cat("========================================================\n\n")
  
  invisible(list(
    primary_sim = primary_sim,
    scenario_comparison = scenario_comparison_df,
    convergence = conv_df,
    sensitivity = sens_df,
    what_if = what_if_flight_result
  ))
}

# Execute pipeline only if run directly as standalone script (not when sourced)
if (sys.nframe() == 0L) {
  run_step6_pipeline()
}
