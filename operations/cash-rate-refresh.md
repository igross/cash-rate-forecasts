# Cash-rate refresh and Mac fallback

## When GitHub Actions misses an update

From your checkout of this repository, run:

```sh
bash scripts/cash-rate-fallback.sh
```

This is a dry run. It checks the live ASX feed against the latest snapshot
from the repository, using a disposable checkout. It does not edit your
normal checkout or publish anything. It needs Git 2.25+ and R. From R,
install the runtime packages once if necessary:

```r
install.packages(c("dplyr", "purrr", "readr", "lubridate", "jsonlite", "curl"),
                 repos = "https://cloud.r-project.org")
```

To publish a real update:

```sh
bash scripts/cash-rate-fallback.sh --publish
```

Use your already-authorized GitHub Git credentials; no password or token
belongs in the script. It fetches the latest main branch, skips duplicate
observations, and will retry a competing update without force pushing.
It will leave an ABS release window to the rapid-release job. A successful
push updates the source repo. Check the actual public feed separately; a
site deployment can lag the source commit. This is data-only: chart rendering
continues in the hosted workflow. It cannot work without ASX and GitHub access.

The regular workflow logs every successful check. The separate
`docs/data/cash-rate-health.json` file records a heartbeat at most once per
hour when quotes stay unchanged, and immediately when they change. The quote
feed's actual observation time does not move when the same payload repeats.

## An always-on scheduler

Keep the GitHub ten-minute path enabled until another host passes a live
dry run and a verified public-feed rollout. A compatible Linux host with
the R packages and Git can run the same script directly:
`bash /absolute/path/to/scripts/cash-rate-fallback.sh --scheduled` for dry
runs, and add `--publish` only after validating read/write credentials,
publish behaviour and memory use. Schedule it every ten minutes with a
single job and monitor its logs. After a confirmed cutover, set repository
Actions variable `EXTERNAL_FAST_REFRESH` to `true` to disable the frequent
GitHub job, leaving full refreshes and ABS handling in place. Retain the
GitHub job as a fallback by unsetting the variable. No alternative host is
required for the on-demand Mac command.
