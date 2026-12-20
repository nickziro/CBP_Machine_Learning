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

Public and private schools compared, for both areas:

1. `scripts/download_schools_nces.R` also downloads private school locations
   (school year 2023-24) for the three states.
2. The two distance scripts above also write, for each plant, its closest public
   school and its closest private school side by side
   (`*_cbp_closest_public_private.csv`), the private schools within 3 miles, and
   the list of all schools within 10 miles of a plant.
3. `scripts/compare_public_private_school_distances.R` compares the two
   distances, draws the histograms, and writes
   `output/public_vs_private_closest_school.csv`. Because public schools are
   several times more numerous, the closest public school is nearer from almost
   any point. The script therefore also reports how far the closest private
   school would be if private schools were a random draw of all school
   locations.
4. `scripts/map_cbp_nearest_private_school.R` draws, for each area, a companion
   to the public school map: each plant joined to its closest private school.
   It uses the county outlines and freeways that the two public school map
   scripts download, so run those first.

Enrollment and student demographics of schools:

1. `scripts/download_public_school_characteristics.R` downloads, for the
   public schools of the three states, every column of the NCES layer that
   `scripts/download_schools_nces.R` takes the locations from (no key needed):
   enrollment by grade, students by race, ethnicity and sex, students eligible
   for free or reduced-price lunch, and teachers. The files join to the public
   school files on the school ID, `NCESSCH`. Run it after
   `scripts/download_schools_nces.R`.
2. `scripts/download_pss_private_schools.R` downloads the Private School
   Universe Survey, school year 2023-24, for the three states (no key needed):
   enrollment by grade, students by race and ethnicity, religious affiliation
   and kind of school. The files join to the private school locations on the
   school ID, `PPIN`.
3. `scripts/houston_school_demographics_near_cbp.R` compares, for Harris
   County, the students of schools within one mile of a plant with the
   students of the other schools: race and ethnicity, and for public schools
   the share eligible for free or reduced-price lunch. Figures are shares of
   students in kindergarten to grade 12, so they are weighted by enrollment.
   It writes four tables and a figure to `output/houston/`. Run it after the
   Houston plant distance script, because it reads the plant locations from
   its output.
4. `scripts/cook_school_demographics_near_cbp.R` makes the same comparison for
   Cook County, with the active plants, and writes the same tables and figure
   to `output/cook/`. Run it after the Cook County plant distance script.

Gas stations as a placebo: how close are gas stations to schools, compared
with the plants?

1. `scripts/download_gas_stations_osm.R` downloads the gas stations that
   OpenStreetMap has in Harris County and Cook County (no key needed). It skips
   a county whose file is already in the raw data folder.
2. `scripts/gas_station_school_distances.R` measures the distance from every
   gas station to its closest public and closest private school, in the same
   way as for the plants, and writes the comparison to
   `output/placebo_gas_stations_vs_cbp.csv`, with one histogram figure per
   area. Run it after the plant distance scripts and the comparison script
   above, because it reads their output.

Oil and gas sites as a second placebo, for Houston only (Cook County has
almost no oil and gas sites):

1. `scripts/download_ogim_harris.R` downloads the Harris County records of the
   Oil and Gas Infrastructure Mapping (OGIM) database, version 3.1 (no key
   needed). It reads them straight from Zenodo, without downloading the whole
   3.8 GB file, which takes a few minutes. It uses the county outlines that
   `scripts/describe_texas_327320.R` downloads, so run that script first.
2. `scripts/ogim_school_distances.R` measures the distance from every oil and
   gas site to its closest public and closest private school, in the same way
   as for the plants, separately for facilities (refineries, terminals,
   pumping and compressor stations, gas storage), wells in use, and plugged
   wells. It writes the comparison to `output/placebo_ogim_vs_cbp_houston.csv`,
   with one histogram figure. Run it after the Houston plant distance script
   and the comparison script above, because it reads their output.
3. `scripts/map_houston_cbp_ogim_facilities.R` maps the plants together with
   the oil and gas facilities (wells are not drawn). It uses the county
   outlines and freeways that the Houston school map script downloads, so run
   that script first.

The scripts need the R packages `jsonlite` and `sf`.

`scripts/raw_data_dir.R` is not run on its own. The other scripts use it to
find the raw data folder.
