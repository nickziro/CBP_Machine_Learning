# ------------------------------------------------------------------------------
# download_schools_nces.R
#
# Downloads the location and basic characteristics of every public school in
# Texas, Illinois and Indiana, charter schools included, from the National Center for
# Education Statistics (NCES) open data service "School Characteristics -
# Current". That layer joins the Common Core of Data (CCD) school directory and
# membership files to the NCES EDGE school geocodes (LATCOD / LONCOD).
#
# No API key is needed. Run from the project root.
#
# Output (one row per school), one file per state:
#     raw_data/nces_public_schools_texas.csv
#     raw_data/nces_public_schools_illinois.csv
#     raw_data/nces_public_schools_indiana.csv
#
# A state whose file is already there is skipped, so that the school year of
# the data does not change by accident: NCES replaces the "Current" layer when
# a new year is released, and a later download can return a different school
# year (it is in the column SURVYEAR). To download a state again, delete its
# file first.
# ------------------------------------------------------------------------------

library(jsonlite)

# postal code = name used in the file name. Indiana is needed because Cook
# County, Illinois, borders it: some Cook plants have Indiana schools nearby.
states  <- c(TX = "texas", IL = "illinois", IN = "indiana")
service <- paste0("https://services1.arcgis.com/Ua5sjt3LWTPigjyD/arcgis/rest/",
                  "services/School_Characteristics_Current/FeatureServer/1/query")
fields  <- c("NCESSCH", "SURVYEAR", "SCH_NAME", "LEAID", "LEA_NAME",
             "LSTREET1", "LCITY", "LSTATE", "LZIP", "CNTY", "NMCNTY",
             "CHARTER_TEXT", "VIRTUAL", "SCHOOL_TYPE_TEXT", "SY_STATUS_TEXT",
             "SCHOOL_LEVEL", "GSLO", "GSHI", "TOTAL", "LATCOD", "LONCOD")
page    <- 2000                       # the service returns at most 2000 rows

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
out_dir <- raw_data_dir()
dir.create(out_dir, showWarnings = FALSE)

query <- function(...) {
  args <- list(...)
  u <- paste0(service, "?",
              paste0(names(args), "=",
                     vapply(args, function(a) URLencode(as.character(a), reserved = TRUE),
                            character(1)),
                     collapse = "&"))
  res <- fromJSON(u)
  if (!is.null(res$error)) stop("NCES service error: ", res$error$message)
  res
}

download_state <- function(state, out_file) {
  where <- sprintf("LSTATE='%s'", state)
  n_expected <- query(where = where, returnCountOnly = "true", f = "json")$count
  cat("Schools reported by the service for ", state, ": ", n_expected, "\n", sep = "")

  pages  <- list()
  offset <- 0
  repeat {
    res <- query(where = where, outFields = paste(fields, collapse = ","),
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

  stopifnot(nrow(schools) == n_expected, !anyDuplicated(schools$NCESSCH))

  write.csv(schools, out_file, row.names = FALSE, na = "")
  cat("Saved", nrow(schools), "schools, school year",
      paste(unique(schools$SURVYEAR), collapse = "/"), "to", out_file, "\n")
}

for (state in names(states)) {
  out_file <- file.path(out_dir, paste0("nces_public_schools_", states[[state]], ".csv"))
  if (file.exists(out_file)) {
    cat("Already there, not downloaded again:", out_file, "\n")
  } else {
    download_state(state, out_file)
  }
}
