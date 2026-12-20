# ------------------------------------------------------------------------------
# download_public_school_characteristics.R
#
# Downloads the enrollment and student demographics of public schools, charter
# schools included, for Texas, Illinois and Indiana, from the National Center
# for Education Statistics (NCES) open data service.
#
# The public school files that scripts/download_schools_nces.R downloads keep
# 21 columns: location, basic characteristics and total enrollment. They come
# from the NCES layer "School Characteristics - Current", which has 75 columns.
# This script downloads all of them: enrollment by grade, by race and ethnicity
# and by sex, students eligible for free or reduced-price lunch, and teachers.
# The data behind the layer are the Common Core of Data (CCD), which every
# public school reports through its state.
#
# The new files join to the existing ones on the school ID, NCESSCH. The script
# stops if a new file does not hold the same schools and school year as the
# existing file of that state, which would mean that NCES has replaced the
# layer with a new year in the meantime.
#
# No API key is needed. Run from the project root, after
# scripts/download_schools_nces.R.
#
# Output (one row per school), one file per state:
#     raw_data/nces_public_school_characteristics_texas.csv
#     raw_data/nces_public_school_characteristics_illinois.csv
#     raw_data/nces_public_school_characteristics_indiana.csv
#
# A file that is already there is skipped. To download again, delete it first.
# ------------------------------------------------------------------------------

library(jsonlite)

states   <- c(TX = "texas", IL = "illinois", IN = "indiana")
service  <- paste0("https://services1.arcgis.com/Ua5sjt3LWTPigjyD/arcgis/rest/services/",
                   "School_Characteristics_Current/FeatureServer/1")
page     <- 2000                      # the service returns at most 2000 rows

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
out_dir <- raw_data_dir()
need_raw_files(out_dir, sprintf("nces_public_schools_%s.csv", states))

query <- function(path, ...) {
  args <- list(...)
  u <- paste0(service, path, "?",
              paste0(names(args), "=",
                     vapply(args, function(a) URLencode(as.character(a), reserved = TRUE),
                            character(1)),
                     collapse = "&"))
  res <- fromJSON(u)
  if (!is.null(res$error)) stop("NCES service error: ", res$error$message)
  res
}

download_state <- function(state, out_file, old_file) {
  where <- sprintf("LSTATE='%s'", state)
  n_expected <- query("/query", where = where, returnCountOnly = "true", f = "json")$count
  cat(sprintf("Public schools reported by the service for %s: %d\n", state, n_expected))

  pages  <- list()
  offset <- 0
  repeat {
    res <- query("/query", where = where, outFields = "*", returnGeometry = "false",
                 orderByFields = "OBJECTID", resultOffset = offset,
                 resultRecordCount = page, f = "json")
    got <- res$features$attributes
    if (is.null(got) || nrow(got) == 0) break
    pages[[length(pages) + 1]] <- got
    offset <- offset + nrow(got)
    cat("  downloaded", offset, "\n")
    if (offset >= n_expected) break
  }
  schools <- do.call(rbind, pages)
  schools$OBJECTID <- NULL                       # row number of the service, not data
  stopifnot(nrow(schools) == n_expected, !anyDuplicated(schools$NCESSCH))

  # same schools and school year as the file the analysis uses?
  old <- read.csv(old_file, colClasses = "character")
  if (!setequal(schools$NCESSCH, old$NCESSCH) ||
      !setequal(trimws(schools$SURVYEAR), trimws(old$SURVYEAR))) {
    stop("The NCES layer no longer holds the same schools or school year as ", old_file,
         ". Nothing saved for ", state, ".", call. = FALSE)
  }

  write.csv(schools, out_file, row.names = FALSE, na = "")
  cat("Saved", nrow(schools), "schools,", ncol(schools), "columns, school year",
      paste(unique(trimws(schools$SURVYEAR)), collapse = "/"), "to", out_file, "\n")
}

for (state in names(states)) {
  out_file <- file.path(out_dir, sprintf("nces_public_school_characteristics_%s.csv",
                                         states[[state]]))
  if (file.exists(out_file)) {
    cat("Already there, not downloaded again:", out_file, "\n")
  } else {
    download_state(state, out_file,
                   file.path(out_dir, sprintf("nces_public_schools_%s.csv", states[[state]])))
  }
}
