# ==============================================================================
# FlightDelayIQ - Application Launcher
# ==============================================================================

suppressPackageStartupMessages({
  if (!requireNamespace("shiny", quietly = TRUE)) {
    stop("Package 'shiny' is required. Please install it with install.packages('shiny')")
  }
})

port <- 3838
host <- "127.0.0.1"

message("------------------------------------------------------------")
message(" FlightDelayIQ — Aviation Delay Intelligence Platform")
message(sprintf(" Running at: http://%s:%d", host, port))
message("------------------------------------------------------------")

shiny::runApp("app", port = port, host = host, launch.browser = TRUE)
