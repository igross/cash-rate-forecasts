# Read-only fixture test: never touches tracked data or the network.
source("R/refresh_once.R")
old <- getwd()
sandbox <- tempfile("fixture-")
dir.create(sandbox)
tryCatch({
  setwd(sandbox)
  for (d in c("combined_data", "docs/data", "daily_data")) dir.create(d, recursive = TRUE)
  base <- as.POSIXct("2026-12-08 07:30:00", tz = "UTC")
  payload <- function(price) jsonlite::toJSON(list(data = list(items = data.frame(
    dateExpiry = c("2026-12-28", "2027-01-29"),
    datePreviousSettlement = rep("2026-12-08", 2),
    dateLastTrade = rep("2026-12-08", 2), priceLastTrade = c(price, 96),
    pricePreviousSettlement = c(95, 96), symbol = c("IBZ2026", "IBF2027")
  ))), auto_unbox = TRUE)
  first <- parse_asx_futures(payload(95), scrape_time = base)
  filename <- scrape_file_path(lubridate::with_tz(base, "Australia/Melbourne"))
  write_csv(first, filename)
  history <- rebuild_all_data(filename)
  saveRDS(history, "combined_data/all_data.Rds")
  write_csv(history, "combined_data/cash_rate.csv")
  write_market_feed(first)
  original <- readLines("docs/data/cash-rate-latest.json")
  fail <- try(refresh_once(fetch = function() '{"data":{"items":[]}}'), silent = TRUE)
  stopifnot(inherits(fail, "try-error"), !file.exists("docs/data/cash-rate-health.json"))
  unchanged <- refresh_once(function() payload(95), function() base + 600)
  stopifnot(!unchanged$changed, length(list.files("daily_data")) == 1L,
            identical(original, readLines("docs/data/cash-rate-latest.json")))
  health <- readLines("docs/data/cash-rate-health.json")
  refresh_once(function() payload(95), function() base + 1200)
  stopifnot(identical(health, readLines("docs/data/cash-rate-health.json")))
  refresh_once(function() payload(95), function() base + 4200)
  stopifnot(!identical(health, readLines("docs/data/cash-rate-health.json")))
  changed <- refresh_once(function() payload(95.25), function() base + 4800)
  updated <- readRDS("combined_data/all_data.Rds")
  stopifnot(changed$changed, length(list.files("daily_data")) == 2L,
            nrow(updated) == 4L,
            identical(updated, rebuild_all_data(sort(list.files("daily_data", full.names = TRUE)))),
            nrow(read_csv("combined_data/cash_rate.csv", show_col_types = FALSE)) == 4L)
  status <- jsonlite::read_json("docs/data/cash-rate-health.json")
  stopifnot(status$marketChanged, status$checkedAt == utc_stamp(base + 4800),
            status$quoteObservedAt == utc_stamp(base + 4800))
  cat("PASS: malformed, unchanged, heartbeat, changed and archive parity\n")
}, finally = {
  setwd(old)
  unlink(sandbox, recursive = TRUE)
})
