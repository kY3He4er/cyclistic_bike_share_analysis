# Cyclistic Bike-Share Analysis

**Google Data Analitics Professional Certificate — Cyclistic capstone case study.** 

**Analysis of 5.85M Chicago bike-share trips using PostgreSQL and Python. Data quality, customer segmentation and marketing recommendations.**

Cyclistic is a fictional company in the case-study scenario; the analysis uses real Chicago Divvy trip records.

SQL case study for a junior Data Analyst portfolio, built end-to-end in PostgreSQL: data quality audit, cleaning, and analysis of one year of bike-share trips.

An earlier pass at the same dataset and business question, done in Python/pandas a few months before this SQL version, is kept for reference in [`python_version/Cyclistic.ipynb`](python_version/Cyclistic.ipynb). The two independent pipelines reach the same core conclusions (e.g. the weekday split by rider group matches to within a few hundredths of a percent), which is good cross-validation; the SQL version goes further on data-quality rigor (duplicate-row check, daylight-saving-time correction instead of a blanket drop) and the bike-type × duration cut. The notebook is kept for comparison only — it reads from a local `dataset/raw` folder from its original project directory and will not run as-is in this repository.

## TL;DR

Member trips are shorter and more concentrated on weekdays; commuting is a plausible explanation, not something the data directly records. A higher share of casual trips occurs on weekends (37.76% vs. 23.58% for members), and casual trips split into two segments by bike type: those on **electric bikes** come closest to member-like duration, while those on **classic bikes** run ~1.7x longer (median 16m 23s vs 9m 37s) and are weighted even more toward weekends — a pattern compatible with leisure use, but not proof of trip purpose. Trip purpose and conversion likelihood are hypotheses here, not established facts (the dataset has no rider-level identity, only individual trips). Worth testing: targeting casual electric-bike riders first for membership conversion, and offering classic-bike casual riders a weekend/day-pass product instead of a straight annual-membership pitch.

## Business task

Cyclistic (a Divvy-style bike-share system in Chicago) sells single-ride/day passes to **casual** riders and annual subscriptions to **members**. The marketing team believes annual members are more profitable, and wants to convert casual riders into members.

**Question answered here:** how do annual members and casual riders use the bikes differently, and which casual-rider trip patterns might justify testing a more targeted membership campaign? Behavioral similarity alone cannot establish conversion likelihood.

**Stakeholders in the fictional case-study brief:** Lily Moreno (Director of Marketing) and the Cyclistic marketing analytics team.

## Data

- **Source:** [Divvy System Data](https://divvybikes-marketing.lyft.net/system-data) (monthly trip-history archives: [download index](https://divvy-tripdata.s3.amazonaws.com/index.html)), period 2025-06 through 2026-05.
- 12 monthly trip-history files, June 2025 – May 2026, 13 raw columns (`ride_id`, `rideable_type`, `started_at`, `ended_at`, start/end station name & id, start/end lat/lng, `member_casual`).
- Raw volume: **5,848,703 rows**, verified against the import checkpoints logged in [`sql/01_create_tables.sql`](sql/01_create_tables.sql) and confirmed file-by-file against the local `raw_data/` folder (not committed — see .gitignore).
- `202601-divvy-tripdata.csv` was misnamed `202501-divvy-tripdata.csv` in the source ZIP archive; renamed after verifying its trip dates fall in January 2026, not January 2025.

**Data credibility (ROCCC):**

- **Reliable & Original** — first-party data collected by the system operator itself (Motivate International Inc.), not a third-party aggregation.
- **Comprehensive** — all 13 standard trip fields, full 12-month cycle, both rider types and both bike types present.
- **Time frame** — a fixed 12-month historical snapshot (June 2025–May 2026); not the latest available year at the December 2026 publication date.
- **Cited** — available under the [Divvy data license agreement](https://divvybikes.com/data-license-agreement).

**Limitations:** no personally identifiable information (so casual riders can't be split into locals vs. tourists), and no pricing data (so revenue-per-segment can't be computed directly from this dataset).

## Tools

PostgreSQL 18, DBeaver.

## Data cleaning & preparation

Full audit trail in [`sql/02_data_quality.sql`](sql/02_data_quality.sql):

- No missing/blank `ride_id`, `started_at`, `ended_at`, or `member_casual`.
- `member_casual` contains only `member` and `casual` — no misspellings or unexpected values.
- **35 duplicate `ride_id`** values, each a pair of fully identical rows → removed.
- Daylight-saving transitions: of 520 trips candidate for the November 2, 2025 fall-back change, 72 were corrected (+1 hour) and **448 remain ambiguous** (see Limitations); separately, **40 trips** crossing the March 8, 2026 spring-forward change were corrected (−1 hour). The 29 trips with a negative local duration were all among the 72 resolved fall-back cases.
- **205 trips** — all starting May 31, 2025, the only pre-window date present in the raw data — fell outside the June 2025–May 2026 analysis window and were excluded. None of the 12 files contain any June 2026 start dates, so nothing was excluded at the trailing edge.

Built in [`sql/03_clean_data.sql`](sql/03_clean_data.sql):

- `cyclistic.clean_trips` — deduplicated, restricted to `started_at >= 2025-06-01` and `< 2026-06-01` (i.e. trips starting June 1, 2025 through May 31, 2026 inclusive), keeping `ride_id`, `rideable_type`, `started_at`, `ended_at`, `member_casual` → **5,848,463 trips**.

Built in [`sql/04_analysis.sql`](sql/04_analysis.sql):

- `cyclistic.trip_durations` — a view that corrects ride length for the 72 resolvable daylight-saving edge cases above. The remaining 448 ambiguous fall-back rows (see the data-quality audit) keep their raw local-timestamp difference, since the source data gives no way to tell which occurrence of the repeated hour a timestamp belongs to — those durations may be off by up to one hour.

Station names/ids and coordinates are kept in `raw_trips` only — `clean_trips` narrows to the five columns above and does not carry them forward; they're better suited to a separate spatial study (popular stations, one-way flow patterns).

## Key findings

Cleaned dataset: **5,848,463 trips** — 3,748,370 member (64.1%) / 2,100,093 casual (35.9%).

### 1. Weekly pattern — members skew toward weekdays, casuals toward weekends

| Day (ISO) | Casual | Member |
|---|---|---|
| Mon | 11.68% | 14.07% |
| Tue | 11.18% | 15.81% |
| Wed | 11.26% | 15.86% |
| Thu | 12.72% | 16.05% |
| Fri | 15.40% | 14.64% |
| Sat | 20.60% | 12.53% |
| Sun | 17.16% | 11.06% |

Weekends account for **37.76%** of all casual trips vs. only **23.58%** of member trips. Member trips are spread fairly evenly across Tuesday–Thursday, a timing pattern consistent with commuting; casual trips peak sharply on Saturday and Sunday, consistent with leisure use. The dataset has no rider-level identity, so these are trip-level shares, not claims about individual riders' habits.

![Share of trips by day of week, member vs casual](charts/weekday_pattern.png)

### 2. Ride duration — casuals ride longer and are far more likely to go long

Median casual trip duration is roughly **3 minutes longer** than member trips, consistently across multiple cutoffs (≥1 second, >1 minute, >5 minutes).

Share of trips by duration band (durations ≥1 second, i.e. excluding near-zero recording noise):

| Band | Casual | Member |
|---|---|---|
| < 1 hour | 95.28% | 99.31% |
| 1–2 hours | 3.54% | 0.47% |
| 2–3 hours | 0.63% | 0.08% |
| 3–5 hours | 0.17% | 0.06% |
| 5–24 hours | 0.15% | 0.05% |
| > 24 hours | 0.23% | 0.03% |

The 1–2 hour band makes up **3.54%** of casual trips vs. just **0.47%** of member trips (~7.5x the share), and overall **4.72%** of casual trips run an hour or longer vs. just **0.69%** of member trips.

### 3. Bike type — similar overall preference, very different behavior underneath

Both groups favor electric bikes at a similar rate, so bike-type choice alone is not a strong differentiator:

| Group | Classic bike | Electric bike |
|---|---|---|
| Casual | 31.52% (661,905) | 68.48% (1,438,188) |
| Member | 34.26% (1,284,147) | 65.74% (2,464,223) |

But duration *within* bike type tells a sharper story:

| Group / bike type | Median duration | Trips ≥ 1 hour |
|---|---|---|
| Casual, classic bike | 16m 23s | 10.34% |
| Casual, electric bike | 9m 37s | 2.13% |
| Member, classic bike | 9m 17s | 0.83% |
| Member, electric bike | 8m 16s | 0.62% |

Casual trips on **classic bikes** have longer durations and a larger share of long rides, consistent with (but not proving) leisure-oriented use — median duration (16m 23s) is ~1.7x longer than casual electric-bike trips (9m 37s) and ~1.8–2x longer than either member segment, with 1 in 10 running past an hour. Casual trips on **electric bikes** run almost as briefly as member trips (9m 37s vs 8–9 minutes) — but that similarity is about duration only, not timing: both casual segments remain more weekend-heavy than members. The casual weekend share is 41.44% on classic bikes versus 36.06% on electric bikes (see query 9 in `sql/04_analysis.sql`), so a short, efficient trip doesn't by itself mean a commute.

![Median trip duration by bike type, member vs casual](charts/duration_by_biketype.png)

## Business recommendations

1. **Hypothesis to test: casual electric-bike riders may respond better to a membership-conversion campaign.** Their ride *duration* (median ~9m37s, only 2.13% of rides over an hour) looks like member behavior, but they still ride mostly on weekends like other casual riders — this is a one-dimensional similarity (efficiency), not proof of commuter intent. Worth a targeted A/B campaign (in-app prompt right after a short, efficient ride) to see whether conversion actually differs from the rest of the casual base, rather than a blanket rollout.
2. **Don't pitch the same offer to casual classic-bike riders.** Their median trip is ~16 minutes with 10%+ running over an hour, concentrated on weekends — a pattern consistent with leisure/tourist use rather than commuting. An annual membership might be a harder sell here; test a weekend pass or bundled multi-day pass instead of a straight membership campaign for this segment.
3. **Test Friday–Sunday campaign timing.** Saturday and Sunday together account for 37.76% of casual trips, compared with 23.58% for members. Friday also accounts for a relatively large share of casual trips. Campaign effectiveness requires a randomized or controlled test; the observed timing alone does not demonstrate lift.
4. **Watch long-ride exposure.** Trips lasting at least one hour account for 4.72% of casual trips and 0.69% of member trips. If Cyclistic charges overage fees past a free window, casual trips likely drive disproportionate overage revenue — worth modeling before assuming membership is the only lever to pull.

## Limitations & possible next steps

- **1,779 trips** with a duration under 1 second were excluded from the duration-band and bike-type-duration analyses (sections 2–3 above) as recording noise; not separately investigated. They remain present in `clean_trips` and the weekday counts.
- **161,324 trips** lasted 1 minute or less overall — a separate, broader observation (not excluded from anything here); this short-trip population deserves its own look in a future pass.
- The **448 ambiguous rows** from the November 2, 2025 fall-back change keep their raw local-timestamp difference in `trip_durations` (see Data cleaning above) — their reported durations may be off by up to one hour.
- Only two `rideable_type` values are present in this period (`classic_bike`, `electric_bike`) — no docked-bike records to compare.
- Seasonal/monthly trend by rider group was not analyzed in this iteration — a natural follow-up given the one full-year window available.
- Station and coordinate fields were deliberately excluded here; a follow-up spatial analysis (busiest stations, one-way flow, start/end imbalance by group) is a logical extension.

## Reproducing this analysis

1. Run [`sql/01_create_tables.sql`](sql/01_create_tables.sql) to create the `cyclistic` schema and the empty `raw_trips` table.
2. Load the 12 monthly CSVs into `cyclistic.raw_trips`. This project used DBeaver's CSV import wizard (right-click the table → Import Data); the same result can be reached with 12 `psql` calls: `\copy cyclistic.raw_trips from '<file>.csv' with (format csv, header true)`.
3. Run [`sql/02_data_quality.sql`](sql/02_data_quality.sql) — audit only, makes no changes.
4. Run [`sql/03_clean_data.sql`](sql/03_clean_data.sql) to build `clean_trips`.
5. Run [`sql/04_analysis.sql`](sql/04_analysis.sql) block by block in DBeaver (each CTE block must be sent as a whole statement; create the duration view in block 2 before running blocks 3–8). Export block 1 as `results/daily_shares.csv`, block 6 as `results/duration_bands.csv`, and block 8 as `results/bike_type_duration.csv`. Block 9 reproduces the weekend split by bike type. These exported aggregate files are already included in the repository so the two charts can be regenerated without importing the raw data. When exporting block 8, preserve the numeric `median_duration_minutes` column (do not substitute the `interval`-typed `median_duration` column).
6. Build the charts:
   ```bash
   python3 -m venv .venv && ./.venv/bin/pip install -r requirements.txt
   ./.venv/bin/python scripts/make_charts.py
   ```

## Repository structure

```
README.md                       this case study and reproducibility instructions
LICENSE                         MIT license for project code (Divvy data retains its own terms)
requirements.txt                chart-generation dependencies
.gitignore                      excludes raw data, private notes and local environments
sql/
  01_create_tables.sql          schema and empty raw table; import checkpoints
  02_data_quality.sql           raw data quality checks
  03_clean_data.sql             deduplicated and date-filtered analysis table
  04_analysis.sql               weekday, duration, bike type and weekend split
results/
  daily_shares.csv              weekday shares by rider group (SQL block 1)
  duration_bands.csv            duration distribution by rider group (SQL block 6)
  bike_type_duration.csv        median and long-ride shares by bike type (SQL block 8)
scripts/make_charts.py          regenerates the figures from results/
charts/                         two PNG figures embedded above
python_version/Cyclistic.ipynb  earlier exploratory pandas notebook (reference only)
```

The 12 original monthly CSVs (roughly 1.1 GB) and database dumps are intentionally excluded. Download the source records from Divvy to rerun the PostgreSQL analysis. The notebook is an earlier independent exploration and expects a local `dataset/raw/` directory; it is not part of the reproducible SQL pipeline. The SQL scripts are intended for a **fresh** `cyclistic` schema: table-creation statements should not be rerun against populated tables without explicitly managing existing objects.
