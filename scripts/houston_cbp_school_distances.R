# ------------------------------------------------------------------------------
# houston_cbp_school_distances.R
#
# For each confirmed Houston concrete batch plant (CBP), finds every public
# school (charter schools included) within `radius_miles` and computes the
# straight-line distance between the plant and the school.
#
# Inputs (raw data folder, see README):
#     Houston_confirmed_CBPs.txt       - plants, coordinates checked by hand
#     nces_public_schools_texas.csv    - from scripts/download_schools_nces.R
#     nces_private_schools_texas.csv   - same
#
# Outputs, in output/houston/:
#     houston_cbp_school_pairs_3mi.csv   - one row per plant-school pair within
#                                          the radius, with the distance
#     houston_cbp_school_summary_3mi.csv - one row per plant (all 131): number
#                                          of schools nearby and the nearest one
#     houston_cbp_closest_school.csv     - one row per plant: its closest school
#                                          at any distance (not capped at 3 mi)
#   The three files above are for public schools (charter schools included).
#   Private schools are kept apart:
#     houston_cbp_private_school_pairs_3mi.csv - one row per plant-private
#                                          school pair within the radius
#     houston_cbp_closest_public_private.csv   - one row per plant: its closest
#                                          public school and its closest private
#                                          school, at any distance, side by side
#     houston_schools_within_10mi.csv    - every public and private school
#                                          within 10 miles of at least one plant
#
# Distances are straight-line ("as the crow flies"), point to point. Both sets
# of coordinates are projected to Texas South Central state plane (NAD83,
# EPSG:32140, metres). Checked against ellipsoidal geodesic distances, every
# pair agrees to within 0.7 metres (about 2 parts in 10,000). The school point is the NCES
# geocode of the school's street address, not the edge of its grounds.
#
# Run from the project root.
# ------------------------------------------------------------------------------

library(sf)

radius_miles  <- 3
pool_miles    <- 10                 # schools this near any plant are listed for
                                    # the public-versus-private comparison
m_per_mile    <- 1609.344
keep_status   <- c("Open", "New")   # drops "Inactive" and "Future" schools
drop_virtual  <- TRUE               # drops fully virtual schools (no campus)

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
raw_dir <- raw_data_dir()
need_raw_files(raw_dir, c("Houston_confirmed_CBPs.txt", "nces_public_schools_texas.csv",
                          "nces_private_schools_texas.csv"))
out_dir <- file.path("output", "houston")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# ---- read --------------------------------------------------------------------

plants <- read.delim(file.path(raw_dir, "Houston_confirmed_CBPs.txt"),
                     stringsAsFactors = FALSE)
plants <- plants[, c("RN", "Lat_web", "Long_web")]
names(plants) <- c("RN", "plant_lat", "plant_lon")
stopifnot(!anyDuplicated(plants$RN), !anyNA(plants$plant_lat), !anyNA(plants$plant_lon))

schools <- read.csv(file.path(raw_dir, "nces_public_schools_texas.csv"),
                    stringsAsFactors = FALSE,
                    colClasses = c(NCESSCH = "character", LEAID = "character",
                                   CNTY = "character", LZIP = "character",
                                   GSLO = "character", GSHI = "character"))
cat("Schools in the NCES file:", nrow(schools), "\n")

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

# ---- distances ---------------------------------------------------------------

to_xy <- function(lon, lat) {
  pts <- st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326)
  st_coordinates(st_transform(pts, 32140))
}
p_xy <- to_xy(plants$plant_lon, plants$plant_lat)
s_xy <- to_xy(schools$LONCOD, schools$LATCOD)

# plants x schools matrix of distances in metres
d <- sqrt(outer(p_xy[, 1], s_xy[, 1], "-")^2 + outer(p_xy[, 2], s_xy[, 2], "-")^2)

hit <- which(d <= radius_miles * m_per_mile, arr.ind = TRUE)
pairs <- data.frame(
  RN             = plants$RN[hit[, 1]],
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
  school_county  = schools$NMCNTY[hit[, 2]],
  school_lat     = schools$LATCOD[hit[, 2]],
  school_lon     = schools$LONCOD[hit[, 2]],
  school_year    = schools$SURVYEAR[hit[, 2]],
  distance_m     = round(d[hit], 1),
  distance_miles = round(d[hit] / m_per_mile, 4),
  stringsAsFactors = FALSE
)
pairs <- pairs[order(pairs$RN, pairs$distance_m), ]

tag <- paste0(radius_miles, "mi")
write.csv(pairs, file.path(out_dir, paste0("houston_cbp_school_pairs_", tag, ".csv")),
          row.names = FALSE, na = "")

# ---- one row per plant -------------------------------------------------------

count_by <- function(keep) {
  n <- table(factor(pairs$RN[keep], levels = plants$RN))
  as.integer(n[plants$RN])
}
nearest <- pairs[!duplicated(pairs$RN), ]          # pairs are sorted by distance
m <- match(plants$RN, nearest$RN)

summary_tab <- data.frame(
  RN                     = plants$RN,
  n_schools              = count_by(rep(TRUE, nrow(pairs))),
  n_charter              = count_by(pairs$charter == 1),
  n_non_charter          = count_by(pairs$charter == 0),
  n_within_1mi           = count_by(pairs$distance_miles <= 1),
  n_within_2mi           = count_by(pairs$distance_miles <= 2),
  enrollment_total       = as.numeric(tapply(pairs$enrollment,
                                             factor(pairs$RN, levels = plants$RN),
                                             sum, na.rm = TRUE)[plants$RN]),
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
          file.path(out_dir, paste0("houston_cbp_school_summary_", tag, ".csv")),
          row.names = FALSE, na = "")

# ---- closest school to every plant, whatever the distance --------------------
# (unlike the summary above, this is not limited to the radius, so all plants
# have a row; used by scripts/map_houston_cbp_nearest_school.R)

j <- apply(d, 1, which.min)
closest <- data.frame(
  RN             = plants$RN,
  plant_lat      = plants$plant_lat,
  plant_lon      = plants$plant_lon,
  NCESSCH        = schools$NCESSCH[j],
  school_name    = schools$SCH_NAME[j],
  district_name  = schools$LEA_NAME[j],
  charter        = schools$charter[j],
  school_level   = schools$SCHOOL_LEVEL[j],
  enrollment     = schools$TOTAL[j],
  school_lat     = schools$LATCOD[j],
  school_lon     = schools$LONCOD[j],
  distance_m     = round(d[cbind(seq_along(j), j)], 1),
  distance_miles = round(d[cbind(seq_along(j), j)] / m_per_mile, 4),
  stringsAsFactors = FALSE
)
write.csv(closest, file.path(out_dir, "houston_cbp_closest_school.csv"),
          row.names = FALSE, na = "")

# ---- private schools ---------------------------------------------------------
# Kept apart from the public schools above, so that each plant has a closest
# public school and a closest private school. The private file has locations
# only (no status, enrollment or grades), so no school is dropped.

private <- read.csv(file.path(raw_dir, "nces_private_schools_texas.csv"),
                    stringsAsFactors = FALSE,
                    colClasses = c(PPIN = "character", ZIP = "character",
                                   STFIP = "character", CNTY = "character",
                                   LOCALE = "character"))
is_text <- vapply(private, is.character, logical(1))
private[is_text] <- lapply(private[is_text], trimws)
stopifnot(!anyDuplicated(private$PPIN), !anyNA(private$LAT), !anyNA(private$LON))

v_xy <- to_xy(private$LON, private$LAT)
dv   <- sqrt(outer(p_xy[, 1], v_xy[, 1], "-")^2 + outer(p_xy[, 2], v_xy[, 2], "-")^2)

hit_v <- which(dv <= radius_miles * m_per_mile, arr.ind = TRUE)
private_pairs <- data.frame(
  RN             = plants$RN[hit_v[, 1]],
  plant_lat      = plants$plant_lat[hit_v[, 1]],
  plant_lon      = plants$plant_lon[hit_v[, 1]],
  PPIN           = private$PPIN[hit_v[, 2]],
  school_name    = private$NAME[hit_v[, 2]],
  school_city    = private$CITY[hit_v[, 2]],
  school_county  = private$NMCNTY[hit_v[, 2]],
  school_lat     = private$LAT[hit_v[, 2]],
  school_lon     = private$LON[hit_v[, 2]],
  school_year    = private$SCHOOLYEAR[hit_v[, 2]],
  distance_m     = round(dv[hit_v], 1),
  distance_miles = round(dv[hit_v] / m_per_mile, 4),
  stringsAsFactors = FALSE
)
private_pairs <- private_pairs[order(private_pairs$RN, private_pairs$distance_m), ]
write.csv(private_pairs,
          file.path(out_dir, paste0("houston_cbp_private_school_pairs_", tag, ".csv")),
          row.names = FALSE, na = "")

# closest public and closest private school to every plant, side by side
jv   <- apply(dv, 1, which.min)
d_pub <- d[cbind(seq_along(j), j)]
d_prv <- dv[cbind(seq_along(jv), jv)]
n_prv <- table(factor(private_pairs$RN, levels = plants$RN))
both <- data.frame(
  RN                        = plants$RN,
  plant_lat                 = plants$plant_lat,
  plant_lon                 = plants$plant_lon,
  public_NCESSCH            = schools$NCESSCH[j],
  public_school             = schools$SCH_NAME[j],
  public_charter            = schools$charter[j],
  public_lat                = schools$LATCOD[j],
  public_lon                = schools$LONCOD[j],
  public_distance_miles     = round(d_pub / m_per_mile, 4),
  private_PPIN              = private$PPIN[jv],
  private_school            = private$NAME[jv],
  private_lat               = private$LAT[jv],
  private_lon               = private$LON[jv],
  private_distance_miles    = round(d_prv / m_per_mile, 4),
  private_minus_public_miles = round((d_prv - d_pub) / m_per_mile, 4),
  closest_is                = ifelse(d_prv < d_pub, "private", "public"),
  stringsAsFactors = FALSE
)
both[[paste0("n_public_", tag)]]  <- summary_tab[[paste0("n_schools_", tag)]]
both[[paste0("n_private_", tag)]] <- as.integer(n_prv[plants$RN])
write.csv(both, file.path(out_dir, "houston_cbp_closest_public_private.csv"),
          row.names = FALSE, na = "")

# Every school, public or private, within `pool_miles` of at least one plant.
# Used by scripts/compare_public_private_school_distances.R.
near_pub <- which(apply(d,  2, min) <= pool_miles * m_per_mile)
near_prv <- which(apply(dv, 2, min) <= pool_miles * m_per_mile)
pool <- rbind(
  data.frame(sector = "public", school_id = schools$NCESSCH[near_pub],
             school_name = schools$SCH_NAME[near_pub], charter = schools$charter[near_pub],
             lat = schools$LATCOD[near_pub], lon = schools$LONCOD[near_pub],
             stringsAsFactors = FALSE),
  data.frame(sector = "private", school_id = private$PPIN[near_prv],
             school_name = private$NAME[near_prv], charter = NA,
             lat = private$LAT[near_prv], lon = private$LON[near_prv],
             stringsAsFactors = FALSE))
write.csv(pool, file.path(out_dir, paste0("houston_schools_within_", pool_miles, "mi.csv")),
          row.names = FALSE, na = "")

# ---- report ------------------------------------------------------------------

cat("\nPrivate schools in the NCES file:", nrow(private), " school year",
    paste(unique(private$SCHOOLYEAR), collapse = "/"), "\n")
cat("Plant-private school pairs within", radius_miles, "miles:", nrow(private_pairs),
    " distinct schools:", length(unique(private_pairs$PPIN)), "\n")
cat("  plants with no private school within the radius:", sum(n_prv == 0), "\n")
cat("Closest school, miles (median / max): public",
    median(both$public_distance_miles), "/", max(both$public_distance_miles),
    "  private", median(both$private_distance_miles), "/",
    max(both$private_distance_miles), "\n")
cat("  plants whose closest school of all is private:", sum(both$closest_is == "private"),
    "of", nrow(both), "\n")
cat("Schools within", pool_miles, "miles of a plant: public", length(near_pub),
    " private", length(near_prv), "\n")

n_col <- summary_tab[[paste0("n_schools_", tag)]]
cat("\nSchools kept:", nrow(schools), " Plants:", nrow(plants), "\n")
cat("Plant-school pairs within", radius_miles, "miles:", nrow(pairs), "\n")
cat("  distinct schools:", length(unique(pairs$NCESSCH)),
    "(charter:", length(unique(pairs$NCESSCH[pairs$charter == 1])), ")\n")
cat("  plants with no school within the radius:", sum(n_col == 0), "\n")
cat("  schools per plant: min", min(n_col), " median", median(n_col),
    " max", max(n_col), "\n")
cat("  nearest school, miles: min", min(summary_tab$nearest_distance_miles, na.rm = TRUE),
    " median", median(summary_tab$nearest_distance_miles, na.rm = TRUE), "\n")
cat("Saved in", out_dir, "\n")
