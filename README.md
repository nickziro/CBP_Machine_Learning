# CBP Machine Learning

Code, output, and paper draft for work on concrete batch plants
(NAICS 327320, ready-mix concrete manufacturing).

## Layout

| Path        | Contents                                                        | In GitHub? |
|-------------|-----------------------------------------------------------------|------------|
| `scripts/`  | R scripts                                                       | yes        |
| `output/`   | Tables and figures written by the scripts                       | yes        |
| `main.tex`  | Paper draft (synced with Overleaf)                              | yes        |
| `raw_data/` | Raw data. Only the provenance notes (`*_README.md`) are tracked | notes only |

The raw data lives in a shared Dropbox folder and is never committed.

## Setup on each machine

This project is used by several co-authors on several machines, and the Dropbox
folder sits at a different path on each one. No path is therefore written into
the scripts. Instead, once per machine (and per co-author), create a one-line
file `raw_data_path.txt` in the project root containing the full path to the
raw data folder on that machine, for example:

    C:/Users/<you>/Dropbox/IU_Bloomington/CBP_Machine_Learning/raw_data
    /Users/<you>/Dropbox/CBP_Machine_Learning/raw_data

Use forward slashes, also on Windows. The file is ignored by git, so it is never
pushed and never overwrites anyone else's: each machine keeps its own. Without
it, the scripts look for a `raw_data/` folder inside the project.

## Reproducing

Run from the project root:

1. `scripts/download_cbp_327320.R` downloads County Business Patterns data into
   `raw_data/`. It needs a Census API key in `CENSUS_API_KEY` (set it in
   `~/.Renviron`).
2. `scripts/describe_texas_327320.R` writes tables and figures to `output/texas/`.

Schools near the Houston plants:

1. `scripts/download_schools_nces.R` downloads Texas public and charter school
   locations from NCES into `raw_data/` (no key needed).
2. `scripts/houston_cbp_school_distances.R` computes the distance from each
   confirmed Houston plant to every school within 3 miles and writes the
   results to `output/houston/`.
