# Illinois_CBPs_permit_listing.txt — data provenance

One row per ready-mix concrete facility (SIC 3273) in Illinois, with a single representative air permit record and the facility's coordinates. 715 rows, 20 tab-separated columns, header in the first line. Created 17 November 2026.

## Upstream source

The file is derived from `foia_permit_listing_sic3273.xlsx`, an Illinois EPA extract obtained through a Freedom of Information Act request. The extract lists every air permit or Registration of Smaller Sources (ROSS) record in the Illinois EPA ACES system for facilities with SIC code 3273 (ready-mixed concrete). It contains 848 permit records for 726 facilities. Facility-level fields (name, address, county, coordinates, cease date) are repeated on each permit row; permit-level fields (permit number, type, status, status date, expiration) vary by row.

Two companion FOIA extracts for the same facilities, `foia_allowable_emissions_sic3273_2021.xlsx` and `foia_sic3273_hrs-days-weeks_2021.xlsx`, hold 2021 allowable emissions and operating schedules for 319 of these facilities. They were not used to build this file but can be joined to it on the facility ID.

## Steps from the FOIA extract to this file

Performed in Python (pandas) on 17 November 2026.

1. Read all 848 permit records.
2. Confirmed that coordinates are identical across all permits within every facility. This held for all 97 multi-permit facilities, so each facility ID maps to exactly one coordinate pair.
3. Selected one permit per facility. Where a facility has more than one permit, a GRANTED permit was preferred over a WITHDRAWN, DENIED, or REJECTED one; among permits with the same status, the one with the latest status date was kept. This reduced the data to 726 rows.
4. Identified facilities whose coordinates are identical to another facility's. There were 22 such facilities at 11 locations, most of them the same company holding two facility IDs at one site. One facility was kept per location, preferring a facility with a GRANTED permit and no cease date, then any GRANTED permit, then the latest status date. The 11 dropped IDs are listed below. This reduced the data to 715 rows, each with a unique coordinate pair.
5. Facilities that are close to another facility (within 300 meters) but not at identical coordinates were all retained. There are 43 such pairs in the file.
6. Kept the 19 original columns, added `n_permits`, formatted dates as YYYY-MM-DD (dropping the time of day from the status date), and wrote a tab-delimited text file with blanks for missing values.
7. Verified: 715 rows, 715 unique facility IDs, 715 unique coordinate pairs.

### Facility IDs dropped for sharing coordinates with a kept facility

| Dropped ID | Kept ID at same location | Location |
|---|---|---|
| 127858AAB | 127858AAA | Joppa, ET Simonds Materials |
| 163100AAP | 163465AAA | Madison / National City, Eagle Park Rd |
| 051817AAA | 051035ABP | Vandalia, Taylor Ready Mix |
| 051020AAH | 051020AAG | Ramsey, S Front St |
| 109804AAD | 109804AAE | Colchester, LCI Concrete |
| 113804AAV | 113804AAU | Bloomington, Rowe Construction |
| 113823AAI | 113090ABB | Normal, Stark Excavating |
| 095803AAA | 095804AAL | Galesburg, I-74 and Spoon River |
| 201808ADE | 201030BBW | Rockford, Sjostrom and Sons Airport Quarry |
| 111060ABF | 111060ABW | McHenry, Meyer Material |
| 201802AAD | 201802AAC | Durand, Rogers Ready Mix |

## Columns

| Column | Description |
|---|---|
| ACES_INTEREST | Record category in the Illinois EPA ACES system: PERMIT or ROSS |
| ID Number | Illinois EPA facility identifier (one per row) |
| ACES ID | Numeric ACES facility key |
| Name | Facility or company name |
| Ceased_Date | Date the facility ceased operation, YYYY-MM-DD; blank if not ceased |
| SIC | Standard Industrial Classification code, always 3273 |
| NAICS | NAICS code, 327320 or 327390 |
| County | County name |
| Address | Street address |
| City | City |
| State | Always IL |
| ZIP | ZIP code, sometimes with plus-four |
| Latitude | Decimal degrees |
| Longitude | Decimal degrees |
| Permit | Number of the selected permit |
| Type | Permit type of the selected permit: ROSS, LIFETIME, OPERATING, CONSTRUCTION, FESOP, JOINT, SIMPLE |
| Status | Status of the selected permit: GRANTED, WITHDRAWN, DENIED, REJECTED |
| Status Date | Date the status was set, YYYY-MM-DD |
| Expiration Date | Permit expiration date, YYYY-MM-DD; filled for 61 rows, mainly FESOP and similar time-limited permits |
| n_permits | Number of permit records the facility had in the original extract (added) |

## Summary of the file

| | Facilities |
|---|---|
| Total rows | 715 |
| Selected permit GRANTED | 343 |
| Selected permit WITHDRAWN | 369 |
| Selected permit DENIED or REJECTED | 3 |
| Cease date present | 380 |
| GRANTED with no cease date (likely active) | 335 |
| Single-permit facilities | 619 |
| Multi-permit facilities | 96 |
| Counties represented | 100 |

## Caveats

- The permit row represents the facility; it is not a full permit history. For the 96 multi-permit facilities, earlier or withdrawn permits are not in this file. Consult the original extract for the full record.
- Status and cease date together define activity. A facility with a GRANTED permit and a blank cease date is the best indicator of an operating plant. A WITHDRAWN status with a cease date indicates a closed or re-registered facility.
- Seven facilities carry a cease date of 1901-01-01, which is a database placeholder rather than a real date. They are 051020AAG, 089809AAF, 115807AAB, 123803AAE, 143802AAB, 161815AAB, and 173030AAQ.
- Coordinates come directly from the Illinois EPA extract and have not been verified against aerial imagery, unlike the Harris County file. Some shared-coordinate pairs involved different companies and street addresses, suggesting geocoding to a common point rather than the true plant location.
- 43 pairs of facilities lie within 300 meters of each other. Some may be the same plant re-registered under a new ID over time, others genuinely adjacent plants. These were retained and would need case-by-case review before being treated as distinct sites.
- The ROSS records are registrations, not permits, under the Illinois Registration of Smaller Sources program. They indicate a low-emitting source that registered in lieu of holding a permit.
- No emissions, production rate, or operating schedule variables are in this file. For 319 facilities, 2021 values are available in the two companion FOIA extracts.
