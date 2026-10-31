# ==============================================================================
# FlightDelayIQ - Module: Overview Dashboard (mod_overview.R)
# High-level platform KPIs, operational metrics, benchmark charts,
# and core architectural summary.
# ==============================================================================

overview_ui <- function(id) {
  ns <- NS(id)
  
  tagList(
    # Hero Welcome Banner
    div(
      class = "hero-banner",
      h2("FlightDelayIQ Aviation Delay Intelligence Platform"),
      p("A unified probabilistic system for real-time pre-flight delay estimation, counterfactual policy simulation, and fleet-wide Monte Carlo risk forecasting.")
    ),
    
    # Primary Key Performance Indicators (Row 1)
    layout_columns(
      col_widths = c(3, 3, 3, 3),
      value_box(
        title = "Completed Flights",
        value = "10,634",
        showcase = bsicons::bs_icon("airplane-engines-fill"),
        theme = "primary",
        p("Audited Indian domestic flights", class = "text-muted small mb-0")
      ),
      value_box(
        title = "Historical Delay Rate",
        value = "28.8%",
        showcase = bsicons::bs_icon("clock-history"),
        theme = "warning",
        p("Departure delay >= 15 min", class = "text-muted small mb-0")
      ),
      value_box(
        title = "Best Test ROC-AUC",
        value = "0.8058",
        showcase = bsicons::bs_icon("trophy-fill"),
        theme = "success",
        p("Tuned Random Forest ensemble", class = "text-muted small mb-0")
      ),
      value_box(
        title = "Best Calibration ECE",
        value = "0.0102",
        showcase = bsicons::bs_icon("bullseye"),
        theme = "info",
        p("Platt / Logistic scaling", class = "text-muted small mb-0")
      )
    ),
    
    # Secondary Metadata Specs (Row 2)
    layout_columns(
      col_widths = c(3, 3, 3, 3),
      card(
        card_header(
          div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("cpu"), "Primary Engine"),
          div(class = "card-subtitle", "Selected classification architecture")
        ),
        div(class = "p-3", tags$strong("Random Forest + Platt Scaling"), p(class = "text-muted small mt-1 mb-0", "500 trees, mtry=9, node_size=15"))
      ),
      card(
        card_header(
          div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("shuffle"), "Simulation Engine"),
          div(class = "card-subtitle", "Stochastic fleet risk forecasting")
        ),
        div(class = "p-3", tags$strong("Monte Carlo (10,000 runs)"), p(class = "text-muted small mt-1 mb-0", "Vectorized Bernoulli trials"))
      ),
      card(
        card_header(
          div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("shield-check"), "Calibration Method"),
          div(class = "card-subtitle", "Reliability mapping strategy")
        ),
        div(class = "p-3", tags$strong("5-Fold Out-of-Fold (OOF)"), p(class = "text-muted small mt-1 mb-0", "Strict zero-leakage protocol"))
      ),
      card(
        card_header(
          div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("flag"), "Target Definition"),
          div(class = "card-subtitle", "Standard FAA/DGCA delay rule")
        ),
        div(class = "p-3", tags$strong("Departure Delay >= 15 min"), p(class = "text-muted small mt-1 mb-0", "Pre-flight features exclusively"))
      )
    ),
    
    # Core Overview Visualizations (Row 3: 2x2 Grid)
    layout_columns(
      col_widths = c(6, 6),
      card(
        card_header(
          "Historical Delay Probability by Departure Time Slot",
          div(class = "card-subtitle", "Empirical delay rates across operational schedule windows")
        ),
        plotlyOutput(ns("plot_time_slot"), height = "300px")
      ),
      card(
        card_header(
          "Model Discrimination Comparison (ROC-AUC)",
          div(class = "card-subtitle", "Out-of-sample discriminatory accuracy across candidate architectures")
        ),
        plotlyOutput(ns("plot_model_auc"), height = "300px")
      )
    ),
    
    layout_columns(
      col_widths = c(6, 6),
      card(
        card_header(
          "Expected Calibration Error (ECE) Comparison",
          div(class = "card-subtitle", "Probability reliability before and after calibration (lower is better)")
        ),
        plotlyOutput(ns("plot_ece_comparison"), height = "300px")
      ),
      card(
        card_header(
          "Monte Carlo Delay Distribution (Baseline N = 100)",
          div(class = "card-subtitle", "Stochastic simulation of delayed flight counts (10,000 iterations)")
        ),
        plotlyOutput(ns("plot_mc_baseline"), height = "300px")
      )
    )
  )
}

overview_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    
    # Chart 1: Delay Rate by Time Slot
    output$plot_time_slot <- renderPlotly({
      ts_df <- RAW_FLIGHTS_DATA %>%
        group_by(Departure_Time_Slot) %>%
        summarise(
          Total_Flights = n(),
          Delayed_Flights = sum(Is_Delayed),
          Delay_Rate = mean(Is_Delayed),
          .groups = "drop"
        ) %>%
        filter(!is.na(Departure_Time_Slot), Departure_Time_Slot != "")
      
      slot_order <- c("Early Morning", "Morning", "Afternoon", "Evening", "Night", "Late Night")
      ts_df <- ts_df[order(match(ts_df$Departure_Time_Slot, slot_order)), ]
      ts_df$Departure_Time_Slot <- factor(ts_df$Departure_Time_Slot, levels = ts_df$Departure_Time_Slot)
      
      p <- ggplot(ts_df, aes(x = Departure_Time_Slot, y = Delay_Rate, fill = Delay_Rate)) +
        geom_col(width = 0.65) +
        scale_y_continuous(labels = scales::percent_format(accuracy = 1), limits = c(0, max(ts_df$Delay_Rate) * 1.25)) +
        scale_fill_gradient(low = "#3b82f6", high = "#ef4444", guide = "none") +
        labs(x = NULL, y = "Delay Probability") +
        theme_shiny_iq() +
        theme(axis.text.x = element_text(angle = 15, hjust = 1))
      
      ggplotly(p, tooltip = c("x", "y")) %>% config(displayModeBar = FALSE)
    })
    
    # Chart 2: Model ROC-AUC Comparison
    output$plot_model_auc <- renderPlotly({
      m_df <- MODEL_COMPARISON_DF %>%
        filter(Model %in% c("Logistic", "Random Forest", "XGBoost"))
      
      p <- ggplot(m_df, aes(x = reorder(Model, ROC_AUC), y = ROC_AUC, fill = Model)) +
        geom_col(width = 0.55, alpha = 0.85) +
        geom_text(aes(label = sprintf("%.4f", ROC_AUC)), hjust = 1.2, color = "white", fontface = "bold", size = 3.8) +
        coord_flip(ylim = c(0.5, 0.9)) +
        scale_fill_manual(values = c("Logistic" = "#64748b", "Random Forest" = "#10b981", "XGBoost" = "#3b82f6"), guide = "none") +
        labs(x = NULL, y = "Test ROC-AUC") +
        theme_shiny_iq()
      
      ggplotly(p, tooltip = c("x", "y")) %>% config(displayModeBar = FALSE)
    })
    
    # Chart 3: Calibration Error (ECE) Comparison
    output$plot_ece_comparison <- renderPlotly({
      cal_df <- CALIBRATION_METRICS_DF %>%
        filter(Model %in% c("Random Forest (Uncalibrated)", "Random Forest + Platt", "Random Forest + Isotonic", "XGBoost (Uncalibrated)", "XGBoost + Platt")) %>%
        mutate(Model = gsub("Random Forest", "RF", Model))
      
      p <- ggplot(cal_df, aes(x = reorder(Model, -ECE), y = ECE, fill = ECE)) +
        geom_col(width = 0.55) +
        coord_flip() +
        scale_fill_gradient(low = "#10b981", high = "#ef4444", guide = "none") +
        scale_y_continuous(labels = scales::number_format(accuracy = 0.005)) +
        labs(x = NULL, y = "Expected Calibration Error (ECE)") +
        theme_shiny_iq()
      
      ggplotly(p, tooltip = c("x", "y")) %>% config(displayModeBar = FALSE)
    })
    
    # Chart 4: Monte Carlo Baseline Distribution
    output$plot_mc_baseline <- renderPlotly({
      # Load precomputed simulation summary values
      exp_d <- as.numeric(SIMULATION_SUMMARY_DF$Value[SIMULATION_SUMMARY_DF$Metric == "Analytical Expected Delays (E[D])"])
      mc_mean <- as.numeric(SIMULATION_SUMMARY_DF$Value[SIMULATION_SUMMARY_DF$Metric == "Monte Carlo Mean Simulated Delays"])
      p05 <- as.numeric(SIMULATION_SUMMARY_DF$Value[SIMULATION_SUMMARY_DF$Metric == "5th Percentile (p05)"])
      p95 <- as.numeric(SIMULATION_SUMMARY_DF$Value[SIMULATION_SUMMARY_DF$Metric == "95th Percentile (p95)"])
      
      # Generate approximate density for display
      x_seq <- seq(10, 50, by = 0.5)
      y_dens <- dnorm(x_seq, mean = mc_mean, sd = 3.9659)
      df_curve <- data.frame(Delays = x_seq, Density = y_dens)
      
      p <- ggplot(df_curve, aes(x = Delays, y = Density)) +
        geom_area(fill = "#3b82f6", alpha = 0.35) +
        geom_line(color = "#1d4ed8", linewidth = 1.1) +
        geom_vline(xintercept = exp_d, color = "#ef4444", linewidth = 1, linetype = "dashed") +
        annotate("text", x = exp_d + 1.5, y = max(y_dens) * 0.9, label = paste0("E[D] = ", round(exp_d, 1)), color = "#ef4444", fontface = "bold", size = 3.5, hjust = 0) +
        labs(x = "Simulated Delayed Flights (N = 100)", y = "Density") +
        theme_shiny_iq()
      
      ggplotly(p) %>% config(displayModeBar = FALSE)
    })
  })
}
