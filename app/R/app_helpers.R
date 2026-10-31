# ==============================================================================
# FlightDelayIQ - Application UI & Formatting Helpers
# Reusable presentation helpers, HTML badge renderers, probability gauge,
# and safe reactive error wrappers.
# ==============================================================================

#' Determine Presentation Risk Category from Calibrated Probability
#' @param prob Numeric probability in [0, 1]
#' @return Character category name
get_risk_category <- function(prob) {
  if (is.na(prob)) return("Unknown")
  if (prob < 0.15) {
    return("Very Low")
  } else if (prob < 0.25) {
    return("Low")
  } else if (prob < 0.40) {
    return("Moderate")
  } else if (prob < 0.60) {
    return("High")
  } else {
    return("Very High")
  }
}

#' Generate Styled HTML Risk Badge
#' @param category Risk category character string
#' @return shiny::tagList HTML badge
render_risk_badge <- function(category) {
  css_class <- switch(
    category,
    "Very Low"  = "badge-risk badge-risk-vlow",
    "Low"       = "badge-risk badge-risk-low",
    "Moderate"  = "badge-risk badge-risk-mod",
    "High"      = "badge-risk badge-risk-high",
    "Very High" = "badge-risk badge-risk-vhigh",
    "badge-risk badge-risk-mod"
  )
  
  icon_name <- switch(
    category,
    "Very Low"  = "shield-check",
    "Low"       = "check-circle",
    "Moderate"  = "exclamation-triangle",
    "High"      = "exclamation-circle",
    "Very High" = "shield-exclamation",
    "info-circle"
  )
  
  tags$span(
    class = css_class,
    tags$i(class = paste0("bi bi-", icon_name)),
    category
  )
}

#' Render HTML Probability Gauge Bar
#' @param prob Numeric probability in [0, 1]
#' @return shiny::tagList HTML component
render_probability_bar <- function(prob) {
  prob_pct <- min(max(prob * 100, 0), 100)
  cat_name <- get_risk_category(prob)
  
  # Clamp pointer display position so pointer pill stays inside card
  badge_left_pct <- min(max(prob_pct, 6), 94)
  
  tags$div(
    class = "risk-gauge-wrapper",
    # Floating Pointer Indicator with Current Value
    tags$div(
      class = "risk-gauge-indicator-container",
      style = sprintf("left: %.1f%%;", badge_left_pct),
      tags$div(
        class = "risk-gauge-value-pill",
        sprintf("%.1f%%", prob_pct)
      ),
      tags$div(class = "risk-gauge-arrow")
    ),
    # Colored Gradient Track
    tags$div(
      class = "risk-gauge-track",
      tags$div(class = "risk-gauge-segment segment-vlow", title = "Very Low Risk (<15%)"),
      tags$div(class = "risk-gauge-segment segment-low", title = "Low Risk (15-25%)"),
      tags$div(class = "risk-gauge-segment segment-mod", title = "Moderate Risk (25-40%)"),
      tags$div(class = "risk-gauge-segment segment-high", title = "High Risk (40-60%)"),
      tags$div(class = "risk-gauge-segment segment-vhigh", title = "Very High Risk (>=60%)")
    ),
    # Numerical Axis Ticks (clean & uncluttered)
    tags$div(
      class = "risk-gauge-ticks",
      tags$span("0%"),
      tags$span("15%"),
      tags$span("25%"),
      tags$span("40%"),
      tags$span("60%"),
      tags$span("100%")
    ),
    # Semantic Risk Band Badges (Clean Wrapping Legend)
    tags$div(
      class = "risk-gauge-legend",
      tags$span(class = "legend-pill pill-vlow", "Very Low (<15%)"),
      tags$span(class = "legend-pill pill-low", "Low (15-25%)"),
      tags$span(class = "legend-pill pill-mod", "Moderate (25-40%)"),
      tags$span(class = "legend-pill pill-high", "High (40-60%)"),
      tags$span(class = "legend-pill pill-vhigh", "Very High (>=60%)")
    )
  )
}

#' Format number as percentage string
#' @param val Numeric value in [0, 1]
#' @param digits Integer decimal places
#' @return Formatted character string
format_pct <- function(val, digits = 1) {
  if (is.na(val) || is.null(val)) return("—")
  sprintf(paste0("%.", digits, "f%%"), val * 100)
}

#' Format integer with comma grouping
#' @param val Numeric integer
#' @return Formatted character string
format_num <- function(val) {
  if (is.na(val) || is.null(val)) return("—")
  scales::comma(val)
}

#' Standardize theme for ggplot objects across modules
theme_shiny_iq <- function() {
  theme_minimal(base_size = 11) +
    theme(
      plot.title = element_text(face = "bold", size = 11, color = "#0f172a", margin = margin(b = 6)),
      plot.subtitle = element_text(size = 9, color = "#64748b", margin = margin(b = 8)),
      plot.margin = margin(t = 10, r = 16, b = 10, l = 12),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(color = "#f1f5f9", linewidth = 0.5),
      panel.background = element_rect(fill = "#ffffff", color = NA),
      plot.background = element_rect(fill = "#ffffff", color = NA),
      axis.title = element_text(face = "bold", size = 9, color = "#334155"),
      axis.text = element_text(size = 8.5, color = "#475569"),
      legend.position = "bottom",
      legend.box.margin = margin(t = 4, b = 2),
      legend.title = element_text(face = "bold", size = 8.5, color = "#334155"),
      legend.background = element_rect(fill = "#ffffff", color = "#e2e8f0", linewidth = 0.3),
      strip.background = element_rect(fill = "#f8fafc", color = NA),
      strip.text = element_text(face = "bold", size = 9, color = "#0f172a")
    )
}
