# ------------------------------------------------------------------------------
# map_cook_cbp_nearest_school.R
#
# The Cook County, Illinois counterpart of
# scripts/map_houston_cbp_nearest_school.R. Map of the active concrete batch
# plants (CBPs) in Cook County and, for each plant, the closest public school
# (charter schools included), joined by a line.
#
# Only active plants are drawn (column `active` = 1; see
# scripts/cook_cbp_school_distances.R), to match the Houston plant list.
#
# Inputs:
#     output/cook/cook_cbp_closest_school.csv
#         - from scripts/cook_cbp_school_distances.R
#     raw data folder / chicago_county_boundaries.geojson
#         - county outlines, cut at the Lake Michigan shoreline. Downloaded here
#           once from the Census Bureau cartographic boundary files (2023,
#           1:500,000) if missing.
#     raw data folder / chicago_primary_roads.geojson
#         - freeways, for orientation only. Downloaded here once from the
#           Census Bureau TIGER/Line files (2023 primary roads) if missing.
#           The map is still drawn if that download fails.
#
# Output:
#     output/cook/cook_cbp_closest_school_map.png
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

crs_map    <- 26971          # Illinois East state plane (NAD83), metres
m_per_mile <- 1609.344

# Colours: one per group, each also has its own symbol shape
col_plant   <- "#257de0"     # blue triangle
col_public  <- "#f47230"     # orange circle
col_charter <- "#00b894"     # aqua square
ink         <- "#191919"
ink_soft    <- "#666666"

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
raw_dir <- raw_data_dir()
out_dir <- file.path("output", "cook")

# ---- read --------------------------------------------------------------------

cl <- read.csv(file.path(out_dir, "cook_cbp_closest_school.csv"),
               colClasses = c(NCESSCH = "character"), stringsAsFactors = FALSE)
cl <- cl[cl$active == 1, ]

xy <- function(lon, lat) {
  st_coordinates(st_transform(
    st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326),
    crs_map))
}
p  <- xy(cl$plant_lon,  cl$plant_lat)
s  <- xy(cl$school_lon, cl$school_lat)
sch <- !duplicated(cl$NCESSCH)            # a school can be closest to 2+ plants

# ---- map extent --------------------------------------------------------------

pad  <- 2.5 * m_per_mile
xlim <- range(c(p[, 1], s[, 1])) + c(-pad, pad)
ylim <- range(c(p[, 2], s[, 2])) + c(-pad, pad)
frame <- st_as_sfc(st_bbox(c(xmin = xlim[1], xmax = xlim[2],
                             ymin = ylim[1], ymax = ylim[2]), crs = st_crs(crs_map)))

# ---- county outlines and freeways (downloaded once, then kept) ---------------

# Downloads a zipped Census shapefile and keeps the part near the map.
fetch_near_map <- function(url, out_file) {
  zip <- tempfile(fileext = ".zip")
  download.file(url, zip, mode = "wb", quiet = TRUE)
  dir <- tempfile(); unzip(zip, exdir = dir)
  us  <- st_read(dir, quiet = TRUE)
  box <- st_transform(st_buffer(frame, 20 * m_per_mile), st_crs(us))
  st_write(us[lengths(st_intersects(us, box)) > 0, ], out_file, quiet = TRUE)
}

county_file <- file.path(raw_dir, "chicago_county_boundaries.geojson")
if (!file.exists(county_file)) {
  message("Downloading county boundaries ...")
  fetch_near_map(paste0("https://www2.census.gov/geo/tiger/GENZ2023/shp/",
                        "cb_2023_us_county_500k.zip"), county_file)
}
counties <- st_transform(st_read(county_file, quiet = TRUE), crs_map)

roads_file <- file.path(raw_dir, "chicago_primary_roads.geojson")
if (!file.exists(roads_file)) {
  try(fetch_near_map(paste0("https://www2.census.gov/geo/tiger/TIGER2023/PRIMARYROADS/",
                            "tl_2023_us_primaryroads.zip"), roads_file), silent = TRUE)
}
roads <- if (file.exists(roads_file))
           st_transform(st_read(roads_file, quiet = TRUE), crs_map) else NULL
if (is.null(roads)) message("Freeways not available; drawing the map without them.")

# ---- draw --------------------------------------------------------------------

mai   <- c(0.15, 0.1, 0.95, 0.1)                 # margins in inches
fig_w <- 9
fig_h <- (fig_w - mai[2] - mai[4]) * diff(ylim) / diff(xlim) + mai[1] + mai[3]
png(file.path(out_dir, "cook_cbp_closest_school_map.png"),
    width = fig_w, height = fig_h, units = "in", res = 300)
par(mai = mai, family = "sans", xpd = FALSE)

plot(NA, xlim = xlim, ylim = ylim, asp = 1, axes = FALSE, xlab = "", ylab = "",
     xaxs = "i", yaxs = "i")

if (!is.null(roads)) plot(st_geometry(roads), col = "#d9d9d9", lwd = 1.6, add = TRUE)
plot(st_geometry(counties), border = "#9c9c9c", lwd = 0.8, add = TRUE)

# county names, placed inside the frame (Indiana counties are marked as such)
inside <- suppressWarnings(st_intersection(st_make_valid(counties), frame))
inside <- inside[as.numeric(st_area(inside)) > 60 * m_per_mile^2 &
                 !(inside$NAME == "Cook" & inside$STUSPS == "IL"), ]
lab <- st_coordinates(suppressWarnings(st_point_on_surface(st_geometry(inside))))
lab[, 1] <- pmin(pmax(lab[, 1], xlim[1] + 3 * m_per_mile), xlim[2] - 3.5 * m_per_mile)
text(lab[, 1], lab[, 2],
     toupper(ifelse(inside$STUSPS == "IL", inside$NAME,
                    paste0(inside$NAME, ", ", inside$STUSPS))),
     col = "#9c9c9c", cex = 0.6, font = 2)

# Lake Michigan is the area east of the shoreline with no county outline
lake <- xy(-87.57, 41.95)
if (lake[1] > xlim[1] && lake[1] < xlim[2] && lake[2] > ylim[1] && lake[2] < ylim[2]) {
  text(lake[1], lake[2], "Lake\nMichigan", col = "#9c9c9c", cex = 0.7, font = 3)
}

# plant -> closest school
segments(p[, 1], p[, 2], s[, 1], s[, 2], col = ink_soft, lwd = 0.9)

is_ch <- cl$charter[sch] == 1
points(s[sch, 1][!is_ch], s[sch, 2][!is_ch], pch = 21, bg = col_public,
       col = "white", lwd = 0.7, cex = 0.95)
points(s[sch, 1][is_ch], s[sch, 2][is_ch], pch = 22, bg = col_charter,
       col = "white", lwd = 0.7, cex = 1.0)
points(p[, 1], p[, 2], pch = 24, bg = col_plant, col = "white", lwd = 0.7, cex = 0.95)

box(col = "#d9d9d9")

# scale bar, bottom left
x0 <- xlim[1] + 0.04 * diff(xlim); y0 <- ylim[1] + 0.04 * diff(ylim)
segments(x0, y0, x0 + 5 * m_per_mile, y0, col = ink, lwd = 2, lend = 1)
text(x0 + 2.5 * m_per_mile, y0, "5 miles", pos = 3, cex = 0.75, col = ink, offset = 0.3)

legend("topright", inset = 0.015, bg = "white", box.col = "#d9d9d9", cex = 0.8,
       text.col = ink, pt.cex = c(1.1, 1.1, 1.15, NA),
       legend = c(sprintf("Concrete batch plant (%d)", nrow(cl)),
                  sprintf("Closest school, not charter (%d)", sum(!is_ch)),
                  sprintf("Closest school, charter (%d)", sum(is_ch)),
                  "Plant to its closest school"),
       pch = c(24, 21, 22, NA), pt.bg = c(col_plant, col_public, col_charter, NA),
       col = c("white", "white", "white", ink_soft), lty = c(NA, NA, NA, 1),
       lwd = c(0.7, 0.7, 0.7, 0.9))

mtext("Cook County concrete batch plants and the closest public school to each",
      side = 3, line = 2.6, adj = 0, cex = 1.15, font = 2, col = ink)
mtext(sprintf(paste0("%d active plants; %d different schools are the closest to at",
                     " least one plant. Median distance %.2f miles, longest %.2f."),
              nrow(cl), sum(sch), median(cl$distance_miles), max(cl$distance_miles)),
      side = 3, line = 1.3, adj = 0, cex = 0.82, col = ink_soft)
mtext(paste0("Plants: Illinois EPA permit listing, active facilities, locations not checked by ",
             "hand. Schools: NCES, school year 2024-25, public and charter."),
      side = 3, line = 0.2, adj = 0, cex = 0.66, col = ink_soft)

invisible(dev.off())
cat("Map saved in", out_dir, "\n")
cat("Plants:", nrow(cl), " distinct closest schools:", sum(sch),
    "(charter:", sum(is_ch), ")\n")
cat("Plants whose closest school is beyond 3 miles:", sum(cl$distance_miles > 3), "\n")
