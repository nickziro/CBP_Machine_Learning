# ------------------------------------------------------------------------------
# raw_data_dir.R
#
# Where the raw data is on this machine. Sourced by the other scripts; not run
# on its own.
#
# The raw data lives in a shared Dropbox folder whose path differs between
# machines and co-authors, so the path is not written into any script. Each
# machine has its own one-line file raw_data_path.txt in the project root
# (ignored by git) holding the full path to the raw data folder. See README.
#
#   raw_data_dir()               - returns the folder, or stops with an
#                                  explanation if the setup is wrong
#   need_raw_files(dir, files)   - stops with an explanation if any of `files`
#                                  is missing from the folder
# ------------------------------------------------------------------------------

raw_data_dir <- function() {
  pointer <- "raw_data_path.txt"
  setup   <- paste0("See \"Setup on each machine\" in README.md: ", pointer,
                    " must hold, on one line, the full path to the raw data ",
                    "folder (in Dropbox) on this machine.")

  if (!file.exists(pointer)) return("raw_data")   # raw data kept inside the project

  con  <- file(pointer, encoding = "UTF-8-BOM")
  line <- tryCatch(readLines(con, n = 1, warn = FALSE), finally = close(con))
  path <- if (length(line)) gsub("^[\"']|[\"']$", "", trimws(line)) else ""

  if (!nzchar(path)) {
    stop(pointer, " is empty.\n", setup, call. = FALSE)
  }
  if (!dir.exists(path)) {
    stop(pointer, " points to a folder that does not exist on this machine:\n    ",
         path, "\nThe file may have been copied from another machine, or Dropbox ",
         "may not have finished syncing.\n", setup, call. = FALSE)
  }
  path
}

need_raw_files <- function(dir, files) {
  missing <- files[!file.exists(file.path(dir, files))]
  if (!length(missing)) return(invisible(TRUE))

  why <- if (file.exists("raw_data_path.txt")) {
    paste0("The folder comes from raw_data_path.txt. Check that it is the raw ",
           "data folder and that Dropbox has finished syncing. Files that the ",
           "scripts download themselves are listed under \"Reproducing\" in ",
           "README.md.")
  } else {
    paste0("There is no raw_data_path.txt in the project root, so the scripts ",
           "looked in the project's own raw_data/ folder, which holds only the ",
           "provenance notes. Create raw_data_path.txt containing, on one line, ",
           "the full path to the raw data folder (in Dropbox) on this machine. ",
           "See \"Setup on each machine\" in README.md.")
  }
  stop("Raw data not found in:\n    ", normalizePath(dir, winslash = "/", mustWork = FALSE),
       "\nMissing: ", paste(missing, collapse = ", "), "\n", why, call. = FALSE)
}
