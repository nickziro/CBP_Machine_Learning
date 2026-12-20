# ------------------------------------------------------------------------------
# ogim_school_distances.R
#
# Second placebo analysis, for Houston only. How close are oil and gas sites to
# schools, compared with concrete batch plants (CBPs)? For Harris County, Texas,
# measures the straight-line distance from every oil and gas site to its closest
# public school (charter schools included) and to its closest private school,
# in exactly the same way as for the plants and for the gas stations
# (scripts/gas_station_school_distances.R).
#
# Cook County is left out: it has almost no oil and gas sites.
#
# Inputs
#   raw data folder (see README):
#     ogim_v3.1_harris_texas.csv   - from scripts/download_ogim_harris.R
#     nces_public_schools_texas.csv, nces_private_schools_texas.csv
#         - from scripts/download_schools_nces.R
#   output folder, for the comparison with the plants:
#     output/houston/houston_cbp_closest_public_private.csv
#         - from scripts/houston_cbp_school_distances.R
#     output/public_vs_private_closest_school.csv
#         - from scripts/compare_public_private_school_distances.R
#
# Outputs
#     output/houston/houston_ogim_closest_public_private.csv
#         - one row per oil and gas site: its group, its closest public school
#           and its closest private school, at any distance
#     output/houston/houston_cbp_vs_ogim_distance_hist.png, .csv
#         - histograms: plants, oil and gas facilities, wells in use
#     output/placebo_ogim_vs_cbp_houston.csv
#         - one row per kind of site
#
# Which oil and gas sites. The OGIM records in Harris County fall into three
# groups, kept apart because they are different kinds of site.
#   1. Facilities: crude oil refineries, petroleum terminals, pipeline pumping
#      stations, natural gas compressor stations and underground gas storage
#      sites. These are industrial sites whose location a firm chose, the
#      closest counterpart to a concrete batch plant. Left out: one terminal
#      recorded as dismantled, and the three "tank batteries", which in Harris
#      County are natural gas pumps for trucks at highway truck stops, that is,
#      gas stations. Two records within `merge_m` metres of each other are
#      treated as one site (the same station is sometimes in two sources).
#   2. Wells in use: wells that have been drilled and are not plugged. These
#      are producing oil and gas wells, shut-in wells, and injection, storage,
#      observation and service wells.
#   3. Plugged wells and dry holes. No longer working sites. Shown for
#      completeness.
#   Left out of 2 and 3: locations that were permitted but not drilled, wells
#   in Galveston Bay (OGIM's "offshore") and one water supply well.
#   A well is where the oil or gas is, so its location is not chosen in the way
#   a plant's is. Wells also come in clusters (oil fields), so they are far from
#   being independent observations; the tests below do not allow for this.
#
# Schools are chosen as in the plant scripts: public schools that are open and
# not fully virtual, and all private schools in the NCES file.
#
# The same two comparisons as in compare_public_private_school_distances.R are
# made for each group: the plain one (closest private against closest public
# school) and the one that allows for private schools being fewer ("random
# labelling" among all schools within 10 miles of a site).
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

merge_m    <- 50                 # metres; see "Facilities" above
radius_miles <- 3
pool_miles <- 10
n_draws    <- 5000               # random relabellings
seed       <- 20261222
bin_width  <- 0.25               # miles
m_per_mile <- 1609.344
keep_status <- c("Open", "New")
col_public  <- "#f47230"
col_private <- "#7b5ea7"
ink        <- "#191919"
ink_soft   <- "#666666"

area_label <- "Houston"
crs        <- 32140              # Texas South Central, metres
out_dir    <- file.path("output", "houston")

facility_layers <- c(Crude_Oil_Refineries            = "Refinery",
                     Petroleum_Terminals             = "Petroleum terminal",
                     Stations_Other                  = "Pipeline pumping station",
                     Natural_Gas_Compressor_Stations = "Gas compressor station",
                     Injection_and_Disposal          = "Underground gas storage")
well_layer   <- "Oil_and_Natural_Gas_Wells"
not_drilled  <- c("PERMITTED LOCATION", "CANCELED LOCATION")
not_oil_gas  <- "WATER SUPPLY WELL"
groups <- c(facility = "Oil and gas facilities", well_in_use = "Wells in use",
            well_plugged = "Plugged wells and dry holes")

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
raw_dir <- raw_data_dir()
need_raw_files(raw_dir, c("ogim_v3.1_harris_texas.csv", "nces_public_schools_texas.csv",
                          "nces_private_schools_texas.csv"))

# ---- helpers (as in gas_station_school_distances.R) --------------------------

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
# Groups of records that are one site: within merge_m of each other.
site_groups <- function(xy) {
  d    <- dist_matrix(xy, xy)
  near <- which(d <= merge_m & upper.tri(d), arr.ind = TRUE)
  group <- seq_len(nrow(xy))
  repeat {                                   # join linked records until stable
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

# ---- oil and gas sites -------------------------------------------------------

ogim <- trim_text(read.csv(file.path(raw_dir, "ogim_v3.1_harris_texas.csv"),
                           stringsAsFactors = FALSE,
                           colClasses = c(OGIM_ID = "character", FAC_ID = "character")))
cat("OGIM records in Harris County:", nrow(ogim), "\n")

fac <- ogim[ogim$layer %in% names(facility_layers), ]
n_fac_raw <- nrow(fac)
fac <- fac[fac$OGIM_STATUS != "ABANDONED", ]
n_fac_closed <- n_fac_raw - nrow(fac)
grp <- site_groups(to_xy(fac$LONGITUDE, fac$LATITUDE, crs))
fac <- fac[!duplicated(grp), ]
fac$group <- "facility"
fac$kind  <- unname(facility_layers[fac$layer])
cat("Facility records:", n_fac_raw, "\n")
cat("  dropped, dismantled:", n_fac_closed, "\n")
cat("  dropped, second record of the same site:", n_fac_raw - n_fac_closed - nrow(fac), "\n")
cat("  facilities kept:", nrow(fac), "\n")
print(table(fac$kind))

wells <- ogim[ogim$layer == well_layer, ]
n_wells_raw <- nrow(wells)
drop_nd  <- wells$FAC_TYPE %in% not_drilled | wells$OGIM_STATUS == "PROPOSED"
drop_off <- !drop_nd & wells$ON_OFFSHORE != "ONSHORE"
drop_oth <- !drop_nd & !drop_off & wells$FAC_TYPE %in% not_oil_gas
wells <- wells[!(drop_nd | drop_off | drop_oth), ]
plugged <- wells$OGIM_STATUS == "ABANDONED" | wells$FAC_TYPE == "DRY HOLE"
wells$group <- ifelse(plugged, "well_plugged", "well_in_use")
wells$kind  <- wells$FAC_TYPE
cat("Well records:", n_wells_raw, "\n")
cat("  dropped, permitted but not drilled:", sum(drop_nd), "\n")
cat("  dropped, in Galveston Bay:", sum(drop_off), "\n")
cat("  dropped, water supply well:", sum(drop_oth), "\n")
cat("  wells in use:", sum(!plugged), "\n")
cat("  plugged wells and dry holes:", sum(plugged), "\n")

tank <- sum(ogim$layer == "Tank_Battery")
cat("Not used, natural gas pumps for trucks (OGIM 'tank batteries'):", tank, "\n")
stopifnot(n_fac_raw + n_wells_raw + tank == nrow(ogim))

sites <- rbind(fac, wells)
s_xy  <- to_xy(sites$LONGITUDE, sites$LATITUDE, crs)

# ---- schools, chosen as in the plant scripts ---------------------------------

pub <- trim_text(read.csv(file.path(raw_dir, "nces_public_schools_texas.csv"),
                          stringsAsFactors = FALSE,
                          colClasses = c(NCESSCH = "character", LEAID = "character",
                                         CNTY = "character", LZIP = "character",
                                         GSLO = "character", GSHI = "character")))
pub <- pub[pub$SY_STATUS_TEXT %in% keep_status & pub$VIRTUAL != "Full Virtual" &
           !is.na(pub$LATCOD) & !is.na(pub$LONCOD), ]
prv <- trim_text(read.csv(file.path(raw_dir, "nces_private_schools_texas.csv"),
                          stringsAsFactors = FALSE,
                          colClasses = c(PPIN = "character", ZIP = "character",
                                         STFIP = "character", CNTY = "character",
                                         LOCALE = "character")))

d_pub <- dist_matrix(s_xy, to_xy(pub$LONCOD, pub$LATCOD, crs)) / m_per_mile
d_prv <- dist_matrix(s_xy, to_xy(prv$LON, prv$LAT, crs)) / m_per_mile

j  <- apply(d_pub, 1, which.min)
jv <- apply(d_prv, 1, which.min)
s_pub <- d_pub[cbind(seq_along(j), j)]
s_prv <- d_prv[cbind(seq_along(jv), jv)]

write.csv(data.frame(
    group                      = unname(groups[sites$group]),
    kind                       = sites$kind,
    ogim_layer                 = sites$layer,
    OGIM_ID                    = sites$OGIM_ID,
    site_name                  = sites$FAC_NAME,
    operator                   = sites$OPERATOR,
    ogim_status                = sites$OGIM_STATUS,
    source_date                = sites$SRC_DATE,
    site_lat                   = sites$LATITUDE,
    site_lon                   = sites$LONGITUDE,
    public_NCESSCH             = pub$NCESSCH[j],
    public_school              = pub$SCH_NAME[j],
    public_charter             = as.integer(pub$CHARTER_TEXT[j] == "Yes"),
    public_distance_miles      = round(s_pub, 4),
    private_PPIN               = prv$PPIN[jv],
    private_school             = prv$NAME[jv],
    private_distance_miles     = round(s_prv, 4),
    private_minus_public_miles = round(s_prv - s_pub, 4),
    closest_is                 = ifelse(s_prv < s_pub, "private", "public"),
    n_public_3mi               = rowSums(d_pub <= radius_miles),
    n_private_3mi              = rowSums(d_prv <= radius_miles),
    stringsAsFactors = FALSE),
  file.path(out_dir, "houston_ogim_closest_public_private.csv"), row.names = FALSE, na = "")

# ---- the plants, for comparison ----------------------------------------------

pl <- read.csv(file.path(out_dir, "houston_cbp_closest_public_private.csv"),
               stringsAsFactors = FALSE)
p_pub <- pl$public_distance_miles
p_prv <- pl$private_distance_miles
ps    <- read.csv(file.path("output", "public_vs_private_closest_school.csv"),
                  stringsAsFactors = FALSE)
ps    <- ps[ps$area == area_label, ]

one_row <- function(site, n, pub_d, prv_d, n_pool_pub, n_pool_prv, r_med, r_lo, r_hi,
                    p_rl, w1, w2) {
  data.frame(
    area = area_label, site = site, sites = n,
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
    wilcoxon_p_public_vs_cbp      = w1,
    wilcoxon_p_private_vs_cbp     = w2,
    stringsAsFactors = FALSE, row.names = NULL)
}
rows <- list(cbp = one_row(
  "Concrete batch plants", nrow(pl), p_pub, p_prv,
  ps$public_schools_within_10mi, ps$private_schools_within_10mi,
  ps$random_median_private_miles, ps$random_median_low_2.5pct,
  ps$random_median_high_97.5pct, ps$p_median_random_labelling, NA, NA))

# ---- each group: random labelling, and the test against the plants -----------

set.seed(seed)
for (g in names(groups)) {
  i  <- which(sites$group == g)
  gp <- d_pub[i, , drop = FALSE]
  gv <- d_prv[i, , drop = FALSE]
  near_pub <- which(apply(gp, 2, min) <= pool_miles)
  near_prv <- which(apply(gv, 2, min) <= pool_miles)
  cols  <- c(asplit(gp[, near_pub, drop = FALSE], 2),
             asplit(gv[, near_prv, drop = FALSE], 2))        # one vector per school
  n_prv <- length(near_prv)
  draws <- vapply(seq_len(n_draws), function(k) {
    median(do.call(pmin, cols[sample.int(length(cols), n_prv)]))
  }, numeric(1))
  p_med <- (1 + sum(draws >= median(s_prv[i]))) / (1 + n_draws)

  rows[[g]] <- one_row(
    unname(groups[g]), length(i), s_pub[i], s_prv[i], length(near_pub), n_prv,
    round(mean(draws), 3), round(quantile(draws, 0.025), 3),
    round(quantile(draws, 0.975), 3), signif(p_med, 3),
    signif(rank_sum_p(p_pub, s_pub[i]), 3), signif(rank_sum_p(p_prv, s_prv[i]), 3))
}

res <- do.call(rbind, rows)
rownames(res) <- NULL
write.csv(res, file.path("output", "placebo_ogim_vs_cbp_houston.csv"), row.names = FALSE)

# ---- figure: plants, facilities, wells in use; public left, private right ----

shown <- list(list(pub = p_pub, prv = p_prv, title = "Houston plants",
                   note = sprintf("%d concrete batch plants", nrow(pl)),
                   col = "plants"))
for (g in c("facility", "well_in_use")) {
  i <- which(sites$group == g)
  shown[[length(shown) + 1]] <- list(
    pub = s_pub[i], prv = s_prv[i],
    title = paste("Harris County", tolower(groups[g])),
    note = sprintf("%s %s", format(length(i), big.mark = ","), tolower(groups[g])),
    col = if (g == "facility") "facilities" else "wells_in_use")
}
breaks <- seq(0, ceiling(max(unlist(lapply(shown, function(s) c(s$pub, s$prv)))) /
                         bin_width) * bin_width, by = bin_width)
pct  <- function(x) 100 * hist(x, breaks = breaks, plot = FALSE)$counts / length(x)
ymax <- max(unlist(lapply(shown, function(s) c(pct(s$pub), pct(s$prv)))))

hist_tab <- data.frame(from_miles = breaks[-length(breaks)], to_miles = breaks[-1])
png(file.path(out_dir, "houston_cbp_vs_ogim_distance_hist.png"),
    width = 10, height = 12.6, units = "in", res = 300)
par(mfrow = c(3, 2), mar = c(3.8, 4.2, 3.6, 1), family = "sans")
for (s in shown) {
  h1 <- panel(s$pub, breaks, ymax, col_public,
              paste0(s$title, ": closest public school"), s$note)
  h2 <- panel(s$prv, breaks, ymax, col_private,
              paste0(s$title, ": closest private school"), s$note)
  hist_tab[[paste0("pct_", s$col, "_closest_public")]]  <- round(h1, 2)
  hist_tab[[paste0("pct_", s$col, "_closest_private")]] <- round(h2, 2)
}
invisible(dev.off())
write.csv(hist_tab, file.path(out_dir, "houston_cbp_vs_ogim_distance_hist.csv"),
          row.names = FALSE)

cat("\n")
print(t(res[, c("site", "sites", "median_closest_public_miles",
                "pct_public_within_half_mile", "pct_public_within_1_mile",
                "median_closest_private_miles", "pct_private_within_1_mile",
                "pct_sites_private_farther", "random_median_private_miles",
                "p_median_random_labelling", "wilcoxon_p_public_vs_cbp",
                "wilcoxon_p_private_vs_cbp")]), quote = FALSE)
cat("\nSaved in output/\n")
