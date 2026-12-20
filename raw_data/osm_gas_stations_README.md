# osm_gas_stations_harris_texas.csv and osm_gas_stations_cook_illinois.csv — data provenance

One row per gas station mapped in OpenStreetMap (OSM), with its location. Harris County, Texas: 2,002 rows. Cook County, Illinois: 1,136 rows. Each file has 14 comma-separated columns, header in the first line. Downloaded 20 December 2026 by `scripts/download_gas_stations_osm.R`.

Gas stations are used as a placebo for the concrete batch plants: another kind of site whose distance to schools is measured in the same way (`scripts/gas_station_school_distances.R`).

## Source

OpenStreetMap, queried through the public Overpass API (`https://overpass-api.de/api/interpreter` and mirror servers). A gas station is any OSM feature tagged `amenity=fuel` that lies inside the county's administrative boundary as OSM draws it. No other filter is applied at download.

The OSM data are as of 20 December 2026, about 12:37 UTC (column `osm_data_as_of`). OSM is edited every day, so a later download returns a slightly different list. The script skips a file that is already in the raw data folder; to download again, delete the file first.

OpenStreetMap data is © OpenStreetMap contributors and is available under the Open Database License, <https://www.openstreetmap.org/copyright>. Work that uses these files should credit OpenStreetMap.

## Columns

| Column | Description |
|---|---|
| osm_type | Kind of OSM feature: `node` (a point), `way` (an outline) or `relation` (several outlines) |
| osm_id | OSM identifier; unique together with `osm_type` |
| lat, lon | Location. For a node, its position. For a way or relation, the centre of its outline |
| name, brand, operator | As tagged in OSM; often blank |
| access | Blank for nearly all stations; `private` marks a station not open to the public |
| addr_housenumber, addr_street, addr_city, addr_postcode | Address, where tagged; often blank |
| county | County used in the query |
| osm_data_as_of | Date and time of the OSM data |

## Summary

| | Harris County | Cook County |
|---|---|---|
| OSM features tagged amenity=fuel | 2,002 | 1,136 |
| Mapped as a point / as an outline | 417 / 1,585 | 18 / 1,118 |
| With a name or brand | 1,498 | 1,114 |
| Marked not open to the public | 3 | 3 |
| Double entries removed in the analysis | 97 | 15 |
| Gas stations used in the analysis | 1,902 | 1,118 |

## How complete is it

OSM is mapped by volunteers and has no official count. As a check, the Census Bureau's County Business Patterns for 2023 report 1,909 gas station establishments in Harris County and 1,036 in Cook County (NAICS 447, gasoline stations). The OSM counts are 105 and 110 percent of these, so coverage looks good.

OSM can be higher than the Census for two reasons. It includes pumps at supermarkets and warehouse clubs, which the Census classifies under other industries. And the Census counts only businesses with paid employees.

## Caveats

- **Double entries.** The same station is sometimes mapped twice, for example once for each canopy, or as both a point and an outline. The files keep these as downloaded. The analysis script treats two entries within 50 metres of each other as one station, unless both carry a name or brand and these differ.
- **Unnamed stations.** About a quarter of the Harris County entries have neither a name nor a brand. They are tagged as fuel stations but cannot be checked against a business name.
- **Closed stations.** A station that has closed may still be on the map if no volunteer has updated it. This has not been checked.
- **Vintage.** The stations are as mapped in December 2026, while the schools are 2023-2024 and 2024-2025 and the Houston plant list reflects mid-2021.
- **County boundary.** Stations are selected by OSM's own county boundary, which may differ slightly from the Census boundary at the edges.
- Coordinates have not been checked by hand.
