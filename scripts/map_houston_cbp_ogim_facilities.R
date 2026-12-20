# ------------------------------------------------------------------------------
# map_houston_cbp_ogim_facilities.R
#
# Maps the Houston concrete batch plants (CBPs) together with the oil and gas
# facilities of Harris County that serve as a placebo for them: refineries,
# petroleum terminals, pipeline pumping stations, natural gas compressor
# stations and underground gas storage sites (see
# scripts/ogim_school_distances.R). Wells are not drawn. The design is the same
# as in the school maps.
#
# Inputs:
#     output/houston/houston_cbp_closest_public_private.csv
#         - from scripts/houston_cbp_school_distances.R
#     output/houston/houston_ogim_closest_public_private.csv
#         - from scripts/ogim_school_distances.R
#     raw data folder / texas_county_boundaries.geojson, houston_primary_roads.geojson
#         - the files that scripts/map_houston_cbp_nearest_school.R uses. Run
#           that script first.
#
# Output:
#     output/houston/houston_cbp_ogim_facilities_map.png
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

m_per_mile <- 1609.344
crs        <- 32140              # Texas South Central state plane, metres
out_dir    <- file.path("output", "houston")

col_plant    <- "#257de0"        # blue triangle, as in the school maps
col_facility <- "#f47230"        # orange; the kind of facility is given by the shape
ink          <- "#191919"
ink_soft     <- "#666666"

# kind of facility -> symbol and size, in the order of the legend
kinds <- data.frame(
  kind = c("Refinery", "Petroleum terminal", "Pipeline pumping station",
           "Gas compressor station", "Underground gas storage"),
  pch  = c(22, 21, 23, 25, 21),
  cex  = c(1.5, 0.95, 0.85, 0.95, 1.5),
  stringsAsFactors = FALSE)
ring <- "Underground gas storage"   # drawn as an open ring: the site is underground

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
raw_dir <- raw_data_dir()
need_raw_files(raw_dir, c("texas_county_boundaries.geojson", "houston_primary_roads.geojson"))

# ---- read --------------------------------------------------------------------

pl  <- read.csv(file.path(out_dir, "houston_cbp_closest_public_private.csv"),
                stringsAsFactors = FALSE)
og  <- read.csv(file.path(out_dir, "houston_ogim_closest_public_private.csv"),
                stringsAsFactors = FALSE)
fac <- og[og$group == "Oil and gas facilities", ]
stopifnot(nrow(fac) > 0, all(fac$kind %in% kinds$kind))

xy <- function(lon, lat) {
  st_coordinates(st_transform(
    st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326), crs))
}
p <- xy(pl$plant_lon, pl$plant_lat)
f <- xy(fac$site_lon, fac$site_lat)

counties <- st_transform(st_read(file.path(raw_dir, "texas_county_boundaries.geojson"),
                                 quiet = TRUE), crs)
roads    <- st_transform(st_read(file.path(raw_dir, "houston_primary_roads.geojson"),
                                 quiet = TRUE), crs)

# ---- map extent --------------------------------------------------------------

pad  <- 2.5 * m_per_mile
xlim <- range(c(p[, 1], f[, 1])) + c(-pad, pad)
ylim <- range(c(p[, 2], f[, 2])) + c(-pad, pad)
frame <- st_as_sfc(st_bbox(c(xmin = xlim[1], xmax = xlim[2],
                             ymin = ylim[1], ymax = ylim[2]), crs = st_crs(crs)))

# ---- draw --------------------------------------------------------------------

mai   <- c(0.15, 0.1, 0.95, 0.1)                 # margins in inches
fig_w <- 9
fig_h <- (fig_w - mai[2] - mai[4]) * diff(ylim) / diff(xlim) + mai[1] + mai[3]
png(file.path(out_dir, "houston_cbp_ogim_facilities_map.png"),
    width = fig_w, height = fig_h, units = "in", res = 300)
par(mai = mai, family = "sans", xpd = FALSE)

plot(NA, xlim = xlim, ylim = ylim, asp = 1, axes = FALSE, xlab = "", ylab = "",
     xaxs = "i", yaxs = "i")

plot(st_geometry(roads), col = "#d9d9d9", lwd = 1.6, add = TRUE)
plot(st_geometry(counties), border = "#9c9c9c", lwd = 0.8, add = TRUE)

# county names, placed inside the frame
inside <- suppressWarnings(st_intersection(st_make_valid(counties), frame))
inside <- inside[as.numeric(st_area(inside)) > 60 * m_per_mile^2 &
                 inside$BASENAME != "Harris", ]
lab <- st_coordinates(suppressWarnings(st_point_on_surface(st_geometry(inside))))
lab[, 1] <- pmin(pmax(lab[, 1], xlim[1] + 3 * m_per_mile), xlim[2] - 3.5 * m_per_mile)
text(lab[, 1], lab[, 2], toupper(inside$BASENAME), col = "#9c9c9c", cex = 0.6, font = 2)

# plants first, facilities on top: the facilities are fewer and lie close together
points(p[, 1], p[, 2], pch = 24, bg = col_plant, col = "white", lwd = 0.7, cex = 0.95)
for (k in rev(seq_len(nrow(kinds)))) {
  i <- fac$kind == kinds$kind[k]
  if (kinds$kind[k] == ring) {
    points(f[i, 1], f[i, 2], pch = 21, bg = NA, col = col_facility, lwd = 2, cex = kinds$cex[k])
  } else {
    points(f[i, 1], f[i, 2], pch = kinds$pch[k], bg = col_facility, col = "white",
           lwd = 0.7, cex = kinds$cex[k])
  }
}

box(col = "#d9d9d9")

# scale bar, bottom left
x0 <- xlim[1] + 0.04 * diff(xlim); y0 <- ylim[1] + 0.04 * diff(ylim)
segments(x0, y0, x0 + 5 * m_per_mile, y0, col = ink, lwd = 2, lend = 1)
text(x0 + 2.5 * m_per_mile, y0, "5 miles", pos = 3, cex = 0.75, col = ink, offset = 0.3)

n_kind  <- as.integer(table(factor(fac$kind, levels = kinds$kind)))
is_ring <- kinds$kind == ring
legend("topright", inset = 0.015, bg = "white", box.col = "#d9d9d9", cex = 0.8,
       text.col = ink,
       legend = c(sprintf("Concrete batch plant (%d)", nrow(pl)),
                  sprintf("%s (%d)", kinds$kind, n_kind)),
       pch    = c(24, kinds$pch),
       pt.bg  = c(col_plant, ifelse(is_ring, NA, col_facility)),
       col    = c("white", ifelse(is_ring, col_facility, "white")),
       pt.lwd = c(0.7, ifelse(is_ring, 2, 0.7)),
       pt.cex = c(1.1, pmin(kinds$cex * 1.1, 1.4)))

mtext("Houston concrete batch plants and Harris County oil and gas facilities",
      side = 3, line = 2.6, adj = 0, cex = 1.15, font = 2, col = ink)
mtext(sprintf(paste0("%d confirmed plants and %d oil and gas facilities. Oil and gas",
                     " wells are not shown."), nrow(pl), nrow(fac)),
      side = 3, line = 1.3, adj = 0, cex = 0.82, col = ink_soft)
mtext(paste0("Plants: TCEQ permits, locations checked by hand (mid-2021). Facilities: ",
             "OGIM database v3.1, sources dated 2015 to 2024."),
      side = 3, line = 0.2, adj = 0, cex = 0.66, col = ink_soft)

invisible(dev.off())
cat("Plants ", nrow(pl), ", oil and gas facilities ", nrow(fac), " (",
    paste(sprintf("%s %d", tolower(kinds$kind), n_kind), collapse = ", "), ")\n", sep = "")
cat("Map saved in output/houston\n")
