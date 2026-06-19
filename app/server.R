server <- function(input, output, session) {

  # ── Cascading filter population ───────────────────────────────────────────

  years <- DBI::dbGetQuery(
    con,
    "SELECT DISTINCT YEAR(start_date) AS yr FROM boulder_results ORDER BY yr DESC"
  )$yr

  shiny::updateSelectInput(session, "year", choices = years)

  shiny::observeEvent(input$year, {
    shiny::req(input$year)
    events <- DBI::dbGetQuery(
      con,
      "SELECT DISTINCT event_name FROM boulder_results
       WHERE YEAR(start_date) = ?
       ORDER BY event_name",
      params = list(as.integer(input$year))
    )$event_name
    shiny::updateSelectInput(session, "event", choices = events)
  })

  shiny::observeEvent(input$event, {
    shiny::req(input$event)
    rounds <- DBI::dbGetQuery(
      con,
      "SELECT DISTINCT round FROM boulder_results
       WHERE event_name = ?
       ORDER BY CASE round
         WHEN 'Final'         THEN 1
         WHEN 'Semi-Final'    THEN 2
         WHEN 'Qualification' THEN 3
         ELSE 4 END",
      params = list(input$event)
    )$round
    shiny::updateSelectInput(session, "round", choices = rounds)
  })

  shiny::observeEvent(input$round, {
    shiny::req(input$event, input$round)
    genders <- DBI::dbGetQuery(
      con,
      "SELECT DISTINCT category FROM boulder_results
       WHERE event_name = ? AND round = ?
       ORDER BY category",
      params = list(input$event, input$round)
    )$category
    shiny::updateSelectInput(session, "gender", choices = genders)
  })

  # ── Fetch filtered data from DuckDB ──────────────────────────────────────

  raw_data <- shiny::reactive({
    shiny::req(input$event, input$round, input$gender)
    sel_cols <- paste(
      c("athlete_name", "original_score", "original_rank", "total_original_score",
        B_RAW_COLS, B_ORIG_COLS),
      collapse = ", "
    )
    DBI::dbGetQuery(
      con,
      sprintf(
        "SELECT %s FROM boulder_results WHERE event_name = ? AND round = ? AND category = ?",
        sel_cols
      ),
      params = list(input$event, input$round, input$gender)
    )
  })

  # ── Apply custom scoring & re-rank ───────────────────────────────────────

  scored_data <- shiny::reactive({
    shiny::req(input$top, input$zone, input$fall)
    df <- raw_data()
    if (nrow(df) == 0) return(df)

    active_b <- B_RAW_COLS[vapply(B_RAW_COLS, function(col) {
      !all(is.na(df[[col]]) | df[[col]] == "0" | df[[col]] == "")
    }, logical(1))]

    for (col in active_b) {
      df[[paste0(col, "_new_score")]] <- score_numeric(
        df[[col]], top = input$top, zone = input$zone, fall = input$fall
      )
    }

    new_score_cols <- paste0(active_b, "_new_score")
    df$total_new_score <- rowSums(df[, new_score_cols, drop = FALSE], na.rm = TRUE)

    ifsc_rank <- boulder_rank(df[, active_b, drop = FALSE], scores = df$original_score)

    score_rank <- function(scores) {
      ord <- order(-scores, ifsc_rank)
      rv  <- integer(length(scores))
      rv[ord] <- seq_along(scores)
      tk <- paste(round(scores, 6), ifsc_rank, sep = "|")
      for (k in unique(tk[duplicated(tk)])) {
        idx <- which(tk == k)
        rv[idx] <- min(rv[idx])
      }
      rv
    }

    df$score_original_rank <- score_rank(df$total_original_score)
    df$new_rank             <- score_rank(df$total_new_score)
    df$rank_change          <- df$score_original_rank - df$new_rank

    df[order(df$new_rank), ]
  })

  # ── Build display table ───────────────────────────────────────────────────

  output$results_table <- DT::renderDataTable({
    df <- scored_data()
    if (nrow(df) == 0) return(data.frame(Message = "No data for this selection."))

    active_b <- B_RAW_COLS[vapply(B_RAW_COLS, function(col) {
      !all(is.na(df[[col]]) | df[[col]] == "0" | df[[col]] == "")
    }, logical(1))]

    bn  <- sub("b", "B", active_b)
    nb  <- length(bn)

    display <- data.frame(
      `Rank Change`   = df$rank_change,
      `New Rank`      = df$new_rank,
      `Original Rank` = df$score_original_rank,
      `Athlete`       = df$athlete_name,
      check.names = FALSE
    )
    for (col in active_b) {
      n <- sub("b", "B", col)
      display[[paste0(n, " Score")]] <- df[[col]]
    }
    for (col in active_b) {
      n <- sub("b", "B", col)
      display[[paste0(n, " Orig Pts")]] <- round(df[[paste0(col, "_original_score")]], 2)
    }
    for (col in active_b) {
      n <- sub("b", "B", col)
      display[[paste0(n, " New Pts")]] <- round(df[[paste0(col, "_new_score")]], 2)
    }
    display[["Total Orig"]] <- round(df$total_original_score, 2)
    display[["Total New"]]  <- round(df$total_new_score, 2)

    sep <- "2px solid #6c757d"

    th <- htmltools::tags$th
    container <- htmltools::tags$table(
      htmltools::tags$thead(
        htmltools::tags$tr(
          th(rowspan = 2, "Rank Change"),
          th(rowspan = 2, "New Rank"),
          th(rowspan = 2, "Original Rank"),
          th(rowspan = 2, "Athlete"),
          th(colspan = nb, style = paste("border-left:", sep), "Score"),
          th(colspan = nb, style = paste("border-left:", sep), "Orig Pts"),
          th(colspan = nb, style = paste("border-left:", sep), "New Pts"),
          th(colspan = 2,  style = paste("border-left:", sep), "Totals")
        ),
        htmltools::tags$tr(
          lapply(seq_along(bn), function(i)
            th(bn[i], style = if (i == 1) paste("border-left:", sep) else NULL)
          ),
          lapply(seq_along(bn), function(i)
            th(bn[i], style = if (i == 1) paste("border-left:", sep) else NULL)
          ),
          lapply(seq_along(bn), function(i)
            th(bn[i], style = if (i == 1) paste("border-left:", sep) else NULL)
          ),
          th("Orig", style = paste("border-left:", sep)),
          th("New")
        )
      )
    )

    DT::datatable(
      display,
      rownames  = FALSE,
      container = container,
      selection = "none",
      options   = list(
        pageLength = 50,
        scrollX    = TRUE,
        order      = list(list(1, "asc")),
        columnDefs = list(list(
          targets = 0,
          render  = DT::JS(
            "function(data, type, row) {",
            "  if (type !== 'display') return data;",
            "  return data > 0 ? '+' + data : String(data);",
            "}"
          )
        ))
      )
    ) |>
      DT::formatStyle(
        "Rank Change",
        color      = DT::styleInterval(c(-0.5, 0.5), c("red", "black", "green")),
        fontWeight = "bold"
      ) |>
      DT::formatStyle(paste0(bn[1], " Score"),    borderLeft = sep) |>
      DT::formatStyle(paste0(bn[1], " Orig Pts"), borderLeft = sep) |>
      DT::formatStyle(paste0(bn[1], " New Pts"),  borderLeft = sep) |>
      DT::formatStyle("Total Orig",               borderLeft = sep)
  })
}
