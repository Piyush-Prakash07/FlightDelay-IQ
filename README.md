# FlightDelayIQ ✈️
### **Probabilistic Aviation Delay Intelligence & Decision-Support Platform**

[![R 4.6+](https://img.shields.io/badge/R-4.6%2B-blue.svg?logo=R&logoColor=white)](https://www.r-project.org/)
[![Shiny Framework](https://img.shields.io/badge/Shiny-1.14%2B-1e88e5.svg?logo=RStudio&logoColor=white)](https://shiny.posit.co/)
[![UI Bootstrap 5](https://img.shields.io/badge/UI-bslib%20Bootstrap%205-0284c7.svg)](https://rstudio.github.io/bslib/)
[![ML ranger & xgboost](https://img.shields.io/badge/ML-ranger%20%7C%20xgboost-22c55e.svg)](https://github.com/imbs-hl/ranger)
[![Test ROC-AUC](https://img.shields.io/badge/ROC--AUC-0.8058-success.svg)](reports/MODEL_LAB_REPORT.md)
[![Calibration ECE](https://img.shields.io/badge/Expected%20Calibration%20Error-0.0102-emerald.svg)](reports/CALIBRATION_EXPLAINABILITY_REPORT.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-amber.svg)](LICENSE)
[![Status: Production-Ready](https://img.shields.io/badge/Status-Production--Ready-purple.svg)]()

---

**FlightDelayIQ** is an enterprise-grade probabilistic decision-support platform for commercial aviation operations. Engineered using **R** and **Shiny**, it moves beyond crude binary classification by estimating **statistically calibrated, posterior flight departure delay probabilities** ($P(\text{Delay} \ge 15\text{ min} \mid \mathbf{x}_{\text{pre-flight}})$), performing **counterfactual what-if schedule optimization**, and running **large-scale stochastic fleet Monte Carlo simulations** to forecast disruption tail risks.

Trained and audited on **10,634 completed domestic Indian commercial flights** across premier carriers (IndiGo, Air India, Vistara, SpiceJet, AirAsia India, GoAir) connecting major metropolitan hubs (DEL, BOM, BLR, MAA, CCU, HYD), FlightDelayIQ operates under **strict pre-flight leakage prevention governance**—guaranteeing that zero post-pushback variables ever contaminate predictive inference.

---

## 📑 Table of Contents

1. [Key Features & Highlights](#-key-features--highlights)
2. [Interactive Dashboard Modules](#-interactive-dashboard-modules)
3. [System Architecture](#-system-architecture)
4. [Machine Learning & Probability Calibration](#-machine-learning--probability-calibration)
5. [Fleet Monte Carlo Stochastic Simulation](#-fleet-monte-carlo-stochastic-simulation)
6. [Strict Leakage Prevention & Governance](#-strict-leakage-prevention--governance)
7. [Repository Organization & File Guide](#-repository-organization--file-guide)
8. [Quick Start & Local Execution](#-quick-start--local-execution)
9. [Automated Testing Suite](#-automated-testing-suite)
10. [GitHub Push & Deployment Guide](#-github-push--deployment-guide)
11. [Technology Stack](#-technology-stack)
12. [License & Disclaimers](#-license--disclaimers)

---

## 🌟 Key Features & Highlights

* **Pre-Flight Temporal Integrity**: 100% immune to data leakage. Only data physically known prior to pushback (scheduled hour, airline, route, terminal congestion, surface meteorology) is permitted in feature engineering.
* **Calibrated Probabilistic Inference**: Employs **Platt Scaling** (Logistic Calibration) and **Isotonic Regression** (PAVA) on 5-fold cross-validated out-of-fold estimates, slashing Expected Calibration Error (**ECE**) from `0.0149` down to **`0.0102`** while maintaining full discrimination (**0.8058 ROC-AUC**).
* **Fleet Monte Carlo Engine**: Vectorized Poisson-Binomial stochastic simulation engine supporting **1,000 to 50,000 iterations**. Converges to analytical expectation ($E[D] = \sum p_i$) within **0.11% relative error**, accurately quantifying severe disruption cascades ($P(D \ge 30)$).
* **Counterfactual What-If Schedule Optimization**: Real-time sensitivity analysis quantifying the non-linear risk reduction achieved by shifting departure time slots, carriers, or rerouting across weather regimes.
* **Dual-Tier Model Explainability**:
  * **Global Directional Attribution**: Combines tree-based split gains with linear sign directions to explain macro risk drivers.
  * **Local Single-Flight Decomposition**: Dynamic waterfall attributions breaking down exact baseline-to-posterior log-odds shifts for individual scheduled flights.
* **Production-Grade Shiny UI**: Enterprise aviation interface built with `bslib` (Bootstrap 5), interactive Plotly visualizations, responsive KPI metric cards, data tables with server-side processing, and light/dark theme adaptation.

---

## 🖥️ Interactive Dashboard Modules

The platform is organized into 8 modular tabs:

| Tab / Module | Key Operational Capabilities | Primary Backend Engine |
| :--- | :--- | :--- |
| **1. Overview** | Executive operational summary, fleet delay KPIs, seasonal delay patterns, and core benchmark visuals. | `mod_overview.R` |
| **2. Risk Calculator** | Single-flight interactive probability calculator with responsive risk gauges, weather radar, and local waterfall driver attribution. | `mod_risk_calculator.R` / `predict_delay_probability.R` |
| **3. What-If Simulator** | Side-by-side counterfactual schedule planner testing departure hour shifts, airline switches, and weather impacts ($N = 100$). | `mod_what_if.R` / `predict_delay_probability.R` |
| **4. Monte Carlo Fleet** | Vectorized stochastic disruption engine simulating 1,000 to 50,000 fleet iterations with tail risk thresholds ($P(D \ge 10, 20, 30)$). | `mod_monte_carlo.R` / `monte_carlo.R` |
| **5. Model Lab** | Rigorous out-of-sample model benchmarking (ROC-AUC, PR-AUC, Brier score, Reliability Curves, Subgroup ECE). | `mod_model_performance.R` / `model_lab.R` |
| **6. Statistics Lab** | Exploratory probability distributions, Gamma/Log-Normal parametric fits, Bayesian updating engines, and hypothesis tests. | `mod_statistics.R` / `eda_probability.R` |
| **7. Explainability** | Global feature importance rankings and single-flight additive attribution waterfalls. | `mod_explainability.R` / `explainability_utils.R` |
| **8. Methodology & Data** | End-to-end 10-stage pipeline documentation, prohibited leakage blacklist, and interactive data explorer table. | `mod_methodology.R` / `data_audit.R` |

---

## 🏛️ System Architecture

```mermaid
flowchart TD
    subgraph Data_Pipeline ["1. Data Ingestion & Governance"]
        RAW["Raw Flight Records<br/>(10,718 rows, Major Indian Routes)"] --> AUDIT["Data Audit & Sentinel Cleansing<br/>(Deduplication & Null Resolution)"]
        AUDIT --> LEAKAGE_GATE{"Strict Pre-Flight Gate<br/>Excludes: Actual Dep/Arr, Status, Category"}
        LEAKAGE_GATE --> CLEAN["Clean Modeling Dataset<br/>(10,634 completed flights)"]
    end

    subgraph Modeling_Lab ["2. Model Benchmarking & Probability Calibration"]
        CLEAN --> TRAIN_SPLIT["Stratified 80/20 Partition<br/>Train: 8,506 | Test: 2,128"]
        TRAIN_SPLIT --> MODELS["Candidate Model Training<br/>• Logistic Regression<br/>• Random Forest (ranger)<br/>• XGBoost (xgboost)"]
        MODELS --> OOF["5-Fold Out-of-Fold Predictions"]
        OOF --> CALIBRATION["Calibration Post-Processing<br/>• Platt Scaling (Logistic GLM)<br/>• Isotonic Regression (PAVA)"]
        CALIBRATION --> CAL_MODEL["Calibrated Model Artifact<br/>(ROC-AUC: 0.8058 | ECE: 0.0102)"]
    end

    subgraph Simulation_Engine ["3. Stochastic Inference & Counterfactuals"]
        CAL_MODEL --> INFERENCE["Single-Flight Inference Engine<br/>predict_delay_probability()"]
        INFERENCE --> WHAT_IF["What-If Counterfactual Optimizer<br/>what_if_probability()"]
        INFERENCE --> MONTE_CARLO["Monte Carlo Fleet Simulator<br/>Poisson-Binomial N=100 (1k-50k runs)"]
    end

    subgraph Shiny_Presentation ["4. Enterprise UI Presentation Layer"]
        INFERENCE & WHAT_IF & MONTE_CARLO --> SHINY["Interactive Shiny Platform<br/>(bslib Bootstrap 5 • Plotly • DT)"]
    end
```

---

## 📊 Machine Learning & Probability Calibration

Models were trained to predict the DGCA/FAA standard operational departure delay threshold ($\text{Departure Delay} \ge 15\text{ minutes}$) using an untouched, stratified out-of-sample test set of **2,128 completed flights**.

### Model Performance Comparison

| Model Architecture | Test ROC-AUC | Brier Score | Accuracy | Precision | Recall (Sens.) | Specificity | F1 Score |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Random Forest (`ranger`)** | **0.8058** | **0.1551** | **76.55%** | **64.84%** | **40.62%** | **91.09%** | **0.4995** |
| **XGBoost (`xgboost`)** | 0.8056 | 0.1542 | 77.44% | 66.18% | 44.37% | 90.83% | 0.5312 |
| **Logistic Regression** | 0.6961 | 0.1863 | 71.38% | 51.52% | 11.09% | 95.78% | 0.1826 |
| **Baseline Empirical** | 0.5000 | 0.2051 | 71.19% | 0.00% | 0.00% | 100.00% | 0.0000 |

### Probability Calibration Diagnostics

Raw tree ensemble outputs represent split-frequency confidence scores rather than empirical probabilities. Applying **Platt Scaling** on 5-fold cross-validated out-of-fold estimates yielded:

| Calibration Method | Test ROC-AUC | Brier Score | Expected Calibration Error (ECE) | Calibration Slope | Calibration Intercept |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Uncalibrated Random Forest** | 0.8058 | 0.1551 | 0.0149 | 0.9421 | 0.0210 |
| **Random Forest + Platt Scaling** | **0.8058** | **0.1548** | **0.0102** | **1.0170** | **0.0565** |
| **Random Forest + Isotonic** | 0.8058 | 0.1553 | 0.0172 | 1.0315 | 0.0412 |
| **Uncalibrated XGBoost** | 0.8056 | 0.1542 | 0.0247 | 0.8842 | 0.0381 |

*Note: Platt Scaling preserved 100% of the underlying model discrimination while achieving near-ideal calibration slope ($1.0170 \approx 1.00$).*

---

## 🎲 Fleet Monte Carlo Stochastic Simulation

A single point probability ($p = 0.28$) fails to communicate operational disruption variance across an entire airline bank. FlightDelayIQ implements a vectorized Bernoulli outcome simulation over calibrated flight probabilities:

$$D_s = \sum_{i=1}^{N} Y_{i,s}, \quad Y_{i,s} \sim \text{Bernoulli}(p_i)$$

For an operational bank of $N = 100$ flights across 10,000 iterations:
* **Analytical Expectation**: $E[D] = \sum p_i = \mathbf{28.3696}$ delayed flights.
* **Simulated Mean**: $\bar{D} = \mathbf{28.4016}$ delayed flights (**0.1129% relative error**).
* **Predictive Dispersion**: 5th to 95th percentile span of **[22.0, 35.0] delayed flights**.
* **Tail Risk Probabilities**:
  * $P(D \ge 1) = 100.0\%$
  * $P(D \ge 20) = 98.90\%$
  * $P(D \ge 30) = \mathbf{38.30\%}$ (High disruption cascade risk)

### Counterfactual Policy & What-If Findings
* **Early Morning Shift (06:00 Departure)**: Lowers mean delay probability to **16.86%** ($E[D] = 16.8$), slashing severe disruption risk $P(D \ge 30)$ to **0.03%**.
* **Peak Evening Congestion (19:00 Departure)**: Causes mean delay probability to jump to **40.32%** ($E[D] = 40.3$), elevating severe disruption risk $P(D \ge 30)$ to **99.10%**.
* **Adverse Surface Weather**: Spikes mean delay probability to **38.89%** ($E[D] = 38.9$), with $P(D \ge 30)$ at **98.20%**.

---

## 🛡️ Strict Leakage Prevention & Governance

Data leakage is the most prevalent pitfall in aviation machine learning. Including variables that are only observed *after* pushback leads to artificially inflated accuracy that collapses in production.

FlightDelayIQ enforces a **zero-tolerance leakage blacklist**:

```text
❌ PROHIBITED POST-FLIGHT ATTRIBUTES (Strictly Excluded)
├── Actual Departure Time (DEP / Departure)
├── Actual Arrival Time (ARR / Arrival)
├── Observed Departure Delay (minutes)
├── Observed Arrival Delay (minutes)
├── Realized Delay Severity Category (Category 0 - 4)
└── Post-Operational Cancellation Status (Status / Is_Cancelled)

✅ PERMITTED PRE-FLIGHT ATTRIBUTES (Authorized for Inference)
├── Scheduled Departure Hour & Minute
├── Airline Carrier Code (IndiGo, Air India, Vistara, etc.)
├── Origin & Destination Airport Route Pairs
├── Scheduled Flight Duration & Distance
├── Diurnal Time Slots (Morning, Afternoon, Evening, Night)
└── Surface Meteorological Observations (Humidity, Pressure, Wind, Cloud Cover, Temp)
```

---

## 📁 Repository Organization & File Guide

```text
FlightDelayIQ/
├── .gitignore                      # Git exclusion rules for R, RStudio, and OS cache
├── FlightDelayIQ.Rproj             # RStudio project configuration file
├── FlightDelayIQ_Project_Report.docx# Comprehensive project documentation
├── README.md                       # Master platform documentation (this file)
├── run_app.bat                     # Windows one-click desktop launcher
├── run_app.R                       # Standalone R launcher script
│
├── app/                            # Interactive R Shiny Application
│   ├── app.R                       # Master UI/Server routing
│   ├── README.md                   # Shiny module documentation
│   ├── R/                          # Modular Shiny components
│   │   ├── app_config.R            # Configuration, asset loading, constants
│   │   ├── app_helpers.R           # Badges, gauge bars, presentation helpers
│   │   ├── mod_overview.R          # Overview KPI dashboard & benchmark plots
│   │   ├── mod_risk_calculator.R   # Single-flight real-time risk calculator
│   │   ├── mod_what_if.R           # Counterfactual policy & schedule simulator
│   │   ├── mod_monte_carlo.R       # Fleet Monte Carlo stochastic engine
│   │   ├── mod_model_performance.R # ML benchmarks & calibration diagnostics
│   │   ├── mod_statistics.R        # Exploratory probability & Bayesian module
│   │   ├── mod_explainability.R    # Global & local feature attribution
│   │   └── mod_methodology.R       # Pipeline governance & interactive data table
│   └── www/
│       └── custom.css              # Custom aviation-themed stylesheet
│
├── data/                           # Data Artifacts (Self-contained)
│   ├── raw/
│   │   └── Dataset.csv             # Raw commercial domestic flights dataset (1.48 MB)
│   └── processed/
│       └── flight_delay_clean.csv  # Cleansed & audited modeling dataset (2.97 MB)
│
├── models/                         # Trained & Calibrated Model Artifacts
│   ├── baseline_model.rds          # Empirical baseline probability model
│   ├── calibrated_model.rds        # Calibrated Random Forest + Platt Scaling
│   ├── calibration_mapping.rds     # Platt & Isotonic mapping objects
│   ├── feature_metadata.rds        # Schema, factor levels, and feature order
│   ├── logistic_model.rds          # Penalized Logistic Regression model
│   ├── random_forest_model.rds     # Optimized Random Forest ensemble (ranger)
│   └── xgboost_model.rds           # Extreme Gradient Boosted trees (xgboost)
│
├── R/                              # Core Statistical & Modeling Pipeline Scripts
│   ├── data_audit.R                # Data ingestion, sanity checks, & sentinel audit
│   ├── preprocess.R                # Cleaning, deduplication, & leakage-free prep
│   ├── eda_probability.R           # Parametric fitting, Bayes, & hypothesis testing
│   ├── model_lab.R                 # Training, cross-validation, & benchmarking
│   ├── calibration.R               # Platt scaling & Isotonic regression post-processing
│   ├── monte_carlo.R               # Vectorized stochastic fleet simulation engine
│   ├── predict_delay_probability.R # Inference API & what-if counterfactual scoring
│   ├── test_inference.R            # Standalone backend validation script
│   └── models/                     # Specialized modeling helper modules
│       ├── ablation_study.R        # Feature importance & ablation testing
│       ├── baseline_model.R        # Zero-rule prior estimator
│       ├── calibration_utils.R     # ECE calculation & reliability diagram utilities
│       ├── data_prep.R             # Modeling matrix formatting
│       ├── evaluation_plots.R      # ROC, PR, & confusion matrix generators
│       ├── explainability_utils.R  # Waterfall & directional attribution routines
│       ├── feature_selection.R     # Redundancy filtering & screening
│       ├── leakage_control.R       # Pre-flight feature validation sentinels
│       ├── logistic_model.R        # Logistic classifier routines
│       ├── metrics_helper.R        # Brier score, log-loss, & classification metrics
│       ├── random_forest_model.R   # Ranger wrapper & hyperparameter tuning
│       ├── redundancy.R            # Multicollinearity & VIF diagnostics
│       ├── subgroup_calibration.R  # Carrier & route subgroup calibration audits
│       └── xgboost_model.R         # XGBoost interface & matrix formulation
│
├── reports/                        # Markdown Reports & Visual Diagnostics
│   ├── DATA_AUDIT.md               # Step 1 Data Audit & Sanity Report
│   ├── PREPROCESSING_REPORT.md     # Step 2 Cleansing & Leakage Control Report
│   ├── EDA_PROBABILITY_REPORT.md   # Step 3 Probability & Statistical Report
│   ├── MODEL_LAB_REPORT.md         # Step 4 Machine Learning Benchmarking Report
│   ├── CALIBRATION_EXPLAINABILITY_REPORT.md # Step 5 Calibration & Explainability Report
│   ├── MONTE_CARLO_REPORT.md       # Step 6 Monte Carlo Simulation Report
│   ├── SHINY_APPLICATION_REPORT.md # Step 7 Interactive Platform Report
│   ├── audit/                      # Audit distribution plots & CSV metrics
│   ├── eda/                        # Exploratory probability curves & correlation plots
│   └── modeling/                   # ROC curves, confusion matrices, & waterfalls
│
└── tests/                          # Automated Testing & Verification
    └── test_shiny_app.R            # End-to-end integration & module validation suite
```

---

## 🚀 Quick Start & Local Execution

### Prerequisites

Ensure you have **R (version 4.0 or higher)** installed. Install the required R packages by running the following command in an R console or terminal:

```r
install.packages(c(
  "shiny", "bslib", "ggplot2", "dplyr", "tidyr",
  "DT", "scales", "plotly", "ranger", "bsicons",
  "pROC", "Matrix"
))
```

### Launching the Dashboard

#### Option A: One-Click Desktop Launcher (Windows)
Double-click [`run_app.bat`](file:///d:/Projects/FlightDelayIQ/run_app.bat) in the project root directory.

#### Option B: From Command Line / Terminal
```bash
Rscript run_app.R
```

#### Option C: From RStudio / R Console
Open `FlightDelayIQ.Rproj` in RStudio and execute:
```r
shiny::runApp("app")
```
The application will launch automatically in your default browser at `http://127.0.0.1:3838`.

---

## 🧪 Automated Testing Suite

To verify that all backend inference engines, Shiny modules, model artifacts, and leakage-prevention sentinels are functioning correctly, run the automated test suite:

```bash
Rscript tests/test_shiny_app.R
```

Expected output:
```text
============================================================
FLIGHTDELAYIQ — STEP 7 AUTOMATED VALIDATION SUITE
============================================================

[CHECK 1] Verifying Application Files & Module Structure...
  ✓ Found: app/app.R
  ...
[CHECK 2] Testing Configuration & Backend Asset Loading...
  ✓ Processed dataset loaded: N = 10634 completed flights
  ✓ Calibrated model package loaded: platt_scaling
...
============================================================
ALL APPLICATION CHECKS PASSED SUCCESSFULLY!
============================================================
```

---

## 📤 GitHub Push & Deployment Guide

This repository is already organized and pre-configured for direct GitHub publishing.

### 1. Files Included in the Repository
* ✅ **Source Code**: All R backend scripts (`R/`), Shiny UI/Server modules (`app/`), and launchers (`run_app.R`, `run_app.bat`).
* ✅ **Trained Models**: High-performance `.rds` models (`models/`) are all under 10 MB each, enabling zero-setup, instant execution upon cloning.
* ✅ **Processed Data**: Complete CSV datasets (`data/raw/` and `data/processed/`) are under 3 MB each.
* ✅ **Documentation & Visuals**: High-resolution diagnostic figures and comprehensive markdown technical reports (`reports/`).

### 2. Files Excluded via `.gitignore`
* ❌ `.Rhistory` & `.RData` (Session history and temporary memory dumps)
* ❌ `.Rproj.user/` (Local RStudio workspace configurations)
* ❌ OS cache files (`Thumbs.db`, `.DS_Store`)

### 3. Step-by-Step Git Commands to Push to GitHub

Open a terminal or PowerShell in this project folder:

```bash
# 1. Check current repository status
git status

# 2. Stage all organized project files
git add .

# 3. Create initial commit
git commit -m "feat: complete FlightDelayIQ probabilistic intelligence platform"

# 4. Set default branch to main
git branch -M main

# 5. Connect to your GitHub repository (replace with your repository URL)
git remote add origin https://github.com/YOUR_USERNAME/FlightDelayIQ.git

# 6. Push to GitHub
git push -u origin main
```

---

## 🛠️ Technology Stack

* **Language**: [R 4.6+](https://www.r-project.org/)
* **Interactive Framework**: [Shiny 1.14+](https://shiny.posit.co/)
* **Theme & UI Design**: [bslib](https://rstudio.github.io/bslib/) (Bootstrap 5, Custom Aviation CSS, Light Theme)
* **Visualizations**: [Plotly](https://plotly.com/r/), [ggplot2](https://ggplot2.tidyverse.org/), [scales](https://scales.r-lib.org/)
* **Interactive Data Tables**: [DT](https://rstudio.github.io/DT/) (DataTables)
* **Machine Learning**: [ranger](https://github.com/imbs-hl/ranger) (Fast Random Forest), [xgboost](https://xgboost.readthedocs.io/), [pROC](https://web.expasy.org/pROC/)
* **Probability Calibration**: Platt Scaling (Logistic GLM), Isotonic Regression (PAVA)
* **Simulation Engine**: Vectorized Monte Carlo Bernoulli outcome simulator

---

## 📜 License & Disclaimers

* **License**: Open-source under the [MIT License](LICENSE).
* **Operational Disclaimer**: FlightDelayIQ provides probabilistic decision-support estimates. Counterfactual what-if scenarios reflect model-based statistical associations within historical observational bounds and do not constitute absolute guarantees of operational outcome.
* **Conditional Independence Assumption**: The Monte Carlo fleet engine aggregates flight outcomes conditionally independent given predicted probabilities ($Y_i \perp Y_j \mid p_i, p_j$). It serves as an empirical probability aggregator rather than a physical airport tarmac network simulator.
