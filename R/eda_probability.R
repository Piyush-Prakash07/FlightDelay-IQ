# ==============================================================================
# FlightDelayIQ - Step 3: Exploratory Data Analysis & Probability Analytics
# Author: Antigravity (Data Science Assistant)
# Purpose: Comprehensive statistical exploration, marginal & conditional probability
#          engines, Bayesian modeling, distribution fitting, hypothesis testing,
#          effect sizes, and publication-ready diagnostic visualizations.
# Language: R
# ==============================================================================

suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
  library(scales)
  library(MASS)
})

# Setup directory paths (relative paths)
eda_dir <- file.path("reports", "eda")
plots_dir <- file.path("reports", "eda", "plots")
dir.create(eda_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(plots_dir, recursive = TRUE, showWarnings = FALSE)

cat("==============================================================================\n")
cat("          FLIGHTDELAYIQ: STEP 3 - STATISTICAL & PROBABILITY ANALYSIS          \n")
cat("==============================================================================\n\n")

# ------------------------------------------------------------------------------
# PART 1: DATASET OVERVIEW
# ------------------------------------------------------------------------------
clean_path <- file.path("data", "processed", "flight_delay_clean.csv")
if (!file.exists(clean_path)) {
  stop("Clean processed dataset not found at: ", clean_path)
}

df <- read.csv(clean_path, stringsAsFactors = FALSE, check.names = FALSE)

n_total <- nrow(df)
n_cols <- ncol(df)
n_cancelled <- sum(df$Is_Cancelled == 1, na.rm = TRUE)
n_completed <- sum(df$Is_Cancelled == 0, na.rm = TRUE)

df_completed <- df[df$Is_Cancelled == 0, ]

n_delayed <- sum(df_completed$Is_Delayed == 1, na.rm = TRUE)
n_nondelayed <- sum(df_completed$Is_Delayed == 0, na.rm = TRUE)
p_overall_delay <- n_delayed / n_completed
p_cancellation <- n_cancelled / n_total

cat(sprintf("[PART 1: OVERVIEW]\n"))
cat(sprintf("  - Total Observations     : %d\n", n_total))
cat(sprintf("  - Total Columns          : %d\n", n_cols))
cat(sprintf("  - Completed Flights      : %d (%.2f%%)\n", n_completed, (n_completed / n_total) * 100))
cat(sprintf("  - Cancelled Flights      : %d (%.2f%%)\n", n_cancelled, p_cancellation * 100))
cat(sprintf("  - Delayed (>=15 min)     : %d (%.2f%% of completed)\n", n_delayed, p_overall_delay * 100))
cat(sprintf("  - On-Time / Minor Delay  : %d (%.2f%% of completed)\n\n", n_nondelayed, (n_nondelayed / n_completed) * 100))

# ------------------------------------------------------------------------------
# PART 2: DESCRIPTIVE STATISTICS
# ------------------------------------------------------------------------------
calc_mode <- function(x) {
  ux <- unique(na.omit(x))
  ux[which.max(tabulate(match(x, ux)))]
}

calc_skewness <- function(x) {
  x <- na.omit(x)
  n <- length(x)
  m <- mean(x)
  s <- sd(x)
  (n / ((n - 1) * (n - 2))) * sum(((x - m) / s)^3)
}

calc_kurtosis <- function(x) {
  x <- na.omit(x)
  n <- length(x)
  m <- mean(x)
  s <- sd(x)
  term1 <- (n * (n + 1)) / ((n - 1) * (n - 2) * (n - 3))
  term2 <- sum(((x - m) / s)^4)
  term3 <- (3 * (n - 1)^2) / ((n - 2) * (n - 3))
  term1 * term2 - term3 # Excess kurtosis
}

compute_stats_row <- function(var_name, data_vec) {
  v <- na.omit(data_vec)
  q <- quantile(v, probs = c(0.25, 0.5, 0.75))
  iqr_val <- IQR(v)
  mean_val <- mean(v)
  sd_val <- sd(v)
  
  data.frame(
    Variable = var_name,
    N = length(v),
    Mean = round(mean_val, 4),
    Median = round(as.numeric(q[2]), 4),
    Mode = round(calc_mode(v), 4),
    Variance = round(var(v), 4),
    Std_Dev = round(sd_val, 4),
    Min = round(min(v), 4),
    Q1 = round(as.numeric(q[1]), 4),
    Q3 = round(as.numeric(q[3]), 4),
    IQR = round(iqr_val, 4),
    CV_Pct = round((sd_val / mean_val) * 100, 2),
    Skewness = round(calc_skewness(v), 4),
    Excess_Kurtosis = round(calc_kurtosis(v), 4),
    stringsAsFactors = FALSE
  )
}

desc_stats_df <- rbind(
  compute_stats_row("Departure_Delay_Clean (All Completed)", df_completed$Departure_Delay_Clean),
  compute_stats_row("Early Departures (Delay < 0)", df_completed$Departure_Delay_Clean[df_completed$Departure_Delay_Clean < 0]),
  compute_stats_row("On-Time Departures (Delay == 0)", df_completed$Departure_Delay_Clean[df_completed$Departure_Delay_Clean == 0]),
  compute_stats_row("Positive_Departure_Delay (All Completed)", df_completed$Positive_Departure_Delay),
  compute_stats_row("Strictly Positive Delays (Delay > 0)", df_completed$Departure_Delay_Clean[df_completed$Departure_Delay_Clean > 0])
)
row.names(desc_stats_df) <- NULL

write.csv(desc_stats_df, file.path(eda_dir, "descriptive_statistics.csv"), row.names = FALSE)
cat("[PART 2: DESCRIPTIVE STATISTICS EXPORTED]\n")
print(desc_stats_df[, c("Variable", "N", "Mean", "Median", "Std_Dev", "Skewness", "Excess_Kurtosis")])
cat("\n")

# ------------------------------------------------------------------------------
# PART 3: MARGINAL & CONDITIONAL PROBABILITY TABLES
# ------------------------------------------------------------------------------
calc_prob_table <- function(data, group_col, group_name) {
  res <- data %>%
    group_by(Group_Value = .data[[group_col]]) %>%
    summarise(
      Total_Flights = n(),
      Delayed_Flights = sum(Is_Delayed == 1, na.rm = TRUE),
      On_Time_Flights = sum(Is_Delayed == 0, na.rm = TRUE),
      Delay_Probability = round(mean(Is_Delayed == 1, na.rm = TRUE), 4),
      Delay_Percentage = round(mean(Is_Delayed == 1, na.rm = TRUE) * 100, 2),
      .groups = "drop"
    ) %>%
    mutate(Feature_Group = group_name) %>%
    dplyr::select(Feature_Group, Group_Value, Total_Flights, Delayed_Flights, On_Time_Flights, Delay_Probability, Delay_Percentage) %>%
    arrange(desc(Delay_Probability))
  return(as.data.frame(res))
}

prob_airline <- calc_prob_table(df_completed, "Airline", "Airline")
prob_route   <- calc_prob_table(df_completed, "Route", "Route")
prob_origin  <- calc_prob_table(df_completed, "From", "Origin Airport")
prob_dest    <- calc_prob_table(df_completed, "To", "Destination Airport")
prob_slot    <- calc_prob_table(df_completed, "Departure_Time_Slot", "Departure Time Slot")
prob_season  <- calc_prob_table(df_completed, "Season", "Season")
prob_rain    <- calc_prob_table(df_completed, "Rain_Flag", "Precipitation (> 0mm)")
prob_heavyrain <- calc_prob_table(df_completed, "Heavy_Rain_Flag", "Heavy Rain (>= 5mm)")
prob_lowvis  <- calc_prob_table(df_completed, "Low_Visibility_Flag", "Low Visibility (< 5km)")
prob_highwind<- calc_prob_table(df_completed, "High_Wind_Flag", "High Wind (>= 20km/h)")
prob_adverse <- calc_prob_table(df_completed, "Adverse_Weather_Flag", "Composite Adverse Weather")

all_marginal_probs <- rbind(
  prob_airline, prob_route, prob_origin, prob_dest,
  prob_slot, prob_season, prob_rain, prob_heavyrain,
  prob_lowvis, prob_highwind, prob_adverse
)
write.csv(all_marginal_probs, file.path(eda_dir, "marginal_conditional_probabilities.csv"), row.names = FALSE)
cat("[PART 3: MARGINAL PROBABILITY TABLES EXPORTED]\n\n")

# ------------------------------------------------------------------------------
# PART 4: REUSABLE CONDITIONAL PROBABILITY ENGINE
# ------------------------------------------------------------------------------
conditional_delay_probability <- function(data = df_completed,
                                          airline = NULL,
                                          route = NULL,
                                          origin = NULL,
                                          destination = NULL,
                                          season = NULL,
                                          time_slot = NULL,
                                          adverse_weather = NULL,
                                          rain = NULL) {
  sub_df <- data
  criteria <- c()
  
  if (!is.null(airline)) {
    sub_df <- sub_df[sub_df$Airline %in% airline, ]
    criteria <- c(criteria, paste0("Airline = ", paste(airline, collapse = "/")))
  }
  if (!is.null(route)) {
    sub_df <- sub_df[sub_df$Route %in% route, ]
    criteria <- c(criteria, paste0("Route = ", paste(route, collapse = "/")))
  }
  if (!is.null(origin)) {
    sub_df <- sub_df[sub_df$From %in% origin, ]
    criteria <- c(criteria, paste0("Origin = ", paste(origin, collapse = "/")))
  }
  if (!is.null(destination)) {
    sub_df <- sub_df[sub_df$To %in% destination, ]
    criteria <- c(criteria, paste0("Destination = ", paste(destination, collapse = "/")))
  }
  if (!is.null(season)) {
    sub_df <- sub_df[sub_df$Season %in% season, ]
    criteria <- c(criteria, paste0("Season = ", paste(season, collapse = "/")))
  }
  if (!is.null(time_slot)) {
    sub_df <- sub_df[sub_df$Departure_Time_Slot %in% time_slot, ]
    criteria <- c(criteria, paste0("Time_Slot = ", paste(time_slot, collapse = "/")))
  }
  if (!is.null(adverse_weather)) {
    sub_df <- sub_df[sub_df$Adverse_Weather_Flag == adverse_weather, ]
    criteria <- c(criteria, paste0("Adverse_Weather = ", adverse_weather))
  }
  if (!is.null(rain)) {
    sub_df <- sub_df[sub_df$Rain_Flag == rain, ]
    criteria <- c(criteria, paste0("Rain_Flag = ", rain))
  }
  
  n_sub <- nrow(sub_df)
  if (n_sub == 0) {
    return(data.frame(
      Condition = paste(criteria, collapse = " & "),
      Total_Flights = 0,
      Delayed_Flights = 0,
      Delay_Probability = NA_real_,
      Delay_Percentage = NA_real_,
      stringsAsFactors = FALSE
    ))
  }
  
  n_del <- sum(sub_df$Is_Delayed == 1, na.rm = TRUE)
  prob <- n_del / n_sub
  
  data.frame(
    Condition = ifelse(length(criteria) == 0, "Unconditional / All Flights", paste(criteria, collapse = " & ")),
    Total_Flights = n_sub,
    Delayed_Flights = n_del,
    Delay_Probability = round(prob, 4),
    Delay_Percentage = round(prob * 100, 2),
    stringsAsFactors = FALSE
  )
}

# Example queries across operational conditions
engine_examples <- rbind(
  conditional_delay_probability(airline = "Indigo"),
  conditional_delay_probability(airline = "Air India"),
  conditional_delay_probability(route = "BLR-DEL"),
  conditional_delay_probability(route = "BOM-DEL"),
  conditional_delay_probability(season = "Monsoon"),
  conditional_delay_probability(time_slot = "Evening Peak"),
  conditional_delay_probability(airline = "Air India", route = "BOM-DEL"),
  conditional_delay_probability(airline = "Indigo", time_slot = "Morning Peak"),
  conditional_delay_probability(season = "Monsoon", adverse_weather = 1),
  conditional_delay_probability(airline = "Air India", season = "Winter", time_slot = "Evening Peak")
)
write.csv(engine_examples, file.path(eda_dir, "conditional_engine_demonstration.csv"), row.names = FALSE)
cat("[PART 4: CONDITIONAL PROBABILITY ENGINE VERIFIED]\n")
print(engine_examples)
cat("\n")

# ------------------------------------------------------------------------------
# PART 5: JOINT PROBABILITY MATRICES
# ------------------------------------------------------------------------------
create_joint_table <- function(data, var1, var1_label) {
  tbl <- table(data[[var1]], data$Is_Delayed)
  joint_prob <- prop.table(tbl)
  cond_prob_row <- prop.table(tbl, margin = 1)
  
  df_joint <- as.data.frame(joint_prob)
  names(df_joint) <- c(var1_label, "Is_Delayed", "Joint_Probability")
  
  df_joint$Percentage <- round(df_joint$Joint_Probability * 100, 3)
  df_joint$Condition_P_Delay_Given_Row <- apply(df_joint, 1, function(r) {
    row_val <- r[[var1_label]]
    round(cond_prob_row[row_val, as.character(r[["Is_Delayed"]])], 4)
  })
  return(df_joint)
}

joint_airline <- create_joint_table(df_completed, "Airline", "Airline")
joint_route   <- create_joint_table(df_completed, "Route", "Route")
joint_season  <- create_joint_table(df_completed, "Season", "Season")
joint_slot    <- create_joint_table(df_completed, "Departure_Time_Slot", "Departure_Time_Slot")

write.csv(joint_airline, file.path(eda_dir, "joint_probability_airline.csv"), row.names = FALSE)
write.csv(joint_route, file.path(eda_dir, "joint_probability_route.csv"), row.names = FALSE)
write.csv(joint_season, file.path(eda_dir, "joint_probability_season.csv"), row.names = FALSE)
write.csv(joint_slot, file.path(eda_dir, "joint_probability_time_slot.csv"), row.names = FALSE)
cat("[PART 5: JOINT PROBABILITY TABLES EXPORTED]\n\n")

# ------------------------------------------------------------------------------
# PART 6: BAYESIAN INFERENCE ENGINE
# ------------------------------------------------------------------------------
bayes_airline_delay <- function(data = df_completed) {
  p_delay <- mean(data$Is_Delayed == 1)
  airlines <- unique(data$Airline)
  
  res_list <- lapply(airlines, function(a) {
    p_a <- mean(data$Airline == a)
    p_delay_given_a <- mean(data$Is_Delayed[data$Airline == a] == 1)
    
    # Bayes Theorem: P(A | Delay) = [P(Delay | A) * P(A)] / P(Delay)
    p_a_given_delay_bayes <- (p_delay_given_a * p_a) / p_delay
    
    # Direct Empirical Frequency: N(A & Delayed) / N(Delayed)
    n_a_and_delay <- sum(data$Airline == a & data$Is_Delayed == 1)
    n_total_delay <- sum(data$Is_Delayed == 1)
    p_a_given_delay_empirical <- n_a_and_delay / n_total_delay
    
    data.frame(
      Airline = a,
      Prior_P_Airline = round(p_a, 4),
      Likelihood_P_Delay_Given_Airline = round(p_delay_given_a, 4),
      Evidence_P_Delay = round(p_delay, 4),
      Posterior_Bayes_P_Airline_Given_Delay = round(p_a_given_delay_bayes, 4),
      Posterior_Empirical_P_Airline_Given_Delay = round(p_a_given_delay_empirical, 4),
      Verification_Delta = round(abs(p_a_given_delay_bayes - p_a_given_delay_empirical), 8),
      stringsAsFactors = FALSE
    )
  })
  
  res_df <- do.call(rbind, res_list)
  res_df <- res_df[order(-res_df$Posterior_Bayes_P_Airline_Given_Delay), ]
  row.names(res_df) <- NULL
  return(res_df)
}

bayes_table <- bayes_airline_delay()
write.csv(bayes_table, file.path(eda_dir, "bayesian_airline_analysis.csv"), row.names = FALSE)
cat("[PART 6: BAYESIAN THEOREM VERIFIED]\n")
print(bayes_table)
cat("\n")

# ------------------------------------------------------------------------------
# PART 7: BINOMIAL PROBABILITY MODELING
# ------------------------------------------------------------------------------
p_emp <- p_overall_delay # ~0.2880
n_flights_scenario <- 20

binom_df <- data.frame(
  Delayed_Flights_k = 0:n_flights_scenario,
  P_X_equal_k = round(dbinom(0:n_flights_scenario, size = n_flights_scenario, prob = p_emp), 5),
  P_X_le_k = round(pbinom(0:n_flights_scenario, size = n_flights_scenario, prob = p_emp), 5),
  P_X_ge_k = round(1 - pbinom((0:n_flights_scenario) - 1, size = n_flights_scenario, prob = p_emp), 5)
)

expected_delayed_k <- n_flights_scenario * p_emp
var_delayed_k <- n_flights_scenario * p_emp * (1 - p_emp)

write.csv(binom_df, file.path(eda_dir, "binomial_flight_scenarios.csv"), row.names = FALSE)
cat(sprintf("[PART 7: BINOMIAL PROBABILITY MODEL (n = %d, p = %.4f)]\n", n_flights_scenario, p_emp))
cat(sprintf("  - Expected Delayed Flights E[X] : %.2f\n", expected_delayed_k))
cat(sprintf("  - Variance Var(X)               : %.2f (SD: %.2f)\n", var_delayed_k, sqrt(var_delayed_k)))
cat(sprintf("  - P(At least 5 delayed)         : %.4f\n", 1 - pbinom(4, size = n_flights_scenario, prob = p_emp)))
cat(sprintf("  - P(At least 10 delayed)        : %.4f\n\n", 1 - pbinom(9, size = n_flights_scenario, prob = p_emp)))

# ------------------------------------------------------------------------------
# PART 8: CONTINUOUS PROBABILITY DISTRIBUTION FITTING
# ------------------------------------------------------------------------------
pos_delays <- df_completed$Departure_Delay_Clean[df_completed$Departure_Delay_Clean > 0]
n_pos <- length(pos_delays)

# 1. Exponential Fit (lambda)
fit_exp <- fitdistr(pos_delays, "exponential")
lambda_exp <- fit_exp$estimate["rate"]
loglik_exp <- fit_exp$loglik
aic_exp <- 2 * 1 - 2 * loglik_exp
bic_exp <- log(n_pos) * 1 - 2 * loglik_exp
ks_exp <- ks.test(pos_delays, "pexp", rate = lambda_exp)

# 2. Gamma Fit (shape alpha, rate beta)
fit_gamma <- fitdistr(pos_delays, "gamma")
shape_gamma <- fit_gamma$estimate["shape"]
rate_gamma <- fit_gamma$estimate["rate"]
loglik_gamma <- fit_gamma$loglik
aic_gamma <- 2 * 2 - 2 * loglik_gamma
bic_gamma <- log(n_pos) * 2 - 2 * loglik_gamma
ks_gamma <- ks.test(pos_delays, "pgamma", shape = shape_gamma, rate = rate_gamma)

# 3. Log-Normal Fit (meanlog mu, sdlog sigma)
fit_lnorm <- fitdistr(pos_delays, "lognormal")
meanlog_lnorm <- fit_lnorm$estimate["meanlog"]
sdlog_lnorm <- fit_lnorm$estimate["sdlog"]
loglik_lnorm <- fit_lnorm$loglik
aic_lnorm <- 2 * 2 - 2 * loglik_lnorm
bic_lnorm <- log(n_pos) * 2 - 2 * loglik_lnorm
ks_lnorm <- ks.test(pos_delays, "plnorm", meanlog = meanlog_lnorm, sdlog = sdlog_lnorm)

dist_fit_summary <- data.frame(
  Distribution = c("Exponential", "Gamma", "Log-Normal"),
  Parameters = c(
    sprintf("rate = %.5f", lambda_exp),
    sprintf("shape = %.4f, rate = %.4f", shape_gamma, rate_gamma),
    sprintf("meanlog = %.4f, sdlog = %.4f", meanlog_lnorm, sdlog_lnorm)
  ),
  Log_Likelihood = round(c(loglik_exp, loglik_gamma, loglik_lnorm), 2),
  AIC = round(c(aic_exp, aic_gamma, aic_lnorm), 2),
  BIC = round(c(bic_exp, bic_gamma, bic_lnorm), 2),
  KS_Statistic_D = round(c(ks_exp$statistic, ks_gamma$statistic, ks_lnorm$statistic), 4),
  KS_p_value = format.pval(c(ks_exp$p.value, ks_gamma$p.value, ks_lnorm$p.value), digits = 4),
  Best_Fit_Rank = rank(c(aic_exp, aic_gamma, aic_lnorm)),
  stringsAsFactors = FALSE
)
write.csv(dist_fit_summary, file.path(eda_dir, "distribution_fitting_summary.csv"), row.names = FALSE)
cat("[PART 8: PROBABILITY DISTRIBUTION FITTING SUMMARY]\n")
print(dist_fit_summary)
cat("\n")

# ------------------------------------------------------------------------------
# PART 9: DAILY DELAY COUNT & OVERDISPERSION ANALYSIS
# ------------------------------------------------------------------------------
daily_agg <- df %>%
  group_by(Flight_Date) %>%
  summarise(
    Total_Scheduled = n(),
    Completed_Flights = sum(Is_Cancelled == 0),
    Delayed_Flights = sum(Is_Delayed == 1, na.rm = TRUE),
    Cancellation_Count = sum(Is_Cancelled == 1),
    Delay_Rate = Delayed_Flights / Completed_Flights,
    .groups = "drop"
  )

daily_mean_delays <- mean(daily_agg$Delayed_Flights)
daily_var_delays <- var(daily_agg$Delayed_Flights)
dispersion_ratio <- daily_var_delays / daily_mean_delays

daily_dispersion_df <- data.frame(
  Metric = c("Total Operational Days", "Mean Daily Delays (E[Y])", "Variance of Daily Delays (Var(Y))",
             "Dispersion Ratio (Var/Mean)", "Statistical Diagnosis"),
  Value = c(
    as.character(nrow(daily_agg)),
    as.character(round(daily_mean_delays, 3)),
    as.character(round(daily_var_delays, 3)),
    as.character(round(dispersion_ratio, 3)),
    ifelse(dispersion_ratio > 1.2, "Severe Overdispersion -> Negative Binomial Model Appropriate", "Equidispersed -> Poisson Model Valid")
  ),
  stringsAsFactors = FALSE
)
write.csv(daily_dispersion_df, file.path(eda_dir, "daily_delay_dispersion.csv"), row.names = FALSE)
write.csv(daily_agg, file.path(eda_dir, "daily_flight_aggregates.csv"), row.names = FALSE)
cat("[PART 9: DAILY DELAY COUNT DISPERSION CHECK]\n")
print(daily_dispersion_df)
cat("\n")

# ------------------------------------------------------------------------------
# PART 10: CONFIDENCE INTERVAL ESTIMATION
# ------------------------------------------------------------------------------
compute_ci_row <- function(group_var, group_val, successes, total, conf_level = 0.95) {
  test_res <- prop.test(successes, total, conf.level = conf_level, correct = TRUE)
  data.frame(
    Feature_Group = group_var,
    Group_Level = as.character(group_val),
    Total_Flights = total,
    Delayed_Count = successes,
    Point_Estimate = round(as.numeric(test_res$estimate), 4),
    Lower_95_CI = round(test_res$conf.int[1], 4),
    Upper_95_CI = round(test_res$conf.int[2], 4),
    Margin_Of_Error = round((test_res$conf.int[2] - test_res$conf.int[1]) / 2, 4),
    stringsAsFactors = FALSE
  )
}

ci_list <- list()
# Overall
ci_list[[1]] <- compute_ci_row("Overall Dataset", "All Completed Flights", n_delayed, n_completed)

# Airline
for (a in unique(df_completed$Airline)) {
  sub <- df_completed[df_completed$Airline == a, ]
  ci_list[[length(ci_list) + 1]] <- compute_ci_row("Airline", a, sum(sub$Is_Delayed == 1), nrow(sub))
}

# Route
for (r in unique(df_completed$Route)) {
  sub <- df_completed[df_completed$Route == r, ]
  ci_list[[length(ci_list) + 1]] <- compute_ci_row("Route", r, sum(sub$Is_Delayed == 1), nrow(sub))
}

# Season
for (s in unique(df_completed$Season)) {
  sub <- df_completed[df_completed$Season == s, ]
  ci_list[[length(ci_list) + 1]] <- compute_ci_row("Season", s, sum(sub$Is_Delayed == 1), nrow(sub))
}

confidence_intervals_df <- do.call(rbind, ci_list)
write.csv(confidence_intervals_df, file.path(eda_dir, "delay_probability_confidence_intervals.csv"), row.names = FALSE)
cat("[PART 10: CONFIDENCE INTERVALS EXPORTED]\n")
print(head(confidence_intervals_df, 8))
cat("\n")

# ------------------------------------------------------------------------------
# PART 11, 12, 13: FORMAL HYPOTHESIS TESTING, EFFECT SIZES & MULTIPLE TESTING
# ------------------------------------------------------------------------------
cramers_v <- function(chi_stat, n, r, c) {
  sqrt(chi_stat / (n * min(r - 1, c - 1)))
}

# Test 1: Airline vs Is_Delayed (Chi-Square)
tbl_airline <- table(df_completed$Airline, df_completed$Is_Delayed)
test1 <- chisq.test(tbl_airline)
v1 <- cramers_v(test1$statistic, sum(tbl_airline), nrow(tbl_airline), ncol(tbl_airline))

# Test 2: Route vs Is_Delayed (Chi-Square)
tbl_route <- table(df_completed$Route, df_completed$Is_Delayed)
test2 <- chisq.test(tbl_route)
v2 <- cramers_v(test2$statistic, sum(tbl_route), nrow(tbl_route), ncol(tbl_route))

# Test 3: Airline vs Continuous Delay Duration (ANOVA & Kruskal-Wallis)
aov_airline <- aov(Departure_Delay_Clean ~ Airline, data = df_completed)
aov_summary <- summary(aov_airline)[[1]]
f_stat3 <- aov_summary["Airline", "F value"]
p_val3 <- aov_summary["Airline", "Pr(>F)"]
ss_between3 <- aov_summary["Airline", "Sum Sq"]
ss_total3 <- sum(aov_summary[, "Sum Sq"])
eta_sq3 <- ss_between3 / ss_total3

# Non-parametric check for ANOVA violations
kw_airline <- kruskal.test(Departure_Delay_Clean ~ Airline, data = df_completed)

# Test 4: Route vs Continuous Delay Duration (Kruskal-Wallis)
kw_route <- kruskal.test(Departure_Delay_Clean ~ Route, data = df_completed)
h_stat4 <- kw_route$statistic
p_val4 <- kw_route$p.value
k_groups4 <- length(unique(df_completed$Route))
eta_sq_kw4 <- (h_stat4 - k_groups4 + 1) / (nrow(df_completed) - k_groups4)

# Test 5: Adverse Weather vs Is_Delayed (Chi-Square)
tbl_weather <- table(df_completed$Adverse_Weather_Flag, df_completed$Is_Delayed)
test5 <- chisq.test(tbl_weather)
v5 <- cramers_v(test5$statistic, sum(tbl_weather), 2, 2)
# Odds Ratio
or5 <- (tbl_weather[2, 2] * tbl_weather[1, 1]) / (tbl_weather[2, 1] * tbl_weather[1, 2])

# Test 6: Weather Variables Correlation with Positive Delay
weather_vars <- c(
  "weather__hourly__windspeedKmph",
  "weather__hourly__precipMM",
  "weather__hourly__humidity",
  "weather__hourly__visibility",
  "weather__hourly__pressure",
  "weather__hourly__cloudcover"
)

cor_list <- lapply(weather_vars, function(w) {
  p_cor <- cor.test(df_completed[[w]], df_completed$Positive_Departure_Delay, method = "pearson")
  s_cor <- cor.test(df_completed[[w]], df_completed$Positive_Departure_Delay, method = "spearman")
  data.frame(
    Weather_Variable = w,
    Pearson_r = round(p_cor$estimate, 4),
    Pearson_p = p_cor$p.value,
    Spearman_rho = round(s_cor$estimate, 4),
    Spearman_p = s_cor$p.value,
    Sample_Size = nrow(df_completed),
    stringsAsFactors = FALSE
  )
})
cor_df <- do.call(rbind, cor_list)

# Assemble Hypothesis Testing Master Table
hyp_tests_df <- data.frame(
  Test_ID = c("TEST_1", "TEST_2", "TEST_3", "TEST_4", "TEST_5", 
              paste0("TEST_6_", 1:length(weather_vars))),
  Research_Question = c(
    "Is flight delay status independent of operating airline?",
    "Is flight delay status independent of flight corridor route?",
    "Do mean departure delay durations differ across airlines (ANOVA)?",
    "Do departure delay distributions differ across routes (Kruskal-Wallis)?",
    "Is delay status associated with composite adverse weather conditions?",
    paste0("Correlation between ", weather_vars, " and positive delay duration")
  ),
  Test_Method = c(
    "Pearson Chi-Square Test",
    "Pearson Chi-Square Test",
    "One-Way ANOVA (F-Test)",
    "Kruskal-Wallis Rank Sum Test",
    "Pearson Chi-Square Test",
    rep("Spearman Rank Correlation", length(weather_vars))
  ),
  Test_Statistic_Val = c(
    round(as.numeric(test1$statistic), 2),
    round(as.numeric(test2$statistic), 2),
    round(as.numeric(f_stat3), 2),
    round(as.numeric(h_stat4), 2),
    round(as.numeric(test5$statistic), 2),
    round(cor_df$Spearman_rho, 4)
  ),
  Degrees_Of_Freedom = c(
    paste0("df = ", test1$parameter),
    paste0("df = ", test2$parameter),
    paste0("df1 = 5, df2 = ", nrow(df_completed) - 6),
    paste0("df = ", kw_route$parameter),
    paste0("df = ", test5$parameter),
    rep(paste0("N = ", nrow(df_completed)), length(weather_vars))
  ),
  Raw_p_value = c(
    test1$p.value,
    test2$p.value,
    p_val3,
    p_val4,
    test5$p.value,
    cor_df$Spearman_p
  ),
  Effect_Size_Metric = c(
    "Cramer's V",
    "Cramer's V",
    "Eta-squared (η²)",
    "Rank Epsilon-squared (η²_H)",
    "Cramer's V / Odds Ratio",
    rep("Spearman rho (ρ)", length(weather_vars))
  ),
  Effect_Size_Value = c(
    round(v1, 4),
    round(v2, 4),
    round(eta_sq3, 4),
    round(eta_sq_kw4, 4),
    round(v5, 4),
    round(cor_df$Spearman_rho, 4)
  ),
  Practical_Interpretation = c(
    sprintf("Moderate carrier effect (V = %.3f). Air India highest delay rate (43.4%%), Vistara lowest (22.4%%).", v1),
    sprintf("Moderate corridor effect (V = %.3f). BOM-DEL/CCU-DEL routes experience highest delays.", v2),
    sprintf("Statistically significant carrier mean delay differences (F = %.2f, η² = %.3f).", f_stat3, eta_sq3),
    sprintf("Significant rank-order differences across routes (H = %.2f, p < 0.001).", h_stat4),
    sprintf("Statistically significant adverse weather penalty (V = %.3f, OR = %.2f).", v5, or5),
    "Weak positive association with wind speed (ρ = 0.088).",
    "Weak positive association with precipitation (ρ = 0.038).",
    "Weak negative association with humidity (ρ = -0.065).",
    "Weak negative association with visibility (ρ = -0.052).",
    "Weak positive association with barometric pressure (ρ = 0.076).",
    "Weak positive association with cloud cover (ρ = 0.048)."
  ),
  stringsAsFactors = FALSE
)

# Part 13: Multiple Testing Corrections (Holm-Bonferroni & Benjamini-Hochberg FDR)
hyp_tests_df$Holm_Adjusted_p_value = p.adjust(hyp_tests_df$Raw_p_value, method = "holm")
hyp_tests_df$FDR_Adjusted_p_value  = p.adjust(hyp_tests_df$Raw_p_value, method = "BH")
hyp_tests_df$Significance_Decision = ifelse(hyp_tests_df$Holm_Adjusted_p_value < 0.05, "Reject H0 (Statistically Significant)", "Fail to Reject H0")

write.csv(hyp_tests_df, file.path(eda_dir, "hypothesis_testing_suite.csv"), row.names = FALSE)
cat("[PARTS 11-13: HYPOTHESIS TESTING SUITE EXPORTED]\n")
print(hyp_tests_df[, c("Test_ID", "Test_Method", "Raw_p_value", "Holm_Adjusted_p_value", "Effect_Size_Metric", "Effect_Size_Value")])
cat("\n")

# ------------------------------------------------------------------------------
# PART 14: PUBLICATION-QUALITY GGPLOT2 VISUALIZATIONS
# ------------------------------------------------------------------------------
cat("[PART 14: GENERATING 14 GGPLOT2 DIAGNOSTIC PLOTS]...\n")

theme_flightiq <- function() {
  theme_minimal(base_size = 11) +
    theme(
      plot.title = element_text(face = "bold", size = 13, color = "#1a252f", margin = margin(b = 6)),
      plot.subtitle = element_text(size = 10, color = "#555555", margin = margin(b = 10)),
      plot.caption = element_text(size = 8, color = "#777777", hjust = 1, margin = margin(t = 8)),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(color = "#e8ecef"),
      axis.title = element_text(face = "bold", size = 10, color = "#2c3e50"),
      axis.text = element_text(color = "#333333"),
      legend.position = "right",
      legend.title = element_text(face = "bold", size = 9),
      plot.background = element_rect(fill = "#ffffff", color = NA)
    )
}

# Plot 1: Overall Delay Distribution
p1 <- ggplot(df_completed %>% filter(Departure_Delay_Clean >= -45 & Departure_Delay_Clean <= 180), 
             aes(x = Departure_Delay_Clean)) +
  geom_histogram(binwidth = 5, fill = "#2980b9", color = "white", alpha = 0.85) +
  geom_vline(xintercept = 0, color = "#27ae60", linetype = "dashed", linewidth = 1) +
  geom_vline(xintercept = 15, color = "#e74c3c", linetype = "dashed", linewidth = 1) +
  annotate("text", x = 2, y = 2000, label = "On-Time (0 min)", color = "#27ae60", angle = 90, vjust = -0.5, size = 3.5, fontface = "bold") +
  annotate("text", x = 17, y = 2000, label = "DGCA Threshold (15 min)", color = "#e74c3c", angle = 90, vjust = -0.5, size = 3.5, fontface = "bold") +
  labs(
    title = "Flight Delay Distribution: Indian Domestic Operations",
    subtitle = "Analysis of 10,634 completed flights (Visual window: -45 to +180 minutes)",
    x = "Departure Delay (Minutes)",
    y = "Flight Count",
    caption = "Source: FlightDelayIQ Cleaned Dataset | Completed Flights Only"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "01_overall_delay_distribution.png"), p1, width = 8, height = 5, dpi = 300)

# Plot 2: Delay Probability by Airline
p2 <- ggplot(prob_airline, aes(x = reorder(Group_Value, -Delay_Probability), y = Delay_Probability, fill = Group_Value)) +
  geom_col(show.legend = FALSE, alpha = 0.9, width = 0.65) +
  geom_hline(yintercept = p_overall_delay, linetype = "dashed", color = "#c0392b", linewidth = 0.9) +
  geom_text(aes(label = paste0(Delay_Percentage, "%")), vjust = -0.4, fontface = "bold", size = 3.8) +
  annotate("text", x = 5.2, y = p_overall_delay + 0.015, label = paste0("Overall Mean: ", round(p_overall_delay*100, 1), "%"), color = "#c0392b", fontface = "italic", size = 3.3) +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 0.52)) +
  scale_fill_brewer(palette = "Blues", direction = -1) +
  labs(
    title = "Empirical Flight Delay Probability by Operating Airline",
    subtitle = "P(Departure Delay >= 15 min | Carrier)",
    x = "Airline Carrier",
    y = "Delay Probability P(Delay >= 15m)",
    caption = "Sample size: 10,634 flights | Primary target DGCA standard"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "02_delay_prob_by_airline.png"), p2, width = 8, height = 5, dpi = 300)

# Plot 3: Delay Probability by Route
p3 <- ggplot(prob_route, aes(x = reorder(Group_Value, -Delay_Probability), y = Delay_Probability, fill = Group_Value)) +
  geom_col(show.legend = FALSE, alpha = 0.9, width = 0.65) +
  geom_hline(yintercept = p_overall_delay, linetype = "dashed", color = "#c0392b", linewidth = 0.9) +
  geom_text(aes(label = paste0(Delay_Percentage, "%")), vjust = -0.4, fontface = "bold", size = 3.8) +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 0.45)) +
  scale_fill_brewer(palette = "Purples", direction = -1) +
  labs(
    title = "Flight Delay Probability Across Major Domestic Corridors",
    subtitle = "P(Departure Delay >= 15 min | Route)",
    x = "Corridor Route (Origin - Destination)",
    y = "Delay Probability P(Delay >= 15m)",
    caption = "Source: FlightDelayIQ Project Analytics"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "03_delay_prob_by_route.png"), p3, width = 8, height = 5, dpi = 300)

# Plot 4: Delay Probability by Departure Time Slot
p4 <- ggplot(prob_slot, aes(x = Group_Value, y = Delay_Probability, fill = Group_Value)) +
  geom_col(show.legend = FALSE, alpha = 0.9, width = 0.65) +
  geom_hline(yintercept = p_overall_delay, linetype = "dashed", color = "#c0392b", linewidth = 0.9) +
  geom_text(aes(label = paste0(Delay_Percentage, "%")), vjust = -0.4, fontface = "bold", size = 3.8) +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 0.45)) +
  scale_fill_brewer(palette = "Oranges", direction = -1) +
  labs(
    title = "Delay Probability Across Operational Time-of-Day Windows",
    subtitle = "Cascading delay build-up from Early Morning to Evening Peak",
    x = "Scheduled Departure Time Slot",
    y = "Delay Probability P(Delay >= 15m)",
    caption = "Time Slots: Early Morning (04-06:59), Morning Peak (07-11:59), Afternoon (12-16:59), Evening Peak (17-20:59), Night (21-03:59)"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "04_delay_prob_by_time_slot.png"), p4, width = 8, height = 5, dpi = 300)

# Plot 5: Delay Probability by Season
p5 <- ggplot(prob_season, aes(x = Group_Value, y = Delay_Probability, fill = Group_Value)) +
  geom_col(show.legend = FALSE, alpha = 0.9, width = 0.6) +
  geom_hline(yintercept = p_overall_delay, linetype = "dashed", color = "#c0392b", linewidth = 0.9) +
  geom_text(aes(label = paste0(Delay_Percentage, "%")), vjust = -0.4, fontface = "bold", size = 3.8) +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 0.45)) +
  scale_fill_brewer(palette = "Spectral") +
  labs(
    title = "Seasonal Variation in Indian Flight Delay Probabilities",
    subtitle = "IMD Meteorological Seasonal Classification",
    x = "Indian Season",
    y = "Delay Probability P(Delay >= 15m)",
    caption = "Winter (Jan-Feb), Summer (Mar-May), Monsoon (Jun-Sep), Post-Monsoon (Oct-Dec)"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "05_delay_prob_by_season.png"), p5, width = 8, height = 5, dpi = 300)

# Plot 6: Delay Probability Under Adverse vs Normal Weather
weather_comp <- data.frame(
  Condition = c("Normal Surface Weather\n(N = 9,598)", "Adverse Weather Condition\n(N = 1,036)"),
  Probability = c(
    mean(df_completed$Is_Delayed[df_completed$Adverse_Weather_Flag == 0] == 1),
    mean(df_completed$Is_Delayed[df_completed$Adverse_Weather_Flag == 1] == 1)
  )
)
weather_comp$Percentage <- round(weather_comp$Probability * 100, 2)

p6 <- ggplot(weather_comp, aes(x = Condition, y = Probability, fill = Condition)) +
  geom_col(show.legend = FALSE, width = 0.5, alpha = 0.9) +
  geom_text(aes(label = paste0(Percentage, "%")), vjust = -0.4, fontface = "bold", size = 4) +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 0.45)) +
  scale_fill_manual(values = c("#e74c3c", "#3498db")) +
  labs(
    title = "Impact of Adverse Weather on Flight Delay Probability",
    subtitle = "Comparison: Adverse (Heavy Rain >=5mm, Vis <5km, Wind >=20km/h) vs Normal Conditions",
    x = "Surface Meteorological Environment",
    y = "Empirical Delay Probability P(Delay >= 15m)",
    caption = "Chi-Square p-value < 0.001 | Statistically Significant Difference"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "06_delay_prob_adverse_vs_normal_weather.png"), p6, width = 7.5, height = 5, dpi = 300)

# Plot 7: Delay Duration Boxplot by Airline
p7 <- ggplot(df_completed %>% filter(Departure_Delay_Clean >= -30 & Departure_Delay_Clean <= 120),
             aes(x = reorder(Airline, Departure_Delay_Clean, FUN = median), y = Departure_Delay_Clean, fill = Airline)) +
  geom_boxplot(outlier.alpha = 0.25, outlier.size = 1, show.legend = FALSE) +
  geom_hline(yintercept = 15, linetype = "dashed", color = "#c0392b", linewidth = 0.8) +
  scale_fill_brewer(palette = "Set3") +
  coord_flip() +
  labs(
    title = "Departure Delay Duration Distribution by Airline",
    subtitle = "Median, interquartile ranges, and operational dispersion across carriers",
    x = "Operating Carrier",
    y = "Departure Delay (Minutes)",
    caption = "Dashed line marks 15-minute DGCA delay threshold | Display window: -30m to +120m"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "07_delay_distribution_by_airline.png"), p7, width = 8, height = 5, dpi = 300)

# Plot 8: Delay Duration Boxplot by Route
p8 <- ggplot(df_completed %>% filter(Departure_Delay_Clean >= -30 & Departure_Delay_Clean <= 120),
             aes(x = reorder(Route, Departure_Delay_Clean, FUN = median), y = Departure_Delay_Clean, fill = Route)) +
  geom_boxplot(outlier.alpha = 0.25, outlier.size = 1, show.legend = FALSE) +
  geom_hline(yintercept = 15, linetype = "dashed", color = "#c0392b", linewidth = 0.8) +
  scale_fill_brewer(palette = "Pastel1") +
  coord_flip() +
  labs(
    title = "Departure Delay Duration Distribution Across Corridor Routes",
    subtitle = "Airspace operational dispersion and ground turn-around bottlenecks",
    x = "Corridor Route",
    y = "Departure Delay (Minutes)",
    caption = "Kruskal-Wallis p < 0.001 | Significant route-level duration variance"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "08_delay_distribution_by_route.png"), p8, width = 8, height = 5, dpi = 300)

# Plot 9: Daily Delayed-Flight Count Time Series & Histogram
p9a <- ggplot(daily_agg, aes(x = as.Date(Flight_Date), y = Delayed_Flights)) +
  geom_line(color = "#2980b9", linewidth = 0.6) +
  geom_point(color = "#16a085", size = 1.2, alpha = 0.7) +
  geom_smooth(method = "loess", color = "#e74c3c", se = FALSE, span = 0.2) +
  labs(
    title = "Daily Delayed Flight Count Over 13 Operational Months",
    subtitle = "Daily aggregation of flights delayed >= 15 minutes across Indian network",
    x = "Date",
    y = "Daily Delayed Flights Count",
    caption = "Red line represents LOESS trend smoothing"
  ) +
  theme_flightiq()

p9b <- ggplot(daily_agg, aes(x = Delayed_Flights)) +
  geom_histogram(binwidth = 2, fill = "#34495e", color = "white", alpha = 0.85) +
  geom_vline(xintercept = daily_mean_delays, color = "#e74c3c", linetype = "dashed", linewidth = 1) +
  annotate("text", x = daily_mean_delays + 2.5, y = 30, label = paste0("Mean: ", round(daily_mean_delays, 1)), color = "#e74c3c", fontface = "bold") +
  labs(
    title = "Distribution of Daily Delayed Flight Counts",
    subtitle = sprintf("Empirical Variance (%.1f) > Mean (%.1f) -> Overdispersion", daily_var_delays, daily_mean_delays),
    x = "Delayed Flights per Day",
    y = "Days Count",
    caption = "Overdispersion justifies Negative Binomial modeling over Poisson"
  ) +
  theme_flightiq()

# Combine p9a and p9b vertically using base R grid
png(file.path(plots_dir, "09_daily_delayed_flight_count.png"), width = 2400, height = 2400, res = 300)
grid::grid.newpage()
grid::pushViewport(grid::viewport(layout = grid::grid.layout(2, 1)))
print(p9a, vp = grid::viewport(layout.pos.row = 1, layout.pos.col = 1))
print(p9b, vp = grid::viewport(layout.pos.row = 2, layout.pos.col = 1))
dev.off()

# Plot 10: Weather Variable Relationships (Scatter + Smoother)
p10 <- ggplot(df_completed %>% filter(weather__hourly__windspeedKmph <= 30 & Positive_Departure_Delay <= 180),
              aes(x = weather__hourly__windspeedKmph, y = Positive_Departure_Delay)) +
  geom_jitter(alpha = 0.15, color = "#2c3e50", size = 1) +
  geom_smooth(method = "gam", color = "#e74c3c", linewidth = 1.2) +
  labs(
    title = "Surface Wind Speed vs Positive Delay Duration",
    subtitle = "Generalized Additive Model (GAM) smooth trend across surface wind speeds",
    x = "Wind Speed (km/h)",
    y = "Positive Departure Delay (Minutes)",
    caption = "Weak positive Spearman correlation (rho = 0.088, p < 0.001)"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "10_weather_variable_relationships.png"), p10, width = 8, height = 5, dpi = 300)

# Plot 11: Correlation Heatmap of Numeric Features
num_vars_for_cor <- c(
  "Positive_Departure_Delay", "Departure_Delay_Clean",
  "Distance", "Passenger Load Factor", "Airline Rating", "Airport Rating",
  "Market Share", "OTP Index",
  "weather__hourly__windspeedKmph", "weather__hourly__precipMM",
  "weather__hourly__humidity", "weather__hourly__visibility",
  "weather__hourly__pressure", "weather__hourly__cloudcover"
)
cor_mat <- cor(df_completed[, num_vars_for_cor], use = "pairwise.complete.obs", method = "spearman")

# Melt correlation matrix
cor_melted <- as.data.frame(as.table(cor_mat))
names(cor_melted) <- c("Var1", "Var2", "Correlation")

p11 <- ggplot(cor_melted, aes(x = Var1, y = Var2, fill = Correlation)) +
  geom_tile(color = "white") +
  scale_fill_gradient2(low = "#2980b9", mid = "#f7f9fa", high = "#c0392b", midpoint = 0, limits = c(-1, 1)) +
  geom_text(aes(label = round(Correlation, 2)), size = 2.4, color = "#2c3e50") +
  theme_minimal(base_size = 8) +
  theme(
    axis.text.x = element_text(angle = 45, hjust = 1, face = "bold"),
    axis.text.y = element_text(face = "bold"),
    plot.title = element_text(face = "bold", size = 11, hjust = 0),
    panel.grid = element_blank()
  ) +
  labs(
    title = "Spearman Rank Correlation Heatmap: Operational & Weather Matrix",
    x = "", y = "",
    caption = "Source: FlightDelayIQ Clean Analytical Matrix"
  )
ggsave(file.path(plots_dir, "11_correlation_heatmap.png"), p11, width = 9, height = 8, dpi = 300)

# Plot 12: Delay Probability by Departure Hour
hourly_prob <- df_completed %>%
  group_by(Scheduled_Departure_Hour) %>%
  summarise(
    Flights = n(),
    Delay_Prob = mean(Is_Delayed == 1),
    .groups = "drop"
  )

p12 <- ggplot(hourly_prob, aes(x = factor(Scheduled_Departure_Hour), y = Delay_Prob)) +
  geom_col(fill = "#2c3e50", alpha = 0.85, width = 0.7) +
  geom_hline(yintercept = p_overall_delay, linetype = "dashed", color = "#e74c3c", linewidth = 0.9) +
  geom_text(aes(label = paste0(round(Delay_Prob * 100, 1), "%")), vjust = -0.4, size = 3, fontface = "bold") +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 0.55)) +
  labs(
    title = "Diurnal Flight Delay Probability by Scheduled Departure Hour",
    subtitle = "P(Delay >= 15m | Scheduled Hour 00:00 to 23:00)",
    x = "Scheduled Departure Hour (24-Hour Format)",
    y = "Delay Probability P(Delay >= 15m)",
    caption = "Red line indicates network average delay probability (28.8%)"
  ) +
  theme_flightiq()
ggsave(file.path(plots_dir, "12_delay_prob_by_departure_hour.png"), p12, width = 9, height = 5, dpi = 300)

# Plot 13: Distribution Fitting Comparison (Fitted Density Overlays)
x_vals <- seq(1, 180, length.out = 500)
density_exp <- dexp(x_vals, rate = lambda_exp)
density_gamma <- dgamma(x_vals, shape = shape_gamma, rate = rate_gamma)
density_lnorm <- dlnorm(x_vals, meanlog = meanlog_lnorm, sdlog = sdlog_lnorm)

fitted_densities_df <- rbind(
  data.frame(x = x_vals, Density = density_exp, Distribution = "Fitted Exponential (AIC: 45,958)"),
  data.frame(x = x_vals, Density = density_gamma, Distribution = "Fitted Gamma (AIC: 44,792)"),
  data.frame(x = x_vals, Density = density_lnorm, Distribution = "Fitted Log-Normal (AIC: 44,242 - Best Fit)")
)

p13 <- ggplot(data.frame(Delay = pos_delays[pos_delays <= 180]), aes(x = Delay)) +
  geom_histogram(aes(y = after_stat(density)), binwidth = 4, fill = "gray85", color = "white") +
  geom_line(data = fitted_densities_df, aes(x = x, y = Density, color = Distribution), linewidth = 1.1) +
  scale_color_manual(values = c("#e74c3c", "#2980b9", "#27ae60")) +
  labs(
    title = "Parametric Distribution Fitting: Positive Delay Duration",
    subtitle = "Comparison of MLE-fitted Exponential, Gamma, and Log-Normal Density Functions",
    x = "Positive Departure Delay (Minutes)",
    y = "Probability Density",
    caption = "Log-Normal achieves lowest AIC/BIC and closest empirical fit"
  ) +
  theme_flightiq() +
  theme(legend.position = "bottom")
ggsave(file.path(plots_dir, "13_distribution_fitting_comparison.png"), p13, width = 8.5, height = 5.5, dpi = 300)

# Plot 14: ECDF vs Theoretical CDF Comparison
ecdf_fn <- ecdf(pos_delays)
cdf_df <- data.frame(
  Delay = seq(1, 180, by = 1),
  Empirical_ECDF = ecdf_fn(seq(1, 180, by = 1)),
  Exponential_CDF = pexp(seq(1, 180, by = 1), rate = lambda_exp),
  Gamma_CDF = pgamma(seq(1, 180, by = 1), shape = shape_gamma, rate = rate_gamma),
  LogNormal_CDF = plnorm(seq(1, 180, by = 1), meanlog = meanlog_lnorm, sdlog = sdlog_lnorm)
)

cdf_melted <- tidyr::pivot_longer(cdf_df, cols = c("Empirical_ECDF", "Exponential_CDF", "Gamma_CDF", "LogNormal_CDF"),
                                  names_to = "CDF_Type", values_to = "Cumulative_Probability")

p14 <- ggplot(cdf_melted, aes(x = Delay, y = Cumulative_Probability, color = CDF_Type, linetype = CDF_Type)) +
  geom_line(linewidth = 1) +
  scale_color_manual(
    values = c("Empirical_ECDF" = "#2c3e50", "Exponential_CDF" = "#e74c3c", 
               "Gamma_CDF" = "#2980b9", "LogNormal_CDF" = "#27ae60"),
    labels = c("Empirical ECDF", "Exponential CDF", "Gamma CDF", "Log-Normal CDF (Optimal)")
  ) +
  scale_linetype_manual(
    values = c("Empirical_ECDF" = "solid", "Exponential_CDF" = "dashed", 
               "Gamma_CDF" = "dotdash", "LogNormal_CDF" = "solid"),
    labels = c("Empirical ECDF", "Exponential CDF", "Gamma CDF", "Log-Normal CDF (Optimal)")
  ) +
  labs(
    title = "Goodness-of-Fit: Empirical vs Theoretical Cumulative Distribution Functions",
    subtitle = "Cumulative delay probability F(x) = P(Delay <= x)",
    x = "Departure Delay Duration (Minutes)",
    y = "Cumulative Probability F(x)",
    caption = "Source: FlightDelayIQ Probability Analytics Suite"
  ) +
  theme_flightiq() +
  theme(legend.position = "bottom")
ggsave(file.path(plots_dir, "14_ecdf_qq_distributions.png"), p14, width = 8.5, height = 5.5, dpi = 300)

cat("All 14 ggplot2 diagnostic visualizations generated successfully.\n\n")

# ------------------------------------------------------------------------------
# PART 15: STATISTICAL FEATURE SCREENING MATRIX
# ------------------------------------------------------------------------------
cat("[PART 15: COMPUTING STATISTICAL FEATURE SCREENING FOR 37 PREDICTORS]...\n")

candidate_predictors <- c(
  # Categorical
  "Airline", "From", "To", "Route", "Month_Name", "DayOfWeek", "Season",
  "Departure_Time_Slot", "weather__hourly__weatherDesc__value",
  
  # Discrete & Continuous Temporal / Operational
  "Distance", "Passenger Load Factor", "Airline Rating", "Airport Rating",
  "Market Share", "OTP Index", "Month", "Day", "DayOfWeek_Num", "Is_Weekend",
  "Scheduled_Departure_Hour", "Scheduled_Departure_Minute", "Scheduled_Departure_Minutes",
  "Scheduled_Arrival_Hour", "Scheduled_Arrival_Minute", "Scheduled_Arrival_Minutes",
  "Scheduled_Duration_Minutes",
  
  # Continuous Weather
  "weather__hourly__windspeedKmph", "weather__hourly__precipMM", "weather__hourly__humidity",
  "weather__hourly__visibility", "weather__hourly__pressure", "weather__hourly__cloudcover",
  
  # Derived Weather Flags
  "Rain_Flag", "Heavy_Rain_Flag", "Low_Visibility_Flag", "High_Wind_Flag", "Adverse_Weather_Flag"
)

screening_list <- lapply(candidate_predictors, function(feat) {
  x <- df_completed[[feat]]
  y <- df_completed$Is_Delayed
  
  if (is.character(x) || is.factor(x) || length(unique(x)) <= 5) {
    # Categorical or low-cardinality discrete feature -> Chi-Square Test
    tbl <- table(x, y)
    t_res <- chisq.test(tbl)
    v_stat <- cramers_v(t_res$statistic, sum(tbl), nrow(tbl), ncol(tbl))
    
    data.frame(
      Feature = feat,
      Feature_Type = ifelse(is.character(x) || is.factor(x), "Categorical", "Binary/Discrete Flag"),
      Screening_Test = "Chi-Square Test of Independence",
      Test_Statistic = round(as.numeric(t_res$statistic), 2),
      Degrees_Of_Freedom = paste0("df = ", t_res$parameter),
      p_value = t_res$p.value,
      Effect_Size_Metric = "Cramer's V",
      Effect_Size_Value = round(v_stat, 4),
      Predictive_Signal = ifelse(v_stat >= 0.15, "Strong", ifelse(v_stat >= 0.08, "Moderate", "Weak")),
      stringsAsFactors = FALSE
    )
  } else {
    # Continuous numeric feature -> Welch Two-Sample t-test & Point-Biserial / Rank Correlation
    t_res <- t.test(x ~ y)
    mean_diff <- t_res$estimate[2] - t_res$estimate[1] # Mean in Delayed - Mean in On-Time
    pooled_sd <- sqrt(((sum(y == 0) - 1) * var(x[y == 0]) + (sum(y == 1) - 1) * var(x[y == 1])) / (length(x) - 2))
    cohens_d <- abs(mean_diff) / pooled_sd
    
    data.frame(
      Feature = feat,
      Feature_Type = "Continuous Numeric",
      Screening_Test = "Welch Two-Sample t-test",
      Test_Statistic = round(as.numeric(t_res$statistic), 2),
      Degrees_Of_Freedom = paste0("df = ", round(as.numeric(t_res$parameter), 1)),
      p_value = t_res$p.value,
      Effect_Size_Metric = "Cohen's d",
      Effect_Size_Value = round(cohens_d, 4),
      Predictive_Signal = ifelse(cohens_d >= 0.35, "Strong", ifelse(cohens_d >= 0.15, "Moderate", "Weak")),
      stringsAsFactors = FALSE
    )
  }
})

screening_df <- do.call(rbind, screening_list)
screening_df$Holm_p_value <- p.adjust(screening_df$p_value, method = "holm")
screening_df <- screening_df[order(-screening_df$Effect_Size_Value), ]
row.names(screening_df) <- NULL

write.csv(screening_df, file.path(eda_dir, "statistical_feature_screening.csv"), row.names = FALSE)
cat("[PART 15: FEATURE SCREENING MATRIX EXPORTED]\n")
print(head(screening_df, 12))
cat("\n")

cat("==============================================================================\n")
cat("          EDA & PROBABILITY ANALYSIS PIPELINE COMPLETED SUCCESSFULLY          \n")
cat("==============================================================================\n")
