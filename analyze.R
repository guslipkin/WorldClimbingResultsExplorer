con <- DBI::dbConnect(duckdb::duckdb(), dbdir = 'data.duckdb')

data <- con |>
  dplyr::tbl('boulder_results') |>
  dplyr::collect()

events <- data |>
  dplyr::select('event_name', 'start_date') |>
  dplyr::distinct() |>
  dplyr::arrange(dplyr::desc(.data$start_date))

TOP <- 25
ZONE <- 5
FALL <- 0.1

data |>
  dplyr::mutate(
    dplyr::across(
      tidyselect::matches('^b[1-6]$'),
      \(x) score_numeric(x, top = TOP, zone = ZONE, fall = FALL),
      .names = '{.col}_new_score'
    ),
    'total_new_score' = rowSums(
      dplyr::across(tidyselect::matches('b[1-6]_new_score')),
      na.rm = TRUE
    )
  ) |>
  dplyr::mutate(
    'new_rank' = dplyr::min_rank(dplyr::desc(.data$total_new_score)),
    .by = c('event_name', 'round', 'category', 'group')
  ) |>
  dplyr::mutate(
    'rank_change' = .data$new_rank - .data$original_rank
  ) |>
  dplyr::select('event_name', 'round', tidyselect::matches('rank')) |>
  dplyr::filter(rank != original_rank)
