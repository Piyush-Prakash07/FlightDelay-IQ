# Test script to validate predict_delay_probability and what_if_probability
suppressPackageStartupMessages({
  library(dplyr)
})

source("R/predict_delay_probability.R")

# 1. Create a valid pre-flight test flight observation
sample_flight <- data.frame(
  Airline = "IndiGo",
  From = "DEL",
  To = "BOM",
  Distance = 1148,
  Route = "DEL_BOM",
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
  weather__hourly__weatherDesc__value = "Light rain",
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

cat("\n--- Test 1: Single Flight Prediction ---\n")
pred_res <- predict_delay_probability(sample_flight)
print(pred_res)

cat("\n--- Test 2: Counterfactual What-If Analysis ---\n")
# What if we change departure time to 06:00 AM (early morning) and Airline to Vistara?
what_if_res <- what_if_probability(sample_flight, list(
  Scheduled_Departure_Hour = 6,
  Departure_Time_Slot = "Morning",
  Airline = "Vistara"
))
print(what_if_res)

cat("\n--- Test 3: Leakage Detection Sentinel ---\n")
# Test that passing post-flight variables raises an informative error
tryCatch({
  leaky_flight <- sample_flight
  leaky_flight$Departure_Delay <- 45
  predict_delay_probability(leaky_flight)
}, error = function(e) {
  cat("Successfully caught data leakage attempt:\n", e$message, "\n")
})
