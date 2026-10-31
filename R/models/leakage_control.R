# ==============================================================================
# FlightDelayIQ - Leakage Control Module
# Strict enforcement of pre-flight predictor validity
# ==============================================================================

# Comprehensive blacklist of outcome, post-flight, and non-generalizable columns
LEAKAGE_EXCLUSIONS <- c(
  "Departure",
  "DEP",
  "Arrival",
  "ARR",
  "Departure.Delay",
  "Departure_Delay",
  "Arrival.Delay",
  "Arrival_Delay",
  "Status",
  "Category",
  "Departure_Delay_Clean",
  "Positive_Departure_Delay",
  "Is_Cancelled",
  "Actual_Departure_Hour",
  "Actual_Departure_Minute",
  "Actual_Arrival_Hour",
  "Actual_Arrival_Minute",
  "Delay_Duration",
  "Used.Date",
  "Flight_Date"
)

#' Verify that no leakage variables are present in the predictor matrix/list
#' @param predictor_names Vector of column names intended as model predictors
#' @param stop_on_error Logical indicating whether to halt execution on violation
#' @return Logical TRUE if valid, throws error or returns FALSE if leakage found
verify_no_leakage <- function(predictor_names, stop_on_error = TRUE) {
  norm_predictors <- tolower(gsub("[._ ]", "", predictor_names))
  norm_exclusions <- tolower(gsub("[._ ]", "", LEAKAGE_EXCLUSIONS))
  
  # Exact normalized matches
  detected_leakage <- predictor_names[norm_predictors %in% norm_exclusions]
  
  # Heuristic pattern checks for post-flight outcome keywords
  suspicious_patterns <- c("delay", "actual", "cancel", "status", "category", "^arr$", "^dep$")
  pattern_matches <- character(0)
  for (pat in suspicious_patterns) {
    matches <- predictor_names[grepl(pat, predictor_names, ignore.case = TRUE)]
    # Filter out valid pre-flight names like Scheduled_Departure, etc.
    invalid_matches <- matches[!grepl("scheduled|sdep|sarr|is_delayed", matches, ignore.case = TRUE)]
    pattern_matches <- union(pattern_matches, invalid_matches)
  }
  
  all_violations <- unique(c(detected_leakage, pattern_matches))
  
  if (length(all_violations) > 0) {
    msg <- paste0(
      "\n================================================================\n",
      "CRITICAL LEAKAGE DETECTED: Pre-flight rule violation!\n",
      "The following prohibited post-flight/outcome variables were detected:\n",
      paste0("  - ", all_violations, collapse = "\n"),
      "\nExecution halted to prevent data leakage.",
      "\n================================================================\n"
    )
    if (stop_on_error) {
      stop(msg, call. = FALSE)
    } else {
      warning(msg, call. = FALSE)
      return(FALSE)
    }
  }
  
  message("[LEAKAGE CHECK PASSED] No post-flight outcome variables found in candidate predictors.")
  return(TRUE)
}
