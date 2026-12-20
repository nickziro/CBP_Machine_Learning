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
   confirmed Houston plant to every school within 3 miles, and to its closest
   school at any distance, and writes the results to `output/houston/`.
3. `scripts/hist_houston_cbp_school_distances.R` draws the histograms of those
   distances and writes the bin counts.
4. `scripts/map_houston_cbp_nearest_school.R` maps each plant and its closest
   school. It uses the county outlines that `scripts/describe_texas_327320.R`
   downloads, so run that script first. On its first run it downloads the
   freeways from the Census Bureau (no key needed).

Schools near the Cook County, Illinois (Chicago) plants, the same analysis as
for Houston:

1. `scripts/download_schools_nces.R` also downloads the Illinois and Indiana
   schools. It skips a state whose file is already in the raw data folder.
2. `scripts/cook_cbp_school_distances.R` computes the distances for every Cook
   County plant in the Illinois EPA listing and writes the results to
   `output/cook/`. The column `active` separates the 35 active plants from the
   62 that have ceased.
3. `scripts/hist_cook_cbp_school_distances.R` draws the histograms, for the
   active plants.
4. `scripts/map_cook_cbp_nearest_school.R` maps each active plant and its
   closest school. On its first run it downloads county outlines and freeways
   from the Census Bureau (no key needed).

The scripts need the R packages `jsonlite` and `sf`.

`scripts/raw_data_dir.R` is not run on its own. The other scripts use it to
find the raw data folder.
