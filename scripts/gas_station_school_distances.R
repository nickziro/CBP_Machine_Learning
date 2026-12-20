# ------------------------------------------------------------------------------
# gas_station_school_distances.R
#
# Placebo analysis. How close are gas stations to schools, compared with
# concrete batch plants (CBPs)? For Harris County, Texas, and Cook County,
# Illinois, measures the straight-line distance from every gas station to its
# closest public school (charter schools included) and to its closest private
# school, in exactly the same way as for the plants, and sets the two kinds of
# site side by side.
#
# Inputs
#   raw data folder (see README):
#     osm_gas_stations_harris_texas.csv, osm_gas_stations_cook_illinois.csv
#         - from scripts/download_gas_stations_osm.R
#     nces_public_schools_*.csv, nces_private_schools_*.csv
#         - from scripts/download_schools_nces.R
#   output folder, for the comparison with the plants:
#     output/<area>/<area>_cbp_closest_public_private.csv
#         - from the two plant distance scripts
#     output/public_vs_private_closest_school.csv
#         - from scripts/compare_public_private_school_distances.R
#
# Outputs
#     output/<area>/<area>_gas_station_closest_public_private.csv
#         - one row per gas station: its closest public school and its closest
#           private school, at any distance
#     output/<area>/<area>_cbp_vs_gas_station_distance_hist.png, .csv
#         - histograms, plants above and gas stations below
#     output/placebo_gas_stations_vs_cbp.csv
#         - one row per area and kind of site (plants, gas stations)
#
# Which gas stations. Every OpenStreetMap feature tagged amenity=fuel in the
# county, except
#   * stations marked as not open to the public (access = private or no), and
#   * double entries. The same station is sometimes mapped twice (for example
#     its two canopies, or a point and an outline). Two entries within
#     `merge_m` metres of each other are treated as one station, unless both
#     carry a name or brand and these differ, in which case they are two
#     stations across the street from each other.
#
# Schools are chosen as in the plant scripts: public schools that are open and
# not fully virtual, and all private schools in the NCES file.
#
# The same two comparisons as in compare_public_private_school_distances.R are
# made for gas stations: the plain one (closest private against closest public
# school) and the one that allows for private schools being fewer ("random
# labelling" among all schools within 10 miles of a gas station).
#
# Cook County plants: active plants only.
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

merge_m    <- 50                 # metres; see "double entries" above
radius_miles <- 3
pool_miles <- 10
n_draws    <- 5000               # random relabellings
seed       <- 20261221
bin_width  <- 0.25               # miles
m_per_mile <- 1609.344
keep_status <- c("Open", "New")
col_public  <- "#f47230"
col_private <- "#7b5ea7"
ink        <- "#191919"
ink_soft   <- "#666666"

areas <- list(
  houston = list(label = "Houston", county = "Harris County", crs = 32140,
                 gas = "osm_gas_stations_harris_texas.csv",
                 public = "nces_public_schools_texas.csv",
                 private = "nces_private_schools_texas.csv",
                 active_only = FALSE),
  cook    = list(label = "Cook County", county = "Cook County", crs = 26971,
                 gas = "osm_gas_stations_cook_illinois.csv",
                 public = c("nces_public_schools_illinois.csv", "nces_public_schools_indiana.csv"),
                 private = c("nces_private_schools_illinois.csv", "nces_private_schools_indiana.csv"),
                 active_only = TRUE)
)

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
raw_dir <- raw_data_dir()
need_raw_files(raw_dir, unlist(lapply(areas, function(a) c(a$gas, a$public, a$private))))

# ---- helpers -----------------------------------------------------------------

to_xy <- function(lon, lat, crs) {
  pts <- st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326)
  st_coordinates(st_transform(pts, crs))
}
dist_matrix <- function(a, b) {
  sqrt(outer(a[, 1], b[, 1], "-")^2 + outer(a[, 2], b[, 2], "-")^2)
}
# Two-sided Wilcoxon rank-sum test of x against y (normal approximation, with
# the correction for ties). Written out because wilcox.test() returns exactly 0
# when the p-value is very small.
rank_sum_p <- function(x, y) {
  n1 <- length(x); n2 <- length(y); n <- n1 + n2
  r  <- rank(c(x, y))
  w  <- sum(r[seq_len(n1)]) - n1 * (n1 + 1) / 2
  ties <- table(r)
  v  <- n1 * n2 / 12 * ((n + 1) - sum(ties^3 - ties) / (n * (n - 1)))
  2 * pnorm(-abs(w - n1 * n2 / 2) / sqrt(v))
}
trim_text <- function(df) {
  is_text <- vapply(df, is.character, logical(1))
  df[is_text] <- lapply(df[is_text], trimws)
  df
}
read_all <- function(files, ...) {
  do.call(rbind, lapply(files, function(f)
    read.csv(file.path(raw_dir, f), stringsAsFactors = FALSE, ...)))
}

# Groups of entries that are one station: within merge_m of each other, and not
# two differently named stations. Returns a group number for every row.
station_groups <- function(xy, label) {
  d    <- dist_matrix(xy, xy)
  near <- which(d <= merge_m & upper.tri(d), arr.ind = TRUE)
  differ <- nzchar(label[near[, 1]]) & nzchar(label[near[, 2]]) &
            label[near[, 1]] != label[near[, 2]]
  near  <- near[!differ, , drop = FALSE]
  group <- seq_len(nrow(xy))
  repeat {                                   # join linked entries until stable
    new <- group
    new[near[, 1]] <- pmin(new[near[, 1]], group[near[, 2]])
    new[near[, 2]] <- pmin(new[near[, 2]], new[near[, 1]])
    if (identical(new, group)) break
    group <- new
  }
  group
}

panel <- function(x, breaks, ymax, fill, title, note) {
  h   <- hist(x, breaks = breaks, plot = FALSE)
  pct <- 100 * h$counts / length(x)
  plot(NA, xlim = range(breaks), ylim = c(0, ymax * 1.14), axes = FALSE, xlab = "", ylab = "")
  axis(1, at = seq(0, max(breaks), by = if (max(breaks) <= 4) 0.5 else 1),
       col = "#b0b0b0", col.axis = ink_soft, cex.axis = 0.85)
  axis(2, las = 1, col = NA, col.ticks = "#b0b0b0", col.axis = ink_soft, cex.axis = 0.85)
  abline(h = axTicks(2), col = "#e6e6e6", lwd = 0.8)
  rect(breaks[-length(breaks)], 0, breaks[-1], pct, col = fill, border = "white", lwd = 1)
  med <- median(x)
  abline(v = med, col = ink, lty = 2, lwd = 1.2)
  text(med, ymax * 1.10, sprintf("median %.2f mi", med), pos = 4, cex = 0.8, col = ink,
       offset = 0.3)
  mtext(title, side = 3, line = 1.6, adj = 0, font = 2, cex = 0.9, col = ink)
  mtext(note,  side = 3, line = 0.5, adj = 0, cex = 0.7, col = ink_soft)
  mtext("Distance (miles)", side = 1, line = 2.4, cex = 0.75, col = ink_soft)
  mtext("Percent of sites", side = 2, line = 2.8, cex = 0.75, col = ink_soft)
  pct
}

plant_stats <- read.csv(file.path("output", "public_vs_private_closest_school.csv"),
                        stringsAsFactors = FALSE)

set.seed(seed)
rows <- list()

for (a in names(areas)) {
  cfg     <- areas[[a]]
  out_dir <- file.path("output", a)
  cat("\n==== ", cfg$label, " ====\n", sep = "")

  # ---- gas stations ----------------------------------------------------------

  gas <- trim_text(read_all(cfg$gas, colClasses = c(osm_id = "character",
                            addr_housenumber = "character", addr_postcode = "character")))
  n_raw <- nrow(gas)
  gas   <- gas[!gas$access %in% c("private", "no"), ]
  n_private_access <- n_raw - nrow(gas)

  g_xy  <- to_xy(gas$lon, gas$lat, cfg$crs)
  label <- toupper(ifelse(nzchar(gas$brand), gas$brand, gas$name))
  group <- station_groups(g_xy, label)
  # within a group keep the entry that has a name or brand, if any
  keep  <- !duplicated(group[order(group, !nzchar(label))])
  keep  <- order(group, !nzchar(label))[keep]
  gas   <- gas[sort(keep), ]
  g_xy  <- to_xy(gas$lon, gas$lat, cfg$crs)
  cat("Gas stations in OpenStreetMap:", n_raw, "\n")
  cat("  dropped, not open to the public:", n_private_access, "\n")
  cat("  dropped, double entries:", n_raw - n_private_access - nrow(gas), "\n")
  cat("  gas stations kept:", nrow(gas), "\n")

  # ---- schools, chosen as in the plant scripts -------------------------------

  pub <- trim_text(read_all(cfg$public, colClasses = c(NCESSCH = "character",
                            LEAID = "character", CNTY = "character", LZIP = "character",
                            GSLO = "character", GSHI = "character")))
  pub <- pub[pub$SY_STATUS_TEXT %in% keep_status & pub$VIRTUAL != "Full Virtual" &
             !is.na(pub$LATCOD) & !is.na(pub$LONCOD), ]
  prv <- trim_text(read_all(cfg$private, colClasses = c(PPIN = "character", ZIP = "character",
                            STFIP = "character", CNTY = "character", LOCALE = "character")))

  d_pub <- dist_matrix(g_xy, to_xy(pub$LONCOD, pub$LATCOD, cfg$crs)) / m_per_mile
  d_prv <- dist_matrix(g_xy, to_xy(prv$LON, prv$LAT, cfg$crs)) / m_per_mile

  j  <- apply(d_pub, 1, which.min)
  jv <- apply(d_prv, 1, which.min)
  g_pub <- d_pub[cbind(seq_along(j), j)]
  g_prv <- d_prv[cbind(seq_along(jv), jv)]

  stations <- data.frame(
    osm_type                   = gas$osm_type,
    osm_id                     = gas$osm_id,
    station_name               = gas$name,
    station_brand              = gas$brand,
    station_lat                = gas$lat,
    station_lon                = gas$lon,
    public_NCESSCH             = pub$NCESSCH[j],
    public_school              = pub$SCH_NAME[j],
    public_charter             = as.integer(pub$CHARTER_TEXT[j] == "Yes"),
    public_distance_miles      = round(g_pub, 4),
    private_PPIN               = prv$PPIN[jv],
    private_school             = prv$NAME[jv],
    private_distance_miles     = round(g_prv, 4),
    private_minus_public_miles = round(g_prv - g_pub, 4),
    closest_is                 = ifelse(g_prv < g_pub, "private", "public"),
    n_public_3mi               = rowSums(d_pub <= radius_miles),
    n_private_3mi              = rowSums(d_prv <= radius_miles),
    stringsAsFactors = FALSE)
  write.csv(stations,
            file.path(out_dir, paste0(a, "_gas_station_closest_public_private.csv")),
            row.names = FALSE, na = "")

  # ---- random labelling, as for the plants -----------------------------------

  near_pub <- which(apply(d_pub, 2, min) <= pool_miles)
  near_prv <- which(apply(d_prv, 2, min) <= pool_miles)
  cols  <- c(asplit(d_pub[, near_pub, drop = FALSE], 2),
             asplit(d_prv[, near_prv, drop = FALSE], 2))     # one vector per school
  n_prv <- length(near_prv)
  draws <- vapply(seq_len(n_draws), function(i) {
    d <- do.call(pmin, cols[sample.int(length(cols), n_prv)])
    c(median(d), mean(d))
  }, numeric(2))
  p_med  <- (1 + sum(draws[1, ] >= median(g_prv))) / (1 + n_draws)
  p_mean <- (1 + sum(draws[2, ] >= mean(g_prv)))   / (1 + n_draws)

  # ---- the plants, for comparison --------------------------------------------

  pl <- read.csv(file.path(out_dir, paste0(a, "_cbp_closest_public_private.csv")),
                 stringsAsFactors = FALSE)
  if (cfg$active_only) pl <- pl[pl$active == 1, ]
  p_pub <- pl$public_distance_miles
  p_prv <- pl$private_distance_miles
  ps    <- plant_stats[plant_stats$area == cfg$label, ]

  w_pub <- list(p.value = rank_sum_p(p_pub, g_pub))           # plants vs gas stations
  w_prv <- list(p.value = rank_sum_p(p_prv, g_prv))

  one_row <- function(site, n, pub_d, prv_d, n_pool_pub, n_pool_prv, r_med, r_lo, r_hi,
                      p_rl, w1, w2) {
    data.frame(
      area = cfg$label, site = site, sites = n,
      median_closest_public_miles   = round(median(pub_d), 3),
      mean_closest_public_miles     = round(mean(pub_d), 3),
      pct_public_within_half_mile   = round(100 * mean(pub_d <= 0.5), 1),
      pct_public_within_1_mile      = round(100 * mean(pub_d <= 1), 1),
      median_closest_private_miles  = round(median(prv_d), 3),
      mean_closest_private_miles    = round(mean(prv_d), 3),
      pct_private_within_1_mile     = round(100 * mean(prv_d <= 1), 1),
      pct_sites_private_farther     = round(100 * mean(prv_d > pub_d), 1),
      public_schools_within_10mi    = n_pool_pub,
      private_schools_within_10mi   = n_pool_prv,
      random_median_private_miles   = r_med,
      random_median_low_2.5pct      = r_lo,
      random_median_high_97.5pct    = r_hi,
      p_median_random_labelling     = p_rl,
      wilcoxon_p_public_cbp_vs_gas  = w1,
      wilcoxon_p_private_cbp_vs_gas = w2,
      stringsAsFactors = FALSE, row.names = NULL)
  }
  rows[[paste(a, "cbp")]] <- one_row(
    "Concrete batch plants", nrow(pl), p_pub, p_prv,
    ps$public_schools_within_10mi, ps$private_schools_within_10mi,
    ps$random_median_private_miles, ps$random_median_low_2.5pct,
    ps$random_median_high_97.5pct, ps$p_median_random_labelling,
    signif(w_pub$p.value, 3), signif(w_prv$p.value, 3))
  rows[[paste(a, "gas")]] <- one_row(
    "Gas stations", nrow(gas), g_pub, g_prv, length(near_pub), n_prv,
    round(mean(draws[1, ]), 3), round(quantile(draws[1, ], 0.025), 3),
    round(quantile(draws[1, ], 0.975), 3), signif(p_med, 3),
    signif(w_pub$p.value, 3), signif(w_prv$p.value, 3))

  # ---- figure: plants above, gas stations below; public left, private right --

  breaks <- seq(0, ceiling(max(p_pub, p_prv, g_pub, g_prv) / bin_width) * bin_width,
                by = bin_width)
  pct  <- function(x) 100 * hist(x, breaks = breaks, plot = FALSE)$counts / length(x)
  ymax <- max(pct(p_pub), pct(p_prv), pct(g_pub), pct(g_prv))
  who  <- if (cfg$active_only) "active concrete batch plants" else "concrete batch plants"
  png(file.path(out_dir, paste0(a, "_cbp_vs_gas_station_distance_hist.png")),
      width = 10, height = 8.4, units = "in", res = 300)
  par(mfrow = c(2, 2), mar = c(3.8, 4.2, 3.6, 1), family = "sans")
  h1 <- panel(p_pub, breaks, ymax, col_public,
              paste0(cfg$label, " plants: closest public school"),
              sprintf("%d %s", nrow(pl), who))
  h2 <- panel(p_prv, breaks, ymax, col_private,
              paste0(cfg$label, " plants: closest private school"),
              sprintf("%d %s", nrow(pl), who))
  h3 <- panel(g_pub, breaks, ymax, col_public,
              paste0(cfg$county, " gas stations: closest public school"),
              sprintf("%s gas stations", format(nrow(gas), big.mark = ",")))
  h4 <- panel(g_prv, breaks, ymax, col_private,
              paste0(cfg$county, " gas stations: closest private school"),
              sprintf("%s gas stations", format(nrow(gas), big.mark = ",")))
  invisible(dev.off())
  write.csv(data.frame(from_miles = breaks[-length(breaks)], to_miles = breaks[-1],
                       pct_plants_closest_public = round(h1, 2),
                       pct_plants_closest_private = round(h2, 2),
                       pct_gas_stations_closest_public = round(h3, 2),
                       pct_gas_stations_closest_private = round(h4, 2)),
            file.path(out_dir, paste0(a, "_cbp_vs_gas_station_distance_hist.csv")),
            row.names = FALSE)
}

res <- do.call(rbind, rows)
rownames(res) <- NULL
write.csv(res, file.path("output", "placebo_gas_stations_vs_cbp.csv"), row.names = FALSE)

cat("\n")
print(t(res[, c("area", "site", "sites", "median_closest_public_miles",
                "pct_public_within_half_mile", "pct_public_within_1_mile",
                "median_closest_private_miles", "pct_sites_private_farther",
                "random_median_private_miles", "p_median_random_labelling",
                "wilcoxon_p_public_cbp_vs_gas", "wilcoxon_p_private_cbp_vs_gas")]),
      quote = FALSE)
cat("\nSaved in output/\n")
