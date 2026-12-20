# ------------------------------------------------------------------------------
# download_gas_stations_osm.R
#
# Downloads the location of every gas station that OpenStreetMap (OSM) has in
# Harris County, Texas, and in Cook County, Illinois. Gas stations are used as
# a "placebo" for the concrete batch plants: another kind of site whose
# distance to schools can be measured in the same way.
#
# A gas station is any OSM feature tagged amenity=fuel inside the county
# boundary. Stations drawn as an outline (a "way" or "relation") are given the
# centre of the outline as their location.
#
# The data come from the Overpass API, a public query service for OSM. No key is
# needed. Run from the project root.
#
# Output (one row per OSM feature), one file per county:
#     raw_data/osm_gas_stations_harris_texas.csv
#     raw_data/osm_gas_stations_cook_illinois.csv
#
# OSM is edited every day, so a later download returns a slightly different
# list. A file that is already there is therefore skipped; the column
# osm_data_as_of records the date of the data. To download again, delete the
# file first.
#
# OpenStreetMap data is (c) OpenStreetMap contributors and is available under
# the Open Database License (https://www.openstreetmap.org/copyright).
# ------------------------------------------------------------------------------

library(jsonlite)

counties <- list(
  harris_texas  = list(state = "US-TX", county = "Harris County"),
  cook_illinois = list(state = "US-IL", county = "Cook County")
)

# The public Overpass servers are often busy, so several are tried in turn.
endpoints <- c("https://overpass-api.de/api/interpreter",
               "https://overpass.private.coffee/api/interpreter",
               "https://maps.mail.ru/osm/tools/overpass/api/interpreter")
tries <- 6

tags_kept <- c("name", "brand", "operator", "access", "addr:housenumber",
               "addr:street", "addr:city", "addr:postcode")

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
out_dir <- raw_data_dir()
dir.create(out_dir, showWarnings = FALSE)

options(HTTPUserAgent = "research-script (R)", timeout = 300)

overpass <- function(query) {
  wait <- 10
  for (i in seq_len(tries)) {
    ep  <- endpoints[(i - 1) %% length(endpoints) + 1]
    res <- tryCatch(suppressWarnings(
      fromJSON(paste0(ep, "?data=", URLencode(query, reserved = TRUE)))),
      error = function(e) NULL)
    if (!is.null(res) && !is.null(res$elements)) return(res)
    message("  no answer from ", ep, "; waiting ", wait, " seconds")
    Sys.sleep(wait)
    wait <- wait * 2
  }
  stop("The Overpass servers did not answer. Try again later.", call. = FALSE)
}

download_county <- function(cfg, out_file) {
  query <- sprintf(paste0(
    '[out:json][timeout:180];',
    'area["ISO3166-2"="%s"]->.st;',
    'rel(area.st)["boundary"="administrative"]["admin_level"="6"]["name"="%s"];',
    'map_to_area->.c;',
    'nwr(area.c)["amenity"="fuel"];',
    'out tags center;'), cfg$state, cfg$county)
  res <- overpass(query)
  e   <- res$elements

  # nodes have lat / lon; ways and relations have the centre of their outline
  lat <- if (!is.null(e$lat)) e$lat else rep(NA_real_, nrow(e))
  lon <- if (!is.null(e$lon)) e$lon else rep(NA_real_, nrow(e))
  if (!is.null(e$center)) {
    lat <- ifelse(is.na(lat), e$center$lat, lat)
    lon <- ifelse(is.na(lon), e$center$lon, lon)
  }
  tag <- function(k) if (k %in% names(e$tags)) e$tags[[k]] else rep(NA_character_, nrow(e))

  st <- data.frame(osm_type = e$type, osm_id = format(e$id, scientific = FALSE, trim = TRUE),
                   lat = lat, lon = lon, stringsAsFactors = FALSE)
  for (k in tags_kept) st[[gsub(":", "_", k, fixed = TRUE)]] <- tag(k)
  st$county         <- cfg$county
  st$osm_data_as_of <- res$osm3s$timestamp_osm_base
  st <- st[order(st$osm_type, st$osm_id), ]

  stopifnot(nrow(st) > 0, !anyNA(st$lat), !anyNA(st$lon),
            !anyDuplicated(paste(st$osm_type, st$osm_id)))
  write.csv(st, out_file, row.names = FALSE, na = "")
  cat("Saved", nrow(st), "gas stations in", cfg$county, "(OSM data as of",
      st$osm_data_as_of[1], ") to", out_file, "\n")
}

for (nm in names(counties)) {
  out_file <- file.path(out_dir, paste0("osm_gas_stations_", nm, ".csv"))
  if (file.exists(out_file)) {
    cat("Already there, not downloaded again:", out_file, "\n")
  } else {
    download_county(counties[[nm]], out_file)
    Sys.sleep(5)                                   # be polite to the server
  }
}
