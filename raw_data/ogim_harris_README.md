# ogim_v3.1_harris_texas.csv and ogim_v3.1_data_catalog.csv — data provenance

`ogim_v3.1_harris_texas.csv`: one row per oil and gas site in Harris County, Texas, with its location. 5,487 rows, 33 comma-separated columns, header in the first line. `ogim_v3.1_data_catalog.csv`: the database's own list of its 189 sources, for the whole world. Both downloaded 20 December 2026 by `scripts/download_ogim_harris.R`.

Oil and gas sites are used as a second placebo for the concrete batch plants, next to the gas stations: another kind of site, this time industrial, whose distance to schools is measured in the same way (`scripts/ogim_school_distances.R`). The analysis is for Houston only. Cook County has almost no oil and gas sites.

## Source

Oil and Gas Infrastructure Mapping (OGIM) database, version 3.1, by Environmental Defense Fund and MethaneSAT, published 24 November 2026 on Zenodo: <https://doi.org/10.5281/zenodo.24505991>. OGIM brings together public records of oil and gas infrastructure from governments, industry and researchers, for 190 countries.

OGIM is a single file of 3.8 GB (`OGIM_v3.1.gpkg`). That file is not kept in the raw data folder. The script reads only the Harris County records directly from Zenodo and saves them here. A record is in Harris County if its location is inside the Census county outline (`texas_county_boundaries.geojson`).

OGIM is available under the Creative Commons Attribution 4.0 license. Work that uses these files should cite the database (see the Zenodo page for the citation).

## What is in the file

The column `layer` gives the OGIM table a record comes from.

| OGIM layer | Records in Harris County | What they are | OGIM's own source | Source date |
|---|---|---|---|---|
| Oil_and_Natural_Gas_Wells | 5,393 | Wells of every kind and status | Texas Railroad Commission | January 2025 |
| Petroleum_Terminals | 53 | Bulk, marine, refinery, airport and gas liquids terminals | HIFLD (U.S. Department of Homeland Security) | July 2021 |
| Stations_Other | 21 | Pumping stations on oil and product pipelines | HIFLD | April 2021 |
| Crude_Oil_Refineries | 9 | Refineries | U.S. Energy Information Administration | January 2024 |
| Natural_Gas_Compressor_Stations | 5 | Compressor stations | HIFLD (2022) and Marchese et al. (2015) | 2015 and 2022 |
| Injection_and_Disposal | 3 | Underground natural gas storage sites | U.S. Energy Information Administration | December 2022 |
| Tank_Battery | 3 | Natural gas pumps for trucks at highway truck stops | HIFLD | October 2022 |

These OGIM layers have no record in Harris County: Gathering_and_Processing, LNG_Facilities, Equipment_and_Components, Offshore_Platforms and Natural_Gas_Flaring_Detections.

These OGIM layers were not downloaded: pipelines, basins, fields and license blocks (lines and areas, not sites), the production layer (the output of wells that are already in the wells layer) and the well pads found by machine learning (not for the United States).

## Main columns

| Column | Description |
|---|---|
| layer | OGIM table the record comes from |
| OGIM_ID | OGIM identifier; unique within a layer |
| CATEGORY | OGIM's name for the kind of infrastructure |
| SRC_REF_ID | OGIM's source; refers to `SRC_ID` in `ogim_v3.1_data_catalog.csv` |
| SRC_DATE | Date the source was published or last updated |
| ON_OFFSHORE | `ONSHORE` or `OFFSHORE` (in Harris County, wells in Galveston Bay) |
| FAC_NAME, FAC_ID, OPERATOR | Name, source identifier and operator; `N/A` where unknown |
| FAC_TYPE | Kind of site within the layer, for example `PLUGGED OIL WELL` or `MARINE TERMINAL` |
| FAC_STATUS | Status as the source gives it |
| OGIM_STATUS | Status in OGIM's common wording, for example `OPERATIONAL`, `ABANDONED` (for a well: plugged), `PROPOSED`; `N/A` where the source gives none |
| DRILL_TYPE, SPUD_DATE, COMP_DATE | For wells: vertical or other, and drilling and completion dates. `1900-01-01` stands for unknown |
| LATITUDE, LONGITUDE | Location |
| ATTRIBUTE_SCORE, DATA_SOURCE_SCORE, UPDATE_FREQUENCY_SCORE, AGGREGATE_QUALITY_SCORE | OGIM's data quality scores |

The remaining columns (capacities, throughput, number of tanks and so on) are blank or `N/A` for nearly all Harris County records. A blank also means the column does not exist in that record's layer.

## Wells by status

| OGIM_STATUS | Wells | Meaning |
|---|---|---|
| ABANDONED | 3,866 | Plugged |
| N/A | 1,086 | No status in the source. By type: oil and gas wells (975), dry holes (110), one water supply well |
| PROPOSED | 251 | Permitted, not drilled |
| INJECTING | 96 | Injection and disposal wells |
| STORAGE, MAINTENANCE, OR OBSERVATION | 66 | Storage, observation and service wells |
| INACTIVE | 28 | Shut-in wells |

## How the analysis uses the file

| | Records |
|---|---|
| Facilities: refineries, terminals, pumping stations, compressor stations, gas storage | 91 |
| Dropped: one terminal recorded as dismantled | 1 |
| Dropped: second record of the same site (within 50 metres) | 3 |
| **Facilities used** | **87** |
| Wells | 5,393 |
| Dropped: permitted or canceled locations, not drilled | 268 |
| Dropped: in Galveston Bay | 132 |
| Dropped: water supply well | 1 |
| **Wells in use** (drilled, not plugged) | **1,122** |
| **Plugged wells and dry holes** | **3,870** |
| Not used: natural gas pumps for trucks | 3 |

## Caveats

- **Different vintages.** The sources date from 2015 to 2025, the schools are 2023-2024 and 2024-2025, and the Houston plant list reflects mid-2021.
- **Wells without a status.** The 975 oil and gas wells with no status are counted as wells in use. Some may no longer produce.
- **Wells cluster.** Wells lie in oil fields, many of them close together, so they are far from being independent observations.
- **One point for a large site.** A refinery or terminal that covers hundreds of acres is one point. The distance to a school is measured from that point, not from the fence line.
- **Completeness.** OGIM takes facilities from national lists. A site that those lists miss is not in the file. Gas processing plants, for example, have no record in Harris County.
- **Classification.** OGIM's refinery layer follows the Energy Information Administration's list, which includes a few sites that are chemical plants or condensate splitters.
- Coordinates have not been checked by hand.
