# ==============================================================================
# FlightDelayIQ - Module: Model Lab & Calibration (mod_model_performance.R)
# Machine learning benchmark evaluation, classification metrics,
# calibration curves, and Expected Calibration Error (ECE) auditing.
# ==============================================================================

model_performance_ui <- function(id) {
  ns <- NS(id)
  
  tagList(
    # Section 1: Classification Performance Summary
    card(
      card_header(
        div(class = "d-flex align-items-center justify-content-between flex-wrap gap-2",
            span(class = "d-flex align-items-center gap-2", bsicons::bs_icon("cpu-fill"), "Out-of-Sample Classification Benchmark"),
            downloadButton(ns("btn_dl_model_metrics"), "Download CSV", class = "btn btn-sm btn-outline-primary")
        ),
        div(class = "card-subtitle", "Evaluated on strictly untouched held-out test cohort (N = 2,128 completed flights)")
      ),
      
      div(
        class = "p-3",
        div(class = "table-responsive mb-3", tableOutput(ns("table_model_metrics"))),
        
        # 3 Comparison Charts
        layout_columns(
          col_widths = c(4, 4, 4),
          card(
            card_header("Discrimination (ROC-AUC)"),
            plotlyOutput(ns("plot_auc"), height = "220px")
          ),
          card(
            card_header("Probabilistic Accuracy (Brier Score)"),
            plotlyOutput(ns("plot_brier"), height = "220px")
          ),
          card(
            card_header("Balance (F1 Score)"),
            plotlyOutput(ns("plot_f1"), height = "220px")
          )
        )
      )
    ),
    
    # Section 2: Probability Calibration Evaluation
    card(
      card_header(
        div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("bullseye"), "Probability Calibration & Empirical Reliability"),
        div(class = "card-subtitle", "Transforming raw classification scores into posterior frequentist probabilities")
      ),
      
      div(
        class = "p-3",
        layout_columns(
          col_widths = c(6, 6),
          div(
            tags$h6(class = "fw-bold mb-2", "Calibration Diagnostics Table"),
            div(class = "table-responsive", tableOutput(ns("table_cal_metrics"))),
            div(
              class = "p-2 bg-light rounded text-muted small mt-2",
              tags$strong("Interpretation: "),
              "Calibration measures how closely predicted probabilities correspond to empirical event frequencies. Random Forest with Platt Scaling achieved an ECE of 0.0102 and a slope of 1.0170, eliminating extreme probability distortion."
            )
          ),
          div(
            tags$h6(class = "fw-bold mb-2", "Calibration Error Comparison (ECE)"),
            plotlyOutput(ns("plot_cal_ece"), height = "240px")
          )
        )
      )
    )
  )
}

model_performance_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    
    # Render Model Performance Table
    output$table_model_metrics <- renderTable({
      MODEL_COMPARISON_DF
    }, striped = TRUE, hover = TRUE, bordered = TRUE, spacing = "s")
    
    # ROC-AUC Bar Chart
    output$plot_auc <- renderPlotly({
      m_df <- MODEL_COMPARISON_DF %>% filter(Model %in% c("Logistic", "Random Forest", "XGBoost"))
      p <- ggplot(m_df, aes(x = Model, y = ROC_AUC, fill = Model)) +
        geom_col(width = 0.5, alpha = 0.85) +
        geom_text(aes(label = sprintf("%.4f", ROC_AUC)), vjust = -0.4, fontface = "bold", size = 3.5) +
        scale_y_continuous(limits = c(0, 1.0), labels = scales::number_format(accuracy = 0.1)) +
        scale_fill_manual(values = c("Logistic" = "#64748b", "Random Forest" = "#10b981", "XGBoost" = "#3b82f6"), guide = "none") +
        labs(x = NULL, y = "ROC-AUC") +
        theme_shiny_iq()
      ggplotly(p) %>% config(displayModeBar = FALSE)
    })
    
    # Brier Score Bar Chart (lower is better)
    output$plot_brier <- renderPlotly({
      m_df <- MODEL_COMPARISON_DF %>% filter(Model %in% c("Logistic", "Random Forest", "XGBoost"))
      p <- ggplot(m_df, aes(x = Model, y = Brier_Score, fill = Model)) +
        geom_col(width = 0.5, alpha = 0.85) +
        geom_text(aes(label = sprintf("%.4f", Brier_Score)), vjust = -0.4, fontface = "bold", size = 3.5) +
        scale_y_continuous(limits = c(0, 0.25), labels = scales::number_format(accuracy = 0.05)) +
        scale_fill_manual(values = c("Logistic" = "#64748b", "Random Forest" = "#10b981", "XGBoost" = "#3b82f6"), guide = "none") +
        labs(x = NULL, y = "Brier Score") +
        theme_shiny_iq()
      ggplotly(p) %>% config(displayModeBar = FALSE)
    })
    
    # F1 Score Bar Chart
    output$plot_f1 <- renderPlotly({
      m_df <- MODEL_COMPARISON_DF %>% filter(Model %in% c("Logistic", "Random Forest", "XGBoost"))
      p <- ggplot(m_df, aes(x = Model, y = F1, fill = Model)) +
        geom_col(width = 0.5, alpha = 0.85) +
        geom_text(aes(label = sprintf("%.4f", F1)), vjust = -0.4, fontface = "bold", size = 3.5) +
        scale_y_continuous(limits = c(0, 0.7), labels = scales::number_format(accuracy = 0.1)) +
        scale_fill_manual(values = c("Logistic" = "#64748b", "Random Forest" = "#10b981", "XGBoost" = "#3b82f6"), guide = "none") +
        labs(x = NULL, y = "F1 Score") +
        theme_shiny_iq()
      ggplotly(p) %>% config(displayModeBar = FALSE)
    })
    
    # Render Calibration Metrics Table
    output$table_cal_metrics <- renderTable({
      CALIBRATION_METRICS_DF
    }, striped = TRUE, hover = TRUE, bordered = TRUE, spacing = "s")
    
    # ECE Horizontal Chart
    output$plot_cal_ece <- renderPlotly({
      p <- ggplot(CALIBRATION_METRICS_DF, aes(x = reorder(Model, -ECE), y = ECE, fill = ECE)) +
        geom_col(width = 0.55) +
        coord_flip() +
        scale_fill_gradient(low = "#10b981", high = "#ef4444", guide = "none") +
        scale_y_continuous(labels = scales::number_format(accuracy = 0.005)) +
        labs(x = NULL, y = "Expected Calibration Error (ECE)") +
        theme_shiny_iq()
      ggplotly(p) %>% config(displayModeBar = FALSE)
    })
    
    # Download Handler
    output$btn_dl_model_metrics <- downloadHandler(
      filename = function() { "flightdelayiq_model_benchmark_metrics.csv" },
      content = function(file) {
        write.csv(MODEL_COMPARISON_DF, file, row.names = FALSE)
      }
    )
  })
}
