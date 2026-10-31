# ==============================================================================
# FlightDelayIQ - R Shiny Probabilistic Aviation Intelligence Platform
# Master Application Entry Point (app/app.R)
# ==============================================================================

suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
  library(ggplot2)
  library(dplyr)
  library(tidyr)
  library(DT)
  library(scales)
  library(plotly)
  library(ranger)
  library(bsicons)
})

# Path resolver for source scripts whether executed from root or /app
resolve_source <- function(file_path) {
  if (file.exists(file_path)) {
    return(file_path)
  }
  app_path <- file.path("app", file_path)
  if (file.exists(app_path)) {
    return(app_path)
  }
  stop("Cannot resolve script: ", file_path)
}

# 1. Load Application Configuration & Presentation Helpers
source(resolve_source("R/app_config.R"))
source(resolve_source("R/app_helpers.R"))

# 2. Load Modular UI and Server Components
source(resolve_source("R/mod_overview.R"))
source(resolve_source("R/mod_risk_calculator.R"))
source(resolve_source("R/mod_what_if.R"))
source(resolve_source("R/mod_monte_carlo.R"))
source(resolve_source("R/mod_model_performance.R"))
source(resolve_source("R/mod_statistics.R"))
source(resolve_source("R/mod_explainability.R"))
source(resolve_source("R/mod_methodology.R"))

# 3. Modern Aviation UI Theme
theme_aviation <- bs_theme(
  version = 5,
  bootswatch = "flatly",
  primary = "#2563eb",
  secondary = "#0f172a",
  success = "#10b981",
  warning = "#f59e0b",
  danger = "#ef4444",
  info = "#0284c7",
  base_font = font_google("Inter"),
  heading_font = font_google("Inter")
)

# 4. Master Navigation UI
ui <- page_navbar(
  title = div(
    class = "d-flex align-items-center gap-2",
    tags$i(class = "bi bi-airplane-engines-fill text-primary"),
    span(class = "fw-bold", "FlightDelayIQ"),
    span(class = "badge bg-primary-subtle text-primary ms-2 d-none d-md-inline", "v1.0")
  ),
  window_title = BROWSER_TITLE,
  theme = theme_aviation,
  fillable = FALSE,
  header = tags$head(
    tags$link(rel = "stylesheet", href = "https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.min.css"),
    tags$link(rel = "stylesheet", type = "text/css", href = "custom.css")
  ),
  
  # Navigation Panels
  nav_panel("Overview", icon = icon("gauge-high"), overview_ui("overview")),
  nav_panel("Flight Risk", icon = icon("calculator"), risk_calculator_ui("risk")),
  nav_panel("What-If Simulator", icon = icon("sliders"), what_if_ui("whatif")),
  nav_panel("Monte Carlo", icon = icon("shuffle"), monte_carlo_ui("mc")),
  nav_panel("Model Lab", icon = icon("chart-line"), model_performance_ui("models")),
  nav_panel("Statistics", icon = icon("chart-pie"), statistics_ui("stats")),
  nav_panel("Explainability", icon = icon("diagram-project"), explainability_ui("explain")),
  nav_panel("Methodology", icon = icon("book"), methodology_ui("methodology")),
  
  # Footer Component
  footer = div(
    class = "app-footer",
    div(
      class = "container text-center",
      tags$p(
        class = "mb-1",
        tags$strong("FlightDelayIQ"), " • Probabilistic Aviation Delay Intelligence Platform"
      ),
      tags$p(
        class = "small text-muted mb-0",
        "Engineered with R • Machine Learning • Probability & Statistics • Shiny. Model outputs are statistical estimates based on historical observations and do not represent guaranteed operational outcomes."
      )
    )
  )
)

# 5. Master Server
server <- function(input, output, session) {
  overview_server("overview")
  risk_calculator_server("risk")
  what_if_server("whatif")
  monte_carlo_server("mc")
  model_performance_server("models")
  statistics_server("stats")
  explainability_server("explain")
  methodology_server("methodology")
}

# 6. Launch Application
shinyApp(ui = ui, server = server)
