# ------------------------------------------------------------------------------
# cook_school_demographics_near_cbp.R
#
# Who goes to school near a concrete batch plant (CBP) in Cook County, Illinois
# (Chicago)? The same comparison as scripts/houston_school_demographics_near_cbp.R
# makes for Houston: the race and ethnicity of students, and for public schools
# the share from low-income families, in schools that are near a plant and in
# the other schools of the county.
#
# Every figure is weighted by enrollment: it is a share of students, not an
# average of school percentages. Only students in kindergarten to grade 12
# (K-12) count.
#
# Schools. All schools located in Cook County with at least one K-12 student.
#   Public (charter schools included): open, not fully virtual, school year
#     2024-25. K-12 students = all students less prekindergarten. Schools with
#     no enrollment figure, with prekindergarten only, or with no students drop
#     out.
#   Private: the schools that answered the 2023-24 Private School Universe
#     Survey. K-12 students = NUMSTUDS, which leaves out prekindergarten.
#
# Near a plant. A school is near a plant if it lies within `near_miles` of any
# of the active Cook County plants, in a straight line. The comparison is
# repeated for the other distances in `rings_miles`.
#
# Race and ethnicity. Private schools report it for K-12 students. Public
# schools report it for all their students, prekindergarten included, and the
# file has no count by grade and race together. The K-12 count of each group in
# a public school is therefore taken as the school's K-12 students times the
# group's share of all its students. The same is done for students eligible for
# free or reduced-price lunch.
#
# Two things differ from Houston, both because of what Illinois reports.
#   * In about one public school in ten the counts by race add up to slightly
#     less than total enrollment (by 0.05 percent over the county). A group's
#     share is therefore taken out of the students whose race is reported.
#   * Free or reduced-price lunch has no figure for 148 schools with a sixth of
#     the students, mostly in well-off suburban districts. The low-income share
#     is computed over the schools that have a figure, so it is too high for
#     the county as a whole, and the output gives the coverage on each side.
#
# Test. Whether the difference between near and other schools in the share of a
# group could be chance: the "near" label is moved at random among the schools
# of the same kind (public, private) `n_draws` times, and the actual difference
# is set against the differences this gives. The school is the unit.
#
# Inputs
#   raw data folder (see README):
#     nces_public_school_characteristics_illinois.csv
#         - from scripts/download_public_school_characteristics.R
#     nces_pss_2023_24_illinois.csv  - from scripts/download_pss_private_schools.R
#     nces_private_schools_illinois.csv - from scripts/download_schools_nces.R
#   output/cook/cook_cbp_closest_public_private.csv
#         - from scripts/cook_cbp_school_distances.R (plant locations)
#
# Outputs, the same four tables and figure as for Houston:
#     output/cook/cook_schools_cbp_distance_demographics.csv
#     output/cook/cook_school_demographics_near_cbp.csv
#     output/cook/cook_school_demographics_near_cbp_test.csv
#     output/cook/cook_student_distance_to_cbp_by_group.csv
#     output/cook/cook_school_demographics_near_cbp.png
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

near_miles  <- 1                       # main definition of "near a plant"
rings_miles <- c(0.5, 1, 2)            # all distances reported
n_draws     <- 5000
seed        <- 20261224
m_per_mile  <- 1609.344
crs         <- 26971                   # Illinois East state plane, metres
state_fips  <- "17"
county_fips <- "031"                   # Cook County
keep_status <- c("Open", "New")
out_dir     <- file.path("output", "cook")

groups <- c(hispanic = "Hispanic", black = "Black", white = "White", asian = "Asian",
            other = "Other or two or more races")
col_near  <- "#f47230"
col_other <- "#9c9c9c"
ink       <- "#191919"
ink_soft  <- "#666666"

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
raw_dir <- raw_data_dir()
need_raw_files(raw_dir, c("nces_public_school_characteristics_illinois.csv",
                          "nces_pss_2023_24_illinois.csv", "nces_private_schools_illinois.csv"))

to_xy <- function(lon, lat) {
  pts <- st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326)
  st_coordinates(st_transform(pts, crs))
}
num <- function(x) {                   # negative values are codes for "no figure"
  x <- suppressWarnings(as.numeric(x))
  ifelse(x < 0, NA, x)
}
zero_if_na <- function(x) ifelse(is.na(x), 0, x)

# ---- public schools ----------------------------------------------------------

pub <- read.csv(file.path(raw_dir, "nces_public_school_characteristics_illinois.csv"),
                stringsAsFactors = FALSE, colClasses = c(NCESSCH = "character", CNTY = "character"))
pub <- pub[trimws(pub$SY_STATUS_TEXT) %in% keep_status & trimws(pub$VIRTUAL) != "Full Virtual" &
           pub$CNTY == paste0(state_fips, county_fips) & !is.na(pub$LATCOD) & !is.na(pub$LONCOD), ]
n_pub_all <- nrow(pub)

member <- num(pub$MEMBER)
no_fig <- is.na(member)
k12    <- member - zero_if_na(num(pub$PK))
race   <- cbind(hispanic = num(pub$HI), black = num(pub$BL), white = num(pub$WH),
                asian = num(pub$AS_),
                other = zero_if_na(num(pub$AM)) + zero_if_na(num(pub$HP)) + num(pub$TR))
race_n   <- rowSums(race)                      # students whose race is reported
frl_rate <- num(pub$TOTFRL) / member           # missing where the school has no figure

keep <- !no_fig & k12 > 0
stopifnot(!anyNA(race[keep, ]), all(race_n[keep] > 0), all(race_n[keep] <= member[keep]),
          all(k12[keep] >= 0))
public <- data.frame(
  kind = "Public", school_id = pub$NCESSCH, school = pub$SCH_NAME,
  charter = as.integer(trimws(pub$CHARTER_TEXT) == "Yes"),
  lat = pub$LATCOD, lon = pub$LONCOD, k12 = k12,
  race / race_n * k12,                         # K-12 students of each group
  low_income = frl_rate * k12,
  stringsAsFactors = FALSE)[keep, ]
cat("Public schools in Cook County, open and not virtual:", n_pub_all, "\n")
cat("  dropped, no enrollment figure:", sum(no_fig), "\n")
cat("  dropped, no K-12 students (prekindergarten only, or empty):", sum(!no_fig & k12 == 0), "\n")
cat("  kept:", nrow(public), "with", format(sum(public$k12), big.mark = ","), "K-12 students\n")
cat("  race counts short of enrollment in", sum(race_n[keep] < member[keep]), "schools, by",
    round(100 * (1 - sum(race_n[keep]) / sum(member[keep])), 2), "percent of students\n")
cat("  without a free or reduced-price lunch figure:", sum(is.na(public$low_income)),
    "schools with", round(100 * sum(public$k12[is.na(public$low_income)]) / sum(public$k12), 1),
    "percent of the K-12 students\n")

# ---- private schools ---------------------------------------------------------

pss <- read.csv(file.path(raw_dir, "nces_pss_2023_24_illinois.csv"), colClasses = "character")
loc <- read.csv(file.path(raw_dir, "nces_private_schools_illinois.csv"), colClasses = "character")
pss <- pss[pss$PSTANSI == state_fips & pss$PCNTY == county_fips, ]
pss <- merge(pss, loc[, c("PPIN", "LAT", "LON")], by = "PPIN")
k12v <- num(pss$NUMSTUDS)
racev <- cbind(hispanic = num(pss$P320), black = num(pss$P325), white = num(pss$P330),
               asian = num(pss$P316),
               other = num(pss$P310) + num(pss$P318) + num(pss$P332))
stopifnot(nrow(pss) > 0, !anyNA(k12v), !anyNA(racev), all(rowSums(racev) == k12v), all(k12v > 0))
private <- data.frame(
  kind = "Private", school_id = pss$PPIN, school = pss$PINST, charter = NA,
  lat = as.numeric(pss$LAT), lon = as.numeric(pss$LON), k12 = k12v, racev,
  low_income = NA_real_, stringsAsFactors = FALSE)
cat("Private schools in Cook County:", nrow(private), "with",
    format(sum(private$k12), big.mark = ","), "K-12 students\n")

# ---- distance from each school to the closest active plant -------------------

schools <- rbind(public, private)
pl   <- read.csv(file.path(out_dir, "cook_cbp_closest_public_private.csv"),
                 stringsAsFactors = FALSE)
pl   <- pl[pl$active == 1, ]
cat("Active plants:", nrow(pl), "\n")
s_xy <- to_xy(schools$lon, schools$lat)
p_xy <- to_xy(pl$plant_lon, pl$plant_lat)
d    <- sqrt(outer(s_xy[, 1], p_xy[, 1], "-")^2 + outer(s_xy[, 2], p_xy[, 2], "-")^2) / m_per_mile
schools$closest_plant_id    <- pl$plant_id[apply(d, 1, which.min)]
schools$closest_plant_miles <- apply(d, 1, min)
schools$plants_within_1mi   <- rowSums(d <= 1)

out <- schools
num_cols <- c("k12", names(groups), "low_income")
out[num_cols] <- lapply(out[num_cols], round, 2)
out$closest_plant_miles <- round(out$closest_plant_miles, 4)
names(out)[match(num_cols, names(out))] <-
  c("k12_students", paste0("k12_", names(groups)), "k12_low_income")
write.csv(out, file.path(out_dir, "cook_schools_cbp_distance_demographics.csv"),
          row.names = FALSE, na = "")

# ---- shares of students, near a plant and elsewhere --------------------------

# share of K-12 students in each group, in percent, for a set of schools
shares <- function(s) {
  sh <- colSums(s[names(groups)]) / sum(s$k12)
  li <- !is.na(s$low_income)
  c(100 * sh, low_income = if (any(li)) 100 * sum(s$low_income[li]) / sum(s$k12[li]) else NA)
}
kinds <- list(Public = schools$kind == "Public", Private = schools$kind == "Private",
              `Public and private` = rep(TRUE, nrow(schools)))

rows <- list()
for (k in names(kinds)) for (r in rings_miles) {
  near <- schools$closest_plant_miles <= r
  for (side in c("near", "other")) {
    s <- schools[kinds[[k]] & (if (side == "near") near else !near), ]
    sh <- shares(s)
    rows[[length(rows) + 1]] <- data.frame(
      kind = k, near_miles = r,
      side = if (side == "near") "Within the distance of a plant" else "Other schools",
      schools = nrow(s), k12_students = round(sum(s$k12)),
      pct_of_k12_students = round(100 * sum(s$k12) / sum(schools$k12[kinds[[k]]]), 1),
      pct_hispanic = round(sh[["hispanic"]], 1), pct_black = round(sh[["black"]], 1),
      pct_white = round(sh[["white"]], 1), pct_asian = round(sh[["asian"]], 1),
      pct_other = round(sh[["other"]], 1),
      pct_low_income = if (k == "Public") round(sh[["low_income"]], 1) else NA,
      pct_students_with_low_income_figure =
        if (k == "Public") round(100 * sum(s$k12[!is.na(s$low_income)]) / sum(s$k12), 1) else NA,
      stringsAsFactors = FALSE)
  }
}
res <- do.call(rbind, rows)
write.csv(res, file.path(out_dir, "cook_school_demographics_near_cbp.csv"),
          row.names = FALSE, na = "")

# ---- test at the main distance: move the "near" label among schools ----------

set.seed(seed)
tests <- list()
for (k in c("Public", "Private")) {
  s    <- schools[kinds[[k]], ]
  near <- s$closest_plant_miles <= near_miles
  gap  <- function(lab) shares(s[lab, ]) - shares(s[!lab, ])
  actual <- gap(near)
  draws  <- vapply(seq_len(n_draws), function(i) gap(sample(near)), actual)
  p <- (1 + rowSums(abs(draws) >= abs(actual), na.rm = TRUE)) / (1 + n_draws)
  what <- if (k == "Public") names(actual) else names(groups)
  tests[[k]] <- data.frame(
    kind = k, near_miles = near_miles,
    group = c(groups, low_income = "Low income (free or reduced-price lunch)")[what],
    pct_near = round(shares(s[near, ])[what], 1), pct_other = round(shares(s[!near, ])[what], 1),
    difference_points = round(actual[what], 1),
    random_low_2.5pct  = round(apply(draws[what, , drop = FALSE], 1, quantile, 0.025, na.rm = TRUE), 1),
    random_high_97.5pct = round(apply(draws[what, , drop = FALSE], 1, quantile, 0.975, na.rm = TRUE), 1),
    p_value = signif(p[what], 3), stringsAsFactors = FALSE, row.names = NULL)
}
tests <- do.call(rbind, tests)
rownames(tests) <- NULL
write.csv(tests, file.path(out_dir, "cook_school_demographics_near_cbp_test.csv"),
          row.names = FALSE)

# ---- distance to the closest plant, for the typical student of each group ----

w_median <- function(x, w) { o <- order(x); x[o][which(cumsum(w[o]) >= sum(w) / 2)[1]] }
dist_rows <- list()
for (k in names(kinds)) {
  s <- schools[kinds[[k]], ]
  for (g in c("all", names(groups), if (k == "Public") "low_income")) {
    w  <- if (g == "all") s$k12 else s[[g]]
    ok <- !is.na(w)
    dist_rows[[length(dist_rows) + 1]] <- data.frame(
      kind = k,
      group = c(all = "All students", groups,
                low_income = "Low income (free or reduced-price lunch)")[[g]],
      k12_students = round(sum(w[ok])),
      median_miles_to_closest_plant = round(w_median(s$closest_plant_miles[ok], w[ok]), 2),
      mean_miles_to_closest_plant = round(weighted.mean(s$closest_plant_miles[ok], w[ok]), 2),
      pct_within_half_mile = round(100 * sum(w[ok & s$closest_plant_miles <= 0.5]) / sum(w[ok]), 1),
      pct_within_1_mile = round(100 * sum(w[ok & s$closest_plant_miles <= 1]) / sum(w[ok]), 1),
      pct_within_2_miles = round(100 * sum(w[ok & s$closest_plant_miles <= 2]) / sum(w[ok]), 1),
      stringsAsFactors = FALSE)
  }
}
by_group <- do.call(rbind, dist_rows)
write.csv(by_group, file.path(out_dir, "cook_student_distance_to_cbp_by_group.csv"),
          row.names = FALSE)

# ---- figure: shares near a plant and elsewhere, public and private -----------

png(file.path(out_dir, "cook_school_demographics_near_cbp.png"),
    width = 10, height = 5.2, units = "in", res = 300)
par(mfrow = c(1, 2), mar = c(4.2, 4.2, 4.6, 1), family = "sans")
for (k in c("Public", "Private")) {
  t  <- tests[tests$kind == k, ]
  n  <- res[res$kind == k & res$near_miles == near_miles, ]
  m  <- rbind(t$pct_near, t$pct_other)
  lab <- c("Hispanic", "Black", "White", "Asian", "Other", "Low\nincome")[seq_len(nrow(t))]
  bp <- barplot(m, beside = TRUE, col = c(col_near, col_other), border = "white",
                ylim = c(0, 100), axes = FALSE, names.arg = rep("", ncol(m)))
  axis(2, las = 1, col = NA, col.ticks = "#b0b0b0", col.axis = ink_soft, cex.axis = 0.85)
  abline(h = seq(20, 100, 20), col = "#e6e6e6", lwd = 0.8)
  barplot(m, beside = TRUE, col = c(col_near, col_other), border = "white", axes = FALSE,
          names.arg = rep("", ncol(m)), add = TRUE)
  text(bp, m + 3, sprintf("%.0f", m), cex = 0.72, col = ink)
  mtext(lab, side = 1, at = colMeans(bp), line = 1.2, cex = 0.8, col = ink_soft, padj = 0.5)
  mtext("Percent of K-12 students", side = 2, line = 2.8, cex = 0.8, col = ink_soft)
  mtext(paste(k, "schools"), side = 3, line = 2.6, adj = 0, font = 2, cex = 1, col = ink)
  mtext(sprintf("Within %g mile of a plant: %d schools, %s students", near_miles,
                n$schools[1], format(n$k12_students[1], big.mark = ",")),
        side = 3, line = 1.4, adj = 0, cex = 0.72, col = col_near)
  mtext(sprintf("Other schools: %d schools, %s students", n$schools[2],
                format(n$k12_students[2], big.mark = ",")),
        side = 3, line = 0.4, adj = 0, cex = 0.72, col = ink_soft)
}
invisible(dev.off())

# ---- print -------------------------------------------------------------------

options(width = 220)
cat("\n"); print(res, row.names = FALSE)
cat("\n"); print(tests, row.names = FALSE)
cat("\n"); print(by_group, row.names = FALSE)
cat("\nSaved in output/cook\n")
