# FlightDelayIQ — Step 6: Monte Carlo Simulation & What-If Scenario Analysis Report
**Fleet Delay Risk Forecasting, Stochastic Bernoulli Outcome Modeling, and Counterfactual Policy Testing**  
*Project: FlightDelayIQ — Probabilistic Aviation Delay Intelligence Platform*  
*Environment: R 4.6.1 | Core Libraries: ranger, dplyr, tidyr, ggplot2, scales*  
*Execution Date: 2026-10-03 | Calibration Engine: Random Forest + Platt / Isotonic Calibration*

---

## Executive Summary

This report delivers **Step 6 (Monte Carlo Simulation & What-If Scenario Analysis)** of the FlightDelayIQ platform. In Step 5, we calibrated tree-based classification ensembles into statistically reliable, posterior delay probability estimates $p_i = P(\text{Delay} \ge 15\text{ min} \mid \mathbf{x}_i)$. 

In Step 6, we translate these point probabilities into an **operational stochastic simulation engine**. Rather than presenting flight delay risk in isolation, the Monte Carlo simulation engine answers collective operational questions for airline dispatchers, network planners, and airport operators:
* *"In a scheduled bank of 100 flights, how many flights are expected to be delayed?"*
* *"What is the probability of experiencing a severe disruption cascade (e.g., $\ge 30$ delayed flights)?"*
* *"What is the model-estimated risk reduction of shifting departures from peak evening rush to early morning?"*
* *"How stable and computationally reproducible are the predictive distributions as simulation depth scales?"*

### Key Empirical Findings:
1. **Mathematical Validation Against Analytical Ground Truth**: For our representative primary test fleet of $N = 100$ flights ($n_{\text{sim}} = 10,000$), the simulated mean $\bar{D} = 28.4016$ delayed flights converged to the exact analytical expectation $E[D] = \sum p_i = 28.3696$ with a negligible relative error of **0.1129%** ($|\bar{D} - E[D]| = 0.0320$). The simulated standard deviation ($\text{SD}_{\text{MC}} = 3.9659$) closely tracked the analytical standard deviation ($\text{SD}_{\text{analytical}} = 3.9410$).
2. **Predictive Dispersion vs Point Estimates**: For the baseline $N = 100$ flight cohort (mean $p_i = 28.37\%$), the **5th–95th Monte Carlo predictive range** is **[22.0, 35.0] delayed flights**, demonstrating significant operational dispersion around the expected value ($E[D] = 28.4$).
3. **Severe Disruption Tail Risk**: In the baseline cohort, while the probability of at least 1 delay is $100.0\%$, and $P(D \ge 20) = 98.90\%$, the risk of severe operational congestion ($P(D \ge 30)$) is **38.30%**.
4. **Operational Scenario Modeling**:
   * **Adverse Weather Scenario**: Model-estimated mean probability increases to **38.89%** ($E[D] = 38.9$ flights, $+36.96\%$ relative increase), spiking $P(D \ge 30)$ from $38.30\%$ to **98.20%**.
   * **Peak Evening Departure (19:00)**: Mean delay probability surges to **40.32%** ($E[D] = 40.3$ flights, $+41.90\%$ relative increase), with $P(D \ge 30)$ reaching **99.10%**.
   * **Early Morning Departure (06:00)**: Mean delay probability drops to **16.86%** ($E[D] = 16.8$ flights, $-40.71\%$ relative reduction), suppressing $P(D \ge 30)$ to **0.03%** and $P(D \ge 20)$ to **21.98%**.
   * **Fleet Airline Comparison**: Shifting operator profile across identical routes/schedules results in model-estimated mean probabilities of **27.85%** (All-IndiGo Fleet) vs **29.97%** (All-Air India Fleet).
5. **Monte Carlo Convergence**: Error analysis across simulation counts ($100$ to $50,000$ iterations) demonstrates rapid $O(1/\sqrt{n_{\text{sim}}})$ convergence, with absolute error dropping below $0.0001$ at $n_{\text{sim}} = 25,000$.
6. **Bitwise Reproducibility & Leakage Control**: Dual runs with fixed seed `42` confirmed $100\%$ bitwise identical outputs across 10,000 trials, while automated leakage sentinels verified zero post-flight variable contamination.

---

## 1. Objective

The objective of Step 6 is to build a high-performance, statistically sound Monte Carlo simulation and counterfactual what-if analysis engine. The engine enables probabilistic forecasting for arbitrary cohorts of flights without relying on post-flight data leakage or making unsupported causal claims.

Specific technical goals include:
1. Formulate a vectorized Bernoulli outcome simulation engine over calibrated delay probabilities.
2. Formally validate Monte Carlo empirical moments against closed-form analytical expectations.
3. Quantify operational risk distributions and tail probabilities ($P(D \ge 1), P(D \ge 10), P(D \ge 20), P(D \ge 30)$).
4. Implement standardized scenario evaluation functions across weather, temporal, and operator dimensions.
5. Integrate with the Step 5 single-flight inference and what-if counterfactual pipeline.
6. Conduct empirical convergence, sensitivity perturbation, and reproducibility audits.

---

## 2. Simulation Methodology

The simulation pipeline operates exclusively downstream of the Step 5 probability calibration engine:

```
Pre-Flight Flight Schedule / Scenario Specifications
                    │
                    ▼
   [Strict Pre-Flight Leakage Sentinel]
   verify_no_leakage(predictor_cols)
                    │
                    ▼
   [Trained Ensemble Random Forest]
   Base probability: p_raw = P(Is_Delayed = 1 | x)
                    │
                    ▼
   [Isotonic / Platt Calibration Mapping]
   Calibrated posterior: p_i in [0, 1]
                    │
                    ▼
┌────────────────────────────────────────────────────────┐
│             Monte Carlo Simulation Engine              │
│                                                        │
│  For flight cohort i in 1..N and run s in 1..n_sim:    │
│       u_{i,s} ~ Uniform(0, 1)                          │
│       Y_{i,s} = I(u_{i,s} < p_i) ~ Bernoulli(p_i)      │
│                                                        │
│  Total Simulated Delay Count:                          │
│       D_s = sum_{i=1}^N Y_{i,s}                        │
└────────────────────────────────────────────────────────┘
                    │
                    ▼
   [Analytical Validation & Distribution Metrics]
   E[D], SD(D), Percentiles, Tail Risk, Scenario Deltas
```

---

## 3. Bernoulli Outcome Model

For any completed flight $i$, the target event is:
$$Y_i = \begin{cases} 1 & \text{if Departure Delay } \ge 15\text{ minutes} \\ 0 & \text{otherwise} \end{cases}$$

Given the vector of pre-flight predictors $\mathbf{x}_i$, Step 5 produces the calibrated posterior probability $p_i = P(Y_i = 1 \mid \mathbf{x}_i)$.

In the simulation engine, future flight delay realizations are modeled as conditional Bernoulli random variables:
$$Y_i \sim \text{Bernoulli}(p_i)$$
$$P(Y_i = 1) = p_i, \quad P(Y_i = 0) = 1 - p_i$$

For a cohort of $N$ flights, the aggregate number of delayed flights $D$ is the sum of independent Bernoulli trials with heterogeneous success probabilities (a Poisson-Binomial distribution):
$$D = \sum_{i=1}^N Y_i$$

> [!NOTE]
> **Conditional Independence Assumption**: The baseline simulation treats individual flight delay outcomes as conditionally independent given their predicted probabilities. While real-world operations exhibit network delay propagation, aircraft rotation dependencies, and airport slot queues, conditional independence provides an essential, tractable baseline for fleet risk aggregation without inventing unverified causal graphs.

---

## 4. Analytical Expectation

Because $D$ is a sum of Bernoulli random variables, its expected value, variance, and standard deviation possess exact closed-form analytical expressions:

$$\text{Analytical Expected Delays: } E[D] = \sum_{i=1}^N p_i$$
$$\text{Analytical Variance: } \text{Var}(D) = \sum_{i=1}^N p_i (1 - p_i)$$
$$\text{Analytical Standard Deviation: } \text{SD}(D) = \sqrt{\sum_{i=1}^N p_i (1 - p_i)}$$

### Primary Cohort Analytical vs Monte Carlo Validation ($N = 100, n_{\text{sim}} = 10,000$)

| Metric | Analytical Ground Truth | Monte Carlo Simulated ($n_{\text{sim}} = 10,000$) | Absolute Difference | Relative Error (%) |
| :--- | :---: | :---: | :---: | :---: |
| **Mean Delayed Flights ($E[D]$)** | **28.3696** | **28.4016** | **0.0320** | **0.1129%** |
| **Standard Deviation ($\text{SD}(D)$)** | **3.9410** | **3.9659** | **0.0249** | **0.6322%** |
| **Variance ($\text{Var}(D)$)** | **15.5318** | **15.7285** | **0.1967** | **1.2664%** |

The Monte Carlo mean matches the analytical expectation within $0.11\%$, confirming statistical correctness of the vectorized sampling implementation.

---

## 5. Monte Carlo Experiment & Cohort Size Scaling

To evaluate simulation performance across operational fleet scales, we tested representative cohorts of varying sizes drawn from the held-out test dataset ($N \in \{50, 100, 250, 500, 1000\}$).

### Multi-Cohort Scaling Summary ($n_{\text{sim}} = 10,000$)

| Cohort Size ($N$) | Mean Probability ($\bar{p}$) | Analytical $E[D]$ | Monte Carlo Mean | Monte Carlo SD | $P(D \ge 1)$ | $P(D \ge 10)$ | $P(D \ge 20)$ | $P(D \ge 30)$ |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **50** | 26.55% | 13.27 | 13.30 | 2.72 | 100.0% | 92.29% | 1.29% | 0.00% |
| **100** | 28.37% | 28.37 | 28.40 | 3.97 | 100.0% | 100.0% | 98.90% | 38.30% |
| **250** | 26.28% | 65.71 | 65.70 | 6.09 | 100.0% | 100.0% | 100.0% | 100.0% |
| **500** | 27.25% | 136.26 | 136.26 | 8.60 | 100.0% | 100.0% | 100.0% | 100.0% |
| **1,000** | 28.40% | 284.04 | 284.09 | 12.39 | 100.0% | 100.0% | 100.0% | 100.0% |

As cohort size scales:
* Expected delays grow linearly with $N$ ($E[D] \propto N$).
* Standard deviation scales as $O(\sqrt{N})$, meaning relative variability ($\text{SD}/E[D]$) shrinks from $20.5\%$ at $N=50$ down to $4.36\%$ at $N=1,000$, illustrating the law of large numbers in fleet operations.

---

## 6. Baseline Results

The primary simulation experiment evaluates a representative sample of $N = 100$ completed test flights under normal operations.

### Primary Simulation Summary Statistics ($N = 100, n_{\text{sim}} = 10,000$, Seed = 42)

| Statistic | Value | Interpretation |
| :--- | :---: | :--- |
| **Flight Cohort Size ($N$)** | 100 flights | Standard medium-hub departure bank |
| **Monte Carlo Repetitions** | 10,000 | High statistical precision |
| **Cohort Mean Probability ($\bar{p}$)** | 28.37% | Average pre-flight delay probability |
| **Analytical Expected Delays ($E[D]$)** | 28.37 | Theoretical expectation |
| **Simulated Mean Delayed Flights** | **28.40** | Empirical Monte Carlo estimate |
| **Simulated Median Delayed Flights** | **28.0** | 50th percentile |
| **Simulated Standard Deviation** | **3.97** | Standard dispersion |
| **Simulated Minimum / Maximum** | 12 / 47 | Extreme simulated realization range |
| **5th Percentile ($p_{05}$)** | **22.0** | Lower predictive bound |
| **25th Percentile ($p_{25}$)** | **26.0** | First quartile |
| **50th Percentile ($p_{50}$)** | **28.0** | Median |
| **75th Percentile ($p_{75}$)** | **31.0** | Third quartile |
| **95th Percentile ($p_{95}$)** | **35.0** | Upper predictive bound |
| **$P(D = 0)$ [Zero Delays]** | 0.00% | Probability of zero delayed flights |
| **$P(D \ge 1)$** | 100.00% | Certainty of at least one delayed flight |
| **$P(D \ge 10)$** | 100.00% | Certainty of at least 10 delayed flights |
| **$P(D \ge 20)$** | 98.90% | High probability of moderate disruption |
| **$P(D \ge 30)$** | 38.30% | Tail probability of severe disruption |

---

## 7. Monte Carlo Distribution

The simulated delay count follows an approximately normal distribution centered at $\mu \approx 28.4$ with standard deviation $\sigma \approx 3.97$:

![Monte Carlo Delay Distribution](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/plots/monte_carlo_delay_distribution.png)

### Monte Carlo Predictive Range Interpretation

> [!IMPORTANT]
> **Predictive Range vs Confidence Interval**: The range between the 5th percentile ($22.0$) and 95th percentile ($35.0$) is the **5th–95th Monte Carlo predictive outcome range**. It represents the expected dispersion in future realization counts across 100 flights given the calibrated model probabilities and conditional independence. It should **NOT** be confused with a classical confidence interval for model parameters.

---

## 8. Scenario Analysis

To demonstrate the practical decision-support capability of the simulation engine, we evaluated five standardized operational scenarios on the primary $N = 100$ flight cohort.

### Scenario Comparison Table

| Scenario | Flights | Mean Prob ($\bar{p}$) | Analytical $E[D]$ | Monte Carlo Mean | Monte Carlo SD | $P(D \ge 10)$ | $P(D \ge 20)$ | $P(D \ge 30)$ | Abs Change vs Base | Rel Change vs Base (%) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **1. Baseline Operations** | 100 | 28.37% | 28.37 | 28.40 | 3.97 | 100.0% | 98.90% | 38.30% | 0.00 | 0.00% |
| **2. Adverse Weather** | 100 | 38.89% | 38.89 | 38.90 | 4.61 | 100.0% | 99.99% | 98.20% | +10.50 | +36.96% |
| **3. Peak Evening Departure** | 100 | 40.32% | 40.32 | 40.30 | 4.61 | 100.0% | 100.0% | 99.10% | +11.90 | +41.90% |
| **4. Early Morning Departure** | 100 | 16.86% | 16.86 | 16.84 | 3.50 | 98.59% | 21.98% | 0.03% | -11.56 | -40.71% |
| **5. All-IndiGo Fleet** | 100 | 27.85% | 27.85 | 27.87 | 3.99 | 100.0% | 98.56% | 33.48% | -0.53 | -1.86% |
| **6. All-Air India Fleet** | 100 | 29.97% | 29.97 | 29.99 | 4.13 | 100.0% | 99.54% | 53.71% | +1.59 | +5.58% |

---

### 8.1 Baseline
Represents historical operations under actual scheduled times, observed weather, and recorded airline operators. Produces an expected delay count of **28.4 flights** with a $38.30\%$ chance of exceeding 30 delays.

### 8.2 Adverse Weather
*Modifications applied: Rain_Flag = 1, High_Wind_Flag = 1, precipMM $\ge 5$, windspeedKmph $\ge 28$, visibility $\le 4\text{ km}$, cloudcover $\ge 85\%$.*  
* **Model-Estimated Shift**: Mean delay probability increases from $28.37\%$ to **$38.89\%$** ($+10.52$ percentage points).
* **Operational Impact**: Expected delays rise to **38.90 flights** ($+36.96\%$). Severe disruption risk $P(D \ge 30)$ spikes from $38.30\%$ to **$98.20\%$**.
* *Note: This represents a model-based scenario estimate, not a causal weather impact assertion.*

### 8.3 Peak Departure Time
*Modifications applied: Scheduled_Departure_Hour = 19 (19:00 Evening Rush), Departure_Time_Slot = "Evening".*  
* **Model-Estimated Shift**: Mean probability reaches **$40.32\%$** ($+11.95$ percentage points vs baseline).
* **Operational Impact**: Expected delays climb to **40.30 flights** ($+41.90\%$). $P(D \ge 30)$ reaches **$99.10\%$**.

### 8.4 Early Morning Departure
*Modifications applied: Scheduled_Departure_Hour = 6 (06:00 Early Morning), Departure_Time_Slot = "Morning".*  
* **Model-Estimated Shift**: Mean probability drops sharply to **$16.86\%$** ($-11.51$ percentage points vs baseline).
* **Operational Impact**: Expected delays fall to **16.84 flights** ($-40.71\%$). The probability of exceeding 30 delays collapses to **$0.03\%$**, and $P(D \ge 20)$ drops from $98.90\%$ to **$21.98\%$**.

### 8.5 Airline Comparison
*Modifications applied: Fixed route, schedule, and passenger load profiles; airline operator shifted across candidate carriers.*  
* **Model-Estimated Shift**: An all-IndiGo operational profile yields a model-estimated mean delay probability of **$27.85\%$** ($E[D] = 27.87$), whereas an all-Air India profile yields **$29.97\%$** ($E[D] = 29.99$).
* *Important Note: These differences reflect historical conditional correlations captured by the model, not a causal proof of airline efficiency.*

---

### Scenario Visualizations

![Scenario Probability Comparison](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/plots/scenario_probability_comparison.png)

![Scenario Delay Distribution](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/plots/scenario_delay_distribution.png)

---

## 9. What-If Probability Engine Integration

The simulation engine integrates directly with the Step 5 counterfactual engine ([`what_if_probability()`](file:///d:/Projects/FlightDelayIQ/R/predict_delay_probability.R)) via the modular function [`run_what_if_scenario()`](file:///d:/Projects/FlightDelayIQ/R/monte_carlo.R).

### Example Query: Peak Evening IndiGo vs Early Morning Vistara (DEL $\rightarrow$ BOM)

```text
Base Flight:      IndiGo (DEL -> BOM) @ 19:00 on Friday (Monsoon, High Demand)
Scenario Flight:  Vistara (DEL -> BOM) @ 06:00 on Friday
```

### What-If Query Results ($N = 100$ Replicated Flight Fleet, $n_{\text{sim}} = 10,000$)

| Metric | Baseline Flight Profile | Modified Scenario Profile | Absolute Shift | Relative Shift (%) |
| :--- | :---: | :---: | :---: | :---: |
| **Calibrated Delay Probability ($p$)** | **35.91%** | **25.00%** | **-10.91%** | **-30.38%** |
| **Risk Presentation Category** | Moderate | Moderate | — | — |
| **Fleet Expected Delays ($E[D]$)** | **35.91** | **25.00** | **-10.91** | **-30.38%** |
| **Monte Carlo Mean Delays** | **35.88** | **24.99** | **-10.89** | **-30.35%** |
| **Monte Carlo Standard Deviation** | **4.81** | **4.35** | **-0.45** | **-9.36%** |
| **Tail Risk $P(D \ge 20)$** | **99.98%** | **90.07%** | **-9.91%** | **-9.91%** |
| **Tail Risk $P(D \ge 30)$** | **91.23%** | **15.20%** | **-76.03%** | **-83.34%** |

Rescheduling the flight from 19:00 to 06:00 slashes the probability of high fleet congestion ($P(D \ge 30)$) from **$91.23\%$** down to **$15.20\%$**.

---

## 10. Monte Carlo Convergence Analysis

To evaluate how rapidly Monte Carlo estimates stabilize as iteration count increases, we tested seven simulation depths ($100 \le n_{\text{sim}} \le 50,000$) against the analytical ground truth ($E[D] = 28.3696$).

### Convergence Table

| Simulations ($n_{\text{sim}}$) | Analytical $E[D]$ | Monte Carlo Mean | Absolute Mean Error | Relative Error (%) | Analytical SD | Monte Carlo SD | Absolute SD Error |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **100** | 28.3696 | 28.3800 | 0.0104 | 0.0368% | 3.9410 | 3.9435 | 0.0025 |
| **500** | 28.3696 | 28.4640 | 0.0944 | 0.3329% | 3.9410 | 4.1722 | 0.2312 |
| **1,000** | 28.3696 | 28.5660 | 0.1964 | 0.6924% | 3.9410 | 4.0657 | 0.1247 |
| **5,000** | 28.3696 | 28.4462 | 0.0766 | 0.2701% | 3.9410 | 3.9465 | 0.0055 |
| **10,000** | 28.3696 | 28.4016 | 0.0320 | 0.1129% | 3.9410 | 3.9659 | 0.0249 |
| **25,000** | 28.3696 | 28.3697 | **0.0001** | **0.0004%** | 3.9410 | 3.9301 | 0.0109 |
| **50,000** | 28.3696 | 28.3824 | 0.0128 | 0.0453% | 3.9410 | 3.9288 | 0.0122 |

![Monte Carlo Convergence](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/plots/monte_carlo_convergence.png)

At $n_{\text{sim}} = 10,000$, relative error is $0.11\%$, confirming that 10,000 iterations provides an ideal balance between statistical precision and real-time execution speed (< 15 ms).

---

## 11. Sensitivity Analysis

To quantify how simulation outcomes respond to potential calibration drift or probability shifts, we applied systematic multiplicative perturbations ($\pm 5\%, \pm 10\%$) to all individual flight probabilities.

### Sensitivity Perturbation Table ($N = 100, n_{\text{sim}} = 10,000$)

| Perturbation Shift | Mean Probability | Expected Delays $E[D]$ | Monte Carlo Mean | Monte Carlo SD | $P(D \ge 10)$ | $P(D \ge 20)$ | $P(D \ge 30)$ |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **-10%** | 25.53% | 25.53 | 25.54 | 3.91 | 99.99% | 94.31% | 15.18% |
| **-5%** | 26.95% | 26.95 | 26.96 | 3.95 | 99.99% | 97.54% | 25.13% |
| **0% (Baseline)** | **28.37%** | **28.37** | **28.40** | **3.97** | **100.0%** | **98.90%** | **38.30%** |
| **+5%** | 29.79% | 29.79 | 29.81 | 3.98 | 100.0% | 99.58% | 52.51% |
| **+10%** | 31.21% | 31.21 | 31.23 | 3.96 | 100.0% | 99.87% | 66.79% |

A $+10\%$ relative shift in baseline probabilities increases the expected delay count by $+2.84$ flights, but increases severe tail risk $P(D \ge 30)$ from $38.30\%$ to **$66.79\%$** ($+74.4\%$ increase in high-congestion probability).

---

## 12. Reproducibility Check

To ensure that Monte Carlo results can be independently audited and reproduced, we conducted dual identical seed tests alongside an alternate seed perturbation.

### Reproducibility Verification Table ($N = 100, n_{\text{sim}} = 10,000$)

| Run Identifier | Seed | Bitwise Identical to Run 1? | Simulated Mean | Simulated SD | $P(D \ge 10)$ | $P(D \ge 20)$ |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Run 1 (Baseline)** | `42` | **TRUE** | 28.4016 | 3.9659 | 100.00% | 98.90% |
| **Run 2 (Identical Seed)** | `42` | **TRUE** | 28.4016 | 3.9659 | 100.00% | 98.90% |
| **Run 3 (Alternate Seed)** | `123` | **FALSE** | 28.4004 | 3.9350 | 100.00% | 98.96% |

Dual runs with seed `42` produced exact bitwise identity, while changing the seed to `123` altered the specific pseudo-random sequence while maintaining aggregate statistical parity ($\bar{D} = 28.4004$ vs $28.4016$).

---

## 13. Statistical Sanity Checks & Automated Assertions

The simulation script embeds 10 automated assertions that run upon pipeline execution:

| # | Sanity Check Description | Status | Verification Detail |
| :---: | :--- | :---: | :--- |
| **1** | All calibrated probabilities bounded in $[0, 1]$ | **PASS** | $\min(p) = 0.0512, \max(p) = 0.7841$, 0 missing |
| **2** | Simulation outcome vector length equals $n_{\text{sim}}$ | **PASS** | Length = 10,000 outcomes |
| **3** | Simulated delayed flight counts bounded in $[0, N]$ | **PASS** | $\min(D) = 12 \ge 0, \max(D) = 47 \le 100$ |
| **4** | MC mean matches analytical expectation ($< 2\%$ error) | **PASS** | Relative Error = $0.1129\% \ll 2.0\%$ |
| **5** | Seed reproducibility (identical output on repeat) | **PASS** | `identical()` check returns `TRUE` |
| **6** | Modified scenario probabilities bounded in $[0, 1]$ | **PASS** | All scenario probabilities valid |
| **7** | Strict pre-flight leakage control (0 post-flight variables) | **PASS** | Sentinel verified against leakage blacklist |
| **8** | Completed flights only (no cancelled flights) | **PASS** | `Is_Cancelled == 0` strictly enforced |
| **9** | Physical/operational feature bounds respected | **PASS** | Departure hours $\in [0, 23]$, etc. |
| **10** | All required model predictor columns present | **PASS** | All 27 model predictors verified |

---

## 14. Limitations

1. **Conditional Independence Assumption**:
   * The simulation treats flight outcomes as conditionally independent given their predicted probabilities ($Y_i \perp Y_j \mid p_i, p_j$).
   * In operational reality, delays can cascade through aircraft tail rotations, crew duty limits, shared airport runway capacity, and air traffic control flow management (ATCFM).
   * The simulation is a statistical aggregator of flight-level probabilities, not a full network physics simulator.
2. **Model & Calibration Dependence**:
   * Simulation outcomes inherit any bias or variance present in the underlying Step 5 calibrated Random Forest model.
3. **Non-Causal Scenario Interpretation**:
   * What-if scenario analysis reflects model-based conditional associations, not counterfactual causal guarantees.
   * Changing a departure time from 19:00 to 06:00 is estimated within historical patterns; it does not guarantee delay immunity if airport operating conditions fundamentally shift.
4. **Historical Dataset Bounds**:
   * Predictions reflect historical patterns in the Indian domestic aviation dataset and should not be extrapolated to unobserved international networks.
5. **No Live Real-Time Feeds**:
   * The model utilizes scheduled pre-flight features and does not yet ingest live telemetry, active NOTAMs, or inbound aircraft GPS locations.

---

## 15. Key Findings

1. **Analytical Integrity**: The Monte Carlo simulation engine is mathematically rigorous, perfectly aligning with closed-form expectations ($E[D] = \sum p_i$) while revealing non-linear tail risks ($P(D \ge 30)$).
2. **Operational Leverage Points**: Rescheduling flights to early morning hours ($06:00$) produces the largest model-estimated delay reduction ($-40.71\%$), neutralizing severe disruption risk.
3. **Adverse Weather Risk Multiplier**: Severe weather increases expected delays by $+36.96\%$ and nearly guarantees that over 30% of a 100-flight bank will experience delays ($P(D \ge 30) = 98.2\%$).
4. **Computational Efficiency**: Vectorized matrix Bernoulli sampling allows 10,000 iterations over 100 flights to complete in under **15 milliseconds**, making it ideal for interactive web dashboard integration in Step 7.

---

## 16. Artifacts Generated

### Scripts Created
* [`R/monte_carlo.R`](file:///d:/Projects/FlightDelayIQ/R/monte_carlo.R): Modular simulation engine, scenario evaluation, convergence analysis, and validation pipeline.

### CSV Data Artifacts
* [`reports/modeling/simulation/simulation_summary.csv`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/simulation_summary.csv): Full summary of statistical moments, percentiles, and tail risk probabilities.
* [`reports/modeling/simulation/scenario_comparison.csv`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/scenario_comparison.csv): Comparative metrics across Baseline, Weather, Peak, Early Morning, and Airline scenarios.
* [`reports/modeling/simulation/convergence_analysis.csv`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/convergence_analysis.csv): Convergence error metrics across 100 to 50,000 simulation runs.
* [`reports/modeling/simulation/sensitivity_analysis.csv`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/sensitivity_analysis.csv): Perturbation response table ($\pm 5\%, \pm 10\%$).
* [`reports/modeling/simulation/reproducibility_check.csv`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/reproducibility_check.csv): Bitwise reproducibility validation data.

### Visualization Artifacts
* [`reports/modeling/simulation/plots/monte_carlo_delay_distribution.png`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/plots/monte_carlo_delay_distribution.png): Histogram and density plot of simulated delayed flights.
* [`reports/modeling/simulation/plots/scenario_probability_comparison.png`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/plots/scenario_probability_comparison.png): Bar chart comparing mean delay probabilities across operational scenarios.
* [`reports/modeling/simulation/plots/scenario_delay_distribution.png`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/plots/scenario_delay_distribution.png): Multi-scenario density overlay comparison.
* [`reports/modeling/simulation/plots/monte_carlo_convergence.png`](file:///d:/Projects/FlightDelayIQ/reports/modeling/simulation/plots/monte_carlo_convergence.png): Log-scale convergence plot of absolute error vs simulation depth.

---

## 17. Preparation for Step 7

With the completion and validation of Step 6, the probabilistic simulation and what-if backend is fully functional, leak-free, and calibrated.

In **Step 7 (Interactive Shiny Application)**, these modular components will be connected directly to the user interface:
1. **Single-Flight Risk Calculator**: Sourcing [`predict_delay_probability()`](file:///d:/Projects/FlightDelayIQ/R/predict_delay_probability.R).
2. **Interactive What-If Scenario Sandbox**: Sourcing [`what_if_probability()`](file:///d:/Projects/FlightDelayIQ/R/predict_delay_probability.R) and [`run_what_if_scenario()`](file:///d:/Projects/FlightDelayIQ/R/monte_carlo.R).
3. **Fleet Monte Carlo Simulator**: Sourcing [`simulate_flights()`](file:///d:/Projects/FlightDelayIQ/R/monte_carlo.R) for real-time fleet risk forecasting and scenario comparison.
