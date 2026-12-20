# ------------------------------------------------------------------------------
# hist_cook_cbp_school_distances.R
#
# The Cook County, Illinois counterpart of
# scripts/hist_houston_cbp_school_distances.R. Frequency histograms of the
# distance between active Cook County concrete batch plants and public schools
# (charter schools included), in quarter-mile bins.
#
#   Left panel : one distance per plant, to its closest school.
#   Right panel: every plant-school pair within 3 miles.
#
# Only active plants are used (column `active` = 1; see
# scripts/cook_cbp_school_distances.R), to match the Houston plant list.
#
# Inputs, both from scripts/cook_cbp_school_distances.R:
#     output/cook/cook_cbp_closest_school.csv
#     output/cook/cook_cbp_school_pairs_3mi.csv
#
# Outputs:
#     output/cook/cook_cbp_school_distance_hist.png
#     output/cook/cook_cbp_school_distance_hist.csv   - the bin counts
#
# Run from the project root.
# ------------------------------------------------------------------------------

out_dir   <- file.path("output", "cook")
bin_width <- 0.25                      # miles
bar_col   <- "#257de0"
ink       <- "#191919"
ink_soft  <- "#666666"

closest <- read.csv(file.path(out_dir, "cook_cbp_closest_school.csv"))
pairs   <- read.csv(file.path(out_dir, "cook_cbp_school_pairs_3mi.csv"))
closest <- closest$distance_miles[closest$active == 1]
pairs   <- pairs$distance_miles[pairs$active == 1]

breaks_closest <- seq(0, ceiling(max(closest) / bin_width) * bin_width, by = bin_width)
breaks_pairs   <- seq(0, 3, by = bin_width)

h1 <- hist(closest, breaks = breaks_closest, plot = FALSE)
h2 <- hist(pairs,   breaks = breaks_pairs,   plot = FALSE)

# ---- table of bin counts -----------------------------------------------------
# One row per bin out to 3 miles; the closest-school count is 0 beyond the
# farthest closest school.

bins <- data.frame(from_miles = breaks_pairs[-length(breaks_pairs)],
                   to_miles   = breaks_pairs[-1],
                   pairs_within_3mi = h2$counts)
bins$plants_by_closest_school <- h1$counts[match(bins$from_miles,
                                                 breaks_closest[-length(breaks_closest)])]
bins$plants_by_closest_school[is.na(bins$plants_by_closest_school)] <- 0
bins <- bins[, c("from_miles", "to_miles", "plants_by_closest_school", "pairs_within_3mi")]
stopifnot(sum(bins$plants_by_closest_school) == length(closest))
write.csv(bins, file.path(out_dir, "cook_cbp_school_distance_hist.csv"),
          row.names = FALSE, na = "")

# ---- draw --------------------------------------------------------------------

panel <- function(h, x, ylab, title, note) {
  plot(h, col = bar_col, border = "white", lwd = 1.5, main = "", xlab = "", ylab = "",
       axes = FALSE, ylim = c(0, max(h$counts) * 1.12))
  axis(1, at = seq(0, max(h$breaks), by = if (max(h$breaks) <= 1.5) 0.25 else 0.5),
       col = "#b0b0b0", col.axis = ink_soft, cex.axis = 0.85)
  axis(2, las = 1, col = NA, col.ticks = "#b0b0b0", col.axis = ink_soft, cex.axis = 0.85)
  abline(h = axTicks(2), col = "#e6e6e6", lwd = 0.8)
  plot(h, col = bar_col, border = "white", lwd = 1.5, add = TRUE)   # bars over grid
  med <- median(x)
  abline(v = med, col = ink, lty = 2, lwd = 1.2)
  text(med, max(h$counts) * 1.09, sprintf("median %.2f mi", med), pos = 4,
       cex = 0.8, col = ink, offset = 0.3)
  mtext(title, side = 3, line = 1.6, adj = 0, font = 2, cex = 0.95, col = ink)
  mtext(note,  side = 3, line = 0.5, adj = 0, cex = 0.72, col = ink_soft)
  mtext("Distance (miles)", side = 1, line = 2.4, cex = 0.8, col = ink_soft)
  mtext(ylab, side = 2, line = 2.8, cex = 0.8, col = ink_soft)
}

png(file.path(out_dir, "cook_cbp_school_distance_hist.png"),
    width = 10, height = 4.6, units = "in", res = 300)
par(mfrow = c(1, 2), mar = c(3.8, 4.2, 3.6, 1), family = "sans")

panel(h1, closest, "Number of plants",
      "Distance from each plant to its closest school",
      sprintf("%d active plants, one distance each", length(closest)))
panel(h2, pairs, "Number of plant-school pairs",
      "Distance for every school within 3 miles of a plant",
      sprintf("%s plant-school pairs", format(length(pairs), big.mark = ",")))

invisible(dev.off())

cat("Closest school: n", length(closest), " median", round(median(closest), 2),
    " share within 1 mile", round(100 * mean(closest <= 1)), "%\n")
cat("Pairs within 3 miles: n", length(pairs), " median", round(median(pairs), 2), "\n")
print(bins, row.names = FALSE)
