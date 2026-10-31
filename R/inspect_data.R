# Script to inspect dataset properties for modeling
suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
})

df <- read.csv("data/processed/flight_delay_clean.csv", stringsAsFactors = FALSE)
cat("Full dataset dimensions:", dim(df), "\n")

# Filter completed flights
modeling_df <- df %>% filter(Is_Cancelled == 0, !is.na(Is_Delayed))
cat("Completed modeling dataset dimensions:", dim(modeling_df), "\n")
cat("Target distribution in modeling dataset:\n")
print(table(modeling_df$Is_Delayed, useNA = "ifany"))
cat("Target proportions:\n")
print(prop.table(table(modeling_df$Is_Delayed)))

cat("\nColumns and non-NA counts:\n")
col_summary <- data.frame(
  Column = colnames(modeling_df),
  Class = sapply(modeling_df, class),
  N_Unique = sapply(modeling_df, function(x) length(unique(x))),
  Missing_Count = sapply(modeling_df, function(x) sum(is.na(x)))
)
print(col_summary, row.names = FALSE)
