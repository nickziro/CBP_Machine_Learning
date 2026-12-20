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
#     nces_private_schools_illinois.csv   - same
#     nces_private_schools_indiana.csv    - same
#
# Outputs, in output/cook/:
#     cook_cbp_school_pairs_3mi.csv   - one row per plant-school pair within the
#                                       radius, with the distance
#     cook_cbp_school_summary_3mi.csv - one row per plant: number of schools
#                                       nearby and the nearest one
#     cook_cbp_closest_school.csv     - one row per plant: its closest school at
#                                       any distance (not capped at 3 mi)
#   The three files above are for public schools (charter schools included).
#   Private schools are kept apart:
#     cook_cbp_private_school_pairs_3mi.csv - one row per plant-private school
#                                       pair within the radius
#     cook_cbp_closest_public_private.csv   - one row per plant: its closest
#                                       public school and its closest private
#                                       school, at any distance, side by side
#     cook_schools_within_10mi.csv    - every public and private school within
#                                       10 miles of at least one active plant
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
pool_miles    <- 10                 # schools this near any active plant are listed
                                    # for the public-versus-private comparison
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
private_files <- c("nces_private_schools_illinois.csv", "nces_private_schools_indiana.csv")
need_raw_files(raw_dir, c("Illinois_CBPs_permit_listing.txt", school_files, private_files))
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

# ---- private schools ---------------------------------------------------------
# Kept apart from the public schools above, so that each plant has a closest
# public school and a closest private school. The private files have locations
# only (no status, enrollment or grades), so no school is dropped.

private <- do.call(rbind, lapply(private_files, function(f) {
  read.csv(file.path(raw_dir, f), stringsAsFactors = FALSE,
           colClasses = c(PPIN = "character", ZIP = "character", STFIP = "character",
                          CNTY = "character", LOCALE = "character"))
}))
is_text <- vapply(private, is.character, logical(1))
private[is_text] <- lapply(private[is_text], trimws)
stopifnot(!anyDuplicated(private$PPIN), !anyNA(private$LAT), !anyNA(private$LON))
# here the county code has 3 digits and the state code is a separate column
private$in_cook <- as.integer(paste0(private$STFIP, private$CNTY) == cook_fips)

v_xy <- to_xy(private$LON, private$LAT)
dv   <- sqrt(outer(p_xy[, 1], v_xy[, 1], "-")^2 + outer(p_xy[, 2], v_xy[, 2], "-")^2)

hit_v <- which(dv <= radius_miles * m_per_mile, arr.ind = TRUE)
private_pairs <- data.frame(
  plant_id       = plants$plant_id[hit_v[, 1]],
  plant_name     = plants$plant_name[hit_v[, 1]],
  active         = plants$active[hit_v[, 1]],
  plant_lat      = plants$plant_lat[hit_v[, 1]],
  plant_lon      = plants$plant_lon[hit_v[, 1]],
  PPIN           = private$PPIN[hit_v[, 2]],
  school_name    = private$NAME[hit_v[, 2]],
  school_city    = private$CITY[hit_v[, 2]],
  school_state   = private$STATE[hit_v[, 2]],
  school_county  = private$NMCNTY[hit_v[, 2]],
  school_in_cook = private$in_cook[hit_v[, 2]],
  school_lat     = private$LAT[hit_v[, 2]],
  school_lon     = private$LON[hit_v[, 2]],
  school_year    = private$SCHOOLYEAR[hit_v[, 2]],
  distance_m     = round(dv[hit_v], 1),
  distance_miles = round(dv[hit_v] / m_per_mile, 4),
  stringsAsFactors = FALSE
)
private_pairs <- private_pairs[order(private_pairs$plant_id, private_pairs$distance_m), ]
write.csv(private_pairs,
          file.path(out_dir, paste0("cook_cbp_private_school_pairs_", tag, ".csv")),
          row.names = FALSE, na = "")

# closest public and closest private school to every plant, side by side
jv    <- apply(dv, 1, which.min)
d_pub <- d[cbind(seq_along(j), j)]
d_prv <- dv[cbind(seq_along(jv), jv)]
n_prv <- table(factor(private_pairs$plant_id, levels = plants$plant_id))
both <- data.frame(
  plant_id                  = plants$plant_id,
  plant_name                = plants$plant_name,
  active                    = plants$active,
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
both[[paste0("n_private_", tag)]] <- as.integer(n_prv[plants$plant_id])
write.csv(both, file.path(out_dir, "cook_cbp_closest_public_private.csv"),
          row.names = FALSE, na = "")

# Every school, public or private, within `pool_miles` of at least one ACTIVE
# plant. Used by scripts/compare_public_private_school_distances.R.
act      <- plants$active == 1
near_pub <- which(apply(d[act, , drop = FALSE],  2, min) <= pool_miles * m_per_mile)
near_prv <- which(apply(dv[act, , drop = FALSE], 2, min) <= pool_miles * m_per_mile)
pool <- rbind(
  data.frame(sector = "public", school_id = schools$NCESSCH[near_pub],
             school_name = schools$SCH_NAME[near_pub], charter = schools$charter[near_pub],
             lat = schools$LATCOD[near_pub], lon = schools$LONCOD[near_pub],
             stringsAsFactors = FALSE),
  data.frame(sector = "private", school_id = private$PPIN[near_prv],
             school_name = private$NAME[near_prv], charter = NA,
             lat = private$LAT[near_prv], lon = private$LON[near_prv],
             stringsAsFactors = FALSE))
write.csv(pool, file.path(out_dir, paste0("cook_schools_within_", pool_miles, "mi.csv")),
          row.names = FALSE, na = "")

# ---- report ------------------------------------------------------------------

cat("\nPrivate schools in the NCES files (Illinois and Indiana):", nrow(private),
    "(in Cook County:", sum(private$in_cook), ")  school year",
    paste(unique(private$SCHOOLYEAR), collapse = "/"), "\n")
for (a in 1:0) {
  b  <- both[both$active == a, ]
  pp <- private_pairs[private_pairs$active == a, ]
  cat(if (a == 1) "Active" else "Ceased", "plants:", nrow(b), "\n")
  cat("  plant-private school pairs within", radius_miles, "miles:", nrow(pp),
      " distinct schools:", length(unique(pp$PPIN)),
      " outside Cook County:", sum(pp$school_in_cook == 0), "\n")
  cat("  plants with no private school within the radius:",
      sum(b[[paste0("n_private_", tag)]] == 0), "\n")
  cat("  closest school, miles (median / max): public",
      median(b$public_distance_miles), "/", max(b$public_distance_miles),
      "  private", median(b$private_distance_miles), "/",
      max(b$private_distance_miles), "\n")
  cat("  plants whose closest school of all is private:",
      sum(b$closest_is == "private"), "of", nrow(b), "\n")
}
cat("Schools within", pool_miles, "miles of an active plant: public", length(near_pub),
    " private", length(near_prv), "\n")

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
