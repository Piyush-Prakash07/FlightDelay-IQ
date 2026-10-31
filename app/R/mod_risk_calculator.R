# ==============================================================================
# FlightDelayIQ - Module: Flight Risk Calculator (mod_risk_calculator.R)
# Real-time pre-flight delay probability prediction, interactive feature entry,
# anti-collision probability gauge, presets, and local feature attribution.
# ==============================================================================

risk_calculator_ui <- function(id) {
  ns <- NS(id)
  
  tagList(
    layout_columns(
      col_widths = c(5, 7),
      
      # Left Column: Interactive Flight Parameter Controls
      card(
        card_header(
          div(class = "d-flex align-items-center justify-content-between",
              span(class = "d-flex align-items-center gap-2", bsicons::bs_icon("sliders"), "Pre-Flight Parameters"),
              span(class = "badge bg-primary-subtle text-primary", "Live Inference")
          ),
          div(class = "card-subtitle", "Specify operational schedule and pre-flight weather conditions")
        ),
        
        # Operational Scenario Quick-Pick Presets
        div(
          class = "px-3 pt-3 pb-1",
          div(
            class = "p-2 bg-light rounded border",
            tags$small(class = "text-muted fw-bold text-uppercase d-block mb-1", tags$i(class = "bi bi-lightning-charge-fill text-warning me-1"), "Quick Operational Presets:"),
            div(
              class = "preset-chips-container mb-0",
              actionButton(ns("preset_peak"), "DEL → BOM (Peak Evening)", class = "preset-chip-btn", icon = icon("plane-arrival")),
              actionButton(ns("preset_calm"), "BLR → CCU (Morning Calm)", class = "preset-chip-btn", icon = icon("sun")),
              actionButton(ns("preset_monsoon"), "BOM → DEL (Monsoon Storm)", class = "preset-chip-btn", icon = icon("cloud-rain"))
            )
          )
        ),
        
        # Flight Route & Schedule Inputs
        accordion(
          open = c("Flight Schedule & Operator", "Weather & Operational Conditions"),
          
          accordion_panel(
            "Flight Schedule & Operator",
            icon = bsicons::bs_icon("airplane"),
            
            fluidRow(
              column(6, selectInput(ns("airline"), "Airline", choices = AVAILABLE_AIRLINES, selected = "IndiGo")),
              column(6, selectInput(ns("day_of_week"), "Day of Week", choices = AVAILABLE_DAYS, selected = "Friday"))
            ),
            fluidRow(
              column(6, selectInput(ns("origin"), "Origin (From)", choices = AVAILABLE_ORIGINS, selected = "DEL")),
              column(6, selectInput(ns("destination"), "Destination (To)", choices = AVAILABLE_DESTS, selected = "BOM"))
            ),
            fluidRow(
              column(6, sliderInput(ns("dep_hour"), "Scheduled Departure Hour", min = 0, max = 23, value = 19, step = 1)),
              column(6, sliderInput(ns("dep_minute"), "Scheduled Departure Minute", min = 0, max = 59, value = 0, step = 5))
            ),
            fluidRow(
              column(6, selectInput(ns("month"), "Month", choices = 1:12, selected = 7)),
              column(6, selectInput(ns("season"), "Season", choices = AVAILABLE_SEASONS, selected = "Monsoon"))
            )
          ),
          
          accordion_panel(
            "Weather & Operational Conditions",
            icon = bsicons::bs_icon("cloud-sun"),
            
            fluidRow(
              column(6, sliderInput(ns("load_factor"), "Load Factor (%)", min = 0, max = 100, value = 85.5, step = 0.5)),
              column(6, sliderInput(ns("otp_index"), "Airline OTP (%)", min = 0, max = 100, value = 86.4, step = 0.5))
            ),
            fluidRow(
              column(6, sliderInput(ns("precip_mm"), "Precipitation (mm)", min = 0, max = 50, value = 4, step = 1)),
              column(6, sliderInput(ns("wind_kmph"), "Wind Speed (km/h)", min = 0, max = 60, value = 18, step = 1))
            ),
            fluidRow(
              column(6, sliderInput(ns("humidity"), "Humidity (%)", min = 0, max = 100, value = 82, step = 1)),
              column(6, sliderInput(ns("visibility"), "Visibility (km)", min = 0, max = 20, value = 5, step = 1))
            ),
            fluidRow(
              column(6, sliderInput(ns("cloudcover"), "Cloud Cover (%)", min = 0, max = 100, value = 75, step = 1)),
              column(6, sliderInput(ns("pressure"), "Pressure (hPa)", min = 980, max = 1040, value = 1008, step = 1))
            )
          )
        ),
        
        # Action Buttons
        div(
          class = "p-3 bg-light border-top d-flex flex-wrap gap-2 justify-content-between align-items-center",
          actionButton(ns("btn_calculate"), "Calculate Delay Risk", class = "btn-primary-action", icon = icon("calculator")),
          actionButton(ns("btn_reset"), "Reset Demo Defaults", class = "btn btn-outline-secondary", icon = icon("rotate-left"))
        )
      ),
      
      # Right Column: Risk Output & Explainability Breakdown
      card(
        card_header(
          div(class = "d-flex align-items-center justify-content-between flex-wrap gap-2",
              span(class = "d-flex align-items-center gap-2", bsicons::bs_icon("activity"), "Delay Probability Assessment"),
              uiOutput(ns("risk_badge_header"))
          ),
          div(class = "card-subtitle", "Calibrated posterior probability from Step 5 inference engine")
        ),
        
        div(
          class = "p-3 p-md-4 text-center",
          div(class = "text-muted small text-uppercase fw-bold mb-1", "Estimated Delay Probability (>= 15 min)"),
          div(
            class = "display-4 fw-bold my-2",
            style = "color: #0b1329; letter-spacing: -0.03em;",
            uiOutput(ns("prob_headline"))
          ),
          uiOutput(ns("risk_category_text")),
          
          # Probability Gauge
          uiOutput(ns("probability_gauge")),
          
          # Metrics Row (Responsive Anti-Collision Badges)
          div(
            class = "row g-2 mt-4 pt-3 border-top text-start",
            div(class = "col-12 col-md-4",
              div(class = "p-2 rounded bg-light border text-center h-100",
                tags$div(class = "text-muted small fw-bold text-uppercase", "Raw Tree Prob"),
                tags$div(class = "h6 mb-0 fw-bold text-secondary mt-1", uiOutput(ns("raw_prob_txt")))
              )
            ),
            div(class = "col-12 col-md-4",
              div(class = "p-2 rounded bg-light border text-center h-100",
                tags$div(class = "text-muted small fw-bold text-uppercase", "Calibration"),
                tags$div(class = "h6 mb-0 fw-bold text-secondary mt-1", uiOutput(ns("cal_method_txt")))
              )
            ),
            div(class = "col-12 col-md-4",
              div(class = "p-2 rounded bg-light border text-center h-100",
                tags$div(class = "text-muted small fw-bold text-uppercase", "Flight Profile"),
                tags$div(class = "h6 mb-0 fw-bold text-secondary mt-1 text-truncate", uiOutput(ns("flight_summary_txt")))
              )
            )
          )
        ),
        
        # Local Feature Drivers Sub-Section
        div(
          class = "p-3 border-top",
          div(class = "d-flex align-items-center gap-2 mb-2",
              bsicons::bs_icon("diagram-3"),
              tags$h6(class = "fw-bold mb-0 text-dark", "Why is this flight at risk?"),
              tags$span(class = "badge bg-secondary-subtle text-secondary small", "Marginal Attribution")
          ),
          
          layout_columns(
            col_widths = breakpoints(xs = 12, md = 6),
            div(
              tags$div(class = "text-danger fw-bold small mb-2 d-flex align-items-center gap-1",
                       tags$i(class = "bi bi-arrow-up-circle-fill"), "Top Upward Risk Drivers (+)"),
              uiOutput(ns("top_risk_factors"))
            ),
            div(
              tags$div(class = "text-success fw-bold small mb-2 d-flex align-items-center gap-1",
                       tags$i(class = "bi bi-arrow-down-circle-fill"), "Top Protective Drivers (-)"),
              uiOutput(ns("top_protective_factors"))
            )
          ),
          
          div(
            class = "mt-3 p-2 bg-light rounded text-muted small",
            tags$i(class = "bi bi-info-circle me-1 text-primary"),
            "Feature attributions describe local model sensitivity relative to historical averages (statistical associations, not causal claims)."
          )
        )
      )
    )
  )
}

risk_calculator_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    
    # Reactive flight inputs assembler with validation
    current_flight <- reactive({
      req(input$airline, input$origin, input$destination)
      
      route_str <- paste0(input$origin, "-", input$destination)
      if (!route_str %in% levels(MODEL_PACKAGE$training_background_sample$Route) && 
          paste0(input$origin, "_", input$destination) %in% levels(MODEL_PACKAGE$training_background_sample$Route)) {
        route_str <- paste0(input$origin, "_", input$destination)
      }
      
      hr <- as.integer(input$dep_hour)
      slot <- case_when(
        hr >= 4  & hr < 8  ~ "Early Morning",
        hr >= 8  & hr < 12 ~ "Morning",
        hr >= 12 & hr < 16 ~ "Afternoon",
        hr >= 16 & hr < 20 ~ "Evening",
        hr >= 20 & hr < 24 ~ "Night",
        TRUE               ~ "Late Night"
      )
      
      is_wknd <- ifelse(input$day_of_week %in% c("Saturday", "Sunday"), 1, 0)
      
      hist_dist <- RAW_FLIGHTS_DATA %>%
        filter((From == input$origin & To == input$destination) | (From == input$destination & To == input$origin)) %>%
        pull(Distance)
      dist_val <- if (length(hist_dist) > 0) as.integer(hist_dist[1]) else 1148
      
      df_obs <- data.frame(
        Airline = input$airline,
        From = input$origin,
        To = input$destination,
        Distance = dist_val,
        Route = route_str,
        Month = as.integer(input$month),
        DayOfWeek = input$day_of_week,
        Is_Weekend = is_wknd,
        Season = input$season,
        Scheduled_Departure_Hour = hr,
        Scheduled_Departure_Minutes = hr * 60 + as.integer(input$dep_minute),
        Departure_Time_Slot = slot,
        Scheduled_Arrival_Hour = (hr + 2) %% 24,
        Scheduled_Duration_Minutes = 120,
        Day = 15,
        Passenger.Load.Factor = as.numeric(input$load_factor),
        Airline.Rating = 4.2,
        Airport.Rating = 4.5,
        Market.Share = 55.2,
        OTP.Index = as.numeric(input$otp_index),
        weather__hourly__windspeedKmph = as.integer(input$wind_kmph),
        weather__hourly__weatherDesc__value = ifelse(input$precip_mm > 0, "Light rain", "Clear"),
        weather__hourly__precipMM = as.integer(input$precip_mm),
        weather__hourly__humidity = as.integer(input$humidity),
        weather__hourly__visibility = as.integer(input$visibility),
        weather__hourly__pressure = as.integer(input$pressure),
        weather__hourly__cloudcover = as.integer(input$cloudcover),
        Rain_Flag = ifelse(input$precip_mm > 0, 1, 0),
        Heavy_Rain_Flag = ifelse(input$precip_mm > 10, 1, 0),
        Low_Visibility_Flag = ifelse(input$visibility < 4, 1, 0),
        High_Wind_Flag = ifelse(input$wind_kmph > 25, 1, 0),
        Adverse_Weather_Flag = ifelse(input$precip_mm > 0 || input$wind_kmph > 25, 1, 0),
        stringsAsFactors = FALSE
      )
      
      return(df_obs)
    })
    
    # Prediction trigger
    prediction_result <- eventReactive(list(input$btn_calculate, input$btn_reset, input$preset_peak, input$preset_calm, input$preset_monsoon), {
      obs <- current_flight()
      res <- tryCatch({
        predict_delay_probability(obs, explain = TRUE)
      }, error = function(e) {
        list(
          Flight_Summary = "Error during inference",
          Raw_Probability = NA,
          Calibrated_Probability = NA,
          Calibrated_Percentage = "N/A",
          Risk_Category = "Unknown",
          Calibration_Method = "None",
          Top_Upward_Drivers = data.frame(Feature = character(0), Impact_Pct = numeric(0)),
          Top_Protective_Drivers = data.frame(Feature = character(0), Impact_Pct = numeric(0)),
          Error = e$message
        )
      })
      return(res)
    }, ignoreNULL = FALSE)
    
    # Preset Observers
    observeEvent(input$preset_peak, {
      updateSelectInput(session, "airline", selected = "IndiGo")
      updateSelectInput(session, "origin", selected = "DEL")
      updateSelectInput(session, "destination", selected = "BOM")
      updateSliderInput(session, "dep_hour", value = 19)
      updateSliderInput(session, "dep_minute", value = 30)
      updateSelectInput(session, "day_of_week", selected = "Friday")
      updateSelectInput(session, "month", selected = 7)
      updateSelectInput(session, "season", selected = "Monsoon")
      updateSliderInput(session, "load_factor", value = 89.0)
      updateSliderInput(session, "otp_index", value = 82.0)
      updateSliderInput(session, "precip_mm", value = 6)
      updateSliderInput(session, "wind_kmph", value = 22)
      updateSliderInput(session, "humidity", value = 85)
      updateSliderInput(session, "visibility", value = 4)
      updateSliderInput(session, "cloudcover", value = 80)
      updateSliderInput(session, "pressure", value = 1005)
    })
    
    observeEvent(input$preset_calm, {
      updateSelectInput(session, "airline", selected = "Vistara")
      updateSelectInput(session, "origin", selected = "BLR")
      updateSelectInput(session, "destination", selected = "DEL")
      updateSliderInput(session, "dep_hour", value = 6)
      updateSliderInput(session, "dep_minute", value = 15)
      updateSelectInput(session, "day_of_week", selected = "Tuesday")
      updateSelectInput(session, "month", selected = 1)
      updateSelectInput(session, "season", selected = "Winter")
      updateSliderInput(session, "load_factor", value = 72.0)
      updateSliderInput(session, "otp_index", value = 91.5)
      updateSliderInput(session, "precip_mm", value = 0)
      updateSliderInput(session, "wind_kmph", value = 8)
      updateSliderInput(session, "humidity", value = 55)
      updateSliderInput(session, "visibility", value = 10)
      updateSliderInput(session, "cloudcover", value = 20)
      updateSliderInput(session, "pressure", value = 1018)
    })
    
    observeEvent(input$preset_monsoon, {
      updateSelectInput(session, "airline", selected = "Air India")
      updateSelectInput(session, "origin", selected = "BOM")
      updateSelectInput(session, "destination", selected = "DEL")
      updateSliderInput(session, "dep_hour", value = 17)
      updateSliderInput(session, "dep_minute", value = 45)
      updateSelectInput(session, "day_of_week", selected = "Thursday")
      updateSelectInput(session, "month", selected = 8)
      updateSelectInput(session, "season", selected = "Monsoon")
      updateSliderInput(session, "load_factor", value = 92.0)
      updateSliderInput(session, "otp_index", value = 75.0)
      updateSliderInput(session, "precip_mm", value = 24)
      updateSliderInput(session, "wind_kmph", value = 36)
      updateSliderInput(session, "humidity", value = 95)
      updateSliderInput(session, "visibility", value = 2)
      updateSliderInput(session, "cloudcover", value = 100)
      updateSliderInput(session, "pressure", value = 998)
    })
    
    # Reset button observer
    observeEvent(input$btn_reset, {
      updateSelectInput(session, "airline", selected = "IndiGo")
      updateSelectInput(session, "origin", selected = "DEL")
      updateSelectInput(session, "destination", selected = "BOM")
      updateSliderInput(session, "dep_hour", value = 19)
      updateSliderInput(session, "dep_minute", value = 0)
      updateSelectInput(session, "day_of_week", selected = "Friday")
      updateSelectInput(session, "month", selected = 7)
      updateSelectInput(session, "season", selected = "Monsoon")
      updateSliderInput(session, "load_factor", value = 85.5)
      updateSliderInput(session, "otp_index", value = 86.4)
      updateSliderInput(session, "precip_mm", value = 4)
      updateSliderInput(session, "wind_kmph", value = 18)
      updateSliderInput(session, "humidity", value = 82)
      updateSliderInput(session, "visibility", value = 5)
      updateSliderInput(session, "cloudcover", value = 75)
      updateSliderInput(session, "pressure", value = 1008)
    })
    
    # UI Outputs
    output$risk_badge_header <- renderUI({
      res <- prediction_result()
      render_risk_badge(res$Risk_Category)
    })
    
    output$prob_headline <- renderUI({
      res <- prediction_result()
      if (is.na(res$Calibrated_Probability)) return("N/A")
      sprintf("%.1f%%", res$Calibrated_Probability * 100)
    })
    
    output$risk_category_text <- renderUI({
      res <- prediction_result()
      cat_name <- res$Risk_Category
      tags$div(
        class = "lead fw-bold mb-3",
        style = switch(cat_name,
                       "Very Low" = "color: #10b981;",
                       "Low" = "color: #059669;",
                       "Moderate" = "color: #d97706;",
                       "High" = "color: #ea580c;",
                       "Very High" = "color: #dc2626;",
                       "color: #64748b;"),
        paste("Presentation Band:", cat_name)
      )
    })
    
    output$probability_gauge <- renderUI({
      res <- prediction_result()
      if (is.na(res$Calibrated_Probability)) return(NULL)
      render_probability_bar(res$Calibrated_Probability)
    })
    
    output$raw_prob_txt <- renderUI({
      res <- prediction_result()
      if (is.na(res$Raw_Probability)) return("—")
      sprintf("%.1f%%", res$Raw_Probability * 100)
    })
    
    output$cal_method_txt <- renderUI({
      res <- prediction_result()
      res$Calibration_Method
    })
    
    output$flight_summary_txt <- renderUI({
      res <- prediction_result()
      res$Flight_Summary
    })
    
    # Local Explainability Lists with safe truncation & anti-collision badges
    output$top_risk_factors <- renderUI({
      res <- prediction_result()
      df_up <- res$Top_Upward_Drivers
      if (is.null(df_up) || nrow(df_up) == 0) {
        return(tags$p(class = "text-muted small fst-italic p-2 bg-light rounded", "No upward risk factors identified."))
      }
      
      tags$ul(
        class = "driver-list-group",
        lapply(seq_len(nrow(df_up)), function(i) {
          feat_display <- df_up$Feature[i]
          feat_clean <- gsub("weather__hourly__", "", feat_display)
          feat_clean <- gsub("_", " ", feat_clean)
          tags$li(
            class = "driver-item",
            span(
              class = "driver-label",
              title = paste0(feat_clean, " (", df_up$Value[i], ")"),
              tags$strong(feat_clean),
              tags$span(class = "text-muted small ms-1", paste0("(", df_up$Value[i], ")"))
            ),
            span(class = "driver-value-badge bg-danger-subtle text-danger", sprintf("+%.2f%%", df_up$Impact_Pct[i]))
          )
        })
      )
    })
    
    output$top_protective_factors <- renderUI({
      res <- prediction_result()
      df_down <- res$Top_Protective_Drivers
      if (is.null(df_down) || nrow(df_down) == 0) {
        return(tags$p(class = "text-muted small fst-italic p-2 bg-light rounded", "No protective drivers identified."))
      }
      
      tags$ul(
        class = "driver-list-group",
        lapply(seq_len(nrow(df_down)), function(i) {
          feat_display <- df_down$Feature[i]
          feat_clean <- gsub("weather__hourly__", "", feat_display)
          feat_clean <- gsub("_", " ", feat_clean)
          tags$li(
            class = "driver-item",
            span(
              class = "driver-label",
              title = paste0(feat_clean, " (", df_down$Value[i], ")"),
              tags$strong(feat_clean),
              tags$span(class = "text-muted small ms-1", paste0("(", df_down$Value[i], ")"))
            ),
            span(class = "driver-value-badge bg-success-subtle text-success", sprintf("%.2f%%", df_down$Impact_Pct[i]))
          )
        })
      )
    })
  })
}
