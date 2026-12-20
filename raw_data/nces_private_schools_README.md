# nces_private_schools_texas.csv, _illinois.csv and _indiana.csv — data provenance

One row per private school, with its location. Texas: 1,330 rows. Illinois: 971 rows. Indiana: 590 rows. Each file has 13 comma-separated columns, header in the first line. Downloaded 20 December 2026 by `scripts/download_schools_nces.R`.

## Source

National Center for Education Statistics (NCES) open data, feature layer "Private School Locations - Current":

    https://services1.arcgis.com/Ua5sjt3LWTPigjyD/arcgis/rest/services/Private_School_Locations_Current/FeatureServer/0

The layer holds the NCES EDGE geocodes for the schools in the Private School Universe Survey (PSS), a survey of private schools that NCES runs every two years. Each file keeps every record for its state (`STATE = 'TX'`, `'IL'` or `'IN'`), with no other filter. All rows are school year 2023-2024 (`SCHOOLYEAR`). The text description of the service mentions 2021-22 in one place, but the data field says 2023-2024 for every row.

NCES replaces the "Current" layer when a new survey year is released. The script skips a file that is already in the raw data folder; to download again, delete the file first.

## Columns

| Column | Description |
|---|---|
| PPIN | PSS school ID (8 characters; read as text to keep leading zeros) |
| SCHOOLYEAR | School year of the record |
| NAME | School name, in capitals |
| STREET, CITY, STATE, ZIP | Location address |
| STFIP | State FIPS code (2 digits) |
| CNTY | County FIPS code, **3 digits, without the state**; `STFIP` + `CNTY` gives the usual 5-digit code |
| NMCNTY | County name |
| LOCALE | NCES locale code (city, suburb, town, rural) |
| LAT, LON | Latitude and longitude of the school's street address (NCES EDGE geocode) |

## Summary

| | Texas | Illinois | Indiana |
|---|---|---|---|
| Private schools | 1,330 | 971 | 590 |
| Missing coordinates | 0 | 0 | 0 |
| In Harris County | 239 | | |
| In Cook County | | 426 | |
| In Lake County, Indiana | | | 41 |

For comparison, the public school files have 1,164 operating schools in Harris County and 1,389 in Cook County.

## Caveats

- **Coverage is incomplete.** The PSS is voluntary. Schools that did not respond, and schools NCES did not know of, are absent, and small or unaffiliated schools are the most likely to be missing. The number of private schools near a plant is therefore a lower bound, and a plant's closest private school may in fact be nearer than the one found here. The public school files, by contrast, are close to a complete count.
- **Locations only.** There is no enrollment, grade span, school level, religious affiliation or operating status. Those are in the PSS survey data file, which NCES publishes separately and which can be joined on `PPIN`. It has not been downloaded.
- **Different year from the public schools.** Private schools are 2023-2024; public schools are 2024-2025; the Houston plant list reflects mid-2021.
- The county code format differs from the public files, where `CNTY` is the 5-digit code.
- Coordinates are address geocodes, a single point per school, and have not been checked by hand.
