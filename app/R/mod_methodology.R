# ==============================================================================
# FlightDelayIQ - Module: Methodology & Data Explorer (mod_methodology.R)
# End-to-end architectural pipeline, strict leakage sentinel rules,
# mathematical assumptions, and interactive historical data explorer.
# ==============================================================================

methodology_ui <- function(id) {
  ns <- NS(id)
  
  tagList(
    # Architecture Overview Card
    card(
      card_header(
        div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("diagram-3-fill"), "FlightDelayIQ 10-Stage Intelligence Pipeline"),
        div(class = "card-subtitle", "Rigorous end-to-end architecture from raw telemetry to calibrated simulation")
      ),
      div(
        class = "p-3",
        layout_columns(
          col_widths = c(3, 3, 3, 3),
          div(class = "p-2 border rounded bg-light", tags$strong("1. Raw Data Audit"), p(class = "small text-muted mb-0", "10,718 raw flight rows audited; 10 duplicates removed.")),
          div(class = "p-2 border rounded bg-light", tags$strong("2. Preprocessing"), p(class = "small text-muted mb-0", "74 cancelled flights isolated; 10,634 completed flights retained.")),
          div(class = "p-2 border rounded bg-light", tags$strong("3. Feature Engineering"), p(class = "small text-muted mb-0", "Temporal cyclic, interaction, and weather flags derived.")),
          div(class = "p-2 border rounded bg-light", tags$strong("4. Leakage Sentinel"), p(class = "small text-muted mb-0", "Strict exclusion of all post-flight outcome columns."))
        ),
        div(class = "my-2"),
        layout_columns(
          col_widths = c(3, 3, 3, 3),
          div(class = "p-2 border rounded bg-light", tags$strong("5. Exploratory Probability"), p(class = "small text-muted mb-0", "Marginal, joint, conditional, and Bayesian updates.")),
          div(class = "p-2 border rounded bg-light", tags$strong("6. Model Lab"), p(class = "small text-muted mb-0", "Tuned Random Forest (ROC-AUC 0.8058) vs XGBoost vs GLM.")),
          div(class = "p-2 border rounded bg-light", tags$strong("7. Probability Calibration"), p(class = "small text-muted mb-0", "5-fold OOF Platt Scaling slashed ECE to 0.0102.")),
          div(class = "p-2 border rounded bg-light", tags$strong("8. Monte Carlo Simulation"), p(class = "small text-muted mb-0", "10,000-run stochastic Poisson-Binomial engine."))
        )
      )
    ),
    
    # Strict Leakage Exclusions Card
    card(
      card_header(
        div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("shield-slash-fill"), "Strict Pre-Flight Leakage Exclusions"),
        div(class = "card-subtitle", "Prohibited variables excluded from all predictive models")
      ),
      div(
        class = "p-3",
        div(
          class = "table-responsive",
          tags$table(
            class = "table table-sm table-bordered",
            tags$thead(
              class = "table-light",
              tags$tr(tags$th("Prohibited Variable"), tags$th("Nature of Leakage"), tags$th("Enforcement Rationale"))
            ),
            tags$tbody(
              tags$tr(tags$td(tags$code("Departure_Delay")), tags$td("Target Outcome"), tags$td("Direct label contamination")),
              tags$tr(tags$td(tags$code("Arrival_Delay")), tags$td("Post-Flight Telemetry"), tags$td("Unavailable at pre-flight dispatch")),
              tags$tr(tags$td(tags$code("Status / Category")), tags$td("Post-Hoc Classification"), tags$td("Recorded after flight termination")),
              tags$tr(tags$td(tags$code("Actual_Departure_Hour")), tags$td("Realized Execution"), tags$td("Reveals delay duration directly")),
              tags$tr(tags$td(tags$code("Is_Cancelled")), tags$td("Terminal Flight Event"), tags$td("Completed flights analyzed separately"))
            )
          )
        )
      )
    ),
    
    # Interactive Historical Data Explorer Card
    card(
      card_header(
        div(class = "d-flex align-items-center justify-content-between flex-wrap gap-2",
            span(class = "d-flex align-items-center gap-2", bsicons::bs_icon("database-fill"), "Completed Flights Dataset Explorer"),
            uiOutput(ns("data_explorer_kpi"))
        ),
        div(class = "card-subtitle", "Filter and inspect historical completed flights (N = 10,634)")
      ),
      div(
        class = "p-3",
        layout_columns(
          col_widths = c(3, 3, 3, 3),
          selectInput(ns("filter_airline"), "Filter Airline", choices = c("All Airlines" = "all", AVAILABLE_AIRLINES)),
          selectInput(ns("filter_origin"), "Filter Origin", choices = c("All Origins" = "all", AVAILABLE_ORIGINS)),
          selectInput(ns("filter_dest"), "Filter Destination", choices = c("All Destinations" = "all", AVAILABLE_DESTS)),
          selectInput(ns("filter_season"), "Filter Season", choices = c("All Seasons" = "all", AVAILABLE_SEASONS))
        ),
        div(class = "table-responsive", DTOutput(ns("table_explorer_dt")))
      )
    )
  )
}

methodology_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    
    # Filtered dataset reactive
    filtered_data <- reactive({
      df <- RAW_FLIGHTS_DATA
      if (input$filter_airline != "all") df <- df %>% filter(Airline == input$filter_airline)
      if (input$filter_origin != "all") df <- df %>% filter(From == input$filter_origin)
      if (input$filter_dest != "all") df <- df %>% filter(To == input$filter_dest)
      if (input$filter_season != "all") df <- df %>% filter(Season == input$filter_season)
      return(df)
    })
    
    # Header KPI badge
    output$data_explorer_kpi <- renderUI({
      df <- filtered_data()
      rate_val <- mean(df$Is_Delayed)
      tagList(
        span(class = "badge bg-primary me-1", paste("Flights:", scales::comma(nrow(df)))),
        span(class = "badge bg-warning text-dark", paste("Observed Delay Rate:", sprintf("%.1f%%", rate_val * 100)))
      )
    })
    
    # Data table output
    output$table_explorer_dt <- renderDT({
      df <- filtered_data() %>%
        select(Airline, From, To, Route, Scheduled_Departure_Hour, DayOfWeek, Season, Passenger.Load.Factor, OTP.Index, Rain_Flag, Is_Delayed) %>%
        head(500)
      
      datatable(
        df,
        options = list(
          pageLength = 10,
          scrollX = TRUE,
          dom = "frtip"
        ),
        rownames = FALSE,
        class = "table-custom hover stripe compact"
      )
    })
  })
}
