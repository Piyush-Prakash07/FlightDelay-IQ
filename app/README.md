# FlightDelayIQ — R Shiny Aviation Delay Intelligence Platform

**FlightDelayIQ** is an interactive, enterprise-grade decision-support platform for probabilistic flight delay risk assessment, counterfactual what-if analysis, and stochastic fleet Monte Carlo simulation.

---

## 1. Quick Start & Launch

### Prerequisites
Ensure R 4.6+ is installed with the required packages:

```r
install.packages(c(
  "shiny", "bslib", "ggplot2", "dplyr", "tidyr", 
  "DT", "scales", "plotly", "ranger", "bsicons"
))
```

### Launching the Dashboard

From the project root directory:

```r
shiny::runApp("app")
```

Or from inside the `app/` directory:

```r
shiny::runApp()
```

---

## 2. Application Architecture

The application follows a clean, modular architecture:

```text
app/
├── app.R                       # Master entry point & navbar routing
├── R/
│   ├── app_config.R            # Configuration, asset loading, constants
│   ├── app_helpers.R           # Presentation badges, gauge bars, formatting
│   │
│   ├── mod_overview.R          # Overview KPI dashboard & benchmark plots
│   ├── mod_risk_calculator.R   # Single-flight real-time risk calculator
│   ├── mod_what_if.R           # Counterfactual policy & schedule simulator
│   ├── mod_monte_carlo.R       # Fleet Monte Carlo stochastic engine
│   ├── mod_model_performance.R # ML benchmarks & calibration diagnostics
│   ├── mod_statistics.R        # Step 3 exploratory probability & Bayes
│   ├── mod_explainability.R    # Global/local feature attribution waterfalls
│   └── mod_methodology.R       # Pipeline governance & data explorer
│
├── www/
│   └── custom.css              # Custom aviation-themed stylesheet
│
└── README.md
```

---

## 3. Authoritative Backend Integrations

The Shiny dashboard serves strictly as a presentation and interaction layer over the validated statistical backend:
* **Single Flight Prediction**: Calls [`predict_delay_probability()`](file:///d:/Projects/FlightDelayIQ/R/predict_delay_probability.R)
* **What-If Counterfactuals**: Calls [`what_if_probability()`](file:///d:/Projects/FlightDelayIQ/R/predict_delay_probability.R) and [`run_what_if_scenario()`](file:///d:/Projects/FlightDelayIQ/R/monte_carlo.R)
* **Monte Carlo Fleet Simulation**: Calls [`simulate_flights()`](file:///d:/Projects/FlightDelayIQ/R/monte_carlo.R)
* **Pre-Flight Leakage Protection**: Enforced by [`verify_no_leakage()`](file:///d:/Projects/FlightDelayIQ/R/models/leakage_control.R)

---

## 4. Key Pages & Features

1. **Overview**: Executive summary, key performance indicators (10,634 flights, 28.8% delay rate, 0.8058 ROC-AUC, 0.0102 ECE), and core benchmark charts.
2. **Flight Risk Calculator**: Interactive parameter input for pre-flight schedule and weather variables with real-time probability gauge and local feature drivers.
3. **What-If Simulator**: Side-by-side comparative analysis of baseline vs modified flights with fleet impact forecasts ($N = 100$).
4. **Monte Carlo Simulator**: Stochastic Poisson-Binomial simulation over 1,000 to 50,000 runs with analytical expectation lines and scenario comparisons.
5. **Model Lab**: Out-of-sample test comparisons across Logistic, Random Forest, and XGBoost with calibration error metrics.
6. **Statistics**: Step 3 exploratory probability distributions, Bayesian updates, and hypothesis testing suites.
7. **Explainability**: Global feature importance and local single-flight attribution waterfalls.
8. **Methodology**: 10-stage pipeline overview, prohibited leakage blacklist, and interactive data explorer.

---

## 5. Statistical Governance & Disclaimers

* **Conditional Independence**: The Monte Carlo simulator models flight outcomes as conditionally independent given predicted probabilities ($Y_i \perp Y_j \mid p_i, p_j$). It is a statistical probability aggregator, not a full network physics simulator.
* **Non-Causal Associations**: What-if scenario predictions reflect model-based conditional associations within historical dataset bounds and do not constitute a causal guarantee of delay elimination.
* **Leakage Exclusions**: Post-flight variables (`Departure Delay`, `Arrival Delay`, `Status`, `Category`, `Is_Cancelled`) are strictly barred from all predictive features.
