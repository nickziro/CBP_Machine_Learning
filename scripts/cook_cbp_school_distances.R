# ------------------------------------------------------------------------------
# cook_cbp_school_distances.R
#
# The Cook County, Illinois (Chicago) counterpart of
# scripts/houston_cbp_school_distances.R. For each ready-mix concrete plant
# (CBP) in Cook County, finds every public school (charter schools included)
# within `radius_miles` and computes the straight-line distance between the
# plant and the school.
#
# Inputs (raw data folder, see README):
#     Illinois_CBPs_permit_listing.txt    - plants, from the Illinois EPA
#     nces_public_schools_illinois.csv    - from scripts/download_schools_nces.R
#     nces_public_schools_indiana.csv     - same; Cook County borders Indiana
#
# Outputs, in output/cook/:
#     cook_cbp_school_pairs_3mi.csv   - one row per plant-school pair within the
#                                       radius, with the distance
#     cook_cbp_school_summary_3mi.csv - one row per plant: number of schools
#                                       nearby and the nearest one
#     cook_cbp_closest_school.csv     - one row per plant: its closest school at
#                                       any distance (not capped at 3 mi)
#
# Which plants. The Illinois listing has every facility that ever held a permit
# or registration, including closed ones. All Cook County facilities are kept
# in the output files, with the column `active`:
#     active = 1  the selected permit is GRANTED and there is no cease date
#     active = 0  the facility has ceased (permit withdrawn, cease date present)
# The active plants are the counterpart of the Houston list, which holds only
# operating plants. The figures and the numbers printed below use active plants.
# Unlike the Houston plants, these locations have NOT been checked by hand.
#
# Which schools. As in the Houston script, a school counts if it is within the
# radius, whichever county it is in. For Cook County that includes schools in
# neighbouring Illinois counties and in Indiana. The columns school_state and
# school_in_cook allow the pairs to be restricted to Cook County schools.
#
# Distances are straight-line ("as the crow flies"), point to point. Both sets
# of coordinates are projected to Illinois East state plane (NAD83, EPSG:26971,
# metres). Checked against ellipsoidal geodesic distances, every pair agrees to
# within 0.2 metres. The school point is the NCES geocode of the school's
# street address, not the edge of its grounds.
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

radius_miles  <- 3
m_per_mile    <- 1609.344
plant_county  <- "COOK"
cook_fips     <- "17031"            # county FIPS code of Cook County, Illinois
crs_m         <- 26971              # Illinois East state plane (NAD83), metres
keep_status   <- c("Open", "New")   # drops "Inactive" and "Future" schools
drop_virtual  <- TRUE               # drops fully virtual schools (no campus)

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
raw_dir <- raw_data_dir()
school_files <- c("nces_public_schools_illinois.csv", "nces_public_schools_indiana.csv")
need_raw_files(raw_dir, c("Illinois_CBPs_permit_listing.txt", school_files))
out_dir <- file.path("output", "cook")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# ---- read --------------------------------------------------------------------

il <- read.delim(file.path(raw_dir, "Illinois_CBPs_permit_listing.txt"),
                 stringsAsFactors = FALSE, check.names = FALSE, quote = "",
                 colClasses = "character")
il <- il[toupper(trimws(il$County)) == plant_county, ]
plants <- data.frame(
  plant_id     = il[["ID Number"]],
  plant_name   = il$Name,
  plant_city   = il$City,
  active       = as.integer(il$Status == "GRANTED" & !nzchar(il$Ceased_Date)),
  permit_type  = il$Type,
  ceased_date  = il$Ceased_Date,
  plant_lat    = as.numeric(il$Latitude),
  plant_lon    = as.numeric(il$Longitude),
  stringsAsFactors = FALSE
)
plants <- plants[order(plants$plant_id), ]
stopifnot(!anyDuplicated(plants$plant_id), !anyNA(plants$plant_lat), !anyNA(plants$plant_lon))
cat("Cook County plants in the Illinois listing:", nrow(plants),
    " active:", sum(plants$active), " ceased:", sum(plants$active == 0), "\n")

schools <- do.call(rbind, lapply(school_files, function(f) {
  read.csv(file.path(raw_dir, f), stringsAsFactors = FALSE,
           colClasses = c(NCESSCH = "character", LEAID = "character",
                          CNTY = "character", LZIP = "character",
                          GSLO = "character", GSHI = "character"))
}))
# The Indiana file pads some text with trailing spaces (the state is "IN ").
is_text <- vapply(schools, is.character, logical(1))
schools[is_text] <- lapply(schools[is_text], trimws)
cat("Schools in the NCES files (Illinois and Indiana):", nrow(schools), "\n")

# ---- choose schools ----------------------------------------------------------

n0 <- nrow(schools)
schools <- schools[schools$SY_STATUS_TEXT %in% keep_status, ]
cat("  dropped, not operating (status not in", paste(keep_status, collapse = "/"), "):",
    n0 - nrow(schools), "\n")

if (drop_virtual) {
  n1 <- nrow(schools)
  schools <- schools[schools$VIRTUAL != "Full Virtual", ]
  cat("  dropped, fully virtual:", n1 - nrow(schools), "\n")
}

n2 <- nrow(schools)
schools <- schools[!is.na(schools$LATCOD) & !is.na(schools$LONCOD), ]
cat("  dropped, no coordinates:", n2 - nrow(schools), "\n")

schools$TOTAL[!is.na(schools$TOTAL) & schools$TOTAL < 0] <- NA   # NCES missing codes
schools$charter <- as.integer(schools$CHARTER_TEXT == "Yes")
schools$in_cook <- as.integer(schools$CNTY == cook_fips)

# ---- distances ---------------------------------------------------------------

to_xy <- function(lon, lat) {
  pts <- st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326)
  st_coordinates(st_transform(pts, crs_m))
}
p_xy <- to_xy(plants$plant_lon, plants$plant_lat)
s_xy <- to_xy(schools$LONCOD, schools$LATCOD)

# plants x schools matrix of distances in metres
d <- sqrt(outer(p_xy[, 1], s_xy[, 1], "-")^2 + outer(p_xy[, 2], s_xy[, 2], "-")^2)

hit <- which(d <= radius_miles * m_per_mile, arr.ind = TRUE)
pairs <- data.frame(
  plant_id       = plants$plant_id[hit[, 1]],
  plant_name     = plants$plant_name[hit[, 1]],
  active         = plants$active[hit[, 1]],
  plant_lat      = plants$plant_lat[hit[, 1]],
  plant_lon      = plants$plant_lon[hit[, 1]],
  NCESSCH        = schools$NCESSCH[hit[, 2]],
  school_name    = schools$SCH_NAME[hit[, 2]],
  district_name  = schools$LEA_NAME[hit[, 2]],
  charter        = schools$charter[hit[, 2]],
  school_type    = schools$SCHOOL_TYPE_TEXT[hit[, 2]],
  school_level   = schools$SCHOOL_LEVEL[hit[, 2]],
  grade_low      = schools$GSLO[hit[, 2]],
  grade_high     = schools$GSHI[hit[, 2]],
  enrollment     = schools$TOTAL[hit[, 2]],
  school_state   = schools$LSTATE[hit[, 2]],
  school_county  = schools$NMCNTY[hit[, 2]],
  school_in_cook = schools$in_cook[hit[, 2]],
  school_lat     = schools$LATCOD[hit[, 2]],
  school_lon     = schools$LONCOD[hit[, 2]],
  school_year    = schools$SURVYEAR[hit[, 2]],
  distance_m     = round(d[hit], 1),
  distance_miles = round(d[hit] / m_per_mile, 4),
  stringsAsFactors = FALSE
)
pairs <- pairs[order(pairs$plant_id, pairs$distance_m), ]

tag <- paste0(radius_miles, "mi")
write.csv(pairs, file.path(out_dir, paste0("cook_cbp_school_pairs_", tag, ".csv")),
          row.names = FALSE, na = "")

# ---- one row per plant -------------------------------------------------------

count_by <- function(keep) {
  n <- table(factor(pairs$plant_id[keep], levels = plants$plant_id))
  as.integer(n[plants$plant_id])
}
nearest <- pairs[!duplicated(pairs$plant_id), ]    # pairs are sorted by distance
m <- match(plants$plant_id, nearest$plant_id)

summary_tab <- data.frame(
  plant_id               = plants$plant_id,
  plant_name             = plants$plant_name,
  plant_city             = plants$plant_city,
  active                 = plants$active,
  n_schools              = count_by(rep(TRUE, nrow(pairs))),
  n_charter              = count_by(pairs$charter == 1),
  n_non_charter          = count_by(pairs$charter == 0),
  n_in_cook              = count_by(pairs$school_in_cook == 1),
  n_within_1mi           = count_by(pairs$distance_miles <= 1),
  n_within_2mi           = count_by(pairs$distance_miles <= 2),
  enrollment_total       = as.numeric(tapply(pairs$enrollment,
                                             factor(pairs$plant_id, levels = plants$plant_id),
                                             sum, na.rm = TRUE)[plants$plant_id]),
  nearest_school         = nearest$school_name[m],
  nearest_NCESSCH        = nearest$NCESSCH[m],
  nearest_charter        = nearest$charter[m],
  nearest_distance_miles = nearest$distance_miles[m],
  stringsAsFactors = FALSE
)
summary_tab$enrollment_total[summary_tab$n_schools == 0] <- 0
names(summary_tab)[names(summary_tab) == "n_schools"] <- paste0("n_schools_", tag)
names(summary_tab)[names(summary_tab) == "enrollment_total"] <- paste0("enrollment_", tag)

write.csv(summary_tab,
          file.path(out_dir, paste0("cook_cbp_school_summary_", tag, ".csv")),
          row.names = FALSE, na = "")

# ---- closest school to every plant, whatever the distance --------------------
# (unlike the summary above, this is not limited to the radius, so all plants
# have a row; used by scripts/map_cook_cbp_nearest_school.R)

j <- apply(d, 1, which.min)
closest <- data.frame(
  plant_id       = plants$plant_id,
  plant_name     = plants$plant_name,
  active         = plants$active,
  plant_lat      = plants$plant_lat,
  plant_lon      = plants$plant_lon,
  NCESSCH        = schools$NCESSCH[j],
  school_name    = schools$SCH_NAME[j],
  district_name  = schools$LEA_NAME[j],
  charter        = schools$charter[j],
  school_level   = schools$SCHOOL_LEVEL[j],
  enrollment     = schools$TOTAL[j],
  school_state   = schools$LSTATE[j],
  school_in_cook = schools$in_cook[j],
  school_lat     = schools$LATCOD[j],
  school_lon     = schools$LONCOD[j],
  distance_m     = round(d[cbind(seq_along(j), j)], 1),
  distance_miles = round(d[cbind(seq_along(j), j)] / m_per_mile, 4),
  stringsAsFactors = FALSE
)
write.csv(closest, file.path(out_dir, "cook_cbp_closest_school.csv"),
          row.names = FALSE, na = "")

# ---- report ------------------------------------------------------------------

report <- function(label, keep_plant) {
  ids   <- plants$plant_id[keep_plant]
  pr    <- pairs[pairs$plant_id %in% ids, ]
  n_col <- summary_tab[[paste0("n_schools_", tag)]][keep_plant]
  near  <- closest$distance_miles[keep_plant]
  cat("\n", label, ": ", length(ids), " plants\n", sep = "")
  cat("  plant-school pairs within", radius_miles, "miles:", nrow(pr), "\n")
  cat("    distinct schools:", length(unique(pr$NCESSCH)),
      "(charter:", length(unique(pr$NCESSCH[pr$charter == 1])), ")\n")
  cat("    pairs with a school outside Cook County:", sum(pr$school_in_cook == 0),
      "(in Indiana:", sum(pr$school_state == "IN"), ")\n")
  cat("  plants with no school within the radius:", sum(n_col == 0), "\n")
  cat("  schools per plant: min", min(n_col), " median", median(n_col),
      " max", max(n_col), "\n")
  cat("  closest school, miles: min", min(near), " median", median(near),
      " max", max(near), "\n")
  cat("  plants whose closest school is outside Cook County:",
      sum(closest$school_in_cook[keep_plant] == 0), "\n")
}
cat("\nSchools kept:", nrow(schools), "(in Cook County:", sum(schools$in_cook), ")\n")
report("Active plants", plants$active == 1)
report("Ceased plants", plants$active == 0)
report("All plants", rep(TRUE, nrow(plants)))
cat("\nSaved in", out_dir, "\n")
