# ==============================================================================
# FlightDelayIQ - Module: What-If Counterfactual Simulator (mod_what_if.R)
# Counterfactual policy analysis, departure rescheduling, operator comparison,
# and comparative fleet risk simulation.
# ==============================================================================

what_if_ui <- function(id) {
  ns <- NS(id)
  
  tagList(
    layout_columns(
      col_widths = c(4, 8),
      
      # Left Column: Scenario Configuration Controls
      card(
        card_header(
          div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("shuffle"), "Counterfactual Scenario Builder"),
          div(class = "card-subtitle", "Define baseline flight and apply hypothetical policy adjustments")
        ),
        
        div(
          class = "p-3",
          tags$h6(class = "fw-bold text-primary mb-2", tags$i(class = "bi bi-geo-alt-fill me-1"), "1. Baseline Flight Profile"),
          selectInput(ns("base_airline"), "Base Airline", choices = AVAILABLE_AIRLINES, selected = "IndiGo"),
          fluidRow(
            column(6, selectInput(ns("base_origin"), "Origin", choices = AVAILABLE_ORIGINS, selected = "DEL")),
            column(6, selectInput(ns("base_dest"), "Destination", choices = AVAILABLE_DESTS, selected = "BOM"))
          ),
          fluidRow(
            column(6, sliderInput(ns("base_hour"), "Base Departure Hour", min = 0, max = 23, value = 19, step = 1)),
            column(6, selectInput(ns("base_day"), "Day of Week", choices = AVAILABLE_DAYS, selected = "Friday"))
          ),
          
          hr(),
          tags$h6(class = "fw-bold text-success mb-2", tags$i(class = "bi bi-pencil-square me-1"), "2. Counterfactual Modifications"),
          
          selectInput(ns("mod_airline"), "Modified Airline", choices = AVAILABLE_AIRLINES, selected = "Vistara"),
          sliderInput(ns("mod_hour"), "Modified Departure Hour", min = 0, max = 23, value = 6, step = 1),
          selectInput(ns("mod_weather_preset"), "Weather Regime",
                      choices = c("Baseline Unchanged" = "same",
                                  "Adverse Rain & Wind" = "adverse",
                                  "Clear Skies & Calm" = "clear")),
          
          div(
            class = "mt-4",
            actionButton(ns("btn_run_whatif"), "Run Scenario Simulation", class = "btn-primary-action w-100", icon = icon("play"))
          )
        )
      ),
      
      # Right Column: Comparative Results & Impact Dashboard
      div(
        # Comparison Value Boxes (Row 1: Full-width 4 cards)
        layout_columns(
          col_widths = c(3, 3, 3, 3),
          card(
            card_header(
              "Base Probability",
              div(class = "card-subtitle", "Original flight profile")
            ),
            div(class = "p-3 text-center", uiOutput(ns("vbox_base_prob")))
          ),
          card(
            card_header(
              "Scenario Probability",
              div(class = "card-subtitle", "Hypothetical profile")
            ),
            div(class = "p-3 text-center", uiOutput(ns("vbox_mod_prob")))
          ),
          card(
            card_header(
              "Absolute Shift",
              div(class = "card-subtitle", "Percentage points")
            ),
            div(class = "p-3 text-center", uiOutput(ns("vbox_abs_shift")))
          ),
          card(
            card_header(
              "Relative Change",
              div(class = "card-subtitle", "Proportional shift")
            ),
            div(class = "p-3 text-center", uiOutput(ns("vbox_rel_shift")))
          )
        ),
        
        # Side-by-Side Visual Comparison Card
        card(
          card_header(
            div(class = "d-flex align-items-center justify-content-between flex-wrap gap-2",
                span(class = "d-flex align-items-center gap-2", bsicons::bs_icon("bar-chart-fill"), "Estimated Delay Risk Comparison"),
                downloadButton(ns("btn_download_whatif"), "Download CSV", class = "btn btn-sm btn-outline-primary")
            ),
            div(class = "card-subtitle", "Side-by-side probability estimates and fleet delay risk distribution (N = 100 flights)")
          ),
          
          div(
            class = "p-3",
            plotlyOutput(ns("plot_whatif_bars"), height = "220px"),
            
            div(
              class = "mt-4",
              tags$h6(class = "fw-bold mb-2", "Fleet Operational Risk Comparison (100 Flights Bank)"),
              div(class = "table-responsive", tableOutput(ns("table_fleet_comparison")))
            ),
            
            # Non-Causal Methodology Warning Banner
            div(
              class = "mt-4 p-3 bg-light rounded border-start border-4 border-warning",
              tags$strong(tags$i(class = "bi bi-exclamation-triangle-fill text-warning me-1"), "Model-Estimated Scenario Interpretation:"),
              tags$p(class = "text-muted small mb-0 mt-1",
                     "Under the trained model and specified input assumptions, the estimated delay probability shifts as reported above. These results represent model-based conditional associations within historical dataset boundaries and do not constitute a causal guarantee that changing departure schedules will causally eliminate delay propagation.")
            )
          )
        )
      )
    )
  )
}

what_if_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    
    # Counterfactual execution reactive
    what_if_data <- eventReactive(input$btn_run_whatif, {
      req(input$base_airline, input$base_origin, input$base_dest)
      
      route_str <- paste0(input$base_origin, "-", input$base_dest)
      if (!route_str %in% levels(MODEL_PACKAGE$training_background_sample$Route) && 
          paste0(input$base_origin, "_", input$base_dest) %in% levels(MODEL_PACKAGE$training_background_sample$Route)) {
        route_str <- paste0(input$base_origin, "_", input$base_dest)
      }
      
      b_hr <- as.integer(input$base_hour)
      b_slot <- case_when(
        b_hr >= 4  & b_hr < 8  ~ "Early Morning",
        b_hr >= 8  & b_hr < 12 ~ "Morning",
        b_hr >= 12 & b_hr < 16 ~ "Afternoon",
        b_hr >= 16 & b_hr < 20 ~ "Evening",
        b_hr >= 20 & b_hr < 24 ~ "Night",
        TRUE                   ~ "Late Night"
      )
      
      base_obs <- data.frame(
        Airline = input$base_airline,
        From = input$base_origin,
        To = input$base_dest,
        Distance = 1148,
        Route = route_str,
        Month = 7,
        DayOfWeek = input$base_day,
        Is_Weekend = ifelse(input$base_day %in% c("Saturday", "Sunday"), 1, 0),
        Season = "Monsoon",
        Scheduled_Departure_Hour = b_hr,
        Scheduled_Departure_Minutes = b_hr * 60,
        Departure_Time_Slot = b_slot,
        Scheduled_Arrival_Hour = (b_hr + 2) %% 24,
        Scheduled_Duration_Minutes = 120,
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
      
      # Determine modifications
      m_hr <- as.integer(input$mod_hour)
      m_slot <- case_when(
        m_hr >= 4  & m_hr < 8  ~ "Early Morning",
        m_hr >= 8  & m_hr < 12 ~ "Morning",
        m_hr >= 12 & m_hr < 16 ~ "Afternoon",
        m_hr >= 16 & m_hr < 20 ~ "Evening",
        m_hr >= 20 & m_hr < 24 ~ "Night",
        TRUE                   ~ "Late Night"
      )
      
      changes <- list(
        Airline = input$mod_airline,
        Scheduled_Departure_Hour = m_hr,
        Scheduled_Departure_Minutes = m_hr * 60,
        Departure_Time_Slot = m_slot
      )
      
      if (input$mod_weather_preset == "adverse") {
        changes$Rain_Flag <- 1
        changes$High_Wind_Flag <- 1
        changes$weather__hourly__precipMM <- 12
        changes$weather__hourly__windspeedKmph <- 32
        changes$weather__hourly__visibility <- 3
      } else if (input$mod_weather_preset == "clear") {
        changes$Rain_Flag <- 0
        changes$High_Wind_Flag <- 0
        changes$weather__hourly__precipMM <- 0
        changes$weather__hourly__windspeedKmph <- 10
        changes$weather__hourly__visibility <- 10
      }
      
      res <- run_what_if_scenario(
        base_flight = base_obs,
        changes = changes,
        cohort_size = 100,
        n_sim = 10000,
        seed = 42
      )
      
      return(res)
    }, ignoreNULL = FALSE)
    
    # Value Box Outputs
    output$vbox_base_prob <- renderUI({
      res <- what_if_data()
      tagList(
        div(class = "h3 font-weight-bold text-primary mb-1", sprintf("%.1f%%", res$baseline_probability * 100)),
        render_risk_badge(get_risk_category(res$baseline_probability))
      )
    })
    
    output$vbox_mod_prob <- renderUI({
      res <- what_if_data()
      tagList(
        div(class = "h3 font-weight-bold text-success mb-1", sprintf("%.1f%%", res$modified_probability * 100)),
        render_risk_badge(get_risk_category(res$modified_probability))
      )
    })
    
    output$vbox_abs_shift <- renderUI({
      res <- what_if_data()
      diff_val <- res$modified_probability - res$baseline_probability
      color_cls <- ifelse(diff_val <= 0, "text-success", "text-danger")
      div(class = paste("h3 font-weight-bold mb-1", color_cls), sprintf("%+.1f pp", diff_val * 100))
    })
    
    output$vbox_rel_shift <- renderUI({
      res <- what_if_data()
      diff_val <- res$modified_probability - res$baseline_probability
      pct_change <- (diff_val / res$baseline_probability) * 100
      color_cls <- ifelse(pct_change <= 0, "text-success", "text-danger")
      div(class = paste("h3 font-weight-bold mb-1", color_cls), sprintf("%+.1f%%", pct_change))
    })
    
    # Side-by-Side Plot
    output$plot_whatif_bars <- renderPlotly({
      res <- what_if_data()
      df_plot <- data.frame(
        Flight_Scenario = c("1. Base Flight Profile", "2. Modified Scenario"),
        Calibrated_Probability = c(res$baseline_probability, res$modified_probability)
      )
      
      p <- ggplot(df_plot, aes(x = Calibrated_Probability, y = Flight_Scenario, fill = Flight_Scenario)) +
        geom_col(width = 0.5, alpha = 0.85) +
        geom_text(aes(label = sprintf("%.1f%%", Calibrated_Probability * 100)), hjust = 1.2, color = "white", fontface = "bold", size = 4) +
        scale_x_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, 1)) +
        scale_fill_manual(values = c("1. Base Flight Profile" = "#3b82f6", "2. Modified Scenario" = "#10b981"), guide = "none") +
        labs(x = "Calibrated Delay Probability", y = NULL) +
        theme_shiny_iq()
      
      ggplotly(p, tooltip = c("x", "y")) %>% config(displayModeBar = FALSE)
    })
    
    # Fleet Comparison Table
    output$table_fleet_comparison <- renderTable({
      res <- what_if_data()
      res$comparison_summary
    }, striped = TRUE, hover = TRUE, bordered = TRUE, spacing = "s")
    
    # Download Handler
    output$btn_download_whatif <- downloadHandler(
      filename = function() {
        paste0("flightdelayiq_whatif_comparison_", format(Sys.Date(), "%Y%m%d"), ".csv")
      },
      content = function(file) {
        res <- what_if_data()
        write.csv(res$comparison_summary, file, row.names = FALSE)
      }
    )
  })
}
