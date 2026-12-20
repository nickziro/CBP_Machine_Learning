# ------------------------------------------------------------------------------
# download_pss_private_schools.R
#
# Downloads the enrollment and student demographics of private schools from the
# Private School Universe Survey (PSS), school year 2023-24, of the National
# Center for Education Statistics (NCES), for Texas, Illinois and Indiana.
#
# The private school files that scripts/download_schools_nces.R downloads hold
# locations only. The PSS public-use file holds what the schools answered in
# the survey: enrollment by grade, enrollment by race and ethnicity, number of
# boys, number of teachers, religious affiliation, kind of school and more. The
# two join on the school ID, PPIN.
#
# NCES publishes one file for the whole country. The script downloads it, keeps
# the schools located in the three states (PSTANSI, the state of the school's
# physical location) and saves one file per state, with every column of the
# original. It also saves the NCES record layout and codebook, which give the
# meaning of each column and of its codes. No key is needed.
#
# Output:
#     raw_data/nces_pss_2023_24_texas.csv
#     raw_data/nces_pss_2023_24_illinois.csv
#     raw_data/nces_pss_2023_24_indiana.csv
#     raw_data/nces_pss_2023_24_layout.pdf
#     raw_data/nces_pss_2023_24_codebook.pdf
#
# A file that is already there is skipped. To download again, delete it first.
#
# Run from the project root.
# ------------------------------------------------------------------------------

base_url <- "https://nces.ed.gov/surveys/pss/"
data_zip <- "zip/pss2324_pu_csv.zip"
docs     <- c(nces_pss_2023_24_layout.pdf   = "pdf/layout2023_24.pdf",
              nces_pss_2023_24_codebook.pdf = "pdf/codebook2023_24.pdf")
states   <- c(texas = "48", illinois = "17", indiana = "18")     # state FIPS codes

# Raw data lives outside the repo: raw_data_path.txt (not in git) holds its folder.
source("scripts/raw_data_dir.R")
out_dir <- raw_data_dir()
dir.create(out_dir, showWarnings = FALSE)

options(HTTPUserAgent = "research-script (R)", timeout = 600)

# ---- documentation -----------------------------------------------------------

for (f in names(docs)) {
  out_file <- file.path(out_dir, f)
  if (file.exists(out_file)) {
    cat("Already there, not downloaded again:", out_file, "\n")
  } else {
    download.file(paste0(base_url, docs[[f]]), out_file, mode = "wb", quiet = TRUE)
    cat("Saved", out_file, "\n")
  }
}

# ---- data --------------------------------------------------------------------

out_files <- file.path(out_dir, paste0("nces_pss_2023_24_", names(states), ".csv"))
names(out_files) <- names(states)
if (all(file.exists(out_files))) {
  cat("Already there, not downloaded again:", paste(out_files, collapse = ", "), "\n")
  quit(save = "no")
}

tmp <- tempfile("pss_")                       # a new, empty folder for the download
dir.create(tmp)
zip_file <- file.path(tmp, "pss.zip")
download.file(paste0(base_url, data_zip), zip_file, mode = "wb", quiet = TRUE)
csv <- grep("\\.csv$", unzip(zip_file, list = TRUE)$Name, value = TRUE, ignore.case = TRUE)
stopifnot(length(csv) == 1)
unzip(zip_file, files = csv, exdir = tmp)

# Everything is read as text, so that IDs and codes keep their leading zeros and
# the numbers are saved exactly as NCES gives them.
pss <- read.csv(file.path(tmp, csv), colClasses = "character", check.names = FALSE,
                stringsAsFactors = FALSE)
unlink(tmp, recursive = TRUE)
names(pss) <- toupper(names(pss))
stopifnot(c("PPIN", "PSTANSI", "P305", "NUMSTUDS") %in% names(pss),
          !anyDuplicated(pss$PPIN), all(states %in% pss$PSTANSI))
cat("PSS 2023-24, whole country:", nrow(pss), "schools,", ncol(pss), "columns\n")

for (s in names(states)) {
  if (file.exists(out_files[[s]])) {
    cat("Already there, not downloaded again:", out_files[[s]], "\n")
    next
  }
  st <- pss[pss$PSTANSI == states[[s]], ]
  st <- st[order(st$PPIN), ]
  write.csv(st, out_files[[s]], row.names = FALSE, na = "")
  cat("Saved", nrow(st), "private schools in", s, "to", out_files[[s]], "\n")
}
