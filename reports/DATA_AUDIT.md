# FlightDelayIQ: Comprehensive Raw Data Audit & Statistical Architecture Report

**Project:** FlightDelayIQ — Indian Flight Delay Probability & Statistical Analytics Platform  
**Course Context:** Probability & Statistics (Third-Year B.Tech Data Science)  
**Dataset Inspected:** `data/raw/Dataset.csv` (Read-Only)  
**Execution Script:** `R/data_audit.R`  
**Audit Status:** Completed Successfully  

---

## 1. Executive Summary

This report documents the initial, rigorous data audit of the raw dataset for **FlightDelayIQ**, an advanced Indian flight delay analytics and probability platform built in R and Shiny. The raw dataset contains **10,718 flight observation records across 29 attributes**, spanning major domestic Indian flight routes between **January 2019 and January 2020**.

Key findings from the data audit include:
- **Zero raw structural nulls / NAs**, but significant **sentinel encoding** (`-1` for unrecorded/cancelled departure/arrival timestamps, and `1440` minutes for cancelled flight delays).
- **10 complete duplicate rows (0.0933%)** identified in the raw file.
- **Data leakage identification:** Columns such as actual departure (`Departure`, `DEP`), actual arrival (`Arrival`, `ARR`), realized delays (`Departure Delay`, `Arrival Delay`), flight completion flag (`Status`), and post-flight delay severity (`Category`) must **never** be used as predictors for pre-flight delay probability forecasting.
- **Target suitability:** `Departure Delay` (continuous in minutes) and `Category` (multi-class 0 to 4) represent the actual observed outcomes. A binary classification target $\text{Delayed} = \mathbb{I}(\text{Departure Delay} \ge 15)$ provides an exact, industry-standard DGCA/FAA operational definition (prevalence: **29.31%** across all flights, **29.51%** across completed flights).
- **Rich statistical & probabilistic properties:** Excellent opportunities for marginal, conditional, and empirical probability estimation, parametric/non-parametric distributions (Gamma, Log-Normal, Exponential, Poisson, Binomial), and formal statistical hypothesis testing ($t$-tests, ANOVA, $\chi^2$ tests of independence, Pearson/Spearman correlation).

---

## 2. Dataset Overview

The dataset records commercial domestic passenger flights in India, connecting major metropolitan hubs (Bengaluru, Delhi, Mumbai, Kolkata, Hyderabad) operated by premier Indian carriers (IndiGo, Air India, Vistara, AirAsia India, SpiceJet, GoAir). Each record links scheduled and actual flight operational times with carrier market performance metrics, airport infrastructure metrics, and localized hourly surface meteorological observations.

---

## 3. Dataset Dimensions

- **Total Number of Rows (Observations):** `10,718`
- **Total Number of Columns (Attributes):** `29`
- **Total Data Elements:** `310,822`

---

## 4. Complete Data Dictionary

| # | Column Name | Raw Class | Storage Type | Description / Domain Meaning |
|---|---|---|---|---|
| 1 | `Used Date` | `character` | `character` | Date of the flight operation (`DD-MM-YYYY`). |
| 2 | `From` | `character` | `character` | Origin 3-letter IATA airport code (`BLR`, `CCU`, `DEL`, `BOM`). |
| 3 | `To` | `character` | `character` | Destination 3-letter IATA airport code (`DEL`, `BOM`, `HYD`). |
| 4 | `Airline` | `character` | `character` | Operating air carrier name. |
| 5 | `Scheduled Departure` | `character` | `character` | Scheduled departure time formatted as string `HH:MM`. |
| 6 | `SDEP` | `integer` | `integer` | Scheduled departure time encoded as integer `HHMM` (e.g., `605` = 06:05). |
| 7 | `Departure` | `character` | `character` | Realized actual departure time string `HH:MM` (`-1` if cancelled/unrecorded). |
| 8 | `DEP` | `integer` | `integer` | Realized actual departure time integer `HHMM` (`-1` if cancelled). |
| 9 | `Scheduled Arrival` | `character` | `character` | Scheduled arrival time formatted as string `HH:MM`. |
| 10 | `SARR` | `integer` | `integer` | Scheduled arrival time encoded as integer `HHMM`. |
| 11 | `Arrival` | `character` | `character` | Realized actual arrival time string `HH:MM` (`-1` if unrecorded/cancelled). |
| 12 | `ARR` | `integer` | `integer` | Realized actual arrival time integer `HHMM` (`-1` if unrecorded/cancelled). |
| 13 | `Departure Delay` | `integer` | `integer` | Difference in minutes: $\text{Actual Departure} - \text{Scheduled Departure}$. Positive = late, negative = early, `1440` = cancelled. |
| 14 | `Arrival Delay` | `integer` | `integer` | Difference in minutes: $\text{Actual Arrival} - \text{Scheduled Arrival}$. |
| 15 | `Status` | `integer` | `integer` | Binary flight status flag: `1` = Completed/Normal, `0` = Cancelled/Abnormal. |
| 16 | `Distance` | `integer` | `integer` | Great-circle route distance in kilometers (or flight miles). |
| 17 | `Passenger Load Factor` | `numeric` | `double` | Airline monthly Passenger Load Factor (PLF) percentage (e.g., 85.0%). |
| 18 | `Airline Rating` | `numeric` | `double` | Carrier service and operational reliability rating (scale 0.0 to 1.0). |
| 19 | `Airport Rating` | `numeric` | `double` | Origin/Destination airport efficiency and infrastructure rating (scale 0.0 to 1.0). |
| 20 | `Market Share` | `numeric` | `double` | Carrier domestic market share percentage (e.g., 47.5% for IndiGo). |
| 21 | `OTP Index` | `numeric` | `double` | Carrier baseline On-Time Performance (OTP) index (scale 0 to 100). |
| 22 | `weather__hourly__windspeedKmph` | `integer` | `integer` | Surface wind speed in km/h at flight departure window. |
| 23 | `weather__hourly__weatherDesc__value` | `character` | `character` | Categorical meteorological condition (e.g., "Partly cloudy", "Clear", "Mist"). |
| 24 | `weather__hourly__precipMM` | `numeric` | `double` | Precipitation amount in millimeters. |
| 25 | `weather__hourly__humidity` | `integer` | `integer` | Relative atmospheric humidity percentage (0–100%). |
| 26 | `weather__hourly__visibility` | `integer` | `integer` | Prevailing horizontal visibility in kilometers. |
| 27 | `weather__hourly__pressure` | `integer` | `integer` | Atmospheric barometric pressure in hPa (millibars). |
| 28 | `weather__hourly__cloudcover` | `integer` | `integer` | Total cloud cover percentage (0–100%). |
| 29 | `Category` | `integer` | `integer` | Pre-binned delay severity classification code (`0`, `1`, `2`, `3`, `4`). |

---

## 5. Data Types

| Storage / Class Type | Count of Columns | Columns |
|---|---|---|
| `character` (Text / String) | 9 | `Used Date`, `From`, `To`, `Airline`, `Scheduled Departure`, `Departure`, `Scheduled Arrival`, `Arrival`, `weather__hourly__weatherDesc__value` |
| `integer` (Discrete Numeric) | 15 | `SDEP`, `DEP`, `SARR`, `ARR`, `Departure Delay`, `Arrival Delay`, `Status`, `Distance`, `weather__hourly__windspeedKmph`, `weather__hourly__humidity`, `weather__hourly__visibility`, `weather__hourly__pressure`, `weather__hourly__cloudcover`, `Category` |
| `double` / `numeric` (Continuous) | 5 | `Passenger Load Factor`, `Airline Rating`, `Airport Rating`, `Market Share`, `OTP Index`, `weather__hourly__precipMM` |

*Exported Table Reference:* [`reports/audit/data_types.csv`](file:///d:/Projects/FlightDelayIQ/reports/audit/data_types.csv)

---

## 6. Missing-Value Analysis

An inspection was conducted for standard `NA`, `NaN`, empty strings `""`, and domain sentinel values:

| Column Name | Explicit `NA` Count | Empty Strings `""` | Sentinel `-1` Count | Sentinel `1440` Count | Effective Missingness / Anomaly |
|---|---|---|---|---|---|
| `Used Date` | 0 | 0 | 0 | 0 | 0.00% |
| `From`, `To`, `Airline` | 0 | 0 | 0 | 0 | 0.00% |
| `Scheduled Departure`, `SDEP` | 0 | 0 | 0 | 0 | 0.00% |
| `Scheduled Arrival`, `SARR` | 0 | 0 | 0 | 0 | 0.00% |
| `Departure`, `DEP` | 0 | 0 | 76 | 0 | 76 flights (0.71%) have `-1` (Cancelled/Unrecorded) |
| `Arrival` | 0 | 0 | 157 | 0 | 157 flights (1.46%) have `-1` |
| `ARR` | 0 | 0 | 76 | 0 | 76 flights (0.71%) have `-1` |
| `Departure Delay` | 0 | 0 | 326 (early 1 min) | 76 (cancelled sentinel) | 76 flights coded as 1440 min delay |
| `Arrival Delay` | 0 | 0 | 206 (early 1 min) | 76 (cancelled sentinel) | 76 flights coded as 1440 min delay |
| `Status` | 0 | 0 | 0 | 0 | 76 rows with Status = 0 |
| Operational & Weather Columns | 0 | 0 | 0 | 0 | 0.00% complete across all rows |

*Exported Table Reference:* [`reports/audit/missing_values.csv`](file:///d:/Projects/FlightDelayIQ/reports/audit/missing_values.csv)

---

## 7. Duplicate Analysis

- **Total Rows in Dataset:** `10,718`
- **Unique Records:** `10,708`
- **Complete Duplicate Rows:** `10` rows (5 duplicate pairs across all 29 columns)
- **Duplicate Percentage:** `0.0933%`
- **Assessment:** Duplicates are rare ($<0.1\%$). They represent duplicated logging entries (e.g., identical timestamps, carrier, delays, and weather). In subsequent preprocessing, deduplication will be safe and recommended.

*Exported Table Reference:* [`reports/audit/duplicates.csv`](file:///d:/Projects/FlightDelayIQ/reports/audit/duplicates.csv)

---

## 8. Numerical Summary

| Variable | Min | Q1 | Median | Mean | Q3 | Max | IQR | Std Dev | Variance |
|---|---|---|---|---|---|---|---|---|---|
| `SDEP` | 5.0 | 725.0 | 1320.0 | 1347.07 | 1955.0 | 2350.0 | 1230.0 | 642.30 | 412,547.2 |
| `DEP` | -1.0 | 710.0 | 1259.0 | 1331.48 | 1944.0 | 2359.0 | 1234.0 | 666.19 | 443,805.0 |
| `SARR` | 5.0 | 750.0 | 1245.0 | 1320.71 | 1925.0 | 2355.0 | 1175.0 | 704.68 | 496,574.0 |
| `ARR` | -1.0 | 724.25 | 1220.0 | 1260.56 | 1925.0 | 2359.0 | 1200.75 | 723.54 | 523,505.6 |
| `Departure Delay` | -60.0 | -1.0 | 0.0 | 26.08 | 18.0 | 1440.0 | 19.0 | 126.09 | 15,898.39 |
| `Arrival Delay` | -61.0 | -6.0 | 3.0 | 27.63 | 23.0 | 1440.0 | 29.0 | 133.55 | 17,834.44 |
| `Status` | 0.0 | 1.0 | 1.0 | 0.9929 | 1.0 | 1.0 | 0.0 | 0.0839 | 0.0070 |
| `Distance` | 848.0 | 1138.0 | 1244.0 | 1287.42 | 1736.0 | 1736.0 | 598.0 | 319.68 | 102,194.9 |
| `Passenger Load Factor` | 76.0 | 84.3 | 85.0 | 86.29 | 90.1 | 94.0 | 5.8 | 3.78 | 14.28 |
| `Airline Rating` | 0.30 | 0.50 | 0.70 | 0.5888 | 0.70 | 0.80 | 0.20 | 0.1580 | 0.0250 |
| `Airport Rating` | 0.86 | 0.88 | 0.90 | 0.8879 | 0.90 | 0.90 | 0.02 | 0.0161 | 0.0003 |
| `Market Share` | 3.8 | 7.0 | 12.1 | 24.20 | 47.5 | 49.9 | 40.5 | 18.41 | 338.92 |
| `OTP Index` | 53.1 | 76.8 | 81.1 | 79.49 | 82.9 | 95.2 | 6.1 | 7.16 | 51.25 |
| `windspeedKmph` | 1.0 | 9.0 | 12.0 | 12.32 | 15.0 | 36.0 | 6.0 | 5.43 | 29.46 |
| `precipMM` | 0.0 | 0.0 | 0.0 | 0.2411 | 0.0 | 21.0 | 0.0 | 1.08 | 1.16 |
| `humidity` | 5.0 | 46.0 | 65.0 | 62.95 | 83.0 | 96.0 | 37.0 | 21.81 | 475.54 |
| `visibility` | 2.0 | 10.0 | 10.0 | 9.95 | 10.0 | 20.0 | 0.0 | 1.72 | 2.94 |
| `pressure` | 991.0 | 1012.0 | 1013.0 | 1012.58 | 1015.0 | 1022.0 | 3.0 | 4.40 | 19.40 |
| `cloudcover` | 0.0 | 4.0 | 25.0 | 32.01 | 57.0 | 100.0 | 53.0 | 28.21 | 795.66 |
| `Category` | 0.0 | 0.0 | 0.0 | 1.0311 | 2.0 | 4.0 | 2.0 | 1.32 | 1.75 |

*Exported Table Reference:* [`reports/audit/numerical_summary.csv`](file:///d:/Projects/FlightDelayIQ/reports/audit/numerical_summary.csv)

---

## 9. Categorical Summary

### 9.1 Origin Airport (`From`) — Cardinality: 4
- `BLR` (Bengaluru): 5,402 flights (50.40%)
- `CCU` (Kolkata): 2,212 flights (20.64%)
- `DEL` (Delhi): 2,054 flights (19.16%)
- `BOM` (Mumbai): 1,050 flights (9.80%)

### 9.2 Destination Airport (`To`) — Cardinality: 3
- `DEL` (Delhi): 6,151 flights (57.39%)
- `BOM` (Mumbai): 2,513 flights (23.45%)
- `HYD` (Hyderabad): 2,054 flights (19.16%)

### 9.3 Route Combinations (`From -> To`) — Cardinality: 5 Distinct Routes
1. `BLR -> DEL`: 2,889 flights (26.95%) — Distance: 1,736 km
2. `BLR -> BOM`: 2,513 flights (23.45%) — Distance: 848 km
3. `CCU -> DEL`: 2,212 flights (20.64%) — Distance: 1,305 km
4. `DEL -> HYD`: 2,054 flights (19.16%) — Distance: 1,244 km
5. `BOM -> DEL`: 1,050 flights (9.80%) — Distance: 1,138 km

### 9.4 Operating Airline (`Airline`) — Cardinality: 7 Raw Levels (6 Distinct Entities)
- `Indigo`: 4,053 flights (37.81%)
- `Air India`: 1,622 flights (15.13%)
- `Vistara`: 1,534 flights (14.31%)
- `Air Asia`: 1,316 flights (12.28%)
- `Spicejet`: 1,005 flights (9.38%)
- `Go Air`: 996 flights (9.29%)
- `SpiceJet`: 192 flights (1.79%) *(Note: Casing inconsistency with `Spicejet`)*

### 9.5 Weather Condition (`weather__hourly__weatherDesc__value`) — Cardinality: 20 Levels
- `Partly cloudy`: 6,452 flights (60.20%)
- `Clear`: 1,111 flights (10.37%)
- `Patchy rain possible`: 936 flights (8.73%)
- `Sunny`: 739 flights (6.89%)
- `Cloudy`: 511 flights (4.77%)
- `Light rain shower`: 363 flights (3.39%)
- `Moderate or heavy rain shower`: 239 flights (2.23%)
- Remaining 13 descriptions (Mist, Fog, Overcast, Thunderstorms, Torrential rain): 367 flights (3.42%)

*Exported Table Reference:* [`reports/audit/categorical_summary.csv`](file:///d:/Projects/FlightDelayIQ/reports/audit/categorical_summary.csv)

---

## 10. Date/Time Variables

The dataset possesses structured temporal columns across multiple formats:

1. `Used Date`: Formatted as string `DD-MM-YYYY`. Spans from **02-01-2019 to 31-01-2020** (246 distinct days).
2. `Scheduled Departure`: Formatted as string `HH:MM` (200 unique schedules, spanning early morning 04:00 to late night 23:55).
3. `SDEP`: Integer representation of scheduled departure ($04:50 \to 450$, $17:40 \to 1740$).
4. `Departure` / `DEP`: Actual realized departure time string and integer (Realized event / Post-departure).
5. `Scheduled Arrival`: Formatted as string `HH:MM` (203 unique schedules).
6. `SARR`: Integer representation of scheduled arrival ($07:00 \to 700$, $19:55 \to 1955$).
7. `Arrival` / `ARR`: Actual realized arrival time string and integer (Realized event / Post-flight).

*Note:* No transformations have been applied to raw columns, maintaining strict read-only compliance.

---

## 11. Target Variable Analysis

### 11.1 Target Candidates in Raw Data
1. `Departure Delay` (Continuous numeric, minutes): Exact time difference between actual pushback and scheduled pushback.
2. `Arrival Delay` (Continuous numeric, minutes): Exact time difference between touchdown/gate arrival and scheduled arrival.
3. `Category` (Discrete ordinal, values 0 to 4): Pre-binned delay severity classification based directly on `Departure Delay`:
   - `Category = 0`: $\text{Departure Delay} \le 0$ min (On-time or early, $N=5,471$, $51.05\%$)
   - `Category = 1`: $1 \le \text{Departure Delay} \le 15$ min (Minor delay, $N=2,286$, $21.33\%$)
   - `Category = 2`: $16 \le \text{Departure Delay} \le 30$ min (Moderate delay, $N=1,026$, $9.57\%$)
   - `Category = 3`: $31 \le \text{Departure Delay} \le 60$ min (Significant delay, $N=1,027$, $9.58\%$)
   - `Category = 4`: $\text{Departure Delay} > 60$ min OR Cancelled (`1440` min) ($N=908$, $8.47\%$)
4. `Status` (Binary flag, values 0 or 1):
   - `Status = 0`: Cancelled / Diverted / Abnormal flight ($N=76$, $0.71\%$)
   - `Status = 1`: Completed flight ($N=10,642$, $99.29\%$)

### 11.2 Supported Prediction Tasks
The dataset fully supports three distinct statistical modeling formulations:
1. **Binary Delay Probability Formulation (Primary Recommended Formulation):**
   $$\text{Delayed} = \begin{cases} 1 & \text{if } \text{Departure Delay} \ge 15 \text{ minutes} \\ 0 & \text{if } \text{Departure Delay} < 15 \text{ minutes} \end{cases}$$
   - *Prevalence:* Overall $P(\text{Delayed}) = 29.31\%$ ($N=3,141$ delayed flights vs $N=7,577$ on-time/minor).
   - *Rationale:* Aligns with Directorate General of Civil Aviation (DGCA) and FAA 15-minute standard threshold for operational delay.
2. **Continuous Delay Duration Formulation:**
   - Modeling $Y = \text{Departure Delay}$ for completed flights ($\text{Status} = 1$).
   - Modeling non-negative delay magnitude $Y^+ = \max(0, \text{Departure Delay})$ via continuous distributions (Exponential, Gamma, Log-Normal).
3. **Multi-Class Delay Severity Formulation:**
   - Modeling $Y \in \{0, 1, 2, 3, 4\}$ via Multinomial Logistic Regression or Ordinal Probit/Logit models.

---

## 12. Data Leakage Analysis

> **Guiding Principle:** For pre-flight prediction, only variables available **strictly before departure** may be used as inputs. Using realized post-departure or post-flight information is invalid data leakage.

| Column Name | Available Before Departure? | Leakage Risk Level | Reason & Explanation |
|---|---|---|---|
| `Used Date` | **Yes** | **None** | Known when booking/scheduling the flight. |
| `From` (Origin) | **Yes** | **None** | Flight route origin known in advance. |
| `To` (Destination) | **Yes** | **None** | Flight route destination known in advance. |
| `Airline` | **Yes** | **None** | Operating carrier known in advance. |
| `Scheduled Departure` | **Yes** | **None** | Official scheduled pushback time. |
| `SDEP` | **Yes** | **None** | Integer encoding of scheduled pushback time. |
| `Departure` | **No** | **CRITICAL LEAKAGE** | Realized actual departure time recorded at runway pushback. |
| `DEP` | **No** | **CRITICAL LEAKAGE** | Realized actual departure integer recorded at takeoff. |
| `Scheduled Arrival` | **Yes** | **None** | Official scheduled landing time. |
| `SARR` | **Yes** | **None** | Integer encoding of scheduled arrival time. |
| `Arrival` | **No** | **CRITICAL LEAKAGE** | Realized actual touchdown/gate arrival time. |
| `ARR` | **No** | **CRITICAL LEAKAGE** | Realized actual touchdown time integer. |
| `Departure Delay` | **No** | **CRITICAL LEAKAGE / TARGET** | Ground truth outcome: $\text{Actual} - \text{Scheduled}$. Target only. |
| `Arrival Delay` | **No** | **CRITICAL LEAKAGE / TARGET** | Ground truth outcome at flight completion. |
| `Status` | **No** | **CRITICAL LEAKAGE / TARGET** | Realized flight outcome (0 = cancelled, 1 = completed). |
| `Distance` | **Yes** | **None** | Static route metric between airport coordinates. |
| `Passenger Load Factor` | **Yes** | **None** | Historical/published carrier monthly capacity index. |
| `Airline Rating` | **Yes** | **None** | Baseline carrier quality/reputation metric. |
| `Airport Rating` | **Yes** | **None** | Baseline airport infrastructure score. |
| `Market Share` | **Yes** | **None** | Carrier monthly industry market share. |
| `OTP Index` | **Yes** | **None** | Carrier baseline historical On-Time Performance index. |
| `weather__hourly__windspeedKmph` | **Yes (Forecast)** | **None** | Available via meteorological terminal aerodrome forecasts (TAF/METAR). |
| `weather__hourly__weatherDesc__value` | **Yes (Forecast)** | **None** | Available via weather forecasts at scheduled departure hour. |
| `weather__hourly__precipMM` | **Yes (Forecast)** | **None** | Available via precipitation forecasts. |
| `weather__hourly__humidity` | **Yes (Forecast)** | **None** | Available via surface weather observations/forecasts. |
| `weather__hourly__visibility` | **Yes (Forecast)** | **None** | Available via surface visibility forecasts. |
| `weather__hourly__pressure` | **Yes (Forecast)** | **None** | Available via barometric pressure forecasts. |
| `weather__hourly__cloudcover` | **Yes (Forecast)** | **None** | Available via cloud ceiling forecasts. |
| `Category` | **No** | **CRITICAL LEAKAGE / TARGET** | Binned realized delay outcome ($0..4$). Target only. |

*Exported Table Reference:* [`reports/audit/potential_leakage.csv`](file:///d:/Projects/FlightDelayIQ/reports/audit/potential_leakage.csv)

---

## 13. Candidate Predictors

Candidate predictors categorized by domain:

### 13.1 Flight & Carrier Features
- `Airline` (Categorical, 6 unique carriers): Captures carrier-specific operational fleet management, ground turnaround efficiency, and scheduling discipline.
- `Distance` (Continuous numeric, km): Captures route length (848 km to 1,736 km), airspace congestion, and flight sector buffer.
- `Airline Rating` (Continuous numeric, 0.3 to 0.8): Represents historical service reliability of the carrier.
- `Market Share` (Continuous numeric, 3.8% to 49.9%): Indicates carrier fleet size, ground operations scale, and airport slot dominance.
- `OTP Index` (Continuous numeric, 53.1 to 95.2): Historical carrier baseline on-time performance percentage.
- `Passenger Load Factor` (Continuous numeric, 76.0% to 94.0%): Operational capacity stress; higher load factors increase passenger boarding and baggage turnaround time.

### 13.2 Airport & Route Features
- `From` (Categorical, 4 origin hubs): Captures origin airport capacity, runway constraints, and peak congestion.
- `To` (Categorical, 3 destination hubs): Captures destination arrival slot constraints and air traffic holding patterns.
- `Airport Rating` (Continuous numeric, 0.86 to 0.90): Baseline airport operational infrastructure rating.
- *Derived Interaction: `Route` (`From_To`)*: Captures specific corridor airspace dynamics (e.g., `BLR -> DEL` vs `BLR -> BOM`).

### 13.3 Temporal & Schedule Features
- `Used Date` $\to$ *Derived Features:*
  - `Month` (1 to 12): Captures annual seasonal variations (monsoon, winter fog in North India).
  - `DayOfWeek` (Monday through Sunday): Captures weekly commercial travel surge vs weekend schedules.
  - `IsWeekend` (Binary 0/1): Business travel patterns.
- `Scheduled Departure` / `SDEP` $\to$ *Derived Features:*
  - `Departure_Hour` (0 to 23): Time of day effect (morning peak 06:00-09:00, evening peak 17:00-21:00, night buffer).
  - `Time_Of_Day_Slot` (Categorical: Early Morning, Morning Peak, Afternoon, Evening Peak, Night).
- `Scheduled Arrival` / `SARR` $\to$ *Derived Features:*
  - `Scheduled_Flight_Duration`: $\text{Scheduled Arrival} - \text{Scheduled Departure}$ (planned block time buffer).

### 13.4 Meteorological / Weather Features
- `weather__hourly__windspeedKmph` (Continuous, 1 to 36 km/h): Surface wind disruptions, crosswind takeoff restrictions.
- `weather__hourly__weatherDesc__value` (Categorical, 20 levels): Qualitative weather events (Fog, Mist, Thunderstorms, Heavy rain).
- `weather__hourly__precipMM` (Continuous, 0 to 21 mm): Runway friction, convective weather deviations.
- `weather__hourly__humidity` (Continuous, 5% to 96%): Associated with fog, low cloud bases, and atmospheric moisture.
- `weather__hourly__visibility` (Continuous, 2 to 20 km): Direct driver of Low Visibility Procedures (LVP) and CAT-III ILS delays.
- `weather__hourly__pressure` (Continuous, 991 to 1,022 hPa): Barometric depression indicators (cyclonic activity / tropical depressions).
- `weather__hourly__cloudcover` (Continuous, 0% to 100%): Ceiling height constraints.

---

## 14. Outlier Analysis

Outlier detection was performed across all numeric variables using the standard Interquartile Range (IQR) rule ($[Q_1 - 1.5 \times \text{IQR}, Q_3 + 1.5 \times \text{IQR}]$):

| Variable Name | Lower Bound | Upper Bound | Outlier Count | Outlier Pct (%) | Statistical & Domain Interpretation |
|---|---|---|---|---|---|
| `Departure Delay` | -29.50 min | 46.50 min | 1,489 | 13.89% | Flights with delays $>46.5$ min or cancelled flights ($1440$ min). Valid operational extreme events. |
| `Arrival Delay` | -49.50 min | 66.50 min | 1,304 | 12.17% | Flights with arrival delays $>66.5$ min or cancellations. |
| `Status` | 1.00 | 1.00 | 76 | 0.71% | The 76 cancelled/abnormal flights ($\text{Status} = 0$). |
| `Passenger Load Factor` | 75.60% | 98.80% | 0 | 0.00% | Well-behaved, bounded operational metric. |
| `Airline Rating` | 0.20 | 1.00 | 0 | 0.00% | Bounded within rating range. |
| `Airport Rating` | 0.85 | 0.93 | 0 | 0.00% | Bounded within airport ratings. |
| `Market Share` | -53.75% | 108.25% | 0 | 0.00% | Bounded within domestic market share. |
| `OTP Index` | 67.65 | 92.05 | 451 | 4.21% | Low OTP carriers during adverse winter operational months. |
| `windspeedKmph` | 0.00 | 24.00 | 456 | 4.25% | High wind days (25–36 km/h) during monsoon storms. |
| `precipMM` | 0.00 | 0.00 | 1,228 | 11.46% | Extreme zero-inflation (median = 0 mm); non-zero rainfall values trigger IQR outlier flags. |
| `humidity` | -9.50 | 138.50 | 0 | 0.00% | Well-behaved natural distribution. |
| `visibility` | 10.00 | 10.00 | 2,752 | 25.68% | Discrete clustering at standard 10 km default reporting; degraded visibility $<10$ km flagged. |
| `pressure` | 1007.50 | 1019.50 | 1,003 | 9.36% | Low pressure systems (monsoon depressions) and winter anticyclones. |
| `cloudcover` | -75.50 | 136.50 | 0 | 0.00% | Well-behaved, spread across 0–100%. |

---

## 15. Data Quality Issues

| # | Issue Identified | Affected Column(s) | Severity | Observations / Examples |
|---|---|---|---|---|
| 1 | **Airline Name Inconsistency** | `Airline` | Low | `Spicejet` ($N=1,005$) and `SpiceJet` ($N=192$) exist as two separate casing strings. Must be unified to `SpiceJet`. |
| 2 | **Sentinel Value `-1` in Timestamps** | `Departure`, `DEP`, `Arrival`, `ARR` | Medium | 76 rows have `-1` in `Departure`/`DEP`/`ARR`, and 157 rows in `Arrival`. Corresponds to cancelled or unrecorded flight timestamps. |
| 3 | **Sentinel Value `1440` in Delays** | `Departure Delay`, `Arrival Delay` | High | Exactly 76 cancelled flights ($\text{Status} = 0$) are assigned `Departure Delay = 1440` and `Arrival Delay = 1440` (24 hours). If modeling continuous delay duration, these 76 rows must be filtered or handled separately. |
| 4 | **Exact Duplicate Records** | All columns | Low | 10 duplicate rows (0.0933%) exist in raw data. Deduplication should be standard in preprocessing. |
| 5 | **Zero-Inflation in Rainfall** | `weather__hourly__precipMM` | Low | 88.54% of rows have `precipMM = 0`. Requires continuous-hurdle or thresholding treatment in statistical modeling. |
| 6 | **Integer Encoded Times (`SDEP`, `SARR`)** | `SDEP`, `SARR`, `DEP`, `ARR` | Informational | Formatted as integer time `HHMM` (e.g. `605` for 06:05, `1740` for 17:40). Not linear continuous hours; arithmetic differences require modular conversion ($(\text{Hour} \times 60) + \text{Minute}$). |

---

## 16. Probability Analysis Opportunities

The dataset offers comprehensive foundations for core probability theory and statistical modeling:

### 16.1 Marginal Probability
- **Unconditional delay probability:** $P(\text{Delay} \ge 15\text{m}) = \frac{3,141}{10,718} = 0.2931$ ($29.31\%$).
- **Unconditional cancellation probability:** $P(\text{Status} = 0) = \frac{76}{10,718} = 0.0071$ ($0.71\%$).

### 16.2 Conditional Probability
- **Delay probability conditioned on airline:** $P(\text{Delay} \ge 15\text{m} \mid \text{Airline} = A_i)$
  - Air India: $43.40\%$
  - Go Air: $37.55\%$
  - SpiceJet (combined): $32.41\%$
  - Air Asia: $27.96\%$
  - IndiGo: $24.70\%$
  - Vistara: $22.42\%$
- **Delay probability conditioned on route:** $P(\text{Delay} \ge 15\text{m} \mid \text{Route} = R_j)$
  - `BOM -> DEL`: $34.76\%$
  - `CCU -> DEL`: $34.00\%$
  - `DEL -> HYD`: $31.84\%$
  - `BLR -> DEL`: $26.86\%$
  - `BLR -> BOM`: $24.75\%$
- **Delay probability conditioned on weather severity:** $P(\text{Delay} \ge 15\text{m} \mid \text{Precipitation} > 0\text{mm} \text{ or Visibility} < 5\text{km})$.

### 16.3 Joint & Empirical Probabilities
- Contingency matrices $P(\text{Airline} = A_i, \text{Route} = R_j, \text{Delay} = 1)$.
- Empirical joint distribution of departure hour and delay severity category.

### 16.4 Probability Distributions for Continuous & Discrete Variables
- **Continuous Delay Duration ($Y = \text{Departure Delay} > 0$):**
  - Evaluate fit against **Exponential distribution** $f(y) = \lambda e^{-\lambda y}$.
  - Evaluate fit against **Gamma distribution** $\text{Gamma}(\alpha, \beta)$ and **Log-Normal distribution** $\text{LogNormal}(\mu, \sigma^2)$.
  - Goodness-of-fit assessment via Kolmogorov-Smirnov (K-S) and Anderson-Darling tests.
- **Count of Delays per Day / Hour ($K$):**
  - Evaluate **Poisson distribution** $P(K=k) = \frac{\lambda^k e^{-\lambda}}{k!}$ vs **Negative Binomial distribution** (testing for overdispersion $\text{Var}(K) > \mathbb{E}[K]$).
- **Binary Flight Delay Counts ($X \sim \text{Binomial}(n, p)$):**
  - Modeling the number of delayed flights out of $n$ daily scheduled flights.

---

## 17. Statistical Test Opportunities

| Statistical Test | Hypotheses / Research Question | Independent Variable | Dependent Variable | Appropriate Function in R |
|---|---|---|---|---|
| **Two-Sample $t$-test / Welch $t$-test** | Is there a statistically significant difference in mean departure delay between peak hours vs off-peak hours? | `Is_Peak_Hour` (Binary) | `Departure Delay` (Continuous) | `t.test()` |
| **One-Way ANOVA** | Do mean departure delays differ significantly across the 6 major Indian airlines? | `Airline` (6 levels) | `Departure Delay` (Continuous) | `aov()`, `summary.aov()` |
| **Post-Hoc Tukey HSD** | Which specific pairs of airlines exhibit statistically significant delay differences? | `Airline` | `Departure Delay` | `TukeyHSD()` |
| **Kruskal-Wallis Test** | Non-parametric test for difference in delay distribution medians across flight routes. | `Route` (5 levels) | `Departure Delay` | `kruskal.test()` |
| **Chi-Square ($\chi^2$) Test of Independence** | Is flight delay occurrence ($\ge 15$ min) statistically independent of operating airline? | `Airline` (Categorical) | `Is_Delayed` (Binary 0/1) | `chisq.test()` |
| **Chi-Square ($\chi^2$) Test of Independence** | Is delay severity category independent of origin airport (`From`)? | `From` (Categorical) | `Category` (Categorical 0..4) | `chisq.test()` |
| **Pearson & Spearman Correlation Tests** | Is there significant correlation between weather variables (wind speed, humidity, visibility) and delay duration? | Weather metrics (`windspeed`, `humidity`, `visibility`) | `Departure Delay` | `cor.test(method="spearman")` |
| **Kolmogorov-Smirnov (K-S) Test** | Does empirical delay duration follow a theoretical Exponential or Gamma distribution? | Empirical Delays | Theoretical Distribution CDF | `ks.test()` |

---

## 18. Recommended Preprocessing (Design Architecture — Not Performed Yet)

1. **Standardize Airline Strings:**
   - Map `"Spicejet"` and `"SpiceJet"` to canonical `"SpiceJet"`.
2. **Handle Duplicate Records:**
   - Remove the 10 completely duplicated rows.
3. **Filter Cancelled Flight Delay Sentinels for Continuous Modeling:**
   - Keep `Status == 0` records for binary/status analysis, but treat `Departure Delay = 1440` as a distinct cancellation state rather than a literal 24-hour physical delay duration.
4. **Temporal Feature Engineering:**
   - Parse `Used Date` into `Date` object $\to$ extract `Month`, `Day`, `DayOfWeek`, `IsWeekend`, and `Season`.
   - Convert `SDEP` and `SARR` integer times into decimal hours $\text{Hour} + \frac{\text{Minute}}{60}$ and standard categorical time-of-day bins (Early Morning, Morning Peak, Afternoon, Evening Peak, Night).
5. **Route Feature Creation:**
   - Combine `From` and `To` into explicit corridor factor `Route` (`"BLR-DEL"`, `"BLR-BOM"`, etc.).
6. **Weather Feature Grouping & Scaling:**
   - Group low-frequency `weatherDesc` categories into cohesive classes (`Rain/Shower`, `Cloudy/Overcast`, `Clear/Sunny`, `Adverse/Thunderstorm`).
   - Center and scale continuous meteorological features for statistical regression modeling.

---

## 19. Recommended Target Definition

For the core objectives of **FlightDelayIQ**, the recommended target specifications are:

1. **Primary Operational Target (Binary Delay Classification):**
   $$\text{Is\_Delayed} = \mathbb{I}(\text{Departure Delay} \ge 15) \in \{0, 1\}$$
   - Matches official DGCA/FAA aviation operational benchmarks.
   - Robust to minor ground taxi variations ($\le 14$ minutes).
   - Dataset Class Balance: **29.31% Delayed** ($N=3,141$) vs **70.69% On-Time** ($N=7,577$).

2. **Secondary Severity Target (Multi-Class Delay Categorization):**
   $$\text{Delay\_Severity} \in \{\text{On-Time (0)}, \text{Minor (1)}, \text{Moderate (2)}, \text{Significant (3)}, \text{Severe/Cancelled (4)}\}$$
   - Enables fine-grained probabilistic risk profiling.

3. **Continuous Target (Delay Magnitude in Minutes):**
   $$Y = \text{Departure Delay} \quad (\text{for flights with } \text{Status} = 1)$$
   - Ideal for parametric survival and duration modeling.

---

## 20. Recommended Next Step

With the comprehensive data audit, data dictionary, leakage identification, and statistical testing framework established:

1. **Next Stage:** Proceed to **Exploratory Data Analysis (EDA) and Formal Statistical & Probability Modeling Pipeline** in R.
2. Formulate reproducible R scripts in `R/` for:
   - Parametric distribution fitting and goodness-of-fit validation.
   - Hypothesis testing execution and reporting ($p$-values, effect sizes, confidence intervals).
   - Probability transition matrices and conditional probability engines for the Shiny dashboard.

---
*Report generated and validated via `R/data_audit.R` on Indian Flight Dataset.*
