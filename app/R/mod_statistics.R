# ==============================================================================
# FlightDelayIQ - Module: Statistical Analysis (mod_statistics.R)
# Interactive exploration of Step 3 exploratory probability, Bayes updates,
# parametric distribution fittings, and hypothesis testing suites.
# ==============================================================================

statistics_ui <- function(id) {
  ns <- NS(id)
  
  tagList(
    layout_columns(
      col_widths = c(3, 9),
      
      # Left Column: Selector Controls
      card(
        card_header(
          div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("pie-chart-fill"), "Statistical Domain"),
          div(class = "card-subtitle", "Choose analytical category")
        ),
        div(
          class = "p-3",
          selectInput(ns("stat_category"), "Analytical Suite",
                      choices = c("1. Marginal & Conditional Probabilities" = "marginal",
                                  "2. Bayesian Airline Delay Posteriors" = "bayesian",
                                  "3. Hypothesis Testing Suite" = "hypothesis",
                                  "4. Descriptive Statistics & Moments" = "descriptive",
                                  "5. Statistical Feature Screening" = "screening"),
                      selected = "marginal"),
          
          hr(),
          downloadButton(ns("btn_dl_stat_table"), "Download CSV", class = "btn btn-outline-primary btn-sm w-100")
        )
      ),
      
      # Right Column: Visualizations & Interactive DT Table
      div(
        # Visual Chart Card
        card(
          card_header(
            div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("bar-chart-steps"), "Statistical Distribution Chart"),
            div(class = "card-subtitle", "Interactive graphical representation of selected statistical suite")
          ),
          div(class = "p-3", plotlyOutput(ns("plot_stat_chart"), height = "260px"))
        ),
        
        # Interactive DT Table Card
        card(
          card_header(
            div(class = "d-flex align-items-center gap-2", bsicons::bs_icon("table"), "Detailed Statistical Table"),
            div(class = "card-subtitle", "Precomputed empirical metrics and test statistics from Step 3 analysis")
          ),
          div(class = "p-3", div(class = "table-responsive", DTOutput(ns("table_stat_dt"))))
        )
      )
    )
  )
}

statistics_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    
    # Active selected statistical dataset
    active_dataset <- reactive({
      req(input$stat_category)
      switch(
        input$stat_category,
        "marginal" = MARGINAL_PROBS_DF,
        "bayesian" = BAYESIAN_AIRLINE_DF,
        "hypothesis" = HYPOTHESIS_TESTS_DF,
        "descriptive" = DESCRIPTIVE_STATS_DF,
        "screening" = FEATURE_SCREENING_DF,
        MARGINAL_PROBS_DF
      )
    })
    
    # Chart Renderer based on selected domain
    output$plot_stat_chart <- renderPlotly({
      
      cat_id <- input$stat_category
      
      if (cat_id == "marginal") {
        
        df <- MARGINAL_PROBS_DF %>%
          arrange(desc(Delay_Probability)) %>%
          head(10)
        
        p <- ggplot(
          df,
          aes(
            x = reorder(Group_Value, Delay_Probability),
            y = Delay_Probability,
            fill = Feature_Group
          )
        ) +
          geom_col(width = 0.6, alpha = 0.85) +
          coord_flip() +
          scale_y_continuous(
            labels = scales::percent_format(accuracy = 1)
          ) +
          labs(
            x = NULL,
            y = "Delay Probability",
            fill = "Feature Group"
          ) +
          theme_shiny_iq() +
          theme(
            legend.position = "top"
          )
        
      } else if (cat_id == "bayesian") {
        
        df <- BAYESIAN_AIRLINE_DF %>%
          arrange(desc(Posterior_Bayes_P_Airline_Given_Delay))
        
        p <- ggplot(
          df,
          aes(
            x = reorder(
              Airline,
              Posterior_Bayes_P_Airline_Given_Delay
            ),
            y = Posterior_Bayes_P_Airline_Given_Delay,
            fill = Posterior_Bayes_P_Airline_Given_Delay
          )
        ) +
          geom_col(width = 0.55) +
          coord_flip() +
          scale_y_continuous(
            labels = scales::percent_format(accuracy = 1)
          ) +
          scale_fill_gradient(
            low = "#3b82f6",
            high = "#10b981",
            guide = "none"
          ) +
          labs(
            x = NULL,
            y = "Bayesian Posterior P(Airline | Delay)"
          ) +
          theme_shiny_iq()
        
      } else if (cat_id == "hypothesis") {
        
        df <- HYPOTHESIS_TESTS_DF %>%
          arrange(desc(Test_Statistic_Val)) %>%
          head(8)
        
        p <- ggplot(
          df,
          aes(
            x = reorder(Test_ID, Test_Statistic_Val),
            y = Test_Statistic_Val,
            fill = Significance_Decision
          )
        ) +
          geom_col(width = 0.55) +
          coord_flip() +
          labs(
            x = "Test",
            y = "Test Statistic",
            fill = "Decision"
          ) +
          theme_shiny_iq() +
          theme(
            legend.position = "top"
          )
        
      } else if (cat_id == "descriptive") {
        
        df <- DESCRIPTIVE_STATS_DF %>%
          filter(is.finite(Mean)) %>%
          arrange(desc(abs(Skewness))) %>%
          head(10)
        
        p <- ggplot(
          df,
          aes(
            x = reorder(Variable, Mean),
            y = Mean
          )
        ) +
          geom_col(width = 0.6, alpha = 0.85) +
          coord_flip() +
          labs(
            x = NULL,
            y = "Mean"
          ) +
          theme_shiny_iq()
        
      } else if (cat_id == "screening") {
        
        df <- FEATURE_SCREENING_DF %>%
          arrange(desc(Effect_Size_Value)) %>%
          head(10)
        
        p <- ggplot(
          df,
          aes(
            x = reorder(Feature, Effect_Size_Value),
            y = Effect_Size_Value,
            fill = Predictive_Signal
          )
        ) +
          geom_col(width = 0.55) +
          coord_flip() +
          labs(
            x = NULL,
            y = "Effect Size",
            fill = "Predictive Signal"
          ) +
          theme_shiny_iq() +
          theme(
            legend.position = "top"
          )
      }
      
      ggplotly(p) %>%
        config(displayModeBar = FALSE)
    })
    
    # Interactive Data Table
    output$table_stat_dt <- renderDT({
      df <- active_dataset()
      datatable(
        df,
        options = list(
          pageLength = 8,
          autoWidth = TRUE,
          scrollX = TRUE,
          dom = "frtip"
        ),
        rownames = FALSE,
        class = "table-custom hover stripe compact"
      )
    })
    
    # Download Handler
    output$btn_dl_stat_table <- downloadHandler(
      filename = function() {
        paste0("flightdelayiq_stats_", input$stat_category, ".csv")
      },
      content = function(file) {
        write.csv(active_dataset(), file, row.names = FALSE)
      }
    )
  })
}
