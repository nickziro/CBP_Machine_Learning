# nces_public_school_characteristics_texas.csv, _illinois.csv and _indiana.csv — data provenance

One row per public school, charter schools included, with its enrollment, the race, ethnicity and sex of its students, the number eligible for free or reduced-price lunch, and its teachers. Texas: 9,624 rows. Illinois: 4,399 rows. Indiana: 1,919 rows. Each file has 74 comma-separated columns, header in the first line. Downloaded 20 December 2026 by `scripts/download_public_school_characteristics.R`.

These files are the full version of the public school files that the analysis uses (`nces_public_schools_*.csv`), which keep 21 of the columns. They hold the same schools for the same school year, 2024-2025, and join on `NCESSCH`. The download script checks this and stops if it is not so.

## Source

National Center for Education Statistics (NCES) open data, feature layer "School Characteristics - Current":

    https://services1.arcgis.com/Ua5sjt3LWTPigjyD/arcgis/rest/services/School_Characteristics_Current/FeatureServer/1

The layer joins the Common Core of Data (CCD) school files to the NCES EDGE school geocodes. The CCD is a yearly census of public schools, reported by each state's education agency, so it is close to a complete count. Each file keeps every record and every column for its state (`LSTATE`), except the service's row number. Counts are as of about 1 October 2024.

NCES replaces the "Current" layer when a new school year is released.

## What is in the files

**Enrollment**

| Column | Description |
|---|---|
| MEMBER | Total students, adult education not included |
| TOTAL | Total students, adult education included. Equal to `MEMBER` in almost every school |
| PK, KG, G01 to G12 | Students in prekindergarten, kindergarten and each grade |
| G13, UG, AE | Grade 13, ungraded and adult education students; rarely used |
| GSLO, GSHI, SCHOOL_LEVEL | Lowest and highest grade, and school level |

**Race, ethnicity and sex of students** (all grades, prekindergarten included)

| Column | Description |
|---|---|
| WH, HI, BL, AS_, TR, AM, HP | White, Hispanic, Black, Asian, two or more races, American Indian or Alaska Native, Native Hawaiian or Pacific Islander |
| WHALM, WHALF and the like | Each group split into boys (`M`) and girls (`F`) |
| TOTMENROL, TOTFENROL | Boys and girls |

**Family income**

| Column | Description |
|---|---|
| TOTFRL | Students eligible for free or reduced-price lunch |
| FRELCH, REDLCH | The same, split into free and reduced-price |
| DIRECTCERT | Students certified for free meals directly from benefit records, without an application |

**Teachers**

| Column | Description |
|---|---|
| FTE | Teachers, in full-time equivalents |
| STUTERATIO | Students per teacher |

**Identification, location and kind of school**

`NCESSCH`, `SURVYEAR`, `SCH_NAME`, `LEAID`, `ST_LEAID`, `LEA_NAME`, address, `PHONE`, `CNTY`, `NMCNTY`, `ULOCALE` (locale code), `CHARTER_TEXT`, `VIRTUAL`, `SCHOOL_TYPE_TEXT`, `STATUS`, `SY_STATUS_TEXT`, `LATCOD`, `LONCOD`. See `nces_public_schools_texas_README.md` for these.

## Negative numbers are codes, not counts

A negative value in a count column means there is no figure. They must be set to missing before adding up or averaging.

| Code | Meaning in the CCD |
|---|---|
| -1 | Missing: not reported |
| -2 | Not applicable, for example grade 9 in an elementary school |
| -9 | Reported, but withheld by NCES because it did not meet its quality standards |

## What is not in the files

No test scores, no count of students learning English or students with disabilities, no spending, and nothing on teachers beyond their number.

## Summary: schools the analysis uses

Schools that are open, not fully virtual, and located in the county.

| | Harris County, Texas | Cook County, Illinois |
|---|---|---|
| Schools | 1,164 | 1,389 |
| Schools with no enrollment figure | 0 | 49 |
| Total students | 876,638 | 696,942 |
| Median school | 635 students | 410 students |
| Hispanic | 58.6 percent | 40.6 percent |
| Black | 19.2 percent | 25.1 percent |
| White | 14.0 percent | 24.2 percent |
| Asian | 5.3 percent | 6.7 percent |
| Two or more races | 2.5 percent | 3.1 percent |
| Schools with a free or reduced-price lunch figure | 1,115 | 1,120 |
| Eligible, as a share of the students in those schools | 70.4 percent | 66.0 percent |

## Caveats

- **Free and reduced-price lunch is an imperfect measure of income.** Under the Community Eligibility Provision a school in a poor area can serve free meals to all its students, and states differ in what they then report. The figure is not comparable from state to state, and within a state it can jump to 100 percent for whole schools.
- **Illinois reports less.** In Cook County the lunch figure is missing for 269 of the 1,389 schools and is not split into free and reduced-price. Enrollment and race are missing for 49 schools. In 115 schools the race counts do not add up exactly to total enrollment.
- **Direct certification is blank for Texas and Illinois.** It is reported for Indiana only.
- **Schools with no students.** Seventeen Harris County schools and 72 Cook County schools report zero students.
- **Private schools are measured differently.** The private school survey (`nces_pss_2023_24_README.md`) is for 2023-2024, is voluntary, counts race for kindergarten to grade 12 only, and has no income measure at all.
- The schools are those of 2024-2025, while the Houston plant list reflects mid-2021.
