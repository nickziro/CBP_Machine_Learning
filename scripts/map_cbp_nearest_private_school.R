# ------------------------------------------------------------------------------
# map_cbp_nearest_private_school.R
#
# Companion maps to scripts/map_houston_cbp_nearest_school.R and
# scripts/map_cook_cbp_nearest_school.R. For Houston and for Cook County, maps
# the concrete batch plants (CBPs) and, for each plant, the closest PRIVATE
# school, joined by a line. The design is the same as in the public school
# maps, so that the two can be placed next to each other.
#
# The frame of each map is drawn around the plants, their closest private
# schools and their closest public schools. It is therefore somewhat larger than
# the frame of the public school map, because private schools are farther away.
#
# Cook County: active plants only (see scripts/cook_cbp_school_distances.R).
#
# Inputs:
#     output/<area>/<area>_cbp_closest_public_private.csv
#         - from the two distance scripts
#     raw data folder / county outlines and freeways, the files that the public
#       school map scripts download. Run those scripts first.
#
# Outputs:
#     output/houston/houston_cbp_closest_private_school_map.png
#     output/cook/cook_cbp_closest_private_school_map.png
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

m_per_mile <- 1609.344

col_plant   <- "#257de0"     # blue triangle, as in the public school maps
col_private <- "#7b5ea7"     # purple diamond
ink         <- "#191919"
ink_soft    <- "#666666"

areas <- list(
  houston = list(
    title        = "Houston",
    plants_note  = "Plants: TCEQ permits, locations checked by hand (mid-2021).",
    crs          = 32140,                       # Texas South Central state plane, metres
    active_only  = FALSE,
    county_file  = "texas_county_boundaries.geojson",
    name_field   = "BASENAME",
    home_county  = "Harris",
    roads_file   = "houston_primary_roads.geojson",
    lake         = NULL),
  cook = list(
    title        = "Cook County",
    plants_note  = "Plants: Illinois EPA permit listing, active facilities, locations not checked by hand.",
    crs          = 26971,                       # Illinois East state plane, metres
    active_only  = TRUE,
    county_file  = "chicago_county_boundaries.geojson",
    name_field   = "NAME",
    home_county  = "Cook",
    roads_file   = "chicago_primary_roads.geojson",
    lake         = c(-87.57, 41.95))            # where to write "Lake Michigan"
)

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
raw_dir <- raw_data_dir()
need_raw_files(raw_dir, unlist(lapply(areas, function(a) c(a$county_file, a$roads_file))))

for (a in names(areas)) {
  cfg     <- areas[[a]]
  out_dir <- file.path("output", a)

  # ---- read ------------------------------------------------------------------

  cl <- read.csv(file.path(out_dir, paste0(a, "_cbp_closest_public_private.csv")),
                 colClasses = c(private_PPIN = "character"), stringsAsFactors = FALSE)
  if (cfg$active_only) cl <- cl[cl$active == 1, ]

  xy <- function(lon, lat) {
    st_coordinates(st_transform(
      st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326),
      cfg$crs))
  }
  p   <- xy(cl$plant_lon,   cl$plant_lat)
  s   <- xy(cl$private_lon, cl$private_lat)
  pub <- xy(cl$public_lon,  cl$public_lat)      # only to set the frame
  sch <- !duplicated(cl$private_PPIN)           # a school can be closest to 2+ plants

  counties <- st_transform(st_read(file.path(raw_dir, cfg$county_file), quiet = TRUE), cfg$crs)
  roads    <- st_transform(st_read(file.path(raw_dir, cfg$roads_file),  quiet = TRUE), cfg$crs)

  # ---- map extent ------------------------------------------------------------

  pad  <- 2.5 * m_per_mile
  xlim <- range(c(p[, 1], s[, 1], pub[, 1])) + c(-pad, pad)
  ylim <- range(c(p[, 2], s[, 2], pub[, 2])) + c(-pad, pad)
  frame <- st_as_sfc(st_bbox(c(xmin = xlim[1], xmax = xlim[2],
                               ymin = ylim[1], ymax = ylim[2]), crs = st_crs(cfg$crs)))

  # ---- draw ------------------------------------------------------------------

  mai   <- c(0.15, 0.1, 0.95, 0.1)               # margins in inches
  fig_w <- 9
  fig_h <- (fig_w - mai[2] - mai[4]) * diff(ylim) / diff(xlim) + mai[1] + mai[3]
  png(file.path(out_dir, paste0(a, "_cbp_closest_private_school_map.png")),
      width = fig_w, height = fig_h, units = "in", res = 300)
  par(mai = mai, family = "sans", xpd = FALSE)

  plot(NA, xlim = xlim, ylim = ylim, asp = 1, axes = FALSE, xlab = "", ylab = "",
       xaxs = "i", yaxs = "i")

  plot(st_geometry(roads), col = "#d9d9d9", lwd = 1.6, add = TRUE)
  plot(st_geometry(counties), border = "#9c9c9c", lwd = 0.8, add = TRUE)

  # county names, placed inside the frame (counties of another state are marked)
  inside <- suppressWarnings(st_intersection(st_make_valid(counties), frame))
  nm     <- inside[[cfg$name_field]]
  other  <- if ("STUSPS" %in% names(inside)) inside$STUSPS != "IL" else rep(FALSE, nrow(inside))
  keep   <- as.numeric(st_area(inside)) > 60 * m_per_mile^2 & !(nm == cfg$home_county & !other)
  inside <- inside[keep, ]
  lab <- st_coordinates(suppressWarnings(st_point_on_surface(st_geometry(inside))))
  lab[, 1] <- pmin(pmax(lab[, 1], xlim[1] + 3 * m_per_mile), xlim[2] - 3.5 * m_per_mile)
  text(lab[, 1], lab[, 2],
       toupper(ifelse(other[keep], paste0(nm[keep], ", ", inside$STUSPS), nm[keep])),
       col = "#9c9c9c", cex = 0.6, font = 2)

  if (!is.null(cfg$lake)) {
    lake <- xy(cfg$lake[1], cfg$lake[2])
    if (lake[1] > xlim[1] && lake[1] < xlim[2] && lake[2] > ylim[1] && lake[2] < ylim[2]) {
      text(lake[1], lake[2], "Lake\nMichigan", col = "#9c9c9c", cex = 0.7, font = 3)
    }
  }

  # plant -> closest private school
  segments(p[, 1], p[, 2], s[, 1], s[, 2], col = ink_soft, lwd = 0.9)
  points(s[sch, 1], s[sch, 2], pch = 23, bg = col_private, col = "white", lwd = 0.7,
         cex = 1.0)
  points(p[, 1], p[, 2], pch = 24, bg = col_plant, col = "white", lwd = 0.7, cex = 0.95)

  box(col = "#d9d9d9")

  # scale bar, bottom left
  x0 <- xlim[1] + 0.04 * diff(xlim); y0 <- ylim[1] + 0.04 * diff(ylim)
  segments(x0, y0, x0 + 5 * m_per_mile, y0, col = ink, lwd = 2, lend = 1)
  text(x0 + 2.5 * m_per_mile, y0, "5 miles", pos = 3, cex = 0.75, col = ink, offset = 0.3)

  legend("topright", inset = 0.015, bg = "white", box.col = "#d9d9d9", cex = 0.8,
         text.col = ink, pt.cex = c(1.1, 1.15, NA),
         legend = c(sprintf("Concrete batch plant (%d)", nrow(cl)),
                    sprintf("Closest private school (%d)", sum(sch)),
                    "Plant to its closest private school"),
         pch = c(24, 23, NA), pt.bg = c(col_plant, col_private, NA),
         col = c("white", "white", ink_soft), lty = c(NA, NA, 1), lwd = c(0.7, 0.7, 0.9))

  who <- if (cfg$active_only) "active plants" else "confirmed plants"
  mtext(paste0(cfg$title, " concrete batch plants and the closest private school to each"),
        side = 3, line = 2.6, adj = 0, cex = 1.15, font = 2, col = ink)
  mtext(sprintf(paste0("%d %s; %d different private schools are the closest to at",
                       " least one plant. Median distance %.2f miles, longest %.2f."),
                nrow(cl), who, sum(sch), median(cl$private_distance_miles),
                max(cl$private_distance_miles)),
        side = 3, line = 1.3, adj = 0, cex = 0.82, col = ink_soft)
  mtext(paste0(cfg$plants_note, " Private schools: NCES, school year 2023-24, ",
               "voluntary survey, some schools missing."),
        side = 3, line = 0.2, adj = 0, cex = 0.66, col = ink_soft)

  invisible(dev.off())
  cat(cfg$title, ": plants ", nrow(cl), ", distinct closest private schools ", sum(sch),
      ", median ", round(median(cl$private_distance_miles), 2), " mi, longest ",
      round(max(cl$private_distance_miles), 2), " mi\n", sep = "")
}
cat("Maps saved in output/houston and output/cook\n")
