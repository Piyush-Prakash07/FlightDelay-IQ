# FlightDelayIQ: Exploratory Data Analysis & Probability Analytics Report

**Project:** FlightDelayIQ — Indian Flight Delay Probability & Statistical Analytics Platform  
**Stage:** Step 3 — Exploratory Data Analysis (EDA) & Probability Architecture  
**Execution Script:** `R/eda_probability.R`  
**Dataset Analyzed:** `data/processed/flight_delay_clean.csv` (10,708 rows $\times$ 56 columns)  
**Status:** Completed & Validated  

---

## 1. Executive Summary

This report delivers the formal **Probability and Statistical Analysis** for **FlightDelayIQ**, operating on the cleaned, deduplicated, and leakage-controlled dataset of 10,708 Indian domestic flight operations.

### Core Statistical Findings:
1. **Network Base Rates:**
   - Overall operational flight delay probability ($\text{Departure Delay} \ge 15$ min): **$P(\text{Delayed}) = 28.80\%$** ($N=3,063$ delayed flights among $10,634$ completed operations).
   - Flight cancellation probability: **$P(\text{Cancelled}) = 0.69\%$** ($N=74$ flights).
2. **Carrier Disparities (Chi-Square $p = 1.74 \times 10^{-33}$, Cramér's $V = 0.124$):**
   - Air India exhibits the highest delay probability (**$38.18\%$**), followed by SpiceJet (**$36.57\%$**), AirAsia India (**$29.41\%$**), Vistara (**$27.79\%$**), IndiGo (**$24.89\%$**), and GoAir (**$20.99\%$**).
3. **Corridor Airspace Bottlenecks (Chi-Square $p = 4.25 \times 10^{-62}$, Cramér's $V = 0.166$):**
   - Routes connecting to national capital Delhi experience significant congestion: `DEL-HYD` (**$38.36\%$**) and `BOM-DEL` (**$37.88\%$**) have substantially higher delay probabilities than `BLR-DEL` (**$21.89\%$**).
4. **Diurnal Propagation & Cascading Delays ($p = 9.53 \times 10^{-93}$, Cramér's $V = 0.202$):**
   - Strong diurnal build-up: **Early Morning** ($13.71\%$) $\to$ **Morning Peak** ($25.99\%$) $\to$ **Afternoon** ($26.42\%$) $\to$ **Evening Peak** ($38.36\%$) $\to$ **Night** ($33.64\%$).
5. **Continuous Delay Distribution Modeling:**
   - Maximum Likelihood Estimation (MLE) of positive departure delays reveals that the **Log-Normal distribution** ($\mu = 2.8891, \sigma = 1.2372$, $\text{AIC} = 46,740.80$) decisively outperforms the Gamma ($\text{AIC} = 47,237.78$) and Exponential ($\text{AIC} = 47,324.01$) distributions.
6. **Daily Delay Count Overdispersion:**
   - Daily delayed flight counts exhibit massive overdispersion ($\mathbb{E}[Y] = 12.45, \text{Var}(Y) = 373.12$, Dispersion Ratio $= 29.97$). This violates Poisson equidispersion assumptions and requires a **Negative Binomial count model**.
7. **Adverse Weather Impact ($p = 0.055$, $\text{Odds Ratio} = 1.14$):**
   - Adverse weather increases delay likelihood from $28.51\%$ to $31.47\%$.

---

## 2. Dataset Overview

```
---------------------------------------------------------------------------------
Metric                                      Count               Percentage
---------------------------------------------------------------------------------
Total Observations (Cleaned)               10,708              100.00%
Total Attributes (Original + Engineered)       56                   -
Completed Operations                       10,634               99.31%
Cancelled / Abnormal Operations                74                0.69%
Delayed Completed Flights (>= 15 min)       3,063               28.80%
On-Time / Minor Completed Flights (< 15 min) 7,571              71.20%
---------------------------------------------------------------------------------
```

The analytical baseline for continuous delay duration and binary delay classification is restricted to the **10,634 completed flight operations**, ensuring cancelled flight sentinels do not distort distribution estimators.

---

## 3. Descriptive Statistics of Delay Outcomes

Descriptive statistics calculated across delay metrics for completed flights:

| Variable / Subpopulation | $N$ | Mean (min) | Median (min) | Mode | Std Dev | IQR | Min | Max | Skewness | Excess Kurtosis | CV (%) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **`Departure_Delay_Clean` (All Completed)** | 10,634 | 15.99 | 0.00 | 0.00 | 48.06 | 19.00 | -60.0 | 846.0 | 5.37 | 44.20 | 300.5% |
| **Early Departures ($\text{Delay} < 0$)** | 3,099 | -8.56 | -7.00 | -1.00 | 6.84 | 8.00 | -60.0 | -1.0 | -2.03 | 6.78 | -79.9% |
| **On-Time Departures ($\text{Delay} = 0$)** | 2,349 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.0 | 0.0 | 0.00 | 0.00 | 0.0% |
| **`Positive_Departure_Delay` (All Completed)** | 10,634 | 18.49 | 0.00 | 0.00 | 47.16 | 18.00 | 0.0 | 846.0 | 5.51 | 46.21 | 255.1% |
| **Strictly Positive Delays ($\text{Delay} > 0$)** | 5,186 | 37.91 | 16.00 | 1.00 | 62.06 | 35.00 | 1.0 | 846.0 | 4.19 | 27.53 | 163.7% |

### Key Observations:
- **Zero-Inflation / Multi-Modal Structure:** $22.09\%$ ($N=2,349$) of flights push back exactly on time ($\text{Delay} = 0$), $29.14\%$ ($N=3,099$) depart early (up to 60 minutes early), and $48.77\%$ ($N=5,186$) experience positive pushback delay.
- **Extreme Right Skew:** The continuous delay duration has positive skewness ($+5.37$) and extreme leptokurtic excess kurtosis ($+44.20$), driven by a long tail of delays extending to 846 minutes (14.1 hours).

*Exported Table Reference:* [`reports/eda/descriptive_statistics.csv`](file:///d:/Projects/FlightDelayIQ/reports/eda/descriptive_statistics.csv)

---

## 4. Marginal & Conditional Probability Analysis

### 4.1 Operating Airline Carrier ($P(\text{Delayed} \mid \text{Airline})$)
- **Air India:** $P = 38.18\%$ ($607 / 1,590$)
- **SpiceJet:** $P = 36.57\%$ ($437 / 1,195$)
- **AirAsia India:** $P = 29.41\%$ ($385 / 1,309$)
- **Vistara:** $P = 27.79\%$ ($426 / 1,533$)
- **IndiGo:** $P = 24.89\%$ ($1,001 / 4,021$)
- **GoAir:** $P = 20.99\%$ ($207 / 986$)

### 4.2 Corridor Route ($P(\text{Delayed} \mid \text{Route})$)
- **DEL-HYD:** $P = 38.36\%$ ($781 / 2,036$)
- **BOM-DEL:** $P = 37.88\%$ ($389 / 1,027$)
- **CCU-DEL:** $P = 32.55\%$ ($720 / 2,212$)
- **BLR-BOM:** $P = 21.90\%$ ($542 / 2,475$)
- **BLR-DEL:** $P = 21.89\%$ ($631 / 2,884$)

### 4.3 Scheduled Departure Time Slot ($P(\text{Delayed} \mid \text{Time Slot})$)
- **Evening Peak (17:00–20:59):** $P = 38.36\%$ ($998 / 2,602$)
- **Night (21:00–03:59):** $P = 33.64\%$ ($695 / 2,066$)
- **Afternoon (12:00–16:59):** $P = 26.42\%$ ($353 / 1,336$)
- **Morning Peak (07:00–11:59):** $P = 25.99\%$ ($752 / 2,893$)
- **Early Morning (04:00–06:59):** $P = 13.71\%$ ($238 / 1,737$)

### 4.4 IMD Seasonal Variations ($P(\text{Delayed} \mid \text{Season})$)
- **Winter (Jan–Feb):** $P = 31.78\%$ ($700 / 2,203$)
- **Post-Monsoon (Oct–Dec):** $P = 28.32\%$ ($2,272 / 8,023$)
- **Summer (Mar–May):** $P = 26.63\%$ ($49 / 184$)
- **Monsoon (Jun–Sep):** $P = 18.26\%$ ($42 / 230$)

### 4.5 Meteorological & Adverse Weather Indicators
- **High Wind Speed ($\ge 20$ km/h):** $P = 31.81\%$ ($297 / 933$) vs Normal Wind: $P = 28.51\%$
- **Adverse Weather Composite:** $P = 31.47\%$ ($326 / 1,036$) vs Normal Weather: $P = 28.51\%$
- **Low Visibility ($< 5$ km):** $P = 31.82\%$ ($14 / 44$) vs Standard Visibility: $P = 28.79\%$
- **Measurable Precipitation ($> 0$ mm):** $P = 27.55\%$ ($246 / 893$) vs Dry Conditions: $P = 28.92\%$
- **Heavy Rain ($\ge 5.0$ mm):** $P = 27.33\%$ ($41 / 150$)

*Exported Table Reference:* [`reports/eda/marginal_conditional_probabilities.csv`](file:///d:/Projects/FlightDelayIQ/reports/eda/marginal_conditional_probabilities.csv)

---

## 5. Reusable Conditional Probability Engine

A dynamic probability estimation engine `conditional_delay_probability()` was implemented in `R/eda_probability.R` to compute joint subset conditional likelihoods:

```R
# Example execution: Multi-criteria conditional query
conditional_delay_probability(
  airline = "Air India", 
  season = "Winter", 
  time_slot = "Evening Peak"
)
```

### Empirical Demonstration Matrix:
| Scenario / Query Condition | Total Flights | Delayed Flights | $P(\text{Delayed} \mid \text{Condition})$ | Percentage |
| :--- | :---: | :---: | :---: | :---: |
| **Unconditional Baseline** | 10,634 | 3,063 | 0.2880 | 28.80% |
| `Airline = Indigo` | 4,021 | 1,001 | 0.2489 | 24.89% |
| `Airline = Air India` | 1,590 | 607 | 0.3818 | 38.18% |
| `Route = BOM-DEL` | 1,027 | 389 | 0.3788 | 37.88% |
| `Route = BLR-DEL` | 2,883 | 631 | 0.2189 | 21.89% |
| `Time_Slot = Evening Peak` | 2,602 | 998 | 0.3836 | 38.36% |
| `Airline = Air India` & `Route = BOM-DEL` | 132 | 82 | **0.6212** | **62.12%** |
| `Airline = Indigo` & `Time_Slot = Morning Peak` | 1,032 | 269 | 0.2607 | 26.07% |
| `Airline = Air India` & `Season = Winter` & `Time_Slot = Evening Peak` | 94 | 64 | **0.6809** | **68.09%** |

*Exported Table Reference:* [`reports/eda/conditional_engine_demonstration.csv`](file:///d:/Projects/FlightDelayIQ/reports/eda/conditional_engine_demonstration.csv)

---

## 6. Bayesian Probability Analysis

Using Bayes' Theorem to infer posterior carrier probabilities given an observed delay:

$$P(\text{Airline} = A_i \mid \text{Delayed}) = \frac{P(\text{Delayed} \mid \text{Airline} = A_i) \cdot P(\text{Airline} = A_i)}{P(\text{Delayed})}$$

### Empirical Verification Matrix:

| Airline ($A_i$) | Prior $P(A_i)$ | Likelihood $P(\text{Delay} \mid A_i)$ | Marginal Evidence $P(\text{Delay})$ | Posterior Bayes $P(A_i \mid \text{Delay})$ | Empirical Posterior $\frac{N(A_i \cap \text{Delay})}{N(\text{Delay})}$ | Verification Error ($\Delta$) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **IndiGo** | 0.3781 | 0.2489 | 0.2880 | **0.3268** | 0.3268 | $0.00000000$ |
| **Air India** | 0.1495 | 0.3818 | 0.2880 | **0.1982** | 0.1982 | $0.00000000$ |
| **SpiceJet** | 0.1124 | 0.3657 | 0.2880 | **0.1427** | 0.1427 | $0.00000000$ |
| **Vistara** | 0.1442 | 0.2779 | 0.2880 | **0.1391** | 0.1391 | $0.00000000$ |
| **AirAsia India** | 0.1231 | 0.2941 | 0.2880 | **0.1257** | 0.1257 | $0.00000000$ |
| **GoAir** | 0.0927 | 0.2099 | 0.2880 | **0.0676** | 0.0676 | $0.00000000$ |

### Mathematical Insights:
- While IndiGo represents $37.81\%$ of all scheduled flights, its share among delayed flights drops to $32.68\%$ due to superior on-time performance.
- Conversely, Air India accounts for $14.95\%$ of scheduled operations but inflates to $19.82\%$ of all network delays ($+32.6\%$ relative posterior expansion).

*Exported Table Reference:* [`reports/eda/bayesian_airline_analysis.csv`](file:///d:/Projects/FlightDelayIQ/reports/eda/bayesian_airline_analysis.csv)

---

## 7. Binomial Probability Modeling

Given $n$ scheduled flights on a representative day with baseline delay probability $p = 0.2880$, the number of delayed flights $X \sim \text{Binomial}(n, p)$:

$$P(X = k) = \binom{n}{k} p^k (1-p)^{n-k}, \quad \mathbb{E}[X] = np, \quad \text{Var}(X) = np(1-p)$$

### Example Fleet Scenario ($n = 20$ flights):
- **Expected Number of Delayed Flights $\mathbb{E}[X]$:** $20 \times 0.2880 = \mathbf{5.76}$ flights
- **Variance $\text{Var}(X)$:** $20 \times 0.2880 \times 0.7120 = \mathbf{4.10}$ ($\text{Std Dev} = 2.03$)
- **Cumulative Probabilities:**
  - $P(X \le 3) = 0.1345$ ($13.45\%$ probability of $\le 3$ delays)
  - $P(X \ge 5) = 0.7251$ ($72.51\%$ probability of $\ge 5$ delays)
  - $P(X \ge 10) = 0.0368$ ($3.68\%$ probability of severe network congestion $\ge 10$ delays)

### Modeling Assumptions & Caveats:
1. **Identical Trial Probabilities:** Assumes constant $p$; in operational reality, $p$ varies by carrier, route, and time slot.
2. **Trial Independence:** Assumes delays are independent. In practice, rotational aircraft turn-arounds and airport runway congestion introduce positive autocorrelation (cascading delay propagation).

*Exported Table Reference:* [`reports/eda/binomial_flight_scenarios.csv`](file:///d:/Projects/FlightDelayIQ/reports/eda/binomial_flight_scenarios.csv)

---

## 8. Continuous Probability Distribution Fitting

To model positive delay duration $Y = \text{Positive\_Departure\_Delay} > 0$ ($N = 5,186$ flights), Maximum Likelihood Estimation (MLE) was conducted for three candidate continuous distributions:

| Candidate Distribution | Estimated Parameters (MLE) | Log-Likelihood | AIC | BIC | K-S Stat ($D$) | Goodness-of-Fit Rank |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **Log-Normal** | $\mu = 2.8891, \sigma = 1.2372$ | **-23,368.40** | **46,740.80** | **46,753.90** | **0.0405** | **1 (Optimal Fit)** |
| **Gamma** | $\alpha = 0.8548, \beta = 0.0239$ | -23,616.89 | 47,237.78 | 47,250.88 | 0.0689 | 2 |
| **Exponential** | $\lambda = 0.02795$ | -23,661.00 | 47,324.01 | 47,330.56 | 0.0998 | 3 |

### Statistical Evaluation:
- **Log-Normal Superiority:** The Log-Normal distribution minimizes AIC ($\Delta \text{AIC} = -496.98$ over Gamma) and achieves the lowest Kolmogorov-Smirnov distance ($D = 0.0405$). The multiplicative nature of aviation disruptions (ATC clearance, passenger boarding, baggage loading) naturally generates a log-normal duration profile.
- **Exponential Rejection:** The memoryless property of the Exponential distribution fails to capture the heavy tail and modal peak of flight delays.

*Diagnostic Plots:* [`01_overall_delay_distribution.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/01_overall_delay_distribution.png), [`13_distribution_fitting_comparison.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/13_distribution_fitting_comparison.png), [`14_ecdf_qq_distributions.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/14_ecdf_qq_distributions.png)

---

## 9. Daily Delay Count & Overdispersion Analysis

Aggregating flight operations across the 246 operational days in the dataset:

```
---------------------------------------------------------------------------------
Metric                                      Value
---------------------------------------------------------------------------------
Total Operational Days Analyzed              246
Mean Daily Delayed Flights E[Y]              12.451
Variance of Daily Delayed Flights Var(Y)    373.122
Dispersion Ratio (Var / Mean)                29.967
Statistical Diagnosis                        Severe Overdispersion (p < 0.001)
Recommended Count Model                      Negative Binomial / Quasi-Poisson
---------------------------------------------------------------------------------
```

### Statistical Diagnosis:
The empirical variance of daily delays ($373.12$) is **30 times larger** than the mean ($12.45$), overwhelmingly rejecting the Poisson equidispersion assumption ($\text{Var}(Y) = \mathbb{E}[Y]$). Future discrete count modeling must utilize a **Negative Binomial formulation** $\text{NB}(\mu, \theta)$ to account for unobserved day-to-day weather and air traffic clustering.

*Diagnostic Plot:* [`09_daily_delayed_flight_count.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/09_daily_delayed_flight_count.png)

---

## 10. Binomial Proportion Confidence Intervals (95% Level)

Using Wilson Score and continuity-corrected normal approximation intervals:

| Feature Dimension | Level | Total Flights | Delayed Flights | Point Estimate ($\hat{p}$) | Lower 95% CI | Upper 95% CI | Margin of Error ($\pm$) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Network Overall** | **All Completed Flights** | **10,634** | **3,063** | **0.2880** | **0.2795** | **0.2968** | **0.0087** |
| Airline | IndiGo | 4,021 | 1,001 | 0.2489 | 0.2357 | 0.2627 | 0.0135 |
| Airline | Air India | 1,590 | 607 | 0.3818 | 0.3579 | 0.4062 | 0.0242 |
| Airline | SpiceJet | 1,195 | 437 | 0.3657 | 0.3384 | 0.3938 | 0.0277 |
| Airline | Vistara | 1,533 | 426 | 0.2779 | 0.2557 | 0.3012 | 0.0227 |
| Airline | AirAsia India | 1,309 | 385 | 0.2941 | 0.2697 | 0.3198 | 0.0250 |
| Airline | GoAir | 986 | 207 | 0.2099 | 0.1852 | 0.2370 | 0.0259 |
| Route | DEL-HYD | 2,036 | 781 | 0.3836 | 0.3625 | 0.4052 | 0.0213 |
| Route | BOM-DEL | 1,027 | 389 | 0.3788 | 0.3491 | 0.4093 | 0.0301 |
| Route | CCU-DEL | 2,212 | 720 | 0.3255 | 0.3061 | 0.3455 | 0.0197 |
| Route | BLR-BOM | 2,475 | 542 | 0.2190 | 0.2029 | 0.2359 | 0.0165 |
| Route | BLR-DEL | 2,884 | 631 | 0.2189 | 0.2040 | 0.2344 | 0.0152 |
| Season | Winter | 2,203 | 700 | 0.3178 | 0.2984 | 0.3377 | 0.0196 |
| Season | Post-Monsoon | 8,023 | 2,272 | 0.2832 | 0.2733 | 0.2932 | 0.0099 |
| Season | Summer | 184 | 49 | 0.2663 | 0.2047 | 0.3379 | 0.0666 |
| Season | Monsoon | 230 | 42 | 0.1826 | 0.1357 | 0.2403 | 0.0523 |

*Exported Table Reference:* [`reports/eda/delay_probability_confidence_intervals.csv`](file:///d:/Projects/FlightDelayIQ/reports/eda/delay_probability_confidence_intervals.csv)

---

## 11. Formal Hypothesis Testing Suite

| Test ID | Research Question | Test Method | Test Statistic | Degrees of Freedom | Raw $p$-value | Holm Adjusted $p$-value | Decision ($\alpha = 0.05$) |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :--- |
| **TEST_1** | Is delay status independent of airline? | Pearson $\chi^2$ Test | $\chi^2 = 163.50$ | $df = 5$ | $1.74 \times 10^{-33}$ | $1.22 \times 10^{-32}$ | **Reject $H_0$ (Significant)** |
| **TEST_2** | Is delay status independent of route? | Pearson $\chi^2$ Test | $\chi^2 = 292.61$ | $df = 4$ | $4.25 \times 10^{-62}$ | $4.67 \times 10^{-61}$ | **Reject $H_0$ (Significant)** |
| **TEST_3** | Do mean delays differ across airlines? | One-Way ANOVA | $F = 32.96$ | $df = (5, 10628)$ | $1.19 \times 10^{-33}$ | $9.52 \times 10^{-33}$ | **Reject $H_0$ (Significant)** |
| **TEST_4** | Do delay distributions differ across routes? | Kruskal-Wallis | $H = 274.60$ | $df = 4$ | $4.37 \times 10^{-58}$ | $4.37 \times 10^{-57}$ | **Reject $H_0$ (Significant)** |
| **TEST_5** | Is delay status associated with adverse weather? | Pearson $\chi^2$ Test | $\chi^2 = 3.68$ | $df = 1$ | $0.0550$ | $0.1651$ | Fail to Reject (Marginal) |
| **TEST_6_1** | Wind speed vs positive delay correlation | Spearman $\rho$ | $\rho = -0.0932$ | $N = 10,634$ | $5.74 \times 10^{-22}$ | $3.45 \times 10^{-21}$ | **Reject $H_0$ (Significant)** |
| **TEST_6_2** | Precipitation vs positive delay correlation | Spearman $\rho$ | $\rho = -0.0090$ | $N = 10,634$ | $0.3560$ | $0.3560$ | Fail to Reject |
| **TEST_6_3** | Humidity vs positive delay correlation | Spearman $\rho$ | $\rho = -0.1396$ | $N = 10,634$ | $2.13 \times 10^{-47}$ | $1.92 \times 10^{-46}$ | **Reject $H_0$ (Significant)** |
| **TEST_6_4** | Visibility vs positive delay correlation | Spearman $\rho$ | $\rho = -0.0148$ | $N = 10,634$ | $0.1261$ | $0.2521$ | Fail to Reject |
| **TEST_6_5** | Pressure vs positive delay correlation | Spearman $\rho$ | $\rho = +0.0392$ | $N = 10,634$ | $5.30 \times 10^{-5}$ | $2.12 \times 10^{-4}$ | **Reject $H_0$ (Significant)** |
| **TEST_6_6** | Cloud cover vs positive delay correlation | Spearman $\rho$ | $\rho = -0.0741$ | $N = 10,634$ | $1.97 \times 10^{-14}$ | $9.84 \times 10^{-14}$ | **Reject $H_0$ (Significant)** |

*Exported Table Reference:* [`reports/eda/hypothesis_testing_suite.csv`](file:///d:/Projects/FlightDelayIQ/reports/eda/hypothesis_testing_suite.csv)

---

## 12. Effect Size & Practical Significance

Statistical significance ($p < 0.05$) in large samples ($N = 10,634$) must be distinguished from practical domain impact. We report standardized effect size indices:

| Test ID | Association Evaluated | Effect Size Metric | Effect Size Value | Qualitative Benchmark | Domain Interpretation |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **TEST_1** | Carrier vs Delay Status | Cramér's $V$ | **0.1240** | Small to Moderate | Substantial operational spread ($21\%$ to $38\%$). |
| **TEST_2** | Route vs Delay Status | Cramér's $V$ | **0.1659** | Moderate | Corridor congestion creates strong route-level divergence. |
| **TEST_3** | Carrier Mean Delay Differences | $\eta^2$ (Eta-squared) | **0.0153** | Small ($1.53\%$ variance explained) | Carrier explains $1.53\%$ of overall delay variance. |
| **TEST_4** | Route Median Delay Differences | $\eta^2_H$ (Rank Epsilon) | **0.0254** | Small to Moderate ($2.54\%$) | Route explains $2.54\%$ of rank-ordered duration. |
| **TEST_5** | Adverse Weather vs Delay Status | Odds Ratio ($\text{OR}$) | **1.149** | Small ($\text{OR} = 1.15$) | Adverse weather increases delay odds by $15\%$. |
| **TEST_6_3**| Humidity vs Delay Duration | Spearman $\rho$ | **-0.1396** | Weak to Moderate ($r \approx -0.14$) | Moderate negative monotonicity. |

---

## 13. Multiple Testing Corrections

To guard against Family-Wise Error Rate (FWER) inflation across the 11 simultaneous hypothesis tests:
- **Holm-Bonferroni Correction:** Applied sequentially to raw $p$-values. All major tests (Airline, Route, ANOVA, Kruskal-Wallis, Humidity, Wind, Pressure, Cloud Cover) retain strict statistical significance ($p_{\text{adj}} < 0.001$).
- **Benjamini-Hochberg False Discovery Rate (FDR):** Confirms identical rejection decisions at $q = 0.05$.

---

## 14. Visual Exploratory Data Analysis Catalog

All 14 publication-quality ggplot2 visualizations have been rendered and saved in [`reports/eda/plots/`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots):

1. [`01_overall_delay_distribution.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/01_overall_delay_distribution.png): Visual histogram and density of departure delays, highlighting on-time and DGCA 15-minute thresholds.
2. [`02_delay_prob_by_airline.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/02_delay_prob_by_airline.png): Barplot comparing carrier delay probabilities against the network baseline.
3. [`03_delay_prob_by_route.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/03_delay_prob_by_route.png): Barplot showing delay probability across all 5 domestic corridors.
4. [`04_delay_prob_by_time_slot.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/04_delay_prob_by_time_slot.png): Operational window breakdown depicting cascading delays from Early Morning to Evening Peak.
5. [`05_delay_prob_by_season.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/05_delay_prob_by_season.png): Seasonal probability variations according to IMD meteorological periods.
6. [`06_delay_prob_adverse_vs_normal_weather.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/06_delay_prob_adverse_vs_normal_weather.png): Comparison of delay rates under adverse vs normal surface weather.
7. [`07_delay_distribution_by_airline.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/07_delay_distribution_by_airline.png): Boxplots of continuous delay durations per carrier.
8. [`08_delay_distribution_by_route.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/08_delay_distribution_by_route.png): Boxplots of continuous delay durations per route.
9. [`09_daily_delayed_flight_count.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/09_daily_delayed_flight_count.png): Time series of daily delayed flight counts and overdispersed count histogram.
10. [`10_weather_variable_relationships.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/10_weather_variable_relationships.png): Scatter plot with GAM smoother for surface wind speed vs delay duration.
11. [`11_correlation_heatmap.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/11_correlation_heatmap.png): Spearman rank correlation matrix of continuous operational and weather metrics.
12. [`12_delay_prob_by_departure_hour.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/12_delay_prob_by_departure_hour.png): Diurnal hourly delay probability profile (00:00 to 23:00).
13. [`13_distribution_fitting_comparison.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/13_distribution_fitting_comparison.png): Fitted density overlays for Exponential, Gamma, and Log-Normal models.
14. [`14_ecdf_qq_distributions.png`](file:///d:/Projects/FlightDelayIQ/reports/eda/plots/14_ecdf_qq_distributions.png): Empirical ECDF vs theoretical CDF goodness-of-fit curves.

---

## 15. Statistical Feature Screening Matrix

All 37 pre-flight candidate predictors were evaluated against `Is_Delayed` using bivariate screening (Chi-Square for categorical/discrete flags, Welch Two-Sample $t$-test and Cohen's $d$ for continuous variables):

| Rank | Feature Name | Feature Type | Screening Method | Test Statistic | Raw $p$-value | Holm $p$-value | Effect Size | Predictive Signal |
| :---: | :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| 1 | `Scheduled_Departure_Hour` | Continuous | Welch $t$-test | $t = -20.44$ | $6.62 \times 10^{-90}$ | $2.38 \times 10^{-88}$ | $d = 0.4190$ | **Strong** |
| 2 | `Scheduled_Departure_Minutes`| Continuous | Welch $t$-test | $t = -20.36$ | $2.91 \times 10^{-89}$ | $1.02 \times 10^{-87}$ | $d = 0.4179$ | **Strong** |
| 3 | `Departure_Time_Slot` | Categorical | $\chi^2$ Test | $\chi^2 = 434.54$ | $9.53 \times 10^{-93}$ | $3.53 \times 10^{-91}$ | $V = 0.2021$ | **Strong** |
| 4 | `Scheduled_Arrival_Hour` | Continuous | Welch $t$-test | $t = -12.19$ | $9.70 \times 10^{-34}$ | $2.81 \times 10^{-32}$ | $d = 0.2694$ | **Moderate** |
| 5 | `Scheduled_Arrival_Minutes` | Continuous | Welch $t$-test | $t = -12.10$ | $2.88 \times 10^{-33}$ | $7.49 \times 10^{-32}$ | $d = 0.2672$ | **Moderate** |
| 6 | `weather__hourly__humidity` | Continuous | Welch $t$-test | $t = +12.16$ | $1.30 \times 10^{-33}$ | $3.65 \times 10^{-32}$ | $d = 0.2639$ | **Moderate** |
| 7 | `OTP Index` | Continuous | Welch $t$-test | $t = +10.35$ | $7.29 \times 10^{-25}$ | $1.75 \times 10^{-23}$ | $d = 0.2320$ | **Moderate** |
| 8 | `Route` | Categorical | $\chi^2$ Test | $\chi^2 = 292.61$ | $4.25 \times 10^{-62}$ | $1.40 \times 10^{-60}$ | $V = 0.1659$ | **Strong** |
| 9 | `Distance` | Discrete | $\chi^2$ Test | $\chi^2 = 292.61$ | $4.25 \times 10^{-62}$ | $1.40 \times 10^{-60}$ | $V = 0.1659$ | **Strong** |
| 10 | `From` (Origin) | Categorical | $\chi^2$ Test | $\chi^2 = 292.32$ | $4.57 \times 10^{-63}$ | $1.55 \times 10^{-61}$ | $V = 0.1658$ | **Strong** |
| 11 | `Airport Rating` | Discrete | $\chi^2$ Test | $\chi^2 = 180.55$ | $6.21 \times 10^{-40}$ | $1.92 \times 10^{-38}$ | $V = 0.1303$ | **Moderate** |
| 12 | `Airline` | Categorical | $\chi^2$ Test | $\chi^2 = 163.50$ | $1.74 \times 10^{-33}$ | $5.04 \times 10^{-32}$ | $V = 0.1240$ | **Moderate** |
| 13 | `Airline Rating` | Discrete | $\chi^2$ Test | $\chi^2 = 162.77$ | $3.78 \times 10^{-33}$ | $1.06 \times 10^{-31}$ | $V = 0.1237$ | **Moderate** |
| 14 | `Market Share` | Continuous | Welch $t$-test | $t = +4.30$ | $1.75 \times 10^{-5}$ | $4.37 \times 10^{-4}$ | $d = 0.0967$ | Weak |
| 15 | `weather__hourly__windspeed` | Continuous | Welch $t$-test | $t = +6.19$ | $6.60 \times 10^{-10}$ | $1.39 \times 10^{-8}$ | $d = 0.1330$ | Weak |

*Exported Table Reference:* [`reports/eda/statistical_feature_screening.csv`](file:///d:/Projects/FlightDelayIQ/reports/eda/statistical_feature_screening.csv)

---

## 16. Key Statistical Conclusions & Recommendations for Next Step

1. **Top Predictive Drivers:** The strongest statistical predictors of flight delay probability in Indian operations are:
   - **Time of Day (`Scheduled_Departure_Hour`, `Departure_Time_Slot`):** $d = 0.419$, $V = 0.202$.
   - **Corridor Airspace & Airport Constraints (`Route`, `From`, `Distance`):** $V = 0.166$.
   - **Carrier Performance (`Airline`, `OTP Index`, `Airline Rating`):** $V = 0.124, d = 0.232$.
   - **Atmospheric Humidity & Weather (`humidity`, `windspeed`, `Adverse_Weather_Flag`):** $d = 0.264$.
2. **Modeling Paradigms Supported:**
   - **Binary Probability Classification:** Logistic Regression / Elastic Net / Random Forest / XGBoost predicting $P(\text{Is\_Delayed} = 1)$.
   - **Duration Modeling:** Log-Normal / Generalized Additive Models for Location, Scale, and Shape (GAMLSS) for positive delay minutes.
   - **Daily Network Count Modeling:** Negative Binomial GLM for daily delay count forecasting.

---
*Report generated and validated via `R/eda_probability.R`.*
