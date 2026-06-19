con <- DBI::dbConnect(duckdb::duckdb(), dbdir = "../data.duckdb", read_only = TRUE)

shiny::onStop(function() DBI::dbDisconnect(con, shutdown = TRUE))

.all_cols   <- DBI::dbGetQuery(con, "DESCRIBE boulder_results")$column_name
B_RAW_COLS  <- sort(grep("^b[0-9]+$",                .all_cols, value = TRUE))
B_ORIG_COLS <- sort(grep("^b[0-9]+_original_score$", .all_cols, value = TRUE))

score_numeric <- function(x, top = 25, zone = 10, fall = 0.1) {
  t_tries <- dplyr::coalesce(
    as.numeric(stringr::str_match(x, "^T([0-9]+)z[0-9]+$")[, 2]),
    as.numeric(stringr::str_match(x, "^([0-9]+)T[0-9]+z$")[, 2])
  )
  z_tries <- dplyr::coalesce(
    as.numeric(stringr::str_match(x, "^z([0-9]+)$")[, 2]),
    as.numeric(stringr::str_match(x, "^([0-9]+)z$")[, 2])
  )
  dplyr::case_when(
    !is.na(t_tries) ~ top  - (t_tries - 1) * fall,
    !is.na(z_tries) ~ zone - (z_tries - 1) * fall,
    TRUE             ~ 0
  )
}

boulder_rank <- function(b_mat, scores = NULL) {
  n <- nrow(b_mat)
  if (n == 0L) return(integer(0L))

  min_rank_vec <- function(n_tops, top_att, n_zones, zone_att) {
    ord      <- order(-n_tops, top_att, -n_zones, zone_att)
    rank_vec <- integer(length(ord))
    rank_vec[ord] <- seq_along(ord)
    tie_key <- paste(n_tops, top_att, n_zones, zone_att, sep = "|")
    for (k in unique(tie_key[duplicated(tie_key)])) {
      idx <- which(tie_key == k)
      rank_vec[idx] <- min(rank_vec[idx])
    }
    rank_vec
  }

  if (!is.null(scores)) {
    m <- stringr::str_match(
      as.character(scores),
      "^([0-9]+)T([0-9]+)z\\s+([0-9]+)\\s+([0-9]+)$"
    )
    if (any(!is.na(m[, 1L]))) {
      return(min_rank_vec(
        dplyr::coalesce(as.integer(m[, 2L]), 0L),
        dplyr::coalesce(as.integer(m[, 4L]), 0L),
        dplyr::coalesce(as.integer(m[, 3L]), 0L),
        dplyr::coalesce(as.integer(m[, 5L]), 0L)
      ))
    }
  }

  if (ncol(b_mat) == 0L) return(rep(1L, n))

  is_top <- function(x) {
    !is.na(x) & (grepl("^T[0-9]+z[0-9]+$", x) | grepl("^[0-9]+T[0-9]+z$", x))
  }
  is_zone <- function(x) {
    !is.na(x) & grepl("z", x, fixed = TRUE)
  }
  top_tries_col <- function(x) {
    dplyr::coalesce(
      suppressWarnings(as.numeric(stringr::str_match(x, "^T([0-9]+)z[0-9]+$")[, 2L])),
      suppressWarnings(as.numeric(stringr::str_match(x, "^([0-9]+)T[0-9]+z$")[, 2L])),
      0
    )
  }
  zone_tries_col <- function(x) {
    dplyr::coalesce(
      suppressWarnings(as.numeric(stringr::str_match(x, "^T[0-9]+z([0-9]+)$")[, 2L])),
      suppressWarnings(as.numeric(stringr::str_match(x, "^[0-9]+T([0-9]+)z$")[, 2L])),
      suppressWarnings(as.numeric(stringr::str_match(x, "^z([0-9]+)$")[, 2L])),
      suppressWarnings(as.numeric(stringr::str_match(x, "^([0-9]+)z$")[, 2L])),
      0
    )
  }

  as_mat <- function(f, type) matrix(vapply(b_mat, f, type(n)), nrow = n)
  min_rank_vec(
    rowSums(as_mat(is_top,         logical)),
    rowSums(as_mat(top_tries_col,  numeric)),
    rowSums(as_mat(is_zone,        logical)),
    rowSums(as_mat(zone_tries_col, numeric))
  )
}
