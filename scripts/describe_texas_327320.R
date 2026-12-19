# ------------------------------------------------------------------------------
# describe_texas_327320.R
#
# Descriptive statistics for concrete batch plants (NAICS 327320, Ready-Mix
# Concrete Manufacturing) in Texas, 1998-2023, from County Business Patterns.
#
# Run from the project folder, after download_cbp_327320.R:
#     source("scripts/describe_texas_327320.R")
#
# Inputs
#     raw_data/cbp_327320_county.csv
#     raw_data/cbp_327320_zip.csv
#   plus two small reference files that this script downloads once (it needs
#   CENSUS_API_KEY for that) and then re-uses:
#     raw_data/cbp_327320_texas_state.csv   - statewide total by year
#     raw_data/texas_county_names.csv       - county FIPS codes and names
#   and county outlines for the map, also downloaded once (no key needed):
#     raw_data/texas_county_boundaries.geojson
#
# Outputs (folder output/texas)
#     tx_establishments_by_year.csv   - the main table
#     tx_size_class_by_year.csv       - plants by employment size, 1998-2016
#     tx_top_counties.csv             - largest counties
#     tx_county_panel.csv             - county x year counts (zeros filled in)
#     tx_zip_panel.csv                - ZIP x year counts (zeros filled in)
#     tx_establishments_by_year.png   - chart
#     tx_county_classes_1998_2016.csv - each county's class for the map
#     tx_county_map_1998_2016.png     - map: counties with no plants, and
#                                       counties that never had more than 2
#     tx_plants_in_small_counties.csv - plants in counties with 1 or 2 plants,
#     tx_plants_in_small_counties.png   before and after the 2017 rule change
#
# How to read the counts
#   * 1998-2016: establishment counts were never withheld, so a county or ZIP
#     code that is absent from the data has zero plants. The panels fill those
#     in as 0.
#   * 2017-2023: the Census Bureau does not publish cells with fewer than 3
#     establishments. An absent county or ZIP code then has 0, 1 or 2 plants;
#     the panels leave those as NA. The STATEWIDE total is still complete in
#     every year, which is why it is downloaded separately.
#   * Counts are employer establishments (locations with paid employees).
# ------------------------------------------------------------------------------

library(jsonlite)

state_fips     <- "48"
state_name     <- "Texas"
n_counties     <- 254            # number of counties in Texas
last_full_year <- 2016           # last year before the "<3 establishments" rule
naics_code     <- "327320"
# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
raw_dir        <- if (file.exists("raw_data_path.txt"))
                    trimws(readLines("raw_data_path.txt", n = 1, warn = FALSE)) else "raw_data"
out_dir        <- file.path("output", "texas")
base_url       <- "https://api.census.gov/data"

dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# ---- read the downloaded files -----------------------------------------------

county <- read.csv(file.path(raw_dir, "cbp_327320_county.csv"),
                   colClasses = "character")
zip    <- read.csv(file.path(raw_dir, "cbp_327320_zip.csv"),
                   colClasses = "character")
county$YEAR <- as.integer(county$YEAR); county$ESTAB <- as.numeric(county$ESTAB)
zip$YEAR    <- as.integer(zip$YEAR);    zip$ESTAB    <- as.numeric(zip$ESTAB)
years <- sort(unique(county$YEAR))

# Texas counties
tx_cty_all <- county[county$state == state_fips, ]
tx_cty     <- tx_cty_all[tx_cty_all$EMPSZES == "001", ]      # totals only

# Texas ZIP codes: 750xx-799xx, plus 885xx (El Paso) and 733xx (Austin).
# ZIP 99999 ("unclassified") cannot be assigned to a state and is left out.
zip3   <- substr(zip$ZIPCODE, 1, 3)
is_tx  <- (zip3 >= "750" & zip3 <= "799") | zip3 %in% c("885", "733")
tx_zip <- zip[is_tx & zip$EMPSZES == "001", ]

# ---- reference data from the API (downloaded once, then cached) --------------

read_url <- function(u) {
  con <- url(u, open = "rb"); on.exit(close(con))
  paste(readLines(con, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}
api_table <- function(u) {
  m  <- fromJSON(read_url(u))
  df <- as.data.frame(m[-1, , drop = FALSE], stringsAsFactors = FALSE)
  names(df) <- m[1, ]
  df
}
need_key <- function() {
  key <- Sys.getenv("CENSUS_API_KEY")
  if (!nzchar(key)) stop("CENSUS_API_KEY is not set (needed once, to download ",
                         "the statewide totals and county names).")
  key
}

# Statewide total for one year (complete in every year, including 2017+)
state_total <- function(year, key) {
  vars      <- names(fromJSON(read_url(sprintf("%s/%d/cbp/variables.json",
                                               base_url, year)))$variables)
  naics_var <- grep("^NAICS[0-9]{4}$", vars, value = TRUE)[1]
  get       <- intersect(c("ESTAB", "EMPSZES", "LFO"), vars)
  df <- api_table(sprintf("%s/%d/cbp?get=%s&for=state:%s&%s=%s&key=%s",
                          base_url, year, paste(get, collapse = ","),
                          state_fips, naics_var, naics_code, key))
  if ("EMPSZES" %in% names(df)) df <- df[df$EMPSZES == "001", ]
  if ("LFO" %in% names(df))     df <- df[df$LFO == "001", ]
  as.numeric(df$ESTAB[1])
}

state_file <- file.path(raw_dir, "cbp_327320_texas_state.csv")
if (file.exists(state_file)) {
  state <- read.csv(state_file)
} else {
  key <- need_key()
  message("Downloading statewide totals ...")
  state <- data.frame(YEAR = years,
                      ESTAB = vapply(years, function(y) {
                        Sys.sleep(0.3)
                        tryCatch(state_total(y, key),
                                 error = function(e) NA_real_)
                      }, numeric(1)))
  write.csv(state, state_file, row.names = FALSE)
}
if (!all(years %in% state$YEAR[!is.na(state$ESTAB)])) {
  warning("Statewide totals are missing for some years; delete ", state_file,
          " and run again to retry.", call. = FALSE)
}

names_file <- file.path(raw_dir, "texas_county_names.csv")
if (file.exists(names_file)) {
  cty_names <- read.csv(names_file, colClasses = "character")
} else {
  key <- need_key()
  message("Downloading county names ...")
  nm <- api_table(sprintf(
    "%s/2023/cbp?get=NAME&for=county:*&in=state:%s&NAICS2017=00&key=%s",
    base_url, state_fips, key))
  cty_names <- data.frame(
    FIPS = paste0(nm$state, nm$county),
    COUNTY_NAME = sub(paste0(" County, ", state_name, "$"), "", nm$NAME),
    stringsAsFactors = FALSE)
  cty_names <- cty_names[order(cty_names$FIPS), ]
  write.csv(cty_names, names_file, row.names = FALSE)
}

# ---- 1. establishments by year -----------------------------------------------

by_year <- function(d, id) {
  do.call(rbind, lapply(years, function(y) {
    x <- d$ESTAB[d$YEAR == y]
    data.frame(YEAR = y, total = sum(x), n = length(x),
               mean = round(mean(x), 2), median = median(x), max = max(x))
  }))
}
cy <- by_year(tx_cty, "FIPS")
zy <- by_year(tx_zip, "ZIPCODE")
full <- years <= last_full_year

tab <- data.frame(
  YEAR                    = years,
  state_total             = state$ESTAB[match(years, state$YEAR)],
  county_file_total       = cy$total,
  zip_file_total          = zy$total,
  counties_with_plants    = cy$n,
  counties_with_no_plants = ifelse(full, n_counties - cy$n, NA),
  mean_per_county         = cy$mean,     # among counties shown in the data
  median_per_county       = cy$median,
  max_in_one_county       = cy$max,
  zips_with_plants        = zy$n,
  max_in_one_zip          = zy$max,
  pct_of_state_in_county_file = round(100 * cy$total /
                                  state$ESTAB[match(years, state$YEAR)], 1),
  pct_of_state_in_zip_file    = round(100 * zy$total /
                                  state$ESTAB[match(years, state$YEAR)], 1),
  county_zip_data_complete    = ifelse(full, "yes", "no (<3 not published)")
)
write.csv(tab, file.path(out_dir, "tx_establishments_by_year.csv"),
          row.names = FALSE)

cat("\n", state_name, "- NAICS", naics_code,
    "establishments by year\n\n")
print(tab[, c("YEAR", "state_total", "county_file_total", "zip_file_total",
              "counties_with_plants", "counties_with_no_plants",
              "max_in_one_county", "zips_with_plants")], row.names = FALSE)

chg <- function(a, b) {
  va <- tab$state_total[tab$YEAR == a]; vb <- tab$state_total[tab$YEAR == b]
  sprintf("%d to %d: %g -> %g (%+.1f%%)", a, b, va, vb, 100 * (vb / va - 1))
}
cat("\nChange in the statewide total\n ",
    chg(min(years), last_full_year), "\n ",
    chg(last_full_year, max(years)), "\n ",
    chg(min(years), max(years)), "\n")

# ---- 2. plants by employment size, 1998-2016 ---------------------------------
# (the county file has no size breakdown for 2012 and 2013)

size_codes <- c("212" = "<5", "220" = "5-9", "230" = "10-19", "241" = "20-49",
                "242" = "50-99", "251" = "100-249", "252" = "250-499",
                "254" = "500-999", "260" = "1000+")
sz <- tx_cty_all[tx_cty_all$EMPSZES %in% names(size_codes) &
                   tx_cty_all$YEAR <= last_full_year, ]
size_tab <- tapply(sz$ESTAB, list(sz$YEAR, sz$EMPSZES), sum)
size_tab <- size_tab[, intersect(names(size_codes), colnames(size_tab)),
                     drop = FALSE]
colnames(size_tab) <- size_codes[colnames(size_tab)]
size_tab <- size_tab[, colSums(size_tab, na.rm = TRUE) > 0, drop = FALSE]
size_out <- data.frame(YEAR = as.integer(rownames(size_tab)), size_tab,
                       check.names = FALSE)
write.csv(size_out, file.path(out_dir, "tx_size_class_by_year.csv"),
          row.names = FALSE)
cat("\nPlants by number of employees (", min(years), "-", last_full_year,
    ")\n\n", sep = "")
print(size_out, row.names = FALSE)

# ---- 3. county and ZIP panels (wide: one row per place, one column per year) -

make_panel <- function(d, id, all_ids) {
  m <- matrix(NA_real_, nrow = length(all_ids), ncol = length(years),
              dimnames = list(all_ids, years))
  m[cbind(match(d[[id]], all_ids), match(d$YEAR, years))] <- d$ESTAB
  m[, full][is.na(m[, full])] <- 0      # absent before 2017 = truly zero
  m
}
# Texas county FIPS codes are the odd numbers 48001 ... 48507 (254 counties).
# Built directly so that counties with no businesses at all are still listed.
all_fips <- sort(unique(c(sprintf("%s%03d", state_fips,
                                  seq(1, 2 * n_counties - 1, by = 2)),
                          tx_cty$FIPS)))
cty_panel <- make_panel(tx_cty, "FIPS", all_fips)
zip_panel <- make_panel(tx_zip, "ZIPCODE", sort(unique(tx_zip$ZIPCODE)))

cty_out <- data.frame(
  FIPS = all_fips,
  COUNTY_NAME = cty_names$COUNTY_NAME[match(all_fips, cty_names$FIPS)],
  cty_panel, check.names = FALSE)
zip_out <- data.frame(ZIPCODE = rownames(zip_panel), zip_panel,
                      check.names = FALSE)
write.csv(cty_out, file.path(out_dir, "tx_county_panel.csv"), row.names = FALSE)
write.csv(zip_out, file.path(out_dir, "tx_zip_panel.csv"), row.names = FALSE)

# ---- 4. largest counties -----------------------------------------------------

show_years <- as.character(c(min(years), 2007, last_full_year, max(years)))
top <- cty_out[order(-cty_out[[as.character(last_full_year)]]),
               c("FIPS", "COUNTY_NAME", show_years)][1:15, ]
top$share_of_state_pct <- round(
  100 * top[[as.character(last_full_year)]] /
    tab$state_total[tab$YEAR == last_full_year], 1)
write.csv(top, file.path(out_dir, "tx_top_counties.csv"), row.names = FALSE)
cat("\nLargest 15 counties, ranked on ", last_full_year,
    " (share of state is for ", last_full_year, "; NA after ", last_full_year,
    " = fewer than 3, not published)\n\n", sep = "")
print(top, row.names = FALSE)

# How concentrated are the plants? (last complete year)
x <- cty_panel[, as.character(last_full_year)]
cat("\nDistribution of plants per county in ", last_full_year, " (all ",
    length(x), " counties)\n", sep = "")
print(table(cut(x, c(-Inf, 0, 1, 2, 5, 10, Inf),
                labels = c("0", "1", "2", "3-5", "6-10", "11+"))))

# ---- 5. chart ----------------------------------------------------------------

png(file.path(out_dir, "tx_establishments_by_year.png"),
    width = 1600, height = 1000, res = 200)
par(mar = c(4, 4.5, 3, 1))
plot(tab$YEAR, tab$state_total, type = "o", pch = 16, lwd = 2,
     ylim = c(0, max(tab$state_total, na.rm = TRUE) * 1.08),
     xlab = "Year", ylab = "Establishments", las = 1,
     main = paste0("Ready-mix concrete plants in ", state_name,
                   " (NAICS ", naics_code, ")"))
lines(tab$YEAR, tab$county_file_total, type = "o", pch = 1, lty = 2,
      col = "#1f77b4")
lines(tab$YEAR, tab$zip_file_total, type = "o", pch = 2, lty = 3,
      col = "#d95f02")
abline(v = last_full_year + 0.5, col = "grey50", lty = 3)
text(last_full_year + 0.6, 0, "cells with <3 plants\nno longer published",
     adj = c(0, 0), cex = 0.7, col = "grey30")
legend("topleft", bty = "n", cex = 0.8,
       legend = c("Statewide total", "Sum of published counties",
                  "Sum of published ZIP codes"),
       lty = c(1, 2, 3), pch = c(16, 1, 2), lwd = c(2, 1, 1),
       col = c("black", "#1f77b4", "#d95f02"))
invisible(dev.off())

# ---- 6. map: counties with no plants / never more than 2, 1998-2016 ----------

# Classify every county on its yearly counts over the complete years
p_full   <- cty_panel[, full, drop = FALSE]
cty_min  <- apply(p_full, 1, min)
cty_max  <- apply(p_full, 1, max)
n_yrs    <- sum(full)
class_levels <- c("No plant in any year",
                  "1 or 2 plants in every year",
                  "Never more than 2 plants, none in some years",
                  "3 or more plants in at least one year")
cty_class <- ifelse(cty_max == 0, class_levels[1],
             ifelse(cty_min >= 1 & cty_max <= 2, class_levels[2],
             ifelse(cty_max <= 2, class_levels[3], class_levels[4])))

# County outlines (downloaded once from the Census Bureau, then cached)
geo_file <- file.path(raw_dir, "texas_county_boundaries.geojson")
if (!file.exists(geo_file)) {
  message("Downloading county boundaries ...")
  writeLines(read_url(paste0(
    "https://tigerweb.geo.census.gov/arcgis/rest/services/TIGERweb/",
    "State_County/MapServer/1/query?where=STATE%3D%27", state_fips, "%27",
    "&outFields=GEOID,BASENAME&outSR=4326&maxAllowableOffset=0.005",
    "&geometryPrecision=4&f=geojson")), geo_file)
}
geo <- fromJSON(geo_file, simplifyVector = FALSE)$features

# Each county as a list of rings (matrices of longitude / latitude)
rings_of <- function(geom) {
  polys <- if (geom$type == "MultiPolygon") geom$coordinates
           else list(geom$coordinates)
  lapply(polys, function(pl) {
    matrix(unlist(pl[[1]]), ncol = 2, byrow = TRUE)     # outer ring only
  })
}
shapes <- lapply(geo, function(f) rings_of(f$geometry))
names(shapes) <- vapply(geo, function(f) f$properties$GEOID, character(1))
geo_names <- vapply(geo, function(f) f$properties$BASENAME, character(1))

# Fill in any county name the CBP name list did not have
no_name <- is.na(cty_out$COUNTY_NAME)
cty_out$COUNTY_NAME[no_name] <- geo_names[match(cty_out$FIPS[no_name],
                                                names(shapes))]
write.csv(cty_out, file.path(out_dir, "tx_county_panel.csv"), row.names = FALSE)

classes <- data.frame(
  FIPS = all_fips, COUNTY_NAME = cty_out$COUNTY_NAME,
  min_plants = cty_min, max_plants = cty_max,
  years_with_a_plant = rowSums(p_full > 0), years_covered = n_yrs,
  class = cty_class, stringsAsFactors = FALSE)
write.csv(classes, file.path(out_dir, "tx_county_classes_1998_2016.csv"),
          row.names = FALSE)

class_n <- table(factor(cty_class, levels = class_levels))
cat("\nCounties by class, ", min(years), "-", last_full_year, "\n", sep = "")
print(data.frame(class = class_levels, counties = as.integer(class_n)),
      row.names = FALSE, right = FALSE)

class_cols <- c("#969696", "#08519c", "#9ecae1", "#e6954a")
names(class_cols) <- class_levels

all_xy <- do.call(rbind, unlist(shapes, recursive = FALSE))
png(file.path(out_dir, "tx_county_map_1998_2016.png"),
    width = 2000, height = 1900, res = 220)
par(mar = c(0.5, 0.5, 3, 0.5))
plot(NA, xlim = range(all_xy[, 1]), ylim = range(all_xy[, 2]),
     asp = 1 / cos(mean(range(all_xy[, 2])) * pi / 180),
     axes = FALSE, xlab = "", ylab = "",
     main = paste0("Ready-mix concrete plants by county, ", state_name, ", ",
                   min(years), "-", last_full_year))
for (f in names(shapes)) {
  for (r in shapes[[f]]) {
    polygon(r[, 1], r[, 2], border = "white", lwd = 0.6,
            col = class_cols[cty_class[match(f, all_fips)]])
  }
}
legend("bottomleft", bty = "n", cex = 0.75, pt.cex = 1.6, pch = 22,
       col = "grey40", pt.bg = class_cols,
       legend = sprintf("%s (%d counties)", class_levels, class_n),
       title = paste0("Yearly counts, ", min(years), "-", last_full_year),
       title.adj = 0)
invisible(dev.off())

# ---- 7. plants in counties with 1 or 2 plants, before and after 2017 ---------
#
# From 2017 on, a county with 1 or 2 plants is not published. So in every year
#     plants in counties with 1 or 2  =  statewide total
#                                        - plants in counties with 3 or more
# Through 2016 both sides can be computed, which checks the identity; from 2017
# only the right-hand side can, and it tells us how many plants are hidden.

st      <- tab$state_total
ge3     <- colSums(cty_panel * (cty_panel >= 3), na.rm = TRUE)
n_ge3   <- colSums(cty_panel >= 3, na.rm = TRUE)
is_small <- cty_panel >= 1 & cty_panel <= 2
small_obs   <- ifelse(full, colSums(cty_panel * is_small, na.rm = TRUE), NA)
n_small_obs <- ifelse(full, colSums(is_small, na.rm = TRUE), NA)
small_implied <- st - ge3

small_tab <- data.frame(
  YEAR                         = years,
  state_total                  = st,
  counties_with_3plus          = n_ge3,
  plants_in_3plus_counties     = ge3,
  plants_in_1to2_observed      = small_obs,        # counted directly (<=2016)
  plants_in_1to2_implied       = small_implied,    # state total - 3plus
  pct_of_state_in_1to2         = round(100 * small_implied / st, 1),
  counties_with_1to2_observed  = n_small_obs,
  # after 2016 the number of such counties is unknown; these are its limits
  counties_with_1to2_min       = ifelse(full, n_small_obs,
                                        ceiling(small_implied / 2)),
  counties_with_1to2_max       = ifelse(full, n_small_obs,
                                        pmin(small_implied, n_counties - n_ge3)),
  basis = ifelse(full, "observed", "implied (hidden by disclosure rule)")
)
write.csv(small_tab, file.path(out_dir, "tx_plants_in_small_counties.csv"),
          row.names = FALSE)

cat("\nPlants in counties with 1 or 2 plants\n\n")
print(small_tab[, c("YEAR", "state_total", "counties_with_3plus",
                    "plants_in_3plus_counties", "plants_in_1to2_observed",
                    "plants_in_1to2_implied", "pct_of_state_in_1to2",
                    "counties_with_1to2_min", "counties_with_1to2_max")],
      row.names = FALSE)
cat("\nCheck, ", min(years), "-", last_full_year,
    ": observed equals implied in every year? ",
    all(small_obs[full] == small_implied[full]), "\n", sep = "")
avg <- function(x, sel) round(mean(x[sel]), 1)
cat("Average per year           ", min(years), "-", last_full_year, "   ",
    last_full_year + 1, "-", max(years), "\n",
    "  plants in 1-2 counties      ", avg(small_implied, full), "       ",
    avg(small_implied, !full), "\n",
    "  share of state total (%)    ", avg(small_tab$pct_of_state_in_1to2, full),
    "        ", avg(small_tab$pct_of_state_in_1to2, !full), "\n",
    "  counties with 3+ plants     ", avg(n_ge3, full), "        ",
    avg(n_ge3, !full), "\n", sep = "")

png(file.path(out_dir, "tx_plants_in_small_counties.png"),
    width = 1600, height = 1000, res = 200)
par(mar = c(4, 4.5, 3, 1))
plot(years, small_implied, type = "n", las = 1,
     ylim = c(0, max(small_implied) * 1.25),
     xlab = "Year", ylab = "Plants",
     main = paste0("Plants in ", state_name,
                   " counties that have only 1 or 2 plants"))
lines(years[full], small_implied[full], type = "o", pch = 16, lwd = 2)
lines(years[!full], small_implied[!full], type = "o", pch = 1, lwd = 2,
      lty = 2, col = "#d95f02")
abline(v = last_full_year + 0.5, col = "grey50", lty = 3)
legend("topleft", bty = "n", cex = 0.8,
       legend = c("Counted directly from county data",
                  "Implied: statewide total minus published counties"),
       lty = c(1, 2), pch = c(16, 1), lwd = 2, col = c("black", "#d95f02"))
invisible(dev.off())

cat("\nTables, charts and map saved in ", out_dir, "\n", sep = "")
