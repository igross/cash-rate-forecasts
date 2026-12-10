# ==============================================================================
# RBA CASH RATE PROBABILITY ANALYSIS
# ==============================================================================
# Purpose: Analyze and visualize RBA cash rate futures data to calculate
#          probabilities of different rate outcomes for upcoming meetings
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. SETUP & LIBRARY LOADING
# ------------------------------------------------------------------------------

suppressPackageStartupMessages({
  library(dplyr)
  library(lubridate)
  library(purrr)
  library(tibble)
  library(ggplot2)
  library(tidyr)
  library(plotly)
  library(readrba)   # For RBA data access
  library(scales)
  library(glue)
})

# ------------------------------------------------------------------------------
# 2. DATA LOADING & CONFIGURATION
# ------------------------------------------------------------------------------

# Rapid ABS-release mode: R/rapid_update.R evaluates this script with a
# `rapid_ctx` list holding inputs already loaded in a warm R session (dataset,
# cached RMSE table, validated policy state, RBA history) and a staging output
# directory. Only the next-meeting line charts are produced in that mode; the
# per-meeting probability bar charts, dated archive copies and summary RDS are
# left to the regular full pipeline. Without `rapid_ctx` nothing changes.
rapid_ctx <- get0("rapid_ctx", ifnotfound = NULL)
rapid_mode <- !is.null(rapid_ctx)
out_path <- function(...) if (rapid_mode) file.path(rapid_ctx$out_dir, ...) else file.path(...)

# Load cash rate futures data (columns: date, cash_rate, scrape_time)
cash_rate <- if (rapid_mode) rapid_ctx$cash_rate else readRDS("combined_data/all_data.Rds")

# Load RMSE lookup table (days_to_meeting → forecast error); cached, never
# recalculated here (R/rmse.R recalculates it in the regular pipeline).
if (rapid_mode) rmse_days <- rapid_ctx$rmse_days else load("combined_data/rmse_new.RData")

print(head(rmse_days$finalrmse, 30))

# Configuration parameters
spread <- 0.00  # Spread adjustment for cash rate
if (!rapid_mode) source("R/rba_policy_state.R")
policy_state <- if (rapid_mode) rapid_ctx$policy_state else rba_policy_state()

# Apply spread adjustment
cash_rate$cash_rate <- cash_rate$cash_rate + spread

# Create output directory structure
if (!dir.exists("docs/meetings")) dir.create("docs/meetings", recursive = TRUE)



# ------------------------------------------------------------------------------
# 3. HELPER FUNCTIONS
# ------------------------------------------------------------------------------

# Linear blend weight: transitions from discrete (0) to probabilistic (1)
# over the last 30 days before a meeting
blend_weight <- function(days_to_meeting) {
  pmax(0, pmin(1, 1 - days_to_meeting / 30))
}

# ------------------------------------------------------------------------------
# 4. DEFINE RBA MEETING SCHEDULE
# ------------------------------------------------------------------------------

meeting_schedule <- tibble(
  meeting_date = as.Date(c(
    "2025-02-18", "2025-04-01", "2025-05-20", "2025-07-08",
    "2025-08-12", "2025-09-30", "2025-11-04", "2025-12-09",
    "2026-02-03", "2026-03-17", "2026-05-05", "2026-06-16",
    "2026-08-11", "2026-09-29", "2026-11-03", "2026-12-08",
    "2027-02-09", "2027-03-23", "2027-05-04", "2027-06-22",
    "2027-08-10", "2027-09-28", "2027-11-02", "2027-12-14"
  ))
) %>% 
  mutate(
    # Determine futures contract expiry month
    # If meeting is in last 1-2 days of month, contract expires next month
    expiry = if_else(
      day(meeting_date) >= days_in_month(meeting_date) - 1,
      ceiling_date(meeting_date, "month"),
      floor_date(meeting_date, "month")
    )
  ) %>% 
  select(expiry, meeting_date)

now_melb <- now(tzone = "Australia/Melbourne")
today_melb <- as.Date(now_melb, tz = "Australia/Melbourne")
cutoff <- ymd_hm(paste0(today_melb, " 14:30"), tz = "Australia/Melbourne")

next_meeting <- as.Date(policy_state$nextMeeting)

print(paste("Next meeting:", next_meeting))

# ------------------------------------------------------------------------------
# 5. DEFINE ABS DATA RELEASE SCHEDULE
# ------------------------------------------------------------------------------

abs_releases <- tribble(
  ~dataset, ~datetime,
  
  # CPI (quarterly releases at 11:30 AM AEST)
  "CPI", ymd_hm("2025-01-29 11:30", tz = "Australia/Melbourne"),
  "CPI", ymd_hm("2025-04-30 11:30", tz = "Australia/Melbourne"),
  "CPI", ymd_hm("2025-07-30 11:30", tz = "Australia/Melbourne"),
  "CPI", ymd_hm("2025-10-29 11:30", tz = "Australia/Melbourne"),

  
  # CPI (monthly releases)
  "CPI Indicator", ymd_hm("2025-01-29 11:30", tz = "Australia/Melbourne"),
  "CPI Indicator", ymd_hm("2025-02-26 11:30", tz = "Australia/Melbourne"),
  "CPI Indicator", ymd_hm("2025-03-26 11:30", tz = "Australia/Melbourne"),
  "CPI Indicator", ymd_hm("2025-04-30 11:30", tz = "Australia/Melbourne"),
  "CPI Indicator", ymd_hm("2025-05-28 11:30", tz = "Australia/Melbourne"),
  "CPI Indicator", ymd_hm("2025-06-25 11:30", tz = "Australia/Melbourne"),
  "CPI Indicator", ymd_hm("2025-07-30 11:30", tz = "Australia/Melbourne"),
  "CPI Indicator", ymd_hm("2025-08-27 11:30", tz = "Australia/Melbourne"),
  "CPI Indicator", ymd_hm("2025-09-24 11:30", tz = "Australia/Melbourne"),
  
"CPI", ymd_hm("2025-11-26 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-01-07 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-01-28 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-02-25 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-03-25 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-04-29 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-05-27 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-06-24 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-07-29 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-08-26 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-09-30 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-10-28 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2026-11-25 11:30", tz = "Australia/Melbourne"),
"CPI", ymd_hm("2027-01-06 11:30", tz = "Australia/Melbourne"),
  
  # WPI (quarterly releases)
  "WPI", ymd_hm("2025-02-19 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2025-05-14 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2025-08-13 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2025-11-19 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2026-02-18 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2026-05-13 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2026-08-12 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2026-11-18 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2027-02-23 11:30", tz = "Australia/Melbourne"),
  
  # National Accounts (quarterly releases)
  "National Accounts", ymd_hm("2025-03-05 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2025-06-04 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2025-09-03 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2025-12-03 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2026-03-04 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2026-06-03 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2026-09-02 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2026-12-02 11:30", tz = "Australia/Melbourne"),
  
  # Labour Force (monthly releases)
  "Labour Force", ymd_hm("2025-01-16 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-02-20 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-03-20 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-04-17 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-05-15 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-06-19 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-07-17 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-08-14 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-09-18 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-10-16 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-11-13 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2025-12-11 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-01-22 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-02-19 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-03-19 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-05-21 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-06-25 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-07-23 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-08-20 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-09-24 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-10-15 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-11-19 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2026-12-17 11:30", tz = "Australia/Melbourne"),
  # Upcoming releases verified on ABS product calendars (25 November 2026).
  "CPI", ymd_hm("2027-01-27 11:30", tz = "Australia/Melbourne"),
  "CPI", ymd_hm("2027-02-24 11:30", tz = "Australia/Melbourne"),
  "CPI", ymd_hm("2027-03-24 11:30", tz = "Australia/Melbourne"),
  "CPI", ymd_hm("2027-04-28 11:30", tz = "Australia/Melbourne"),
  "CPI", ymd_hm("2027-05-26 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2027-05-19 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2027-08-18 11:30", tz = "Australia/Melbourne"),
  "WPI", ymd_hm("2027-11-17 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2027-03-03 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2027-06-02 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2027-09-01 11:30", tz = "Australia/Melbourne"),
  "National Accounts", ymd_hm("2027-12-01 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2027-01-21 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2027-02-18 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2027-03-25 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2027-04-15 11:30", tz = "Australia/Melbourne"),
  "Labour Force", ymd_hm("2027-05-20 11:30", tz = "Australia/Melbourne"),
  "Household Spending", ymd_hm("2026-11-30 11:30", tz = "Australia/Melbourne"),
  "Household Spending", ymd_hm("2027-01-12 11:30", tz = "Australia/Melbourne"),
  "Household Spending", ymd_hm("2027-02-09 11:30", tz = "Australia/Melbourne"),
  "Household Spending", ymd_hm("2027-02-26 11:30", tz = "Australia/Melbourne"),
  "Household Spending", ymd_hm("2027-03-31 11:30", tz = "Australia/Melbourne"),
  "Household Spending", ymd_hm("2027-05-06 11:30", tz = "Australia/Melbourne")
)

# ------------------------------------------------------------------------------
# 6. DETERMINE CURRENT RATE & MEETING CONTEXT
# ------------------------------------------------------------------------------

# Find the most recent past meeting
last_meeting <- max(meeting_schedule$meeting_date[
  meeting_schedule$meeting_date <= Sys.Date()
])

# Use the announced target immediately; retain workbook rates only for history.
initial_rt <- current_rate <- policy_state$rate
rba_historical <- if (rapid_mode) rapid_ctx$rba_historical else read_rba(series_id = "FIRMMCRTD")
message("Announced cash-rate target: ", current_rate, "; next decision: ", next_meeting)

# ------------------------------------------------------------------------------
# 7. FILTER SCRAPES BASED ON TIME CUTOFF
# ------------------------------------------------------------------------------

# Use Melbourne midnight at the previous meeting, including today's snapshots
# immediately after rollover. Date-to-POSIXct comparisons otherwise use UTC.
previous_meeting <- max(meeting_schedule$meeting_date[meeting_schedule$meeting_date < next_meeting])
window_start <- as.POSIXct(paste(previous_meeting, "00:00:00"), tz = "Australia/Melbourne")
all_times <- sort(unique(cash_rate$scrape_time[!is.na(cash_rate$scrape_time)]))
scrapes <- all_times[all_times >= window_start]
# A refresh just after rollover may precede the first new scrape. Retain the
# latest observed snapshot rather than drawing an empty chart or inventing data.
if (!length(scrapes) && length(all_times)) scrapes <- tail(all_times, 1)
if (!length(scrapes)) stop("No cash-rate snapshots available.")

print("Latest scrapes:")
print(tail(scrapes))

# ------------------------------------------------------------------------------
# 8. CALCULATE IMPLIED MEAN RATES FOR EACH SCRAPE × MEETING
# ------------------------------------------------------------------------------

# For each scrape time, calculate the implied rate for each future meeting
all_list <- map(scrapes, function(scr) {
  
  scr_date <- as.Date(scr, tz = "Australia/Sydney")
  snapshot_rate <- rba_rate_at_snapshot(scr, policy_state, rba_historical)
  
  # Get the most recent futures price for each contract expiry at this scrape
  df_rates <- cash_rate %>% 
    filter(scrape_time == scr) %>%
    select(
      expiry = date,
      forecast_rate = cash_rate,
      scrape_time
    )
  
  # Join futures prices to meeting schedule
  df <- meeting_schedule %>%
    distinct(expiry, meeting_date) %>%
    mutate(scrape_time = scr) %>%
    left_join(df_rates, by = "expiry") %>%
    arrange(expiry)
  
  # Remove contracts with no price data yet
  df <- df %>% filter(!is.na(forecast_rate), as.POSIXct(paste(meeting_date, "14:30:00"), tz = "Australia/Sydney") > scr)
  if (nrow(df) == 0) return(NULL)
  
  # Calculate implied rates iteratively
  prev_implied <- NA_real_
  out <- vector("list", nrow(df))
  
  for (i in seq_len(nrow(df))) {
    row <- df[i, ]
    
    # Starting rate is either initial rate or previous meeting's implied rate
    rt_in <- if (is.na(prev_implied)) snapshot_rate else prev_implied
    
    # Calculate implied rate for this meeting
    # If meeting is before contract expiry, use contract rate directly
    # Otherwise, decompose the weighted average
    r_tp1 <- if (row$meeting_date < row$expiry) {
      row$forecast_rate
    } else {
      # Days before meeting / total days in month
      nb <- (day(row$meeting_date) - 1) / days_in_month(row$expiry)
      na <- 1 - nb
      # Solve for rate after meeting: (contract_rate - rt_in * nb) / na
      (row$forecast_rate - rt_in * nb) / na
    }
    
    out[[i]] <- tibble(
      scrape_time = scr,
      meeting_date = row$meeting_date,
      implied_mean = r_tp1,
      days_to_meeting = as.integer(row$meeting_date - scr_date),
      previous_rate = rt_in
    )
    
    prev_implied <- r_tp1
  }
  
  bind_rows(out)
})

# Combine all scrapes and add forecast uncertainty (RMSE)
all_estimates <- all_list %>%
  compact() %>%
  bind_rows() %>%
  filter(days_to_meeting >= 0) %>%
  left_join(rmse_days, by = "days_to_meeting") %>%
  rename(stdev = finalrmse)

# Handle missing or invalid standard deviations
max_rmse <- suppressWarnings(max(rmse_days$finalrmse, na.rm = TRUE))
if (!is.finite(max_rmse)) {
  stop("No finite RMSE values found in rmse_days$finalrmse")
}

bad_sd <- !is.finite(all_estimates$stdev) | 
          is.na(all_estimates$stdev) | 
          all_estimates$stdev <= 0
n_bad <- sum(bad_sd, na.rm = TRUE)

if (n_bad > 0) {
  message(sprintf(
    "Replacing %d missing/invalid stdev(s) with max RMSE = %.4f",
    n_bad, max_rmse
  ))
  all_estimates$stdev[bad_sd] <- max_rmse
}

# Display sample of estimates
all_estimates %>% filter(meeting_date == next_meeting) %>% tail(100) %>% print(n = Inf, width = Inf)

# ------------------------------------------------------------------------------
# 9. CALCULATE PROBABILITIES FOR EACH RATE BUCKET
# ------------------------------------------------------------------------------

# Define rate buckets (0.10% to 6.10% in 0.25% increments)
bucket_centers <- seq(0.10, 6.10, by = 0.25)
half_width <- 0.125  # Each bucket spans ±0.125% around center

# Find the bucket closest to current rate (for "no change")
current_center <- bucket_centers[which.min(abs(bucket_centers - current_rate))]

# Calculate probabilities for each estimate × bucket combination
bucket_list <- vector("list", nrow(all_estimates))

for (i in seq_len(nrow(all_estimates))) {
  mu_i <- all_estimates$implied_mean[i]
  sigma_i <- all_estimates$stdev[i]
  d_i <- all_estimates$days_to_meeting[i]
  
  # METHOD 1: Probabilistic (uses normal distribution)
  p_vec <- sapply(bucket_centers, function(b) {
    lower <- b - half_width
    upper <- b + half_width
    pnorm(upper, mean = mu_i, sd = sigma_i) - 
      pnorm(lower, mean = mu_i, sd = sigma_i)
  })
  p_vec[p_vec < 0] <- 0
  p_vec[p_vec < 0.01] <- 0  # Remove noise
  p_vec <- p_vec / sum(p_vec)  # Normalize
  
  # METHOD 2: Linear interpolation (for near-term precision)
  nearest <- order(abs(bucket_centers - mu_i))[1:2]
  b1 <- min(bucket_centers[nearest])
  b2 <- max(bucket_centers[nearest])
  w2 <- (mu_i - b1) / (b2 - b1)  # Interpolation weight
  
  l_vec <- numeric(length(bucket_centers))
  l_vec[bucket_centers == b1] <- 1 - w2
  l_vec[bucket_centers == b2] <- w2
  
  # BLEND: Linear method near meeting, probabilistic method far out
  blend <- blend_weight(d_i)
  v <- blend * l_vec + (1 - blend) * p_vec
  
  bucket_list[[i]] <- tibble(
    scrape_time = all_estimates$scrape_time[i],
    meeting_date = all_estimates$meeting_date[i],
    implied_mean = mu_i,
    stdev = sigma_i,
    days_to_meeting = d_i,
    bucket = bucket_centers,
    probability_linear = l_vec,
    probability_prob = p_vec,
    probability = v,
    # All move calculations are relative to the current interest rate
    diff = bucket_centers - current_rate,
    diff_s = sign(bucket_centers - current_rate) * 
             abs(bucket_centers - current_rate)^(1/4)  # For color scaling
  )
}

all_estimates_buckets <- bind_rows(bucket_list)

# ------------------------------------------------------------------------------
# 10. CREATE BAR CHARTS FOR EACH FUTURE MEETING
# ------------------------------------------------------------------------------

# Identify future meetings and latest scrape
future_meetings <- meeting_schedule$meeting_date[
  meeting_schedule$meeting_date > Sys.Date()
]
latest_scrape <- max(all_estimates_buckets$scrape_time)

print(paste("Latest scrape:", latest_scrape))

# Generate a bar chart for each upcoming meeting (skipped in rapid mode)
for (mt in if (rapid_mode) character() else as.character(future_meetings)) {
  
  # Filter data for this specific meeting and latest scrape
  bar_df <- all_estimates_buckets %>%
    filter(
      scrape_time == latest_scrape,
      meeting_date == mt
    )
  
  # Create bar chart with color gradient (blue=cut, gray=hold, red=hike)
  p <- ggplot(bar_df, aes(x = factor(bucket), y = probability, fill = diff_s)) +
    geom_col(show.legend = FALSE) +
    scale_y_continuous(labels = percent_format(accuracy = 1)) +
    scale_fill_gradient2(
      midpoint = 0,
      low = "#0022FF",      # Blue for cuts
      mid = "#B3B3B3",      # Gray for no change
      high = "#FF2200",     # Red for hikes
      limits = range(bar_df$diff_s, na.rm = TRUE)
    ) +
    labs(
      title = paste("Cash Rate Outcome Probabilities —", 
                   format(as.Date(mt), "%d %B %Y")),
      subtitle = paste(
        "As of", 
        format(
          with_tz(as.POSIXct(latest_scrape),
                 tzone = "Australia/Sydney"),
          "%d %B %Y, %I:%M %p AEST"
        )
      ),
      x = "Target Rate (%)",
      y = "Probability (%)"
    ) +
    theme_bw() +
    theme(axis.text.x = element_text(angle = 45, hjust = 1))
  
  meeting_plot_dir <- file.path("docs", "plots", "meeting_probabilities")
  if (!dir.exists(meeting_plot_dir)) {
    dir.create(meeting_plot_dir, recursive = TRUE)
  }

  # Save chart
  ggsave(
    filename = file.path(
      meeting_plot_dir,
      paste0("rate_probabilities_", gsub(" ", "_", mt), ".png")
    ),
    plot = p,
    width = 6,
    height = 4,
    dpi = 300,
    device = "png"
  )
}



# ------------------------------------------------------------------------------
# 12. PREPARE DATA FOR LINE CHART (TOP 3-4 OUTCOMES)
# ------------------------------------------------------------------------------

print(all_estimates_buckets %>% filter(meeting_date == next_meeting))

# First, create the move labels for ALL buckets
buckets_with_moves <- all_estimates_buckets %>%
  filter(meeting_date == next_meeting) %>%
  mutate(
    diff_center = bucket - current_center,
    move = case_when(
      near(diff_center, -0.75, tol = 0.01) ~ "-75 bp cut",
      near(diff_center, -0.50, tol = 0.01) ~ "-50 bp cut",
      near(diff_center, -0.25, tol = 0.01) ~ "-25 bp cut",
      near(diff_center, 0.00, tol = 0.01) ~ "No change",
      near(diff_center, 0.25, tol = 0.01) ~ "+25 bp hike",
      near(diff_center, 0.50, tol = 0.01) ~ "+50 bp hike",
      near(diff_center, 0.75, tol = 0.01) ~ "+75 bp hike",
      TRUE ~ sprintf("%+.0f bp", round(diff_center * 100))
    )
  ) %>%
  filter(!is.na(move))  # Remove any buckets that couldn't be labeled

# NOW identify the top 3-4 most probable outcomes (from labeled buckets only)
top3_buckets <- buckets_with_moves %>% 
  group_by(bucket, move) %>%
  summarise(probability = mean(probability, na.rm = TRUE), .groups = "drop") %>%
  slice_max(order_by = probability, n = 4, with_ties = FALSE) %>% 
  pull(bucket)

# Include all outcomes used by the linear comparison over the displayed history.
comparison_buckets <- buckets_with_moves %>%
  filter(probability_linear > 1e-10) %>%
  pull(bucket) %>% unique()
display_buckets <- union(top3_buckets, comparison_buckets)

# Retain every labelled bucket, including moves beyond +/-75 bp.
move_levels <- buckets_with_moves %>%
  distinct(diff_center, move) %>%
  arrange(diff_center) %>%
  pull(move) %>%
  unique()

# Filter to top outcomes
top3_df <- buckets_with_moves %>%
  filter(bucket %in% display_buckets) %>%
  mutate(
    move = factor(
      move,
      levels = move_levels
    )
  ) %>%
  arrange(move, scrape_time) %>%
  select(-diff_center)

# Verify we have data
if (nrow(top3_df) == 0) {
  stop("No valid data in top3_df. Check bucket matching logic.")
}

# Set x-axis limits for line chart
# Start at the meeting immediately before the upcoming meeting
previous_meeting <- meeting_schedule %>%
  filter(meeting_date < next_meeting) %>%
  slice_max(meeting_date, n = 1, with_ties = FALSE) %>%
  pull(meeting_date)

# Start at the first finite model observation, not the prior meeting window.
visible_times <- top3_df$scrape_time[
  !is.na(top3_df$scrape_time) &
    (is.finite(top3_df$probability) | is.finite(top3_df$probability_linear))
]
if (!length(visible_times)) stop("No finite probability observations to plot.")
start_xlim <- min(visible_times)
end_xlim <- as.POSIXct(paste(next_meeting, "18:00:00"), tz = "Australia/Melbourne")
cat("Line chart x-axis limits:", as.character(start_xlim), "to", as.character(end_xlim), "\n")

# ==============================================================================
# Save summary data instead of HTML
# ==============================================================================
# Get top 3 probabilities for latest scrape
top3_summary <- top3_df %>%
  filter(scrape_time == latest_scrape, bucket %in% top3_buckets) %>%
  group_by(move) %>%
  summarise(probability = mean(probability, na.rm = TRUE), .groups = "drop") %>%
  arrange(desc(probability)) %>%
  slice_head(n = 3)

# Create summary data object
rba_summary_data <- list(
  scrape_date = as.Date(latest_scrape, tz = "Australia/Melbourne"),
  next_meeting = next_meeting,
  top3_moves = top3_summary$move,
  top3_probabilities = top3_summary$probability
)

# Save as RDS file (regular pipeline only)
if (!rapid_mode) {
  saveRDS(rba_summary_data, "docs/rba_summary_data.rds")
  cat("\nProbability summary data saved to: docs/rba_summary_data.rds\n")
}


# ------------------------------------------------------------------------------
# 13. CREATE LINE CHART SHOWING PROBABILITY EVOLUTION
# ------------------------------------------------------------------------------

# Define colour palettes for moves and ABS releases
move_colors <- c(
  "-75 bp cut" = "#000080",
  "-50 bp cut" = "#004B8E",
  "-25 bp cut" = "#5FA4D4",
  "No change" = "#BFBFBF",
  "+25 bp hike" = "#E07C7C",
  "+50 bp hike" = "#B50000",
  "+75 bp hike" = "#800000"
)

# Preserve the familiar colours and extend the palette for larger moves.
extra_moves <- setdiff(move_levels, names(move_colors))
if (length(extra_moves)) {
  move_colors <- c(move_colors, setNames(
    grDevices::hcl.colors(length(extra_moves), palette = "Dark 3"), extra_moves
  ))
}
stopifnot(!anyNA(top3_df$move), all(as.character(top3_df$move) %in% names(move_colors)))

abs_colors <- c(
  "CPI" = "#FF6B6B",
  "CPI Indicator" = "#4ECDC4",
  "WPI" = "#45B7D1",
  "National Accounts" = "#FFA726",
  "Labour Force" = "#AB47BC",
  "Household Spending" = "#2E7D32"
)

combined_colors <- c(move_colors, abs_colors)

# Prepare data for alternate model comparison
top3_df_long <- top3_df %>%
  select(scrape_time, move, probability, probability_linear) %>%
  pivot_longer(
    cols = c(probability, probability_linear),
    names_to = "model",
    values_to = "probability_value"
  ) %>%
  drop_na(probability_value) %>%
  mutate(
    model = recode(
      model,
      probability = "Standard probability model",
      probability_linear = "Two-outcome linear model"
    ),
    model = factor(
      model,
      levels = c("Standard probability model", "Two-outcome linear model")
    )
  )


std_df <- top3_df_long %>%
  filter(model == "Standard probability model")

lin_df <- top3_df_long %>%
  filter(model == "Two-outcome linear model")


# Create static line plot
line <- ggplot(top3_df, aes(x = with_tz(scrape_time, "Australia/Melbourne"),
                            y = probability,
                            colour = move,
                            group = move)) +
  geom_line(aes(y = probability_linear), linewidth = 0.85,
            alpha = 0.45, linetype = "dashed") +
  geom_point(aes(y = probability_linear), size = 1, alpha = 0.45) +
  geom_line(linewidth = 1.2) +
  geom_point(size = 1.5) +
  scale_colour_manual(
    values = combined_colors,
    name = ""
  ) +
  scale_x_datetime(
    limits = c(start_xlim, end_xlim),
    date_breaks = "2 day",
    date_labels = "%d %b",
    expand = c(0, 0)
  ) +
  scale_y_continuous(
    limits = c(0, 1),
    labels = percent_format(accuracy = 1),
    expand = c(0, 0)
  ) +
  labs(
    title = glue("Cash-Rate Moves for the Next Meeting on {format(next_meeting, '%d %b %Y')}"),
    subtitle = glue("as of {format(as.Date(latest_scrape, tz = 'Australia/Melbourne'), '%d %b %Y')}"),
    x = "Forecast date",
    y = "Probability",
    caption = "Lighter dashed lines: two-outcome linear probabilities (no historical-error distribution)."
  ) +
  # Add vertical lines for ABS data releases
  geom_vline(
    data = abs_releases,
    aes(xintercept = datetime, colour = dataset),
    linetype = "dashed",
    alpha = 0.8
  ) +
  theme_bw() +
  theme(
    axis.text.x = element_text(angle = 45, hjust = 1, size = 9),
    axis.text.y = element_text(size = 12),
    axis.title.x = element_text(size = 14),
    axis.title.y = element_text(size = 14),
    legend.position = "right",
    legend.title = element_blank()
  )

line_plot_dir <- out_path("docs", "plots", "line_charts")
if (!dir.exists(line_plot_dir)) {
  dir.create(line_plot_dir, recursive = TRUE)
}

# Save static plot (two versions)
ggsave(file.path(line_plot_dir, "line.png"), line, width = 10, height = 5, dpi = 300)
# Dated per-meeting archive copy (regular pipeline only)
if (!rapid_mode) ggsave(
  file.path(
    line_plot_dir,
    glue("line_{format(next_meeting, '%d %b %Y')}.png")
  ), 
  line, 
  width = 10, 
  height = 5, 
  dpi = 300
)

print(top3_df, n = 50)


line_dual <- ggplot() +
  geom_point(data = top3_df_long,
    aes(x = with_tz(scrape_time, "Australia/Melbourne"), y = probability_value,
        colour = move), size = 1.5) +
  # Standard probability model (solid)
  geom_line(
    data = std_df,
    aes(
      x = with_tz(scrape_time, "Australia/Melbourne"),
      y = probability_value,
      colour = move,
      group = move,
      linetype = "Standard probabilities"
    ),
    linewidth = 1.1
  ) +
  # Two-outcome linear model (lighter dashed)
  geom_line(
    data = lin_df,
    aes(
      x = with_tz(scrape_time, "Australia/Melbourne"),
      y = probability_value,
      colour = move,
      group = move,
      linetype = "Linear probability model"
    ),
    linewidth = 0.85, alpha = 0.45
  ) +
  scale_colour_manual(
    values = combined_colors,
    name = ""
  ) +
  scale_linetype_manual(
    values = c(
      "Standard probabilities" = "solid",
      "Linear probability model" = "dashed"
    ),
    name = "Model"
  ) +
  scale_x_datetime(
    limits = c(start_xlim, end_xlim),
    date_breaks = "2 day",
    date_labels = "%d %b",
    expand = c(0, 0)
  ) +
  scale_y_continuous(
    limits = c(0, 1),
    labels = percent_format(accuracy = 1),
    expand = c(0, 0)
  ) +
  labs(
    title = glue("Cash-Rate Moves for the Next Meeting on {format(next_meeting, '%d %b %Y')}"),
    subtitle = glue(
      "Comparing standard probabilities with two-outcome linear model as of {format(as.Date(latest_scrape, tz = 'Australia/Melbourne'), '%d %b %Y')}"
    ),
    x = "Forecast date",
    y = "Probability",
    caption = "Lighter dashed lines: two-outcome linear probabilities (no historical-error distribution)."
  ) +
  geom_vline(
    data = abs_releases,
    aes(xintercept = datetime, colour = dataset),
    linetype = "dashed",
    alpha = 0.8
  ) +
  theme_bw() +
  theme(
    axis.text.x = element_text(angle = 45, hjust = 1, size = 9),
    axis.text.y = element_text(size = 12),
    axis.title.x = element_text(size = 14),
    axis.title.y = element_text(size = 14),
    legend.position = "right"
  )

ggsave(file.path(line_plot_dir, "line_dual.png"), line_dual, width = 10, height = 5, dpi = 300)
if (!rapid_mode) ggsave(
  file.path(
    line_plot_dir,
    glue("line_dual_{format(next_meeting, '%d %b %Y')}.png")
  ),
  line_dual,
  width = 10,
  height = 5,
  dpi = 300
)

# ------------------------------------------------------------------------------
# 14. CREATE INTERACTIVE VERSION WITH PROPER VERTICAL LINES
# ------------------------------------------------------------------------------

meeting_label <- format(next_meeting, "%d %b %Y")
melbourne_plot_time <- function(t) {
  format(t, "%Y-%m-%d %H:%M:%S", tz = "Australia/Melbourne")
}

# Keep historical dates and add releases from the same calendar used by
# the update workflow. Prefer the calendar's time if a release was changed.
calendar_file <- "combined_data/abs_release_calendar.csv"
interactive_releases <- abs_releases
if (file.exists(calendar_file)) {
  calendar <- readr::read_csv(calendar_file, col_types = readr::cols(.default = "c"))
  if (all(c("dataset", "release_date", "release_time") %in% names(calendar))) {
    calendar <- calendar %>%
      transmute(dataset, datetime = lubridate::ymd_hm(paste(release_date, release_time),
                                                     tz = "Australia/Melbourne", quiet = TRUE)) %>%
      filter(!is.na(dataset), !is.na(datetime))
    interactive_releases <- bind_rows(calendar, abs_releases) %>%
      mutate(local_date = as.Date(datetime, tz = "Australia/Melbourne")) %>%
      distinct(dataset, local_date, .keep_all = TRUE)
  }
}

release_segments <- interactive_releases %>%
  filter(datetime >= start_xlim & datetime <= end_xlim) %>%
  arrange(datetime, dataset) %>%
  mutate(local_time = melbourne_plot_time(datetime), first_in_legend = !duplicated(dataset))

# Build interactive chart directly in Plotly so probability traces always render
interactive_line <- plot_ly()

fmt_hover_probability <- function(p) ifelse(is.finite(p), percent(p, accuracy = 1), "—")
line_int_plot <- top3_df %>%
  mutate(
    local_time = melbourne_plot_time(scrape_time),
    probability_pct = probability * 100,
    linear_pct = probability_linear * 100,
    hover_text = paste0("<b>", move, "</b> · Standard ", fmt_hover_probability(probability),
                        " · Linear ", fmt_hover_probability(probability_linear))
  ) %>%
  arrange(move, local_time)

for (mv in unique(as.character(line_int_plot$move))) {
  mv_data <- line_int_plot %>% filter(move == mv)

  interactive_line <- interactive_line %>%
    add_trace(
      data = mv_data,
      x = ~local_time,
      y = ~probability_pct,
      type = "scatter",
      mode = if (dplyr::n_distinct(mv_data$local_time) < 2L) "lines+markers" else "lines",
      marker = if (dplyr::n_distinct(mv_data$local_time) < 2L) list(color = unname(move_colors[[mv]]), size = 7) else NULL,
      name = mv,
      legendgroup = mv,
      line = list(
        color = unname(move_colors[[mv]]),
        width = 1.2
      ),
      text = ~hover_text,
      hovertemplate = "%{text}<extra></extra>",
      inherit = FALSE
    )

  interactive_line <- interactive_line %>%
    add_trace(
      data = mv_data, x = ~local_time, y = ~linear_pct,
      type = "scatter",
      mode = if (dplyr::n_distinct(mv_data$local_time) < 2L) "lines+markers" else "lines",
      name = paste0(mv, " (linear)"), legendgroup = mv, showlegend = FALSE,
      opacity = 0.45,
      line = list(color = unname(move_colors[[mv]]), width = 1, dash = "dash"),
      marker = if (dplyr::n_distinct(mv_data$local_time) < 2L) list(color = unname(move_colors[[mv]]), size = 6) else NULL,
      # The solid trace carries both values; omit the duplicate dashed row.
      hoverinfo = "skip",
      inherit = FALSE
    )
}

# One legend item per ABS series in the displayed window. Toggle the whole
# series together, including its hover markers, with the legend.
if (nrow(release_segments) > 0) {
  for (i in seq_len(nrow(release_segments))) {
    seg <- release_segments[i, ]
    seg_col <- if (seg$dataset %in% names(abs_colors)) unname(abs_colors[[seg$dataset]]) else "#808080"
    seg_group <- paste0("ABS / ", seg$dataset)

    interactive_line <- interactive_line %>%
      add_trace(
        type = "scatter",
        mode = "lines",
        x = rep(seg$local_time, 2),
        y = c(0, 100),
        name = seg$dataset,
        legendgroup = seg_group,
        line = list(color = seg_col, dash = "dash", width = 1),
        hoverinfo = "skip",
        showlegend = seg$first_in_legend,
        inherit = FALSE
      ) %>%
      add_trace(
        type = "scatter",
        mode = "markers",
        x = seg$local_time,
        y = 98,
        name = seg$dataset,
        legendgroup = seg_group,
        marker = list(size = 8, symbol = "line-ns-open", color = seg_col),
        text = seg$dataset,
        hovertemplate = paste0(seg$dataset, "<extra></extra>"),
        showlegend = FALSE,
        inherit = FALSE
      )
  }
}

interactive_line <- interactive_line %>%
  layout(
    hovermode = "x unified",
    legend = list(x = 1.02, y = 0.5, xanchor = "left"),
    showlegend = TRUE
  )

# Final layout adjustments
plotly_start_xlim <- format(as.POSIXct(start_xlim, tz = "Australia/Melbourne"), "%Y-%m-%d %H:%M:%S")
plotly_end_xlim <- format(as.POSIXct(end_xlim, tz = "Australia/Melbourne"), "%Y-%m-%d %H:%M:%S")

interactive_line <- interactive_line %>%
  layout(
    xaxis = list(
      title = "Forecast date",
      type = "date",
      tickangle = 45,
      tickmode = "linear",
      dtick = 2 * 24 * 60 * 60 * 1000,
      tickformat = "%d %b",
      # d3 time formats allow literal text before the date. Plotly displays
      # this as a single heading above all traces at the hovered x value.
      hoverformat = paste0("Meeting ", meeting_label, " · %d %b %Y, %H:%M Melbourne"),
      showticklabels = TRUE,
      showline = TRUE,
      linecolor = "#333333",
      linewidth = 1,
      mirror = TRUE,
      gridcolor = "#E5E5E5",
      zeroline = FALSE,
      automargin = TRUE,
      range = c(plotly_start_xlim, plotly_end_xlim)
    ),
    yaxis = list(
      title = "Probability",
      tickformat = "d",
      tickmode = "linear",
      tick0 = 0,
      dtick = 20,
      ticksuffix = "%",
      range = c(0, 100),
      fixedrange = TRUE,
      showline = TRUE,
      linecolor = "#333333",
      linewidth = 1,
      mirror = TRUE,
      gridcolor = "#E5E5E5",
      zeroline = FALSE
    ),
    paper_bgcolor = "white",
    plot_bgcolor = "white",
    font = list(color = "#222222"),
    title = list(
      text = paste0(
        glue("Cash-Rate Moves for the Next Meeting on {format(next_meeting, '%d %b %Y')}"),
        "<br>",
        "<sub>", glue("as of {format(as.Date(latest_scrape, tz = 'Australia/Melbourne'), '%d %b %Y')}"), "</sub>"
      )
    )
  )

# R Plotly recycles hoverinfo over the points in each trace. Plotly.js
# needs scalar "skip" to exclude a trace before it selects the unified
# hover heading; an array of "skip" values can leave that heading blank.
interactive_line <- plotly::plotly_build(interactive_line)
interactive_line$x$data <- lapply(interactive_line$x$data, function(trace) {
  if (length(trace$hoverinfo) && all(trace$hoverinfo == "skip")) {
    trace$hoverinfo <- jsonlite::unbox("skip")
  } else if (length(trace$hovertemplate)) {
    trace$hoverinfo <- jsonlite::unbox("x+text")
    template <- unique(trace$hovertemplate)
    if (length(template) == 1L) trace$hovertemplate <- jsonlite::unbox(template)
  }
  trace
})

# Save interactive HTML
htmlwidgets::saveWidget(
  interactive_line,
  file = out_path("docs", "line_interactive.html"),
  selfcontained = TRUE
)

cat("\nInteractive chart saved to: docs/line_interactive.html\n")
