# Houston_confirmed_CBPs.txt — data provenance

One row per confirmed concrete batch plant (CBP) in Harris County, Texas, with a single representative TCEQ permit and its emissions. 131 rows, 18 tab-separated columns, header in the first line. Created 17 November 2026.

## Upstream source

The file is derived from `All_162_permits_.dta`, which is produced by the Stata script `01e_Harris_CBP_data_cleanup.do` (CBP Research project, Dropbox). That script:

1. Imports permit data hand-collected from the TCEQ website (`Permits.xlsx`) and converts emissions, production, schedule, and coordinate fields from strings to numeric.
2. Merges it with the TCEQ Public Information Request extract from December 2020 (`PIR 56418 - NSR.xlsx`) on RN and permit number. Fields present in both sources keep both versions, suffixed `_web` (website collection) and `_PIR` (TCEQ database extract).
3. Drops permits that are VOID or CANCELLED, plants no longer operating, and plants outside Harris County.
4. Manually verifies every plant location against Google Maps and the permit's physical address. Web coordinates are corrected where needed. Only plants with a confirmed CBP at the location (`log_lat_web_check == 1`) are retained.
5. Resolves regulated entities (RNs) with multiple permits, deciding which permits are additive, and zeroes out emissions of superseded permits while keeping their start dates.
6. Imputes missing PM fractions using median ratios across plants (PM2.5/PM10 ≈ 0.166, PM10/PM ≈ 0.476), then fills emissions for permits that report only a production rate using the median emissions of plants in the same capacity bin (≤100, 100–200, 200–300 cubic yards per hour).
7. Collapses emission sources to one row per permit, giving 162 permits across 131 RNs.

One RN (RN106533789) operates at two separate sites and was split into RN106533789 and RN106533790 so that each RN maps to one location.

## Steps from the .dta to this file

Performed in Python (pandas) on 17 November 2026.

1. Read `All_162_permits_.dta` (162 permits, 131 RNs, 64 variables).
2. Confirmed that latitude and longitude are identical across all permits within each RN. This held for all 25 multi-permit RNs, so every RN corresponds to exactly one coordinate pair.
3. Selected one permit per RN:
   - 106 RNs have a single permit, which was kept as is.
   - For the 25 RNs with multiple permits, candidates were restricted to permits with at least one non-zero emissions value (TSP, PM, PM10, PM2.5, or VOC). One candidate was then drawn at random with a fixed seed (20261117).
   - If no permit had non-zero emissions, a permit with a production rate was preferred, and failing that any permit. This fallback applied to a single RN, RN100647395, whose permits report neither emissions nor production data.
4. Kept the 18 columns listed below, formatted dates as YYYY-MM-DD, and wrote a tab-delimited text file with blanks for missing values.
5. Verified: 131 rows, 131 unique RNs, 131 unique coordinate pairs, no duplicate permit numbers.

The file was originally written as `One_permit_per_RN.txt` and renamed to `Houston_confirmed_CBPs.txt`.

## Columns

| Column | Description | Source |
|---|---|---|
| RN | TCEQ regulated entity number (one per plant site) | both |
| PermitNumber | The selected representative permit | both |
| Pem_Type_PIR | Permit type (STDPMT, PBR, EXEMPT, CONSTRUCT) | PIR |
| Pem_Start_PIR | Earliest issuance date of the permit, YYYY-MM-DD | PIR |
| Lat_web | Latitude, manually verified and corrected | web |
| Long_web | Longitude, manually verified and corrected | web |
| CITYNAME | City from the PIR address record | PIR |
| ZIPCD | ZIP code from the PIR address record | PIR |
| NearCityName | Nearest city from the website record | web |
| PlantProductionRatecubicyds | Permitted production rate, cubic yards per hour | web |
| NumberofWeeksinOperation | Permitted operating weeks per year | web |
| NumberofHoursinOperation | Permitted operating hours per day | web |
| NumberofDaysinOperation | Permitted operating days per week | web |
| TSP | Total suspended particulates, tons per year | web, summed to permit |
| PM | Particulate matter, tons per year | web, summed, partly imputed |
| PM10 | PM10, tons per year | web, summed, partly imputed |
| PM25 | PM2.5, tons per year | web, summed, partly imputed |
| VOCTonsYr | Volatile organic compounds, tons per year | web, summed |

## Caveats

- Emissions reflect the selected permit only. For RNs where the upstream script flags permits as additive (`add_permits == 1`), the plant total is the sum across its permits and will exceed the value here. Affected RNs with more than one emitting permit include RN100519248, RN101960433, RN102540879, and RN106955834.
- PM, PM10, and PM2.5 values may be imputed rather than reported. The imputation flags (`emissions_data`, `no_PM25`, `no_PM10_PM25`) are not carried into this file; consult `All_162_permits_.dta` to distinguish observed from imputed values.
- Zero emissions in all five pollutant columns means no data, not zero emissions. This applies to RN100647395 and to any single-permit RN with no emissions or production data.
- CITYNAME and ZIPCD are blank for 76 rows because the PIR address fields are sparsely populated. Pem_Type_PIR and Pem_Start_PIR are blank for 5 permits that exist only in the website collection.
- Start dates differ between the PIR and website sources for about a third of permits. The PIR date is reported here; the upstream script uses the earlier of the two when building plant-level start years.
- Coordinates and permit counts reflect the state of the TCEQ data as of mid-2021.
