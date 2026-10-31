# ==============================================================================
# FlightDelayIQ - Module: Monte Carlo Simulator (mod_monte_carlo.R)
# Interactive stochastic fleet delay simulation, Poisson-Binomial modeling,
# operational scenario comparison, and empirical distribution visualization.
# ==============================================================================

monte_carlo_ui <- function(id) {
  ns <- NS(id)
  
  tagList(
    layout_columns(
      col_widths = c(4, 8),
      
      # Left Column: Simulation Controls
      card(
        card_header(
          div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("gear-fill"), "Simulation Setup"),
          div(class = "card-subtitle", "Configure fleet size, iteration depth, and operational scenario")
        ),
        
        div(
          class = "p-3",
          selectInput(ns("cohort_size"), "Cohort Flight Count (N)",
                      choices = c("50 flights" = 50, "100 flights (Standard)" = 100, "250 flights" = 250, "500 flights" = 500, "1,000 flights" = 1000),
                      selected = 100),
          
          selectInput(ns("n_sim"), "Simulation Iterations (n_sim)",
                      choices = c("1,000 runs" = 1000, "5,000 runs" = 5000, "10,000 runs (Recommended)" = 10000, "25,000 runs" = 25000, "50,000 runs" = 50000),
                      selected = 10000),
          
          selectInput(ns("scenario_type"), "Operational Scenario",
                      choices = c("1. Baseline Operations" = "baseline",
                                  "2. Adverse Weather Regime" = "weather",
                                  "3. Peak Evening Rush (19:00)" = "peak",
                                  "4. Early Morning Schedule (06:00)" = "early",
                                  "5. All-IndiGo Fleet Profile" = "indigo",
                                  "6. All-Air India Fleet Profile" = "airindia"),
                      selected = "baseline"),
          
          numericInput(ns("seed_val"), "Random Reproducibility Seed", value = 42, min = 1, max = 999999),
          
          div(
            class = "mt-4 d-grid gap-2",
            actionButton(ns("btn_simulate"), "Run Monte Carlo Simulation", class = "btn-primary-action", icon = icon("play")),
            
            hr(),
            tags$label(class = "form-label text-muted small fw-bold text-uppercase", "Download Simulation Artifacts"),
            div(
              class = "d-flex gap-2",
              downloadButton(ns("btn_dl_summary"), "Summary CSV", class = "btn btn-sm btn-outline-secondary w-50"),
              downloadButton(ns("btn_dl_scenarios"), "Scenarios CSV", class = "btn btn-sm btn-outline-secondary w-50")
            )
          )
        )
      ),
      
      # Right Column: Distribution Outputs & Metrics
      div(
        # Value Boxes Row (Full-width 4 cards)
        layout_columns(
          col_widths = c(3, 3, 3, 3),
          card(
            card_header(
              "Analytical E[D]",
              div(class = "card-subtitle", "Expected delays")
            ),
            div(class = "p-3 text-center", uiOutput(ns("vbox_exp_delays")))
          ),
          card(
            card_header(
              "Monte Carlo Mean",
              div(class = "card-subtitle", "Simulation average")
            ),
            div(class = "p-3 text-center", uiOutput(ns("vbox_mc_mean")))
          ),
          card(
            card_header(
              "Monte Carlo SD",
              div(class = "card-subtitle", "Trial dispersion")
            ),
            div(class = "p-3 text-center", uiOutput(ns("vbox_mc_sd")))
          ),
          card(
            card_header(
              "Predictive Range",
              div(class = "card-subtitle", "5th–95th percentile")
            ),
            div(class = "p-3 text-center", uiOutput(ns("vbox_range")))
          )
        ),
        
        # Primary Simulated Distribution Plot Card
        card(
          card_header(
            div(class = "d-flex align-items-center justify-content-between flex-wrap gap-2",
                span(class = "d-flex align-items-center gap-2", bsicons::bs_icon("graph-up"), "Simulated Delay Count Distribution"),
                uiOutput(ns("tail_risk_badges"))
            ),
            div(class = "card-subtitle", "Empirical Poisson-Binomial density with analytical expectation reference")
          ),
          div(
            class = "p-3",
            plotlyOutput(ns("plot_mc_dist"), height = "280px")
          )
        ),
        
        # Scenario Comparison Table Card
        card(
          card_header(
            div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("table"), "Comparative Scenario Analysis"),
            div(class = "card-subtitle", "Evaluating operational shifts against baseline performance")
          ),
          div(
            class = "p-3",
            div(class = "table-responsive", tableOutput(ns("table_scenarios")))
          )
        )
      )
    )
  )
}

monte_carlo_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    
    # Active simulation reactive trigger
    sim_data <- eventReactive(input$btn_simulate, {
      n_f <- as.integer(input$cohort_size)
      n_s <- as.integer(input$n_sim)
      seed <- as.integer(input$seed_val)
      scen <- input$scenario_type
      
      # Sample representative flights from held-out test cohort
      meta <- FEATURE_META
      test_df <- RAW_FLIGHTS_DATA[meta$test_indices, ]
      
      set.seed(seed)
      sample_idx <- sample(seq_len(nrow(test_df)), n_f, replace = (n_f > nrow(test_df)))
      cohort_df <- test_df[sample_idx, ]
      
      # Apply scenario modifications if requested
      if (scen == "weather") {
        cohort_df$Rain_Flag <- 1
        cohort_df$High_Wind_Flag <- 1
        cohort_df$weather__hourly__precipMM <- pmax(cohort_df$weather__hourly__precipMM, 5)
        cohort_df$weather__hourly__windspeedKmph <- pmax(cohort_df$weather__hourly__windspeedKmph, 28)
        cohort_df$weather__hourly__visibility <- pmin(cohort_df$weather__hourly__visibility, 4)
      } else if (scen == "peak") {
        cohort_df$Scheduled_Departure_Hour <- 19
        cohort_df$Scheduled_Departure_Minutes <- 19 * 60
        cohort_df$Departure_Time_Slot <- "Evening"
      } else if (scen == "early") {
        cohort_df$Scheduled_Departure_Hour <- 6
        cohort_df$Scheduled_Departure_Minutes <- 6 * 60
        cohort_df$Departure_Time_Slot <- "Morning"
      } else if (scen == "indigo") {
        cohort_df$Airline <- "IndiGo"
      } else if (scen == "airindia") {
        cohort_df$Airline <- "Air India"
      }
      
      probs <- predict_batch_probabilities(cohort_df, pkg = MODEL_PACKAGE)
      res <- simulate_flights(probs, n_sim = n_s, seed = seed)
      res$cohort_df <- cohort_df
      return(res)
    }, ignoreNULL = FALSE)
    
    # Value Box Outputs
    output$vbox_exp_delays <- renderUI({
      res <- sim_data()
      div(class = "h3 font-weight-bold text-primary mb-0", sprintf("%.2f", res$expected_delays))
    })
    
    output$vbox_mc_mean <- renderUI({
      res <- sim_data()
      div(class = "h3 font-weight-bold text-dark mb-0", sprintf("%.2f", res$simulated_mean))
    })
    
    output$vbox_mc_sd <- renderUI({
      res <- sim_data()
      div(class = "h3 font-weight-bold text-muted mb-0", sprintf("%.2f", res$simulated_sd))
    })
    
    output$vbox_range <- renderUI({
      res <- sim_data()
      div(class = "h3 font-weight-bold text-info mb-0", sprintf("[%d, %d]", as.integer(res$p05), as.integer(res$p95)))
    })
    
    output$tail_risk_badges <- renderUI({
      res <- sim_data()
      tagList(
        span(class = "badge bg-warning-subtle text-warning border me-1", sprintf("P(D>=10): %.1f%%", (res$probability_at_least_10 %||% 0) * 100)),
        span(class = "badge bg-danger-subtle text-danger border", sprintf("P(D>=20): %.1f%%", (res$probability_at_least_20 %||% 0) * 100))
      )
    })
    
    # Primary Distribution Plot
    output$plot_mc_dist <- renderPlotly({
      res <- sim_data()
      df_sim <- data.frame(Delays = res$simulation_results)
      
      p <- ggplot(df_sim, aes(x = Delays)) +
        geom_histogram(aes(y = after_stat(density)), binwidth = 1, fill = "#3b82f6", color = "#1d4ed8", alpha = 0.65) +
        geom_density(color = "#1e3a8a", linewidth = 1.1) +
        geom_vline(xintercept = res$expected_delays, color = "#ef4444", linewidth = 1, linetype = "solid") +
        annotate("rect", xmin = res$p05, xmax = res$p95, ymin = -Inf, ymax = Inf, fill = "#3b82f6", alpha = 0.08) +
        labs(x = "Simulated Delayed Flights", y = "Density") +
        theme_shiny_iq()
      
      ggplotly(p) %>% config(displayModeBar = FALSE)
    })
    
    # Scenario Comparison Table
    output$table_scenarios <- renderTable({
      SCENARIO_COMPARISON_DF
    }, striped = TRUE, hover = TRUE, bordered = TRUE, spacing = "s")
    
    # Downloads
    output$btn_dl_summary <- downloadHandler(
      filename = function() { "flightdelayiq_simulation_summary.csv" },
      content = function(file) {
        write.csv(SIMULATION_SUMMARY_DF, file, row.names = FALSE)
      }
    )
    
    output$btn_dl_scenarios <- downloadHandler(
      filename = function() { "flightdelayiq_scenario_comparison.csv" },
      content = function(file) {
        write.csv(SCENARIO_COMPARISON_DF, file, row.names = FALSE)
      }
    )
  })
}
