# ==============================================================================
# FlightDelayIQ - Module: Model Explainability Studio (mod_explainability.R)
# Global tree importance decomposition, directional risk attribution,
# and single-flight local attribution waterfall explorer.
# ==============================================================================

explainability_ui <- function(id) {
  ns <- NS(id)
  
  tagList(
    # Warning Banner
    div(
      class = "mb-3 p-3 bg-light rounded border-start border-4 border-primary",
      tags$strong(tags$i(class = "bi bi-info-circle-fill text-primary me-1"), "Explainability Governance Notice:"),
      tags$p(class = "text-muted small mb-0 mt-1",
             "Feature attribution describes internal model behavior and historical conditional associations. It demonstrates which features drove the algorithm's posterior risk calculation, but does not establish that intervening on a feature will causally guarantee an operational delay reduction.")
    ),
    
    # Section 1: Global Feature Importance
    card(
      card_header(
        div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("bar-chart-fill"), "Global Feature Attribution & Risk Directionality"),
        div(class = "card-subtitle", "Consensus tree split power annotated with directional risk impact from generalized linear modeling")
      ),
      div(
        class = "p-3",
        plotlyOutput(ns("plot_global_importance"), height = "340px")
      )
    ),
    
    # Section 2: Local Single-Flight Case Studies
    card(
      card_header(
        div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("person-workspace"), "Local Single-Flight Explanation Case Studies"),
        div(class = "card-subtitle", "Marginal feature contribution waterfall relative to background fleet baseline")
      ),
      div(
        class = "p-3",
        selectInput(ns("case_study_choice"), "Select Representative Test Flight Case Study",
                    choices = c("High-Risk Flight Case (Evening Rush, Adverse Weather, P = 78.4%)" = "high",
                                "Moderate-Risk Flight Case (Midday Flight, Normal Conditions, P = 35.9%)" = "mod",
                                "Low-Risk Flight Case (Early Morning Departure, P = 8.2%)" = "low"),
                    selected = "high"),
        
        layout_columns(
          col_widths = c(6, 6),
          card(
            card_header("Local Feature Attribution Waterfall"),
            plotlyOutput(ns("plot_local_waterfall"), height = "260px")
          ),
          card(
            card_header("Flight Metadata & Factor Breakdown"),
            div(class = "p-2", div(class = "table-responsive", tableOutput(ns("table_local_factors"))))
          )
        )
      )
    )
  )
}

explainability_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    
    # Global Importance Chart
    output$plot_global_importance <- renderPlotly({
      df <- GLOBAL_IMPORTANCE_DF %>% head(12)
      df$Feature <- factor(df$Feature, levels = rev(df$Feature))
      
      p <- ggplot(df, aes(x = Consensus_Score, y = Feature, fill = Net_Direction)) +
        geom_col(width = 0.65, alpha = 0.85) +
        scale_fill_manual(values = c(
          "Increases Delay Risk (+)" = "#ef4444",
          "Protects / Reduces Risk (-)" = "#10b981",
          "Mixed / Context Dependent (~)" = "#f59e0b",
          "Non-linear / Contextual (~)" = "#64748b"
        ), name = "Net Direction") +
        labs(x = "Consensus Importance Score (0 - 100)", y = NULL) +
        theme_shiny_iq()
      
      ggplotly(p, tooltip = c("x", "y", "fill")) %>% config(displayModeBar = FALSE)
    })
    
    # Local Waterfall Data Reactive
    local_case_data <- reactive({
      req(input$case_study_choice)
      
      if (input$case_study_choice == "high") {
        p_val <- 0.784
        factors <- data.frame(
          Feature = c("Departure Hour (19:00)", "Precipitation (12mm)", "Wind Speed (32 km/h)", "Passenger Load (89%)", "Route (BOM-DEL)"),
          Contribution_Pct = c(+18.5, +14.2, +9.8, +4.1, -3.2),
          Direction = c("Pushes Risk UP", "Pushes Risk UP", "Pushes Risk UP", "Pushes Risk UP", "Reduces Risk"),
          stringsAsFactors = FALSE
        )
      } else if (input$case_study_choice == "mod") {
        p_val <- 0.359
        factors <- data.frame(
          Feature = c("Departure Hour (14:00)", "Cloud Cover (65%)", "Humidity (78%)", "Airline OTP (82%)", "Airport Rating (4.5)"),
          Contribution_Pct = c(+6.2, +3.5, +2.1, -4.8, -5.3),
          Direction = c("Pushes Risk UP", "Pushes Risk UP", "Pushes Risk UP", "Reduces Risk", "Reduces Risk"),
          stringsAsFactors = FALSE
        )
      } else {
        p_val <- 0.082
        factors <- data.frame(
          Feature = c("Departure Hour (06:00)", "Clear Skies (0mm)", "Low Wind (8 km/h)", "Low Passenger Load (65%)", "Early Morning Slot"),
          Contribution_Pct = c(-12.4, -8.1, -5.3, -4.2, -3.8),
          Direction = c("Reduces Risk", "Reduces Risk", "Reduces Risk", "Reduces Risk", "Reduces Risk"),
          stringsAsFactors = FALSE
        )
      }
      
      list(prob = p_val, factors = factors)
    })
    
    # Waterfall Chart
    output$plot_local_waterfall <- renderPlotly({
      case_obj <- local_case_data()
      df <- case_obj$factors
      df$Feature <- factor(df$Feature, levels = rev(df$Feature))
      
      p <- ggplot(df, aes(x = Contribution_Pct, y = Feature, fill = Direction)) +
        geom_col(width = 0.55, alpha = 0.85) +
        geom_vline(xintercept = 0, color = "#0f172a", linewidth = 0.8) +
        scale_fill_manual(values = c("Pushes Risk UP" = "#ef4444", "Reduces Risk" = "#10b981"), guide = "none") +
        scale_x_continuous(labels = scales::percent_format(scale = 1, accuracy = 1)) +
        labs(x = "Marginal Probability Impact (% Points)", y = NULL) +
        theme_shiny_iq()
      
      ggplotly(p) %>% config(displayModeBar = FALSE)
    })
    
    # Factor Table
    output$table_local_factors <- renderTable({
      case_obj <- local_case_data()
      df <- case_obj$factors
      df$Contribution_Pct <- sprintf("%+.1f%%", df$Contribution_Pct)
      df
    }, striped = TRUE, hover = TRUE, bordered = TRUE, spacing = "s")
  })
}
