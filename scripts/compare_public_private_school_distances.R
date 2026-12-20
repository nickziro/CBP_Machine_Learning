# ------------------------------------------------------------------------------
# compare_public_private_school_distances.R
#
# Are private schools farther from concrete batch plants (CBPs) than public
# schools? For Houston and for Cook County, compares each plant's distance to
# its closest public school (charter schools included) with its distance to its
# closest private school.
#
# Two comparisons are made, and they answer different questions.
#
#   1. Plain comparison. Is the closest private school farther from a plant
#      than the closest public school? Reported with a paired, one-sided
#      Wilcoxon signed-rank test.
#
#      This is almost bound to say yes, for a reason that has nothing to do
#      with plants: there are several times more public schools than private
#      ones, so from ANY point the closest public school tends to be nearer.
#
#   2. Comparison that allows for the number of schools ("random labelling").
#      Take every school, public or private, within 10 miles of a plant. Keep
#      the school locations fixed, pick at random as many of them as there are
#      private schools, and call those "private". Measure each plant's distance
#      to its closest "private" school. Repeating this many times shows how far
#      the closest private school would be if private schools were simply a
#      random draw from all school locations. If the actual distance is larger
#      than nearly all of the random draws, private schools are farther from
#      plants than their smaller number alone explains.
#
# Cook County: active plants only (see scripts/cook_cbp_school_distances.R).
#
# Inputs, from scripts/houston_cbp_school_distances.R and
# scripts/cook_cbp_school_distances.R (so no raw data is needed here):
#     output/<area>/<area>_cbp_closest_public_private.csv
#     output/<area>/<area>_schools_within_10mi.csv
#
# Outputs:
#     output/public_vs_private_closest_school.csv   - one row per area
#     output/<area>/<area>_cbp_public_private_distance_hist.png
#     output/<area>/<area>_cbp_public_private_distance_hist.csv - the bin counts
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

n_draws    <- 5000               # random relabellings
seed       <- 20261220
pool_miles <- 10                 # must match the distance scripts
bin_width  <- 0.25               # miles
m_per_mile <- 1609.344
col_public  <- "#f47230"
col_private <- "#7b5ea7"
ink        <- "#191919"
ink_soft   <- "#666666"

areas <- list(
  houston = list(label = "Houston", crs = 32140, active_only = FALSE),
  cook    = list(label = "Cook County", crs = 26971, active_only = TRUE)
)

to_xy <- function(lon, lat, crs) {
  pts <- st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326)
  st_coordinates(st_transform(pts, crs))
}
row_min <- function(m) apply(m, 1, min)

panel <- function(x, breaks, ymax, fill, title, note) {
  h <- hist(x, breaks = breaks, plot = FALSE)
  plot(h, col = fill, border = "white", lwd = 1.2, main = "", xlab = "", ylab = "",
       axes = FALSE, ylim = c(0, ymax * 1.12))
  axis(1, at = seq(0, max(breaks), by = if (max(breaks) <= 4) 0.5 else 1),
       col = "#b0b0b0", col.axis = ink_soft, cex.axis = 0.85)
  axis(2, las = 1, col = NA, col.ticks = "#b0b0b0", col.axis = ink_soft, cex.axis = 0.85)
  abline(h = axTicks(2), col = "#e6e6e6", lwd = 0.8)
  plot(h, col = fill, border = "white", lwd = 1.2, add = TRUE)      # bars over grid
  med <- median(x)
  abline(v = med, col = ink, lty = 2, lwd = 1.2)
  text(med, ymax * 1.09, sprintf("median %.2f mi", med), pos = 4, cex = 0.8, col = ink,
       offset = 0.3)
  mtext(title, side = 3, line = 1.6, adj = 0, font = 2, cex = 0.95, col = ink)
  mtext(note,  side = 3, line = 0.5, adj = 0, cex = 0.72, col = ink_soft)
  mtext("Distance (miles)", side = 1, line = 2.4, cex = 0.8, col = ink_soft)
  mtext("Number of plants", side = 2, line = 2.8, cex = 0.8, col = ink_soft)
  h$counts
}

set.seed(seed)
results <- list()

for (a in names(areas)) {
  cfg     <- areas[[a]]
  out_dir <- file.path("output", a)

  both <- read.csv(file.path(out_dir, paste0(a, "_cbp_closest_public_private.csv")),
                   stringsAsFactors = FALSE)
  if (cfg$active_only) both <- both[both$active == 1, ]
  pool <- read.csv(file.path(out_dir, paste0(a, "_schools_within_", pool_miles, "mi.csv")),
                   stringsAsFactors = FALSE)

  pub <- both$public_distance_miles
  prv <- both$private_distance_miles
  n   <- nrow(both)

  # ---- 1. plain comparison ---------------------------------------------------
  wil <- suppressWarnings(wilcox.test(prv, pub, paired = TRUE, alternative = "greater"))

  # ---- 2. random labelling ---------------------------------------------------
  p_xy <- to_xy(both$plant_lon, both$plant_lat, cfg$crs)
  s_xy <- to_xy(pool$lon, pool$lat, cfg$crs)
  D <- sqrt(outer(p_xy[, 1], s_xy[, 1], "-")^2 + outer(p_xy[, 2], s_xy[, 2], "-")^2) /
       m_per_mile                                      # plants x schools, miles
  is_prv <- pool$sector == "private"
  n_prv  <- sum(is_prv)

  # the pool must reproduce the distances in the closest-school file
  stopifnot(max(abs(row_min(D[, is_prv])  - prv)) < 1e-3,
            max(abs(row_min(D[, !is_prv]) - pub)) < 1e-3)

  draws <- replicate(n_draws, {
    d <- row_min(D[, sample.int(ncol(D), n_prv), drop = FALSE])
    c(median = median(d), mean = mean(d))
  })
  obs  <- c(median = median(prv), mean = mean(prv))
  pval <- (1 + rowSums(draws >= obs)) / (1 + n_draws)   # one-sided: private farther

  results[[a]] <- data.frame(
    area                          = cfg$label,
    plants                        = n,
    public_schools_within_10mi    = sum(!is_prv),
    private_schools_within_10mi   = n_prv,
    median_closest_public_miles   = round(median(pub), 3),
    median_closest_private_miles  = round(median(prv), 3),
    mean_closest_public_miles     = round(mean(pub), 3),
    mean_closest_private_miles    = round(mean(prv), 3),
    plants_private_farther        = sum(prv > pub),
    pct_plants_private_farther    = round(100 * mean(prv > pub), 1),
    wilcoxon_p_private_farther    = signif(wil$p.value, 3),
    random_median_private_miles   = round(mean(draws["median", ]), 3),
    random_median_low_2.5pct      = round(quantile(draws["median", ], 0.025), 3),
    random_median_high_97.5pct    = round(quantile(draws["median", ], 0.975), 3),
    p_median_random_labelling     = signif(pval[["median"]], 3),
    random_mean_private_miles     = round(mean(draws["mean", ]), 3),
    p_mean_random_labelling       = signif(pval[["mean"]], 3),
    random_draws                  = n_draws,
    stringsAsFactors = FALSE, row.names = NULL)

  # ---- figure: closest public and closest private, same scales ---------------
  breaks <- seq(0, ceiling(max(pub, prv) / bin_width) * bin_width, by = bin_width)
  ymax   <- max(hist(pub, breaks = breaks, plot = FALSE)$counts,
                hist(prv, breaks = breaks, plot = FALSE)$counts)
  png(file.path(out_dir, paste0(a, "_cbp_public_private_distance_hist.png")),
      width = 10, height = 4.6, units = "in", res = 300)
  par(mfrow = c(1, 2), mar = c(3.8, 4.2, 3.6, 1), family = "sans")
  who <- if (cfg$active_only) "active plants" else "plants"
  c_pub <- panel(pub, breaks, ymax, col_public,
                 paste0(cfg$label, ": closest public school"),
                 sprintf("%d %s; %s public and charter schools within %d miles of a plant",
                         n, who, format(sum(!is_prv), big.mark = ","), pool_miles))
  c_prv <- panel(prv, breaks, ymax, col_private,
                 paste0(cfg$label, ": closest private school"),
                 sprintf("%d %s; %s private schools within %d miles of a plant",
                         n, who, format(n_prv, big.mark = ","), pool_miles))
  invisible(dev.off())

  write.csv(data.frame(from_miles = breaks[-length(breaks)], to_miles = breaks[-1],
                       plants_by_closest_public = c_pub,
                       plants_by_closest_private = c_prv),
            file.path(out_dir, paste0(a, "_cbp_public_private_distance_hist.csv")),
            row.names = FALSE)
}

res <- do.call(rbind, results)
write.csv(res, file.path("output", "public_vs_private_closest_school.csv"),
          row.names = FALSE)

for (i in seq_len(nrow(res))) {
  r <- res[i, ]
  cat("\n", r$area, " (", r$plants, " plants)\n", sep = "")
  cat("  schools within ", pool_miles, " miles of a plant: public ",
      r$public_schools_within_10mi, ", private ", r$private_schools_within_10mi, "\n", sep = "")
  cat("  closest school, median miles: public ", r$median_closest_public_miles,
      ", private ", r$median_closest_private_miles, "\n", sep = "")
  cat("  plants whose closest private school is farther: ", r$plants_private_farther,
      " (", r$pct_plants_private_farther, "%), Wilcoxon p = ",
      r$wilcoxon_p_private_farther, "\n", sep = "")
  cat("  if private schools were a random draw of school locations, the median would be ",
      r$random_median_private_miles, " (95% of draws: ", r$random_median_low_2.5pct,
      " to ", r$random_median_high_97.5pct, ")\n", sep = "")
  cat("  share of random draws with a median at least as large as the actual one: p = ",
      r$p_median_random_labelling, " (mean: p = ", r$p_mean_random_labelling, ")\n", sep = "")
}
cat("\nSaved in output/\n")
