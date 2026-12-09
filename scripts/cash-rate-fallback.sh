#!/usr/bin/env bash
# One shot. Defaults to a dry run; no checkout changes are kept.
set -euo pipefail
publish=false
scheduled=false
source_url="${CASH_RATE_GIT_URL:-https://github.com/igross/cash-rate-forecasts.git}"
ref="${CASH_RATE_REF:-main}"
for arg in "$@"; do
  case "$arg" in
    --publish) publish=true ;;
    --scheduled) scheduled=true ;;
    *) echo "Usage: bash scripts/cash-rate-fallback.sh [--publish] [--scheduled]" >&2; exit 2 ;;
  esac
done
if "$publish" && [[ "$ref" != main ]]; then
  echo 'Publishing is only available from main.' >&2; exit 2
fi
command -v Rscript >/dev/null || { echo 'Rscript is required; install R first.' >&2; exit 2; }
Rscript -e 'p <- c("dplyr","purrr","readr","lubridate","jsonlite","curl"); m <- p[!vapply(p, requireNamespace, logical(1), quietly=TRUE)]; if(length(m)) stop("Install missing R packages: ", paste(m, collapse=", "))'
lock="${CASH_RATE_LOCK_DIR:-${TMPDIR:-/tmp}/cash-rate-refresh-$(id -u).lock}"
if ! mkdir "$lock" 2>/dev/null; then echo "Refresh locked: $lock" >&2; exit 1; fi
tmp=''
trap 'if [[ -n "$tmp" ]]; then rm -rf -- "$tmp"; fi; rmdir -- "$lock"' EXIT
tmp="$(mktemp -d)"
export GIT_TERMINAL_PROMPT=0
git clone -q --depth=1 --filter=blob:none --no-checkout --single-branch --branch "$ref" "$source_url" "$tmp/repo"
cd "$tmp/repo"
git sparse-checkout init --no-cone
git sparse-checkout set --no-cone '/R/' '/combined_data/all_data.Rds' '/combined_data/cash_rate.csv' '/combined_data/abs_release_calendar.csv' '/docs/data/cash-rate-latest.json' '/docs/data/cash-rate-health.json' "/daily_data/scraped_cash_rate_$(TZ=Australia/Melbourne date +%F)_*.csv"
# Fetch only today's snapshots for collision detection, not the archive.
git checkout -q "$ref"
git config user.name "Cash rate refresh"
git config user.email "${CASH_RATE_GIT_EMAIL:-cash-rate-refresh@users.noreply.github.com}"
for attempt in 1 2 3; do
  if (( attempt > 1 )); then
    git fetch -q --depth=1 origin "$ref"
    # Only resets our disposable worktree, never the user's ordinary checkout.
    git reset -q --hard FETCH_HEAD
    git clean -q -fd -- daily_data docs/data
  fi
  mkdir -p daily_data
  if "$scheduled" || "$publish"; then
    Rscript R/refresh_once.R --scheduled
  else
    Rscript R/refresh_once.R
  fi
  if ! "$publish"; then echo 'Dry run only; nothing pushed.'; exit 0; fi
  for path in combined_data/all_data.Rds combined_data/cash_rate.csv docs/data/cash-rate-latest.json docs/data/cash-rate-health.json; do
    [[ ! -f "$path" ]] || git add -- "$path"
  done
  while IFS= read -r -d '' path; do git add -- "$path"; done < <(git ls-files -z --others --exclude-standard -- daily_data)
  if git diff --cached --quiet; then echo 'No new quote or heartbeat to publish.'; exit 0; fi
  git commit -qm 'Refresh cash-rate futures (local fallback)'
  before="$(git rev-parse HEAD^)"
  if git push origin HEAD:refs/heads/main; then exit 0; fi
  remote_tip="$(git ls-remote origin refs/heads/main | cut -f1)"
  if [[ -z "$remote_tip" || "$remote_tip" == "$before" ]]; then
    echo 'Publish failed without a competing update. Check credentials and push permissions.' >&2; exit 1
  fi
done
echo 'Publish lost three races with another writer; no force push attempted.' >&2
exit 1
