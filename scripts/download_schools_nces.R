# ------------------------------------------------------------------------------
# download_schools_nces.R
#
# Downloads the location and basic characteristics of every public school in
# Texas, charter schools included, from the National Center for Education
# Statistics (NCES) open data service "School Characteristics - Current".
# That layer joins the Common Core of Data (CCD) school directory and
# membership files to the NCES EDGE school geocodes (LATCOD / LONCOD).
#
# No API key is needed. Run from the project root.
#
# Output (one row per school):
#     raw_data/nces_public_schools_texas.csv
#
# The school year of the data is in the column SURVYEAR. NCES replaces the
# "Current" layer when a new year is released, so re-running this script later
# can return a different school year.
# ------------------------------------------------------------------------------

library(jsonlite)

state   <- "TX"
service <- paste0("https://services1.arcgis.com/Ua5sjt3LWTPigjyD/arcgis/rest/",
                  "services/School_Characteristics_Current/FeatureServer/1/query")
fields  <- c("NCESSCH", "SURVYEAR", "SCH_NAME", "LEAID", "LEA_NAME",
             "LSTREET1", "LCITY", "LSTATE", "LZIP", "CNTY", "NMCNTY",
             "CHARTER_TEXT", "VIRTUAL", "SCHOOL_TYPE_TEXT", "SY_STATUS_TEXT",
             "SCHOOL_LEVEL", "GSLO", "GSHI", "TOTAL", "LATCOD", "LONCOD")
page    <- 2000                       # the service returns at most 2000 rows

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
out_dir <- if (file.exists("raw_data_path.txt"))
             trimws(readLines("raw_data_path.txt", n = 1, warn = FALSE)) else "raw_data"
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

where <- sprintf("LSTATE='%s'", state)
n_expected <- query(where = where, returnCountOnly = "true", f = "json")$count
cat("Schools reported by the service:", n_expected, "\n")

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

out_file <- file.path(out_dir, "nces_public_schools_texas.csv")
write.csv(schools, out_file, row.names = FALSE, na = "")
cat("Saved", nrow(schools), "schools, school year",
    paste(unique(schools$SURVYEAR), collapse = "/"), "to", out_file, "\n")
