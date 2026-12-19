# nces_public_schools_texas.csv — data provenance

One row per public school in Texas, charter schools included, with its location and basic characteristics. 9,624 rows, 21 comma-separated columns, header in the first line. Downloaded 19 December 2026 by `scripts/download_schools_nces.R`.

## Source

National Center for Education Statistics (NCES) open data, feature layer "School Characteristics - Current":

    https://services1.arcgis.com/Ua5sjt3LWTPigjyD/arcgis/rest/services/School_Characteristics_Current/FeatureServer/1

The layer joins the Common Core of Data (CCD) school directory and membership files to the NCES EDGE school geocodes. The download keeps every record with `LSTATE = 'TX'`, with no other filter. All rows are school year 2024-2025 (`SURVYEAR`).

NCES replaces the "Current" layer when a new school year is released, so re-running the script later can return a different year.

## Columns

| Column | Description |
|---|---|
| NCESSCH | NCES school ID (12 digits; read as text to keep leading digits exact) |
| SURVYEAR | School year of the record |
| SCH_NAME | School name |
| LEAID, LEA_NAME | NCES district ID and name; charter operators appear as their own district |
| LSTREET1, LCITY, LSTATE, LZIP | Location address |
| CNTY, NMCNTY | County FIPS code and name |
| CHARTER_TEXT | "Yes" for charter schools, otherwise "No" |
| VIRTUAL | Virtual status; "Full Virtual" marks schools with no physical campus |
| SCHOOL_TYPE_TEXT | Regular, Alternative Education, Special Education, or Career and Technical |
| SY_STATUS_TEXT | Operating status in the school year (Open, New, Inactive, Future, ...) |
| SCHOOL_LEVEL | Elementary, Middle, High, Other, ... |
| GSLO, GSHI | Lowest and highest grade offered |
| TOTAL | Total enrollment |
| LATCOD, LONCOD | Latitude and longitude of the school's street address (NCES EDGE geocode) |

## Caveats

- The schools are those of 2024-2025, while the Houston plant list reflects TCEQ data as of mid-2021. Schools that closed before 2024-2025 are absent, and schools that opened after 2021 are present.
- Coordinates are address geocodes, a single point per school. They are not the boundary of the school grounds and have not been checked by hand.
- Private schools are not included.
- Several schools can share one address and therefore one coordinate pair.
