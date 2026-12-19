# Texas_CBPs_permit_listing.txt — data provenance

One row per TCEQ regulated entity (RN) in Texas with usable coordinates, excluding portable plants and the Harris County plants already in `Houston_confirmed_CBPs.txt`, collapsed to one RN per coordinate pair, and with rounded city-centroid coordinates removed. Each row carries one representative air permit record. 1,306 rows, 18 tab-separated columns, header in the first line. Created 17 November 2026.

## Upstream source

The file is derived from `22-70921.xlsx`, a TCEQ New Source Review (NSR) permit extract obtained through a public information request (the file name appears to be the request number). The extract lists 9,336 permit records for 2,305 RNs statewide, with permit number, type, status, issuance and renewal dates, address, county, and coordinates. Its column layout matches the earlier Harris County PIR 56418 extract used in the `01e_Harris_CBP_data_cleanup.do` workflow, with city, ZIP, county, and a free-text location description added.

The companion file `All_RN_NSR_list.xlsx` is a single column of 2,311 RN codes defining the requested population. It contains every RN in the extract plus 6 that have no permit records there.

## Steps from the extract to this file

Performed in Python (pandas) on 17 November 2026.

1. Read all 9,336 permit records for 2,305 RNs.
2. Flagged usable coordinates: latitude and longitude both present, both non-zero, and inside a Texas bounding box (25.8 to 36.6 N, 106.7 to 93.5 W). The extract has 1,353 rows with missing coordinates and 3,708 rows with coordinates of exactly zero. 1,630 RNs have at least one row with usable coordinates; 675 have none and were dropped.
3. Dropped portable plants, defined as any RN whose physical location description or physical address contains the word PORTABLE on any permit row. This flag is consistent within RNs (where one row says PORTABLE, all rows do). It removed 404 RNs, 170 of which had usable coordinates. Six RNs that hold hundreds of permits each, located in Tarrant and Denton counties, are among them.
4. Dropped the 131 RNs listed in `Houston_confirmed_CBPs.txt`. 104 of them were still present at this stage.
5. Selected one permit per remaining RN: an ISSUED permit was preferred over any other status; among those, a row with usable coordinates was preferred; among those, the latest earliest-issuance date was kept.
6. Took coordinates from the selected permit row where usable (1,353 RNs). For 3 RNs the selected permit row had no usable coordinates, so the most common usable coordinate pair among the RN's other permits was used. The `coord_source` column records which.
7. Added `n_permits`, `n_issued`, and `n_coords` summarising the RN's full permit record, formatted dates as YYYY-MM-DD, collapsed line breaks inside address fields, and wrote a tab-delimited file with blanks for missing values.
8. Verified: 1,356 rows, 1,356 unique RNs, no Houston RNs, no PORTABLE mentions, no zero or blank coordinates.
9. Collapsed RNs that share an identical coordinate pair to one RN per location, following the rule used for the Illinois file. There were 45 such RNs at 21 locations. The RN kept at each location is the one whose selected permit is ISSUED, then the one with more ISSUED permits, then the one with the latest issuance date. The 24 dropped RNs are listed below. RNs that are close to another RN (within 300 metres) but not at identical coordinates were all retained; 90 such pairs remain.
10. Verified: 1,332 rows, 1,332 unique RNs, 1,332 unique coordinate pairs.
11. Dropped the 26 RNs whose latitude and longitude both have only two decimal places. These are rounded city centroids or grid points, not plant locations (for example 32.77, -96.78 for Dallas and 29.44, -98.46 for San Antonio). 20 of the 26 had an ISSUED selected permit. They are listed below; their street addresses are in the extract and could be geocoded to restore them.
12. Verified: 1,306 rows, 1,306 unique RNs, 1,306 unique coordinate pairs.

Funnel: 2,305 RNs in extract → 1,630 with usable coordinates → 1,460 after dropping portable → 1,356 after dropping Houston → 1,332 after collapsing shared coordinates → 1,306 after dropping two-decimal coordinates.

### RNs dropped for two-decimal (centroid) coordinates

| RN | Status | Address | City | County |
|---|---|---|---|---|
| RN100249739 | ISSUED | 7002 Harborside Dr | Galveston | Galveston |
| RN100249903 | ISSUED | 500 Trinity St | Coleman | Coleman |
| RN100250398 | ISSUED | 801 N 6th St | Kingsville | Kleberg |
| RN100250596 | ISSUED | 3580 FM 482 | New Braunfels | Comal |
| RN100250604 | ISSUED | 6129 Agnes St | Corpus Christi | Nueces |
| RN100250695 | ISSUED | 5103 N Loop 1604 W | San Antonio | Bexar |
| RN100518141 | ISSUED | 5525 N US Highway 281 | Marble Falls | Burnet |
| RN100519099 | ISSUED | 2807 Howard Ln | Austin | Travis |
| RN100519263 | ISSUED | 11500 Boudreaux Rd | Tomball | Harris |
| RN100828599 | ISSUED | 22002 Bush Dr | Waco | McLennan |
| RN100830090 | ISSUED | 7600 Rock Prairie Rd | College Station | Brazos |
| RN101295905 | ISSUED | 105 County Road 403 | Comanche | Comanche |
| RN101677359 | ISSUED | 4001 SW 1st Ave | Amarillo | Carson |
| RN102191905 | ISSUED | 1442 Sunray Rd | Ingleside | San Patricio |
| RN102214046 | ISSUED | 2350 State Highway 16 S | Bandera | Bandera |
| RN102412533 | ISSUED | 1845 Highway 56 N | Glen Rose | Somervell |
| RN102668878 | VOID | 10006 Hallettsville Hwy | Victoria | Victoria |
| RN102707379 | VOID | 7050 Bennington St | Houston | Harris |
| RN102707684 | ISSUED | 580 Corinth St | Dallas | Dallas |
| RN102707833 | ISSUED | 1522 Mansfield Webb Rd | Arlington | Tarrant |
| RN103129920 | VOID | 2935 Highway 71 E | Del Valle | Travis |
| RN103949699 | VOID | 905 E 2nd St | Brady | McCulloch |
| RN104130935 | ISSUED | 6895 Templin Ct | San Angelo | Tom Green |
| RN105112452 | VOID | (none) | | Hunt |
| RN106051956 | ISSUED | 1803 W County Road 137 | Midland | Midland |
| RN106052632 | VOID | 7410 Miller Road 2 Bldg C | Houston | Harris |

Note that five of these (RN100249739, RN100250695, RN102707379, RN102707684, and RN102707833) were the RN kept at a shared-centroid location in step 9. The eight RNs collapsed onto them in step 9 are therefore also absent from the file. All are recoverable from the extract by geocoding their street addresses.

### RNs dropped for sharing coordinates with a kept RN

| Dropped RN | Kept RN at same location | City or county |
|---|---|---|
| RN106876634 | RN106874258 | San Patricio County |
| RN111386413 | RN111282083 | Freeport, Brazoria |
| RN102218187 | RN100249739 | Galveston / Texas City, Galveston |
| RN100250638 | RN100250695 | Converse / San Antonio, Bexar |
| RN100250794 | RN100250695 | San Antonio, Bexar |
| RN102181567 | RN102707379 | Cypress / Houston, Harris |
| RN106953722 | RN108757790 | Montgomery County |
| RN107095150 | RN107095135 | Austin, Travis |
| RN111395471 | RN111397212 | Cleveland, Liberty |
| RN105162556 | RN105161459 | Freestone County |
| RN105162564 | RN105161426 | Rusk County |
| RN102941473 | RN102707684 | Dallas, Dallas |
| RN102740123 | RN102707684 | Rowlett / Dallas, Dallas |
| RN102455540 | RN102707684 | Balch Springs / Dallas, Dallas |
| RN102707775 | RN102707833 | Fort Worth / Arlington, Tarrant |
| RN107095358 | RN107095341 | Titus County |
| RN108979923 | RN106102064 | Dallas / Collin county line |
| RN102310935 | RN102983400 | Melissa, Collin |
| RN110790094 | RN111002101 | Grayson County |
| RN109229575 | RN110255213 | Lubbock, Lubbock |
| RN107874505 | RN107147043 | Kermit / Lubbock |
| RN102177219 | RN105776132 | Hereford, Deaf Smith |
| RN111138145 | RN111146171 | Amarillo, Randall |
| RN109194605 | RN111238101 | Perryton, Ochiltree |

**Important:** several of these shared coordinates are rounded city centroids rather than plant locations, for example 29.44, -98.46 (San Antonio), 32.77, -96.78 (Dallas), 32.77, -97.29 (Fort Worth), 29.33, -94.80 (Galveston), and 29.84, -95.44 (Houston). The RNs collapsed at those points have different street addresses in different towns, so they are almost certainly distinct plants whose coordinates are simply unreliable. The Dallas centroid alone absorbed plants in Rowlett and Balch Springs. For those locations, geocoding the physical address would recover the dropped plants; the dropped RNs are retained in the original extract.

## Columns

| Column | Description |
|---|---|
| RN | TCEQ regulated entity number (one per row) |
| Permit Number | Number of the selected permit |
| Permit Type | Type of the selected permit: STDPMT, PBR, CONSTRUCT, EXEMPT, DEMINIMIS |
| Permit Status | Status of the selected permit: ISSUED, VOID, PENDING, EFFECTIVE, TRANSFER |
| Earliest Issuance Date | First issuance date of the selected permit, YYYY-MM-DD |
| Date of Last Renewal | Last renewal of the selected permit, YYYY-MM-DD; blank for most |
| Renewal Date | Next renewal due date of the selected permit, YYYY-MM-DD |
| Physical Address | Street address, where TCEQ recorded one |
| City Name | City, where recorded |
| Zip Code | ZIP code, where recorded |
| Physical Location Description | Free-text location description from TCEQ |
| County Name | County |
| Latitude | Decimal degrees |
| Longitude | Decimal degrees |
| n_permits | Number of permit records the RN had in the extract (added) |
| n_issued | Number of those with status ISSUED (added) |
| n_coords | Number of distinct usable coordinate pairs across the RN's permits (added) |
| coord_source | "selected permit" or "other permit of same RN" (added) |

## Summary of the file

| | RNs |
|---|---|
| Total rows | 1,306 |
| Selected permit ISSUED | 1,014 |
| Selected permit VOID | 270 |
| Selected permit PENDING, EFFECTIVE, or TRANSFER | 22 |
| RNs with no ISSUED permit at all | 292 |
| Single-permit RNs | 871 |
| Counties represented | 188 |
| Harris County RNs remaining | 55 |

The largest counties are Dallas, Tarrant, Harris, Collin, Denton, Williamson, Montgomery, and Bexar.

## Caveats

- Activity status is from the selected permit. An RN whose selected permit is VOID has no ISSUED permit at all (292 RNs); these are most likely closed sites and may warrant exclusion depending on the use.
- 18 RNs have a PENDING permit with an issuance date in the year 3000, a TCEQ placeholder. They appear as 3000-01-01 in the file.
- The address fields are split. Physical Address, City, and ZIP are blank for about half the rows, and the location description is blank for about a third; most rows have at least one of the two.
- 17 RNs have more than one distinct usable coordinate pair across their permits, in most cases tens of kilometres apart. These behave like portable or relocated plants even though they are not labelled PORTABLE. The `n_coords` column flags them, and the coordinate reported is the selected permit's.
- Coordinates have not been verified against aerial imagery, unlike the Harris County file.
- Two-decimal coordinates have been removed (step 11), but 15 rows still have both coordinates at three decimal places, roughly 100-metre precision. These were kept, since 100 metres usually still lands on or beside the plant, but they are less reliable than the rest.
- 90 pairs of RNs lie within 300 metres of each other without being identical. These were retained and would need case-by-case review, as with the Illinois data.
- The Harris County exclusion used RN codes. The 55 Harris RNs that remain were not among the 131 confirmed plants, so they are either voided, non-CBP, or were excluded during the 2021 manual review.
- A small number of RNs have dozens or hundreds of permits and addresses that correspond to large industrial complexes, for example the Port Arthur refinery site at 2555 Savannah Ave with 263 permits. Whether the extract is limited to concrete batch plant permits or covers all NSR permits at RNs that have ever held one has not been confirmed; the `n_permits` column helps spot such sites.
