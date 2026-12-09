# One incremental refresh; run from the repository root.
source("R/market_data.R")
source("R/abs_release_calendar.R")

utc_stamp <- function(t) format(t, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

fetch_snapshot <- function() {
  fixture <- Sys.getenv("CASH_RATE_FIXTURE")
  if (nzchar(fixture)) return(paste(readLines(fixture, warn = FALSE), collapse = "\n"))
  for (attempt in 1:3) {
    result <- tryCatch({
      handle <- curl::new_handle(connecttimeout = 8, timeout = 20,
                                 httpheader = c("Cache-Control" = "no-cache"))
      response <- curl::curl_fetch_memory(asx_futures_url, handle = handle)
      if (response$status_code != 200L) stop("ASX HTTP ", response$status_code)
      rawToChar(response$content)
    }, error = identity)
    if (!inherits(result, "error")) return(result)
    if (attempt == 3L) stop(result)
    Sys.sleep(2)
  }
}

refresh_once <- function(fetch = fetch_snapshot, clock = Sys.time,
                         heartbeat_seconds = 3600) {
  raw <- fetch()
  checked <- clock()
  local_time <- lubridate::with_tz(checked, "Australia/Melbourne")
  incoming <- parse_asx_futures(raw, scrape_time = local_time)
  clean <- clean_scrape_data(incoming)
  checked_rate <- clean[is.finite(clean$cash_rate), , drop = FALSE]
  if (nrow(checked_rate) < 2L || anyDuplicated(checked_rate$date) ||
      !"symbol" %in% names(clean) || anyNA(clean$symbol)) {
    stop("ASX response did not contain a valid futures curve")
  }

  rds <- "combined_data/all_data.Rds"
  feed <- "docs/data/cash-rate-latest.json"
  health <- "docs/data/cash-rate-health.json"
  history <- readRDS(rds)
  latest <- max(history$scrape_time, na.rm = TRUE)
  last <- history[which(history$scrape_time == latest), , drop = FALSE]
  changed <- !identical(market_signature(clean), market_signature(last))
  if (changed) {
    snapshot <- scrape_file_path(local_time)
    if (file.exists(snapshot)) stop("A snapshot already exists for this minute; retry later")
    # Read only the new CSV through the same normalisation used by the archive.
    write_csv(incoming, snapshot)
    update <- append_scrape_files(history, snapshot)
    saveRDS(update$all_data, rds)
    append_cash_rate_csv(update$all_data, update$new_rows)
    write_market_feed(incoming, feed)
  } else if (!file.exists(feed)) {
    write_market_feed(last, feed)
  }
  quote <- jsonlite::read_json(feed, simplifyVector = TRUE)
  previous <- if (file.exists(health)) tryCatch(
    jsonlite::read_json(health, simplifyVector = TRUE), error = function(e) NULL
  ) else NULL
  previous_check <- if (is.null(previous$checkedAt)) NA_real_ else
    as.numeric(as.POSIXct(previous$checkedAt, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  if (changed || is.na(previous_check) || as.numeric(checked) - previous_check >= heartbeat_seconds) {
    jsonlite::write_json(list(schemaVersion = 1L, checkedAt = utc_stamp(checked),
                              quoteObservedAt = quote$scrapedAt, quoteDate = quote$quoteDate,
                              marketChanged = changed),
                         health, auto_unbox = TRUE, pretty = TRUE)
  }
  cat("ASX checked at ", utc_stamp(checked), "; last stored quote ",
      quote$scrapedAt, "; market ", if (changed) "changed" else "unchanged", "\n", sep = "")
  invisible(list(changed = changed, checked = checked))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  if ("--scheduled" %in% args) {
    now <- Sys.time()
    day <- melbourne_date(now)
    hhmm <- format(now, "%H:%M", tz = "Australia/Melbourne")
    if (hhmm >= "10:40" && hhmm <= "11:45" && nrow(abs_releases_on(day, load_abs_calendar()))) {
      message("ABS rapid-update window: leaving publication to the release workflow.")
      quit(status = 0)
    }
  }
  refresh_once()
}
