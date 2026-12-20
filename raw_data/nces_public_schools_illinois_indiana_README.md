# nces_public_schools_illinois.csv and nces_public_schools_indiana.csv — data provenance

One row per public school, charter schools included, with its location and basic characteristics. Illinois: 4,399 rows. Indiana: 1,919 rows. Both have 21 comma-separated columns, header in the first line. Downloaded 20 December 2026 by `scripts/download_schools_nces.R`.

These are the Illinois and Indiana counterparts of `nces_public_schools_texas.csv`. They have the same source, the same columns and the same school year, so see `nces_public_schools_texas_README.md` for the source, the column descriptions and the general caveats.

## Why two states

The files are used to measure distances from the Cook County, Illinois concrete batch plants to nearby schools (`scripts/cook_cbp_school_distances.R`). Cook County borders Lake County, Indiana, so a plant in the south-east of the county can have Indiana schools within 3 miles. Indiana is downloaded for that reason only.

In practice it matters little: no active Cook County plant has an Indiana school within 3 miles. One ceased plant does, with 9 Indiana schools in range.

## Download

Each file keeps every record with `LSTATE = 'IL'` or `LSTATE = 'IN'`, with no other filter. All rows are school year 2024-2025 (`SURVYEAR`), the same year as the Texas file.

The script skips a state whose file is already in the raw data folder. To download a state again, delete its file first. NCES replaces the "Current" layer when a new school year is released, so a later download can return a different year.

## Summary

| | Illinois | Indiana |
|---|---|---|
| Schools | 4,399 | 1,919 |
| Status Open or New | 4,399 | 1,917 |
| Fully virtual | 3 | 13 |
| Missing coordinates | 0 | 0 |
| In Cook County (FIPS 17031) | 1,389 | n/a |
| Charter schools in Cook County | 118 | n/a |

## Caveats specific to these files

- In the Indiana file some text values are padded with trailing spaces. The state code is `"IN "`, not `"IN"`. Trim text columns before comparing them; `scripts/cook_cbp_school_distances.R` does.
- The `VIRTUAL` column uses spelled-out values here ("Not Virtual", "Supplemental Virtual", "Full Virtual"), while the Texas file also has the codes "M" and "N". "Full Virtual" means the same in all three files.
- Enrollment (`TOTAL`) is a negative missing-value code for 49 Cook County schools.
- 67 Cook County schools share their coordinates with another school at the same address.
- The schools are those of 2024-2025, while the Illinois plant listing comes from a FOIA extract with 2021 companion files. Schools that closed before 2024-2025 are absent, and schools that opened since are present.
