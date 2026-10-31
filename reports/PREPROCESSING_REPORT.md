# FlightDelayIQ: Data Preprocessing & Feature Engineering Architecture Report

**Project:** FlightDelayIQ — Indian Flight Delay Probability & Statistical Analytics Platform  
**Stage:** Step 2 — Preprocessing Pipeline & Pre-Flight Feature Engineering  
**Script:** `R/preprocess.R`  
**Output Dataset:** `data/processed/flight_delay_clean.csv`  
**Validation Status:** Passed (All 7 Automated Assertions Verified)  

---

## 1. Executive Summary

This report provides the full technical specification for the reproducible data preprocessing and feature engineering pipeline implemented in `R/preprocess.R`.

The preprocessing pipeline strictly enforces:
1. **Raw data protection:** `data/raw/Dataset.csv` was treated as strictly read-only and remains completely unmodified.
2. **Deterministic deduplication:** Identified and removed 10 exact duplicate records (0.0933%), retaining 10,708 unique flight operations.
3. **Data standardizations:** Standardized carrier casing inconsistencies (`Spicejet` and `SpiceJet` unified to canonical `SpiceJet`).
4. **Rigorous cancellation handling:** Segregated 74 cancelled flights (`Status = 0`, `Departure Delay = 1440`), preventing artificial distortion of continuous statistical delay distributions.
5. **Aviation-grounded target creation:** Derived `Is_Delayed` directly from departure outcomes using the DGCA/FAA $\ge 15$-minute threshold ($N=3,063$ delayed flights, $28.80\%$ prevalence among completed flights).
6. **Temporal & scheduled time engineering:** Transformed non-linear `HHMM` integer times into linear continuous minutes, extracted cyclic date features, and established IMD-aligned Indian seasons.
7. **Leakage isolation:** Cataloged and isolated 10 realized post-event outcome columns from the pre-flight prediction matrix.
8. **Candidate predictor formulation:** Established 37 strictly pre-flight predictors (9 categorical and 28 numerical).

---

## 2. Dataset Changes & Transformations

| Operation | Before (Raw Dataset) | After (Clean Dataset) | Change Delta & Notes |
| :--- | :--- | :--- | :--- |
| **Total Rows** | 10,718 | 10,708 | $-10$ rows (exact duplicate removal) |
| **Total Columns** | 29 | 56 | $+27$ engineered features |
| **Complete Duplicate Rows** | 10 | 0 | $-10$ (100% duplicate free) |
| **Airlines (Unique Strings)** | 7 (`Spicejet` + `SpiceJet`) | 6 (`SpiceJet` unified) | 1,005 `Spicejet` + 192 `SpiceJet` $\to$ 1,197 `SpiceJet` |
| **Cancelled Flights (`Status = 0`)** | 76 | 74 | 2 cancelled duplicates removed; 74 flagged via `Is_Cancelled = 1` |
| **Completed Flights (`Status = 1`)** | 10,642 | 10,634 | 8 completed duplicates removed; 10,634 completed operations |
| **Delayed Flights ($\ge 15$ min)** | 3,141 (with sentinels) | 3,063 (completed only) | 74 cancelled + 4 duplicates excluded; 28.80% base rate |
| **On-Time Flights ($< 15$ min)** | 7,577 | 7,571 | 71.20% of completed flights |
| **Missing Values (Candidate Predictors)** | 0 NAs | 0 NAs | Fully complete pre-flight feature matrix |

### Before and After Airline Distribution

| Airline | Raw Count | Clean Count | Clean Percentage (%) |
| :--- | :---: | :---: | :---: |
| **IndiGo** (`Indigo`) | 4,053 | 4,051 | 37.83% |
| **Air India** (`Air India`) | 1,622 | 1,620 | 15.13% |
| **Vistara** (`Vistara`) | 1,534 | 1,534 | 14.33% |
| **AirAsia India** (`Air Asia`) | 1,316 | 1,314 | 12.27% |
| **SpiceJet** (`SpiceJet` + `Spicejet`) | 1,197 | 1,197 | 11.18% |
| **GoAir** (`Go Air`) | 996 | 992 | 9.26% |
| **Total** | **10,718** | **10,708** | **100.00%** |

---

## 3. Detailed Feature Engineering Catalog

A total of **27 new attributes** were engineered to support statistical and probabilistic modeling:

### 3.1 Date & Temporal Features
1. `Flight_Date` (`Date`): Parsed from string `Used Date` (`DD-MM-YYYY`).
2. `Year` (`integer`): Calendar year ($2019, 2020$).
3. `Month` (`integer`): Calendar month ($1$ to $12$).
4. `Month_Name` (`character`): Abbreviated month string (`Jan`, `Feb`, ..., `Dec`).
5. `Day` (`integer`): Day of the month ($1$ to $31$).
6. `DayOfWeek` (`character`): Day name (`Monday`, `Tuesday`, ..., `Sunday`).
7. `DayOfWeek_Num` (`integer`): ISO weekday number ($1 = \text{Monday}, \dots, 7 = \text{Sunday}$).
8. `Is_Weekend` (`integer`): Binary indicator ($1$ for Saturday/Sunday, $0$ for weekdays).
9. `Season` (`factor`): Indian Meteorological Department (IMD) standard seasonal classification:
   - `Winter`: January – February (Months 1, 2)
   - `Summer`: March – May (Months 3, 4, 5)
   - `Monsoon`: June – September (Months 6, 7, 8, 9)
   - `Post-Monsoon`: October – December (Months 10, 11, 12)

### 3.2 Scheduled Departure Time Features
10. `Scheduled_Departure_Hour` (`integer`): Extracted hour ($0$ to $23$) via $\lfloor \text{SDEP} / 100 \rfloor$.
11. `Scheduled_Departure_Minute` (`integer`): Extracted minute ($0$ to $59$) via $\text{SDEP} \pmod{100}$.
12. `Scheduled_Departure_Minutes` (`integer`): Cumulative daily minutes from midnight ($\text{Hour} \times 60 + \text{Minute}$, range: $0$ to $1439$).
13. `Departure_Time_Slot` (`factor`): Aviation operational departure window:
    - `Early Morning`: 04:00 – 06:59 ($N=1,752, 16.36\%$)
    - `Morning Peak`: 07:00 – 11:59 ($N=2,916, 27.23\%$)
    - `Afternoon`: 12:00 – 16:59 ($N=1,336, 12.48\%$)
    - `Evening Peak`: 17:00 – 20:59 ($N=2,629, 24.55\%$)
    - `Night`: 21:00 – 03:59 ($N=2,075, 19.38\%$)

### 3.3 Scheduled Arrival Time & Duration Features
14. `Scheduled_Arrival_Hour` (`integer`): Extracted arrival hour ($0$ to $23$) via $\lfloor \text{SARR} / 100 \rfloor$.
15. `Scheduled_Arrival_Minute` (`integer`): Extracted arrival minute ($0$ to $59$) via $\text{SARR} \pmod{100}$.
16. `Scheduled_Arrival_Minutes` (`integer`): Cumulative daily arrival minutes ($0$ to $1439$).
17. `Scheduled_Duration_Minutes` (`integer`): Planned block time duration in minutes, accounting for midnight boundary rollovers (Median: $135$ min, Range: $35$ to $1,415$ min).

### 3.4 Route Features
18. `Route` (`factor`): Concatenated corridor code `From-To` (e.g., `BLR-DEL`, `BLR-BOM`, `BOM-DEL`, `CCU-DEL`, `DEL-HYD`).

### 3.5 Meteorological & Adverse Weather Indicators
19. `Rain_Flag` (`integer`): Binary flag for any measurable precipitation ($\text{precipMM} > 0$, $N=893, 8.34\%$).
20. `Heavy_Rain_Flag` (`integer`): Binary flag for moderate/heavy rainfall ($\text{precipMM} \ge 5.0\text{ mm/hr}$, IMD threshold, $N=150, 1.40\%$).
21. `Low_Visibility_Flag` (`integer`): Binary flag for degraded surface visibility ($< 5\text{ km}$, triggering ATC spacing buffers, $N=44, 0.41\%$).
22. `High_Wind_Flag` (`integer`): Binary flag for strong surface winds ($\ge 20\text{ km/h}$, $N=935, 8.73\%$).
23. `Adverse_Weather_Flag` (`integer`): Composite indicator ($1$ if `Heavy_Rain_Flag = 1` OR `Low_Visibility_Flag = 1` OR `High_Wind_Flag = 1`, $N=1,045, 9.76\%$).

### 3.6 Target & Cleaned Outcome Variables
24. `Is_Cancelled` (`integer`): Binary cancellation flag ($1$ for cancelled/diverted flights, $0$ for completed flights).
25. `Is_Delayed` (`integer`): Primary binary classification target ($1$ for $\text{Departure Delay} \ge 15\text{ min}$, $0$ for $<15\text{ min}$, `NA` for cancelled flights).
26. `Departure_Delay_Clean` (`numeric`): Continuous delay in minutes for completed flights (`NA` for cancelled flights to remove the artificial $1440$ sentinel).
27. `Positive_Departure_Delay` (`numeric`): Pure delay magnitude for completed flights ($\max(0, \text{Departure\_Delay\_Clean})$, $0$ for early/on-time flights, positive integer for late flights).

---

## 4. Target Definition & Statistical Grounding

The primary prediction target `Is_Delayed` is constructed as:

$$\text{Is\_Delayed} = \begin{cases} 
1, & \text{if } \text{Is\_Cancelled} = 0 \text{ and } \text{Departure Delay} \ge 15 \\
0, & \text{if } \text{Is\_Cancelled} = 0 \text{ and } \text{Departure Delay} < 15 \\
\text{NA}, & \text{if } \text{Is\_Cancelled} = 1 
\end{cases}$$

### Statistical Rationale:
1. **Regulatory Alignment:** Adheres to the Directorate General of Civil Aviation (DGCA) and Federal Aviation Administration (FAA) standard operational definition where delays under 15 minutes are categorized as on-time due to normal air traffic management taxi variance.
2. **Decoupling from Post-Event Classification:** Derived purely from physical departure time differences, **not** from `Category` (which is a post-hoc binned variable) and **not** from `Arrival Delay` (which is a post-flight outcome).
3. **Target Prevalence in Analytical Base:**
   - Completed Flights Analyzed: $10,634$
   - Delayed Flights ($\ge 15$ min): $3,063$ ($28.80\%$)
   - On-Time / Minor Delay Flights ($<15$ min): $7,571$ ($71.20\%$)

---

## 5. Cancellation Handling Architecture

In the raw dataset, cancelled flights are encoded with $\text{Status} = 0$ and $\text{Departure Delay} = 1440$ (24 hours).

### Treatment in Pipeline:
1. **Preservation:** Cancelled flights ($N=74$) are retained in `data/processed/flight_delay_clean.csv` to allow dedicated operational cancellation modeling and survival analysis.
2. **Sentinel Isolation:** In `Departure_Delay_Clean`, `Positive_Departure_Delay`, and `Is_Delayed`, cancelled flights are coded as `NA` rather than $1440$. This prevents severe skew and distortion of continuous variance, mean, and parametric distribution estimators (Exponential, Gamma, Log-Normal).
3. **Explicit Cancellation Target:** The `Is_Cancelled` indicator provides a standalone binary target for flight cancellation probability modeling.

---

## 6. Data Leakage Control Matrix

To prevent data leakage, the pipeline strictly classifies all attributes. The following **10 columns** are designated as post-event leakage and must **never** be used in the pre-flight prediction matrix $X$:

| Column Name | Type | Phase Recorded | Why it is Leakage |
| :--- | :--- | :--- | :--- |
| `Departure` | `character` | At pushback | Actual departure timestamp string; reveals exact realized takeoff. |
| `DEP` | `integer` | At pushback | Actual departure timestamp integer ($HHMM$). |
| `Arrival` | `character` | At landing | Actual touchdown timestamp string; reveals flight outcome. |
| `ARR` | `integer` | At landing | Actual touchdown timestamp integer ($HHMM$). |
| `Departure Delay` | `integer` | Post-departure | Ground-truth difference between actual and scheduled departure. |
| `Arrival Delay` | `integer` | Post-landing | Ground-truth arrival delay outcome. |
| `Status` | `integer` | Post-flight | Realized operational completion flag ($0 = \text{cancelled}, 1 = \text{completed}$). |
| `Category` | `integer` | Post-flight | Realized binned delay severity classification ($0..4$). |
| `Departure_Delay_Clean` | `numeric` | Post-departure | Cleaned realization of continuous delay duration. |
| `Positive_Departure_Delay` | `numeric` | Post-departure | Cleaned magnitude of positive delay duration. |

---

## 7. Pre-Flight Candidate Predictor Set

A total of **37 strictly pre-flight predictors** are available for statistical modeling and probability estimation:

### 7.1 Categorical Predictors (9 Features)
- `Airline`: Carrier factor (`Air Asia`, `Air India`, `Go Air`, `Indigo`, `SpiceJet`, `Vistara`).
- `From`: Origin airport code (`BLR`, `BOM`, `CCU`, `DEL`).
- `To`: Destination airport code (`BOM`, `DEL`, `HYD`).
- `Route`: Corridor factor (`BLR-BOM`, `BLR-DEL`, `BOM-DEL`, `CCU-DEL`, `DEL-HYD`).
- `Month_Name`: Month string (`Jan`, `Feb`, ..., `Dec`).
- `DayOfWeek`: Weekday string (`Monday` through `Sunday`).
- `Season`: IMD season factor (`Winter`, `Summer`, `Monsoon`, `Post-Monsoon`).
- `Departure_Time_Slot`: Operational departure window (`Early Morning`, `Morning Peak`, `Afternoon`, `Evening Peak`, `Night`).
- `weather__hourly__weatherDesc__value`: Meteorological condition description.

### 7.2 Numerical / Discrete Predictors (28 Features)
- **Route & Infrastructure:** `Distance`, `Airport Rating`.
- **Carrier & Operational:** `Passenger Load Factor`, `Airline Rating`, `Market Share`, `OTP Index`.
- **Temporal & Schedule:** `Month`, `Day`, `DayOfWeek_Num`, `Is_Weekend`, `Scheduled_Departure_Hour`, `Scheduled_Departure_Minute`, `Scheduled_Departure_Minutes`, `Scheduled_Arrival_Hour`, `Scheduled_Arrival_Minute`, `Scheduled_Arrival_Minutes`, `Scheduled_Duration_Minutes`.
- **Continuous Meteorological:** `weather__hourly__windspeedKmph`, `weather__hourly__precipMM`, `weather__hourly__humidity`, `weather__hourly__visibility`, `weather__hourly__pressure`, `weather__hourly__cloudcover`.
- **Derived Weather Indicators:** `Rain_Flag`, `Heavy_Rain_Flag`, `Low_Visibility_Flag`, `High_Wind_Flag`, `Adverse_Weather_Flag`.

---

## 8. Validation Suite Results

The automated validation suite embedded in `R/preprocess.R` executed and verified all 7 critical data integrity checks:

```
[PASS] 1. Raw file timestamp unaltered (read-only protection verified).
[PASS] 2. Exact duplicate removal row count matches expectation (10,708 rows).
[PASS] 3. Airline names standardized to 6 canonical carrier levels.
[PASS] 4. Date components parsed and bounded (2019-2020, Months 1-12, Days 1-31).
[PASS] 5. Scheduled departure/arrival hours, minutes, and durations validated.
[PASS] 6. Primary target 'Is_Delayed' strictly aligned with >=15 min DGCA threshold.
[PASS] 7. Zero missing values across all candidate prediction features.
```

---
*Report generated and validated via `R/preprocess.R`.*
