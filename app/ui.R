ui <- bslib::page_sidebar(
  title = "World Climbing Results Explorer",
  sidebar = bslib::sidebar(
    width = 280,
    shiny::selectInput("year",   "Year",              choices = NULL),
    shiny::selectInput("event",  "Event",             choices = NULL),
    shiny::selectInput("round",  "Round",             choices = NULL),
    shiny::selectInput("gender", "Gender",            choices = NULL),
    shiny::hr(),
    shiny::h6("Custom Scoring"),
    shiny::numericInput("top",  "Points for Top",      value = 25,  min = 0, step = 1),
    shiny::numericInput("zone", "Points for Zone",     value = 10,  min = 0, step = 1),
    shiny::numericInput("fall", "Penalty per Attempt", value = 0.1, min = 0, step = 0.1)
  ),
  bslib::card(
    bslib::card_header("Results"),
    DT::dataTableOutput("results_table")
  )
)
