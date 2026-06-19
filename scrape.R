WC_BASE   <- "https://www.worldclimbing.com"
DAPI_BASE <- "https://dapi.ifsc-climbing.org/v2/content/en-gb"

`%||%` <- function(a, b) if (!is.null(a)) a else b

# ── Score utilities ───────────────────────────────────────────────────────────
# Per-boulder scores use two equivalent notations:
#   new style: T{top_tries}z{zone_tries}  e.g. "T3z2", "z4", "0"
#   old style: {top_tries}T{zone_tries}z  e.g. "3T2z", "4z", "0"
#
# Scoring formula (verified against API total_score field):
#   Top       → 25 - (top_tries  - 1) * 0.1
#   Zone only → 10 - (zone_tries - 1) * 0.1
#   Nothing   → 0

# Vectorized: per-boulder score string → numeric point value.
# Accepts either new-style (T#z#) or old-style (#T#z).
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

# Vectorized: convert new-style T#z# → old-style #T#z.
score_to_old <- function(x) {
  stringr::str_replace_all(x, c(
    "^T([0-9]+)z([0-9]+)$" = "\\1T\\2z",
    "^z([0-9]+)$"          = "\\1z"
  ))
}

# Rank a group of athletes using IFSC tiebreaker rules (new and old scoring).
# scores: the original_score column for the group (used for old-style events).
# b_mat:  data frame of b# columns (used for new-style events).
# Ranking order: tops DESC → top attempts ASC → zones DESC → zone attempts ASC.
# Returns integer min-ranks (tied athletes share the lowest rank in their group).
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

  # Old-style summary: "4T4z 6 5" → tops zones top_att zone_att directly from API.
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

  # New-style: compute tiebreak components from individual b# columns.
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

# Vectorized: convert old-style #T#z → new-style T#z#.
score_to_new <- function(x) {
  stringr::str_replace_all(x, c(
    "^([0-9]+)T([0-9]+)z$" = "T\\1z\\2",
    "^([0-9]+)z$"          = "z\\1"
  ))
}

# ── Helpers ───────────────────────────────────────────────────────────────────

# Extract the "N:" line from a Next.js RSC (text/x-component) response body.
rsc_line <- function(body, prefix = "1:") {
  lines <- stringr::str_split(body, "\n")[[1]]
  hits  <- lines[stringr::str_starts(lines, stringr::fixed(prefix))]
  if (length(hits) == 0L) return(NULL)
  stringr::str_sub(hits[1L], nchar(prefix) + 1L)
}

# Plain GET returning body string; never throws on HTTP error.
wc_get <- function(url, ...) {
  httr2::request(url) |>
    httr2::req_headers(...) |>
    httr2::req_timeout(30) |>
    httr2::req_error(is_error = \(r) FALSE) |>
    httr2::req_perform() |>
    httr2::resp_body_string()
}

# ── Step 1: Detect the Server Action hash ─────────────────────────────────────
# The hash for getEventDcatResult is embedded in a static JS chunk.
# We find the chunk URL from any event results page and extract the hash.

get_server_action_hash <- function(sample_slug = "ifsc-european-cup-munich-2025") {
  results_url <- paste0(WC_BASE, "/events/", sample_slug, "/results/index")
  body <- wc_get(results_url)

  # Find all _next/static/chunks/*.js URLs referenced in the page
  chunk_urls <- stringr::str_extract_all(
    body,
    '/_next/static/chunks/[0-9a-f-]+\\.js'
  )[[1L]] |> unique()

  for (rel_url in chunk_urls) {
    chunk_body <- wc_get(paste0(WC_BASE, rel_url))
    # Pattern: createServerReference("HASH",arg,arg,arg,"getEventDcatResult")
    m <- stringr::str_match(
      chunk_body,
      'createServerReference[^"]*"([0-9a-f]{20,})"[^"]*"getEventDcatResult"'
    )
    if (!is.na(m[1L, 2L])) {
      message("  Hash found in chunk: ", rel_url)
      return(m[1L, 2L])
    }
  }
  stop("Could not locate getEventDcatResult Server Action hash in any loaded chunk.")
}

# ── Step 2: Collect boulder event slugs from the IFSC data API ───────────────
# dapi ordering is non-chronological (recent events first, then 2013, then
# 1990s–2012 in order, then 2016–2023 at the end). A per-season scan with
# early-stopping misses most years. We scan all ~1355 items once instead.
#
# Discipline detection:
#   - Recent events (2023+): have explicit "boulder"/"lead"/"speed" tags.
#   - Older events: tags only encode organiser/region/age. Discipline is encoded
#     in the slug itself as dash-separated single letters before the location:
#     "ifsc-climbing-world-cup-b-meiringen-sui-2022"  → b = boulder
#     "ifsc-climbing-world-cup-b-s-slc-usa-2022"      → b+s, has boulder
#     "ifsc-climbing-world-cup-l-s-edinburgh-gbr-2022"→ l+s, no boulder

get_all_boulder_slugs <- function(seasons) {
  season_chrs <- as.character(as.integer(seasons))
  slugs <- character(0)
  skip  <- 0L
  seen  <- character(0)

  repeat {
    body <- tryCatch(
      httr2::request(paste0(DAPI_BASE, "/events")) |>
        httr2::req_url_query(`$skip` = as.character(skip), `$limit` = "100") |>
        httr2::req_timeout(20) |>
        httr2::req_error(is_error = \(r) FALSE) |>
        httr2::req_perform() |>
        httr2::resp_body_string(),
      error = \(e) NULL
    )
    if (is.null(body)) break
    data <- tryCatch(jsonlite::fromJSON(body, simplifyVector = FALSE), error = \(e) NULL)
    if (is.null(data) || length(data$items) == 0L) break

    batch_slugs <- purrr::map_chr(data$items, "slug")
    # Guard against the API looping (shouldn't happen but cheap to check)
    if (length(intersect(batch_slugs, seen)) > length(batch_slugs) * 0.5) break
    seen <- c(seen, batch_slugs)

    for (item in data$items) {
      slug     <- item$slug %||% ""
      slug_yr  <- stringr::str_extract(slug, "[0-9]{4}$")
      if (is.na(slug_yr) || !slug_yr %in% season_chrs) next

      tag_slugs       <- purrr::map_chr(item$tags %||% list(), "slug")
      discipline_tags <- intersect(tag_slugs, c("boulder", "lead", "speed", "combined"))

      include <- if (length(discipline_tags) > 0L) {
        "boulder" %in% discipline_tags
      } else {
        # No discipline tags: use slug-name heuristic for old-style events.
        # If the slug encodes discipline letters (b/l/s) and b is not among
        # them, it's a lead/speed-only event — skip. Otherwise include.
        parts   <- strsplit(slug, "-", fixed = TRUE)[[1L]]
        in_disc <- parts %in% c("b", "l", "s")
        if (any(in_disc)) "b" %in% parts[in_disc] else TRUE
      }
      if (include) slugs <- c(slugs, slug)
    }

    skip <- skip + length(data$items)
    Sys.sleep(0.2)
  }
  unique(slugs)
}

# ── Step 3: Extract eventId + navigationItems from a results page ─────────────

get_event_meta <- function(event_slug) {
  url  <- paste0(WC_BASE, "/events/", event_slug, "/results/index")
  raw  <- wc_get(url)
  # The RSC payload encodes JSON as a JS string with escaped quotes (\")
  body <- gsub('\\\\"', '"', raw)

  id_m <- stringr::str_match(body, '"eventId":"(\\d+)"')
  if (is.na(id_m[1L, 2L])) return(NULL)
  event_id <- as.integer(id_m[1L, 2L])

  # navigationItems value is a one-level-nested JSON object: {"id":{...},...}
  nav_m <- stringr::str_match(
    body,
    '"navigationItems":(\\{(?:[^{}]|\\{[^{}]*\\})*\\})'
  )
  if (is.na(nav_m[1L, 2L])) return(NULL)
  nav_items <- tryCatch(jsonlite::fromJSON(nav_m[1L, 2L]), error = \(e) NULL)
  if (is.null(nav_items)) return(NULL)

  # Event date: appears as adjacent <span>dd-dd</span><span>Month YYYY</span>
  date_m <- stringr::str_match(
    body,
    '>(\\d{2}-\\d{2})</span><span[^>]+>([A-Z][a-z]+ \\d{4})<'
  )
  event_date <- if (!is.na(date_m[1L, 1L])) {
    paste(date_m[1L, 2L], date_m[1L, 3L])
  } else NA_character_

  list(
    slug       = event_slug,
    event_id   = event_id,
    nav_items  = nav_items,
    event_date = event_date
  )
}

# ── Step 4: Call the Server Action ────────────────────────────────────────────

fetch_dcat_results <- function(event_slug, event_id, nav_id, action_hash) {
  url <- paste0(WC_BASE, "/events/", event_slug, "/results/index")
  payload <- paste0(
    '[{"event_id":', as.integer(event_id),
    ',"id":', as.integer(nav_id), '}]'
  )

  resp <- httr2::request(url) |>
    httr2::req_method("POST") |>
    httr2::req_headers(
      "Next-Action"  = action_hash,
      "Content-Type" = "text/plain;charset=UTF-8",
      "Accept"       = "text/x-component"
    ) |>
    httr2::req_body_raw(payload) |>
    httr2::req_timeout(30) |>
    httr2::req_error(is_error = \(r) FALSE) |>
    httr2::req_perform()

  if (httr2::resp_status(resp) != 200L) return(NULL)

  raw  <- httr2::resp_body_string(resp)
  json <- rsc_line(raw, "1:")
  if (is.null(json)) return(NULL)

  tryCatch(
    jsonlite::fromJSON(json, simplifyVector = FALSE)$data,
    error = \(e) NULL
  )
}

# ── Step 5: Parse one dcat result into a tidy data frame ─────────────────────

# Format a single boulder ascent as a short string: "T1z1", "z2", or "0".
format_ascent <- function(a) {
  top     <- isTRUE(a$top)
  zone    <- isTRUE(a$zone)
  t_tries <- a$top_tries  %||% NA_integer_
  z_tries <- a$zone_tries %||% NA_integer_
  if (top)       paste0("T", t_tries, "z", z_tries)
  else if (zone) paste0("z", z_tries)
  else           "0"
}

parse_dcat_result <- function(data, event_slug, event_date) {
  if (is.null(data) || length(data$ranking) == 0L) return(NULL)

  event_name <- data$event %||% NA_character_
  # Extract Men/Women from dcat string (e.g. "BOULDER Men")
  category_from_dcat <- stringr::str_extract(data$dcat %||% "", "Men|Women") %||% NA_character_

  # Build look-up from category_round_id to round name and route names
  round_lu_list <- purrr::map(data$category_rounds, function(cr) {
    list(
      id     = as.character(cr$category_round_id),
      name   = cr$name,
      routes = purrr::map_chr(cr$routes %||% list(), "name")
    )
  })
  round_lu <- purrr::set_names(
    round_lu_list,
    purrr::map_chr(round_lu_list, function(x) x$id)
  )

  purrr::map(data$ranking, function(athlete) {
    purrr::map(athlete$rounds %||% list(), function(rnd) {
      cr_id      <- as.character(rnd$category_round_id %||% "")
      round_name <- rnd$round_name %||% round_lu[[cr_id]]$name %||% NA_character_
      # Normalize round name capitalisation/hyphenation
      round_name <- dplyr::case_when(
        grepl("semi.?final", round_name, ignore.case = TRUE) ~ "Semi-Final",
        grepl("qual",        round_name, ignore.case = TRUE) ~ "Qualification",
        grepl("final",       round_name, ignore.case = TRUE) ~ "Final",
        TRUE ~ round_name
      )

      ascents <- if (is.list(rnd$ascents)) rnd$ascents else list()
      boulder_scores <- purrr::map_chr(ascents, format_ascent)

      base <- tibble::tibble(
        event_name   = event_name,
        event_date   = event_date,
        round        = round_name,
        category     = category_from_dcat,
        group        = NA_integer_,
        rank         = as.integer(rnd$rank %||% athlete$rank %||% NA_integer_),
        athlete_name = paste(
          stringr::str_to_title(tolower(athlete$firstname %||% "")),
          toupper(athlete$lastname %||% "")
        ) |> stringr::str_trim(),
        original_score = rnd$score %||% NA_character_
      )

      if (length(boulder_scores) > 0L) {
        names(boulder_scores) <- paste0("b", seq_along(boulder_scores))
        dplyr::bind_cols(base, tibble::as_tibble(as.list(boulder_scores)))
      } else {
        base
      }
    }) |> dplyr::bind_rows()
  }) |> dplyr::bind_rows()
}

# ── Main orchestration ────────────────────────────────────────────────────────

scrape_boulder_results <- function(seasons = as.integer(format(Sys.Date(), "%Y")):2019) {
  message("Detecting Server Action hash...")
  action_hash <- get_server_action_hash()
  message("Hash: ", action_hash)

  message("Scanning IFSC data API for boulder event slugs (seasons ",
          paste(range(seasons), collapse = "-"), ")...")
  all_slugs <- get_all_boulder_slugs(seasons)
  message("  Found ", length(all_slugs), " candidate slugs")

  message("Processing ", length(all_slugs), " total candidate events...")

  purrr::map(all_slugs, function(slug) {
    message("  ", slug)
    meta <- tryCatch(get_event_meta(slug), error = \(e) {
      message("    META ERROR: ", conditionMessage(e)); NULL
    })
    if (is.null(meta)) return(NULL)

    boulder_ids <- names(meta$nav_items)[purrr::map_lgl(meta$nav_items, \(x) {
      isTRUE(tolower(x[["discipline"]] %||% "") == "boulder")
    })]

    if (length(boulder_ids) == 0L) {
      message("    No boulder categories – skipping")
      return(NULL)
    }

    purrr::map(boulder_ids, function(nav_id) {
      Sys.sleep(0.3)
      dcat <- tryCatch(
        fetch_dcat_results(slug, meta$event_id, nav_id, action_hash),
        error = \(e) { message("    FETCH ERROR: ", conditionMessage(e)); NULL }
      )
      parse_dcat_result(dcat, slug, meta$event_date)
    }) |>
      dplyr::bind_rows()
  }, .progress = TRUE) |>
    dplyr::bind_rows() |>
    dplyr::mutate(
      'start_date' = {
        .data$event_date |>
          stringr::str_remove_all('-\\d{1,2}') |>
          lubridate::parse_date_time(orders = 'd B Y') |>
          lubridate::as_date()
      },
      dplyr::across(
        tidyselect::matches('^b[1-6]$'),
        score_numeric,
        .names = '{.col}_original_score'
      ),
      'total_original_score' = rowSums(
        dplyr::across(tidyselect::matches('b[1-6]_original_score')),
        na.rm = TRUE
      )
    ) |>
    dplyr::mutate(
      'original_rank' = boulder_rank(
        dplyr::pick(tidyselect::matches('^b[1-6]$')),
        scores = original_score
      ),
      'points_rank' = dplyr::min_rank(dplyr::desc(total_original_score)),
      .by = c('event_name', 'round', 'category', 'group')
    )
}

# ── Entry point (only runs when script is executed directly, not sourced) ─────

if (sys.nframe() == 0L) {
  results <- scrape_boulder_results()
  if (nrow(results) > 0L) {
    readr::write_csv(results, "boulder_results.csv")
    message("Saved ", nrow(results), " rows to boulder_results.csv")
    con <- DBI::dbConnect(duckdb::duckdb(), dbdir = "data.duckdb")
    DBI::dbWriteTable(con, "boulder_results", results, overwrite = TRUE)
    DBI::dbDisconnect(con)
    message("Also wrote to data.duckdb")
  } else {
    message("No results found.")
  }
}

