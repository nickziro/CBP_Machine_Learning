# ------------------------------------------------------------------------------
# download_cbp_327320.R
#
# Downloads County Business Patterns (CBP) data from the Census Bureau API for
# NAICS 327320 (Ready-Mix Concrete Manufacturing, i.e. concrete batch plants)
# at the county and ZIP code level, for every year in `years`.
#
# Setup (once): store your Census API key in your user .Renviron file as
#     CENSUS_API_KEY=your_key_here
# (open the file with  file.edit("~/.Renviron")  and restart R), or for a
# single session run  Sys.setenv(CENSUS_API_KEY = "your_key_here")  first.
#
# Output (long format, one row per geography x year x employment-size class):
#     raw_data/cbp_327320_county.csv
#     raw_data/cbp_327320_zip.csv
#
# Notes
#  * County data come from the "cbp" endpoint in every year.
#  * ZIP code data come from the separate "zbp" endpoint through 2017 and from
#    the "cbp" endpoint from 2018 on. The script works this out from the API's
#    own metadata, so it does not need editing when new years are released.
#  * At the ZIP level the Census Bureau publishes only establishment counts by
#    industry (no employment or payroll).
#  * Counties / ZIP codes with no published 327320 record are simply absent.
#  * BREAK IN 2017: from 2017 on, the Census Bureau does not publish any cell
#    with fewer than 3 establishments. Most counties and nearly all ZIP codes
#    have only 1 or 2 ready-mix plants, so they vanish from the data in 2017
#    (ZIP totals fall from about 5,500 to under 1,000). This is a disclosure
#    rule, not a real decline, and not a download error.
#  * Before 2017, an EMP or PAYANN value of 0 means "withheld", not zero.
# ------------------------------------------------------------------------------

library(jsonlite)

naics_code <- "327320"
years      <- 1998:2023   # 1998 is the first NAICS year; earlier years use SIC
# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
out_dir    <- if (file.exists("raw_data_path.txt"))
                trimws(readLines("raw_data_path.txt", n = 1, warn = FALSE)) else "raw_data"
base_url   <- "https://api.census.gov/data"

api_key <- Sys.getenv("CENSUS_API_KEY")
if (!nzchar(api_key)) {
  stop("No API key found. Set CENSUS_API_KEY in ~/.Renviron (see header).")
}

# Variables to request when the year's dataset has them
wanted_county <- c("ESTAB", "EMP", "EMP_N", "EMP_F",
                   "PAYANN", "PAYANN_N", "PAYQTR1", "PAYQTR1_N",
                   "EMPSZES", "LFO")
wanted_zip    <- c("ESTAB", "EMPSZES", "LFO")

# State FIPS codes (50 states + DC), used when a nationwide county request is
# too large for the API and has to be split up state by state
state_fips <- sprintf("%02d", c(1, 2, 4:6, 8:13, 15:42, 44:51, 53:56))

# Employment-size class codes (212 is the pre-2017 code for "fewer than 5")
size_labels <- c("001" = "All establishments",
                 "210" = "<5",      "212" = "<5",
                 "220" = "5-9",     "230" = "10-19",
                 "241" = "20-49",   "242" = "50-99",
                 "251" = "100-249", "252" = "250-499",
                 "254" = "500-999", "260" = "1000+")

# ---- helpers -----------------------------------------------------------------

status <- new.env()          # status$failed: did the last API request fail?

read_url <- function(u) {
  con <- url(u, open = "rb")
  on.exit(close(con))
  paste(readLines(con, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

# Metadata (variables / geographies); needs no key. NULL if dataset is absent.
get_meta <- function(year, dataset, what) {
  u <- sprintf("%s/%d/%s/%s.json", base_url, year, dataset, what)
  tryCatch(fromJSON(read_url(u), simplifyVector = FALSE),
           error = function(e) NULL, warning = function(w) NULL)
}

# Name of the ZIP code geography in a dataset ("zip code" or "zipcode"), or NA
zip_geo_name <- function(year, dataset) {
  g <- get_meta(year, dataset, "geography")
  if (is.null(g)) return(NA_character_)
  nm <- vapply(g$fips, function(f) f$name, character(1))
  hit <- grep("^zip ?code$", nm, value = TRUE)
  if (length(hit)) hit[1] else NA_character_
}

# One API call -> data frame (all columns character), or NULL if nothing
query_api <- function(year, dataset, vars, naics_var, geo, warn = TRUE) {
  u <- sprintf("%s/%d/%s?get=%s&%s&%s=%s&key=%s",
               base_url, year, dataset, paste(vars, collapse = ","),
               geo, naics_var, naics_code, api_key)
  status$failed <- FALSE
  txt <- tryCatch(suppressWarnings(read_url(u)), error = function(e) {
    status$failed <- TRUE
    if (warn) {
      warning(sprintf("%d %s: request failed (%s)", year, dataset,
                      gsub(api_key, "<key>", conditionMessage(e), fixed = TRUE)),
              call. = FALSE)
    }
    NULL
  })
  if (is.null(txt) || !nzchar(trimws(txt))) return(NULL)   # no data
  if (grepl("^\\s*<", txt)) {
    stop("The API returned a web page instead of data - the key is probably ",
         "missing, invalid, or not yet activated.", call. = FALSE)
  }
  m <- fromJSON(txt)                       # character matrix, row 1 = header
  if (nrow(m) < 2) return(NULL)
  df <- as.data.frame(m[-1, , drop = FALSE], stringsAsFactors = FALSE)
  names(df) <- m[1, ]
  df <- df[, !duplicated(names(df)), drop = FALSE]
  df$YEAR <- year
  df
}

# All counties for one year. Tries a single nationwide request first; older
# years exceed the API's size limit for one request, so it then falls back to
# one request per state.
fetch_county <- function(year, dataset, vars, naics_var) {
  df <- query_api(year, dataset, vars, naics_var, "for=county:*&in=state:*",
                  warn = FALSE)
  if (!status$failed) return(df)

  message("      nationwide request failed - going state by state")
  failed <- character(0)
  parts <- lapply(state_fips, function(s) {
    d <- query_api(year, dataset, vars, naics_var,
                   paste0("for=county:*&in=state:", s), warn = FALSE)
    if (status$failed) failed <<- c(failed, s)
    d
  })
  if (length(failed) == length(state_fips)) return(NULL)   # nothing worked
  if (length(failed)) {
    warning(sprintf("%d: county request failed for state(s) %s", year,
                    paste(failed, collapse = ", ")), call. = FALSE)
  }
  bind_fill(parts)
}

# Download one geography level for one year
get_year <- function(year, level = c("county", "zip")) {
  level <- match.arg(level)

  if (level == "county") {
    dataset <- "cbp"
    geo     <- "for=county:*&in=state:*"
    wanted  <- wanted_county
  } else {
    dataset  <- "cbp"
    zip_name <- zip_geo_name(year, dataset)
    if (is.na(zip_name)) {
      dataset  <- "zbp"
      zip_name <- zip_geo_name(year, dataset)
    }
    if (is.na(zip_name)) {
      warning(sprintf("%d: no ZIP code data found", year), call. = FALSE)
      return(NULL)
    }
    geo    <- paste0("for=", URLencode(zip_name), ":*")
    wanted <- wanted_zip
  }

  meta <- get_meta(year, dataset, "variables")
  if (is.null(meta)) {
    warning(sprintf("%d: dataset '%s' not available", year, dataset),
            call. = FALSE)
    return(NULL)
  }
  avail     <- names(meta$variables)
  naics_var <- grep("^NAICS[0-9]{4}$", avail, value = TRUE)[1]
  vars      <- intersect(wanted, avail)

  if (level == "county") {
    df <- fetch_county(year, dataset, vars, naics_var)
    if (is.null(df) && any(grepl("_N$", vars))) {
      # In a few years (2005, 2006) the API lists the noise-flag variables but
      # fails when they are requested, so retry without them.
      message("      retrying without the noise-flag variables")
      df <- fetch_county(year, dataset, vars[!grepl("_N$", vars)], naics_var)
    }
    if (is.null(df)) {
      warning(sprintf("%d: no county data could be downloaded", year),
              call. = FALSE)
    }
  } else {
    df <- query_api(year, dataset, vars, naics_var, geo)
  }
  if (is.null(df)) return(NULL)

  names(df)[names(df) == naics_var]   <- "NAICS"
  names(df)[names(df) == "zip code"]  <- "ZIPCODE"
  names(df)[names(df) == "zipcode"]   <- "ZIPCODE"
  df$NAICS_VINTAGE <- naics_var
  df$SOURCE        <- dataset
  df
}

# rbind data frames whose columns differ across years
bind_fill <- function(lst) {
  lst  <- Filter(Negate(is.null), lst)
  if (!length(lst)) return(NULL)
  cols <- unique(unlist(lapply(lst, names)))
  do.call(rbind, lapply(lst, function(d) {
    d[setdiff(cols, names(d))] <- NA
    d[, cols, drop = FALSE]
  }))
}

tidy <- function(df, id_cols) {
  # keep "all legal forms" only, where the legal-form breakdown is returned
  if ("LFO" %in% names(df)) {
    df <- df[is.na(df$LFO) | df$LFO == "001", , drop = FALSE]
    df$LFO <- NULL
  }
  if (!"EMPSZES" %in% names(df)) df$EMPSZES <- "001"
  df$EMPSZES_LABEL <- unname(size_labels[df$EMPSZES])
  num <- intersect(c("ESTAB", "EMP", "PAYANN", "PAYQTR1"), names(df))
  df[num] <- lapply(df[num], as.numeric)
  first <- c("YEAR", id_cols, "NAICS", "EMPSZES", "EMPSZES_LABEL", num)
  df <- df[, c(first, setdiff(names(df), first)), drop = FALSE]
  df <- df[do.call(order, df[c("YEAR", id_cols, "EMPSZES")]), , drop = FALSE]
  rownames(df) <- NULL
  df
}

download_level <- function(level) {
  bind_fill(lapply(years, function(y) {
    message(sprintf("  %s %d ...", level, y))
    d <- get_year(y, level)
    message(sprintf("      %d rows", if (is.null(d)) 0L else nrow(d)))
    Sys.sleep(0.5)                           # be polite to the API
    d
  }))
}

# ---- run ---------------------------------------------------------------------

dir.create(out_dir, showWarnings = FALSE)

message("County level")
county <- download_level("county")
if (!is.null(county)) {
  county$FIPS <- paste0(county$state, county$county)   # 5-digit county FIPS
  county <- tidy(county, c("FIPS", "state", "county"))
  write.csv(county, file.path(out_dir, "cbp_327320_county.csv"),
            row.names = FALSE)
}

message("ZIP code level")
zip <- download_level("zip")
if (!is.null(zip)) {
  zip <- tidy(zip, "ZIPCODE")
  write.csv(zip, file.path(out_dir, "cbp_327320_zip.csv"), row.names = FALSE)
}

# Quick check: U.S. totals by year (all-establishment rows only)
if (!is.null(county)) {
  message("\nCounty file - establishments in published counties, by year:")
  tot <- county[county$EMPSZES == "001", ]
  print(aggregate(ESTAB ~ YEAR, data = tot, FUN = sum))
}
if (!is.null(zip)) {
  message("\nZIP file - establishments in published ZIP codes, by year:")
  tot <- zip[zip$EMPSZES == "001", ]
  print(aggregate(ESTAB ~ YEAR, data = tot, FUN = sum))
}
