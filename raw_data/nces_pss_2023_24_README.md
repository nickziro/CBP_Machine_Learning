# nces_pss_2023_24_texas.csv, _illinois.csv and _indiana.csv — data provenance

One row per private school, with its enrollment, the race and ethnicity of its students, and what kind of school it is. Texas: 1,330 rows. Illinois: 971 rows. Indiana: 590 rows. Each file has 359 comma-separated columns, header in the first line. Downloaded 20 December 2026 by `scripts/download_pss_private_schools.R`.

Two documentation files from NCES are saved with them: `nces_pss_2023_24_layout.pdf` (the name and a short description of every column) and `nces_pss_2023_24_codebook.pdf` (the survey question and the meaning of every code).

These files add the survey answers to the private school location files (`nces_private_schools_*.csv`), which hold locations only. The two join on `PPIN`. Every school in a location file is in the survey file of the same state, and the other way round.

## Source

Private School Universe Survey (PSS), school year 2023-24, public-use data file, National Center for Education Statistics (NCES):

    https://nces.ed.gov/surveys/pss/pssdata.asp
    https://nces.ed.gov/surveys/pss/zip/pss2324_pu_csv.zip

NCES publishes one file for the whole country (22,510 schools). Each file here keeps the schools physically located in its state (`PSTANSI` = 48, 17 or 18), with every column of the original and no other change. The survey is held every two years. Schools reported their situation around 1 October 2023.

## What is in the files

Column names are NCES's own. Most survey answers are named `P` plus a number.

**Enrollment**

| Column | Description |
|---|---|
| P305 | Total students enrolled, prekindergarten included |
| NUMSTUDS | Students in kindergarten to grade 12 and ungraded. This is the total that the race and sex counts add up to |
| P150 | Prekindergarten students |
| P140, P160, P170, P180 | Ungraded, kindergarten, transitional kindergarten, transitional first grade |
| P190, P200, ..., P300 | Grades 1 to 12, one column each (P190 is grade 1, P300 is grade 12) |
| P135, P145, ..., P295 | Whether the school offers that grade |
| LOGR2024, HIGR2024 | Lowest and highest grade offered |
| LEVEL, LEVEL2, LEVEL3, LEVEL4, GRADE2 | Elementary, secondary or combined, defined in slightly different ways |
| SIZE | Size class: under 50, 50-149, 150-299, 300-499, 500-749, 750 or more |

**Race, ethnicity and sex of students** (kindergarten to grade 12; prekindergarten is not included)

| Column | Description |
|---|---|
| P320 | Hispanic or Latino, of any race |
| P330, P325, P316, P318, P310 | White, Black, Asian, Native Hawaiian or Pacific Islander, American Indian or Alaska Native (each not Hispanic) |
| P332 | Two or more races |
| P_HISP, P_WHITE, P_BLACK, P_ASIAN, P_PACIFIC, P_INDIAN, P_TR | The same as a percentage of `NUMSTUDS` |
| P335 | Coeducational, all girls or all boys |
| P340, MALES | Number of boys |

**Kind of school**

| Column | Description |
|---|---|
| RELIG | Catholic, other religious, or nonsectarian |
| ORIENT | Religious orientation in 30 categories (Baptist, Jewish, Islamic, Lutheran and so on) |
| TYPOLOGY | Nine types: three Catholic, three other religious, and nonsectarian regular, special program and special education |
| P415 | Regular, Montessori, special program emphasis, special education, vocational, alternative, or early childhood program |
| P450 to P640 | Membership of some 40 school associations, one column each |
| DIOCESE | Diocese, for Catholic schools |

**Teachers and other**

| Column | Description |
|---|---|
| P385 to P410, NUMTEACH | Teachers by share of full time, and in full-time equivalents |
| STTCH_RT | Students per teacher |
| P345, P350, P360 | Whether the school had a twelfth grade last year, how many, and the percentage who went on to a four-year college |
| P645, P650, P655, TOTHRS | Days in the school year and length of the school day |
| P411, P412, P413 | In-person, virtual and hybrid classes |

**Identification and location**

| Column | Description |
|---|---|
| PPIN | School ID; joins to the location files |
| PINST | School name |
| PL_ADD, PL_CIT, PL_STABB, PL_ZIP | Address of the school's location (`PADDRS` and the like are the mailing address) |
| PCNTY, PCNTNM | County code (3 digits, without the state) and county name |
| LATITUDE24, LONGITUDE24, ULOCALE24 | Location and locale code |

**Technical columns**

| Column | Description |
|---|---|
| F_P135 to F_P660 (109 columns) | One flag per survey answer: 0 as the school reported it, 4 filled in by NCES from a similar school, 5 corrected by NCES |
| PFNLWT | Weight. A school that answered also stands for schools that did not answer; see caveats |
| REPW1 to REPW88 | Replicate weights, for standard errors of national estimates |

## What is not in the files

There is no measure of family income or poverty (nothing like the free and reduced-price lunch counts for public schools), no tuition, no test scores, no count of students learning English or students with disabilities, and no race or ethnicity for prekindergarten students or for teachers.

## Summary: Harris County, Texas

238 private schools.

| | |
|---|---|
| Total enrollment, prekindergarten included (`P305`) | 57,359 |
| Enrollment in kindergarten to grade 12 (`NUMSTUDS`) | 47,033 |
| Median school, kindergarten to grade 12 | 102 students |
| Schools with fewer than 50 such students | 90 |
| Largest school | 1,565 |
| White | 51.0 percent |
| Hispanic | 18.8 percent |
| Asian | 12.6 percent |
| Black | 9.1 percent |
| Two or more races | 7.9 percent |
| American Indian, Pacific Islander | 0.6 percent |
| Catholic / other religious / nonsectarian schools | 40 / 98 / 100 |
| Elementary / secondary / combined schools (`LEVEL`) | 153 / 19 / 66 |
| Early childhood programs (`P415` = 7) | 41 |

Total enrollment and the race counts have no missing values. The race counts add up to `NUMSTUDS` in every school.

## Caveats

- **Schools that did not answer are absent.** The survey is voluntary, and the file holds only the schools that answered. The weight `PFNLWT` shows how much is missing: in Harris County it averages 1.3, so the 238 schools stand for roughly 310. Which schools are missing is not known, and their enrollment is not in the totals above.
- **Some answers were filled in by NCES.** In Harris County the race counts of 17 to 19 of the 238 schools, and the number of boys in 25, are not the school's own figures but taken from a similar school (flag 4). Total enrollment was filled in for one school.
- **Race counts leave out prekindergarten.** They cover kindergarten to grade 12. In Harris County 10,326 of the 57,359 students are in prekindergarten.
- **Early childhood programs are included.** A program counts as a school if it has a kindergarten or a higher grade. In Harris County 41 schools are early childhood programs and 47 have kindergarten as their highest grade, so many "schools" have very few students of school age.
- **Possible double entry.** Two Harris County records are both named The Village School, with different IDs, locations about 170 metres apart, and 1,548 and 1,655 students. They are probably the same school entered twice, which would overstate county enrollment by about 1,600. This has not been checked.
- **Questions that do not apply are blank.** For example, the college-going rate is blank for schools without a twelfth grade.
- **Location columns here and in the location files** come from the same NCES geocoding but have not been compared row by row. The analysis so far uses the location files.
- **Different year from the public schools.** Private schools are 2023-2024; public schools are 2024-2025.
