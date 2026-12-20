# ------------------------------------------------------------------------------
# download_schools_nces.R
#
# Downloads school locations for Texas, Illinois and Indiana from the National
# Center for Education Statistics (NCES) open data service. Two kinds of file:
#
#   Public schools, charter schools included: location and basic
#   characteristics, from the layer "School Characteristics - Current". That
#   layer joins the Common Core of Data (CCD) school directory and membership
#   files to the NCES EDGE school geocodes (LATCOD / LONCOD).
#
#   Private schools: location only, from the layer "Private School Locations -
#   Current". These are the NCES EDGE geocodes (LAT / LON) of the schools in the
#   Private School Universe Survey (PSS), which is voluntary and held every two
#   years. The layer has no enrollment or grade information.
#
# No API key is needed. Run from the project root.
#
# Output (one row per school), one file per state and kind:
#     raw_data/nces_public_schools_texas.csv      nces_private_schools_texas.csv
#     raw_data/nces_public_schools_illinois.csv   nces_private_schools_illinois.csv
#     raw_data/nces_public_schools_indiana.csv    nces_private_schools_indiana.csv
#
# A file that is already there is skipped, so that the school year of the data
# does not change by accident: NCES replaces the "Current" layers when a new
# year is released, and a later download can return a different school year (it
# is in the column SURVYEAR for public schools, SCHOOLYEAR for private ones).
# To download a file again, delete it first.
# ------------------------------------------------------------------------------

library(jsonlite)

# postal code = name used in the file name. Indiana is needed because Cook
# County, Illinois, borders it: some Cook plants have Indiana schools nearby.
states   <- c(TX = "texas", IL = "illinois", IN = "indiana")
base_url <- "https://services1.arcgis.com/Ua5sjt3LWTPigjyD/arcgis/rest/services/"
page     <- 2000                      # the service returns at most 2000 rows

kinds <- list(
  public = list(
    service     = "School_Characteristics_Current/FeatureServer/1/query",
    state_field = "LSTATE",
    id_field    = "NCESSCH",
    fields      = c("NCESSCH", "SURVYEAR", "SCH_NAME", "LEAID", "LEA_NAME",
                    "LSTREET1", "LCITY", "LSTATE", "LZIP", "CNTY", "NMCNTY",
                    "CHARTER_TEXT", "VIRTUAL", "SCHOOL_TYPE_TEXT", "SY_STATUS_TEXT",
                    "SCHOOL_LEVEL", "GSLO", "GSHI", "TOTAL", "LATCOD", "LONCOD")),
  private = list(
    service     = "Private_School_Locations_Current/FeatureServer/0/query",
    state_field = "STATE",
    id_field    = "PPIN",
    fields      = c("PPIN", "SCHOOLYEAR", "NAME", "STREET", "CITY", "STATE", "ZIP",
                    "STFIP", "CNTY", "NMCNTY", "LOCALE", "LAT", "LON"))
)

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
out_dir <- raw_data_dir()
dir.create(out_dir, showWarnings = FALSE)

query <- function(service, ...) {
  args <- list(...)
  u <- paste0(base_url, service, "?",
              paste0(names(args), "=",
                     vapply(args, function(a) URLencode(as.character(a), reserved = TRUE),
                            character(1)),
                     collapse = "&"))
  res <- fromJSON(u)
  if (!is.null(res$error)) stop("NCES service error: ", res$error$message)
  res
}

download_state <- function(kind, state, out_file) {
  k     <- kinds[[kind]]
  where <- sprintf("%s='%s'", k$state_field, state)
  n_expected <- query(k$service, where = where, returnCountOnly = "true", f = "json")$count
  cat(sprintf("%s schools reported by the service for %s: %d\n", kind, state, n_expected))

  pages  <- list()
  offset <- 0
  repeat {
    res <- query(k$service, where = where, outFields = paste(k$fields, collapse = ","),
                 returnGeometry = "false", orderByFields = "OBJECTID",
                 resultOffset = offset, resultRecordCount = page, f = "json")
    got <- res$features$attributes
    if (is.null(got) || nrow(got) == 0) break
    pages[[length(pages) + 1]] <- got
    offset <- offset + nrow(got)
    cat("  downloaded", offset, "\n")
    if (offset >= n_expected) break
  }
  schools <- do.call(rbind, pages)

  stopifnot(nrow(schools) == n_expected, !anyDuplicated(schools[[k$id_field]]))

  write.csv(schools, out_file, row.names = FALSE, na = "")
  year <- schools[[if (kind == "public") "SURVYEAR" else "SCHOOLYEAR"]]
  cat("Saved", nrow(schools), "schools, school year",
      paste(unique(trimws(year)), collapse = "/"), "to", out_file, "\n")
}

for (kind in names(kinds)) {
  for (state in names(states)) {
    out_file <- file.path(out_dir, sprintf("nces_%s_schools_%s.csv", kind, states[[state]]))
    if (file.exists(out_file)) {
      cat("Already there, not downloaded again:", out_file, "\n")
    } else {
      download_state(kind, state, out_file)
    }
  }
}
