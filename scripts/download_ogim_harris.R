# ------------------------------------------------------------------------------
# download_ogim_harris.R
#
# Downloads the oil and gas sites in Harris County, Texas, from the Oil and Gas
# Infrastructure Mapping (OGIM) database, version 3.1, of Environmental Defense
# Fund and MethaneSAT (https://doi.org/10.5281/zenodo.24505991). Oil and gas
# sites are used as a second "placebo" for the concrete batch plants, next to
# the gas stations: another kind of site, this time industrial, whose distance
# to schools can be measured in the same way.
#
# OGIM is one file of 3.8 GB that covers the whole world. It is not downloaded.
# The script reads only the Harris County records straight from Zenodo, which
# the file format (GeoPackage) allows, and saves them as one small file. This
# takes a few minutes, most of it for the wells. No key is needed.
#
# Which records. Every record of the OGIM layers listed in `layers` below (the
# layers that hold sites, as points) that lies inside Harris County, by the
# Census county outline that scripts/describe_texas_327320.R downloads. Layers
# left out: pipelines, basins, fields and license blocks (lines and areas, not
# sites), the production layer (the output of wells that are already in the
# wells layer) and the well pads found by machine learning (not for the U.S.).
#
# Output (one row per OGIM record):
#     raw_data/ogim_v3.1_harris_texas.csv
#     raw_data/ogim_v3.1_data_catalog.csv   - OGIM's list of its own sources;
#                                             SRC_REF_ID in the first file
#                                             refers to SRC_ID in this one
#
# A file that is already there is skipped. To download again, delete it first.
# OGIM is available under the Creative Commons Attribution 4.0 license.
#
# Run from the project root, after scripts/describe_texas_327320.R.
# ------------------------------------------------------------------------------

library(sf)

ogim_url <- "https://zenodo.org/records/24505991/files/OGIM_v3.1.gpkg"
harris_geoid <- "48201"
layers <- c("Oil_and_Natural_Gas_Wells", "Crude_Oil_Refineries", "Petroleum_Terminals",
            "Natural_Gas_Compressor_Stations", "Gathering_and_Processing",
            "Stations_Other", "Injection_and_Disposal", "Tank_Battery",
            "LNG_Facilities", "Equipment_and_Components", "Offshore_Platforms",
            "Natural_Gas_Flaring_Detections")

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
out_dir <- raw_data_dir()
need_raw_files(out_dir, "texas_county_boundaries.geojson")
out_file <- file.path(out_dir, "ogim_v3.1_harris_texas.csv")
cat_file <- file.path(out_dir, "ogim_v3.1_data_catalog.csv")

if (file.exists(out_file) && file.exists(cat_file)) {
  cat("Already there, not downloaded again:", out_file, "\n")
  quit(save = "no")
}

# Settings for reading part of a remote file (GDAL's /vsicurl/).
Sys.setenv(GDAL_HTTP_USERAGENT = "research-script (R)", GDAL_HTTP_MAX_RETRY = "5",
           GDAL_HTTP_RETRY_DELAY = "5", CPL_VSIL_CURL_ALLOWED_EXTENSIONS = ".gpkg",
           GDAL_DISABLE_READDIR_ON_OPEN = "EMPTY_DIR", VSI_CACHE = "TRUE",
           VSI_CACHE_SIZE = "200000000")
remote <- paste0("/vsicurl/", ogim_url)

counties <- st_read(file.path(out_dir, "texas_county_boundaries.geojson"), quiet = TRUE)
harris   <- st_transform(counties[counties$GEOID == harris_geoid, ], 4326)
stopifnot(nrow(harris) == 1)
box <- st_as_text(st_as_sfc(st_bbox(harris)))       # the file is searched by this box
sf_use_s2(FALSE)                                     # plain geometry is enough here

missing_layers <- setdiff(layers, st_layers(remote, do_count = FALSE)$name)
if (length(missing_layers)) {
  stop("Not in the OGIM file: ", paste(missing_layers, collapse = ", "), call. = FALSE)
}

parts <- list()
for (l in layers) {
  x <- st_read(remote, layer = l, wkt_filter = box, quiet = TRUE)
  if (nrow(x)) {
    x <- x[lengths(suppressMessages(st_intersects(x, harris))) > 0, ]   # box -> county
  }
  cat(sprintf("%-34s %6d records in Harris County\n", l, nrow(x)))
  if (!nrow(x)) next
  df <- st_drop_geometry(x)
  df[] <- lapply(df, as.character)                  # layers differ in their columns
  parts[[l]] <- cbind(layer = l, df, stringsAsFactors = FALSE)
}

all_cols <- unique(unlist(lapply(parts, names)))
ogim <- do.call(rbind, lapply(parts, function(p) {
  p[setdiff(all_cols, names(p))] <- NA_character_
  p[all_cols]
}))
rownames(ogim) <- NULL
stopifnot(nrow(ogim) > 0, !anyNA(ogim$LATITUDE), !anyNA(ogim$LONGITUDE),
          !anyDuplicated(paste(ogim$layer, ogim$OGIM_ID)))

catalog <- st_drop_geometry(st_read(remote, layer = "Data_Catalog", quiet = TRUE))
stopifnot(all(ogim$SRC_REF_ID %in% as.character(catalog$SRC_ID)))

write.csv(ogim, out_file, row.names = FALSE, na = "")
write.csv(catalog, cat_file, row.names = FALSE, na = "")
cat("Saved", nrow(ogim), "OGIM records in Harris County to", out_file, "\n")
cat("Saved OGIM's list of sources to", cat_file, "\n")
