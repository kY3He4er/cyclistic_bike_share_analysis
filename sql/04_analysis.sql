-- Cyclistic rider analysis for June 2025 through May 2026.
-- Run 03_clean_data.sql first if cyclistic.clean_trips has not been built.

-- 1. Share of trips by day of the week and rider group.
-- ISO weekday numbering runs from Monday (1) to Sunday (7).
with trips_by_day as (
	select
		extract(isodow from started_at)::integer as day_of_week,
		member_casual,
		count(*) as trip_count
	from cyclistic.clean_trips
	group by 1, 2
),
group_totals as (
	select
		day_of_week,
		member_casual,
		trip_count,
		sum(trip_count) over (partition by member_casual) as group_trip_count
	from trips_by_day
),
daily_shares as (
    select
        day_of_week,
        member_casual,
        trip_count,
        group_trip_count,
        100.0 * trip_count / group_trip_count as pct_of_group
    from group_totals
)
select
    day_of_week,
    member_casual,
    trip_count,
    group_trip_count,
    round(pct_of_group, 2) as pct_of_group
    -- round(sum(pct_of_group) over (partition by member_casual), 2) as group_pct_check
from daily_shares
order by day_of_week, member_casual;

-- Previous run: weekends accounted for 37.76% of casual trips
-- and 23.58% of member trips.

-- 2. Define duration logic in a reusable view.
-- Run this statement before running any of the duration queries below.
create or replace view cyclistic.trip_durations as
select
    ride_id,
    member_casual,
    started_at,
    ended_at,
    case
        -- Fall back: the endpoints are outside the repeated hour.
        when started_at < timestamp '2025-11-02 01:00'
         and ended_at >= timestamp '2025-11-02 02:00'
            then ended_at - started_at + interval '1 hour'

        -- Fall back: infer a crossing for a negative duration within 01:00–02:00.
        -- Other trips with endpoints in the repeated hour can be ambiguous.
        when started_at >= timestamp '2025-11-02 01:00'
         and started_at < timestamp '2025-11-02 02:00'
         and ended_at >= timestamp '2025-11-02 01:00'
         and ended_at < started_at
            then ended_at - started_at + interval '1 hour'

        -- Spring forward: subtract the skipped hour.
        when started_at < timestamp '2026-03-08 02:00'
         and ended_at >= timestamp '2026-03-08 03:00'
            then ended_at - started_at - interval '1 hour'

        -- Remaining fall-back candidates (448 rows, see 02_data_quality.sql
        -- section 5) are left as the raw local-timestamp difference: the
        -- source data gives no way to tell which occurrence of the repeated
        -- 01:00-02:00 hour a timestamp belongs to, so these durations may be
        -- off by up to one hour in either direction.
        else ended_at - started_at
    end as trip_duration,
    rideable_type
from cyclistic.clean_trips;

-- 3. Check for nonpositive durations after the clock corrections.
-- Expected result: no rows. Success.
select
    started_at::date as ride_date,
    member_casual,
    count(*) as nonpositive_trips,
    min(trip_duration) as min_duration
from cyclistic.trip_durations
where trip_duration <= interval '0 seconds'
group by started_at::date, member_casual
order by ride_date, member_casual;

-- 4. Compare median rental durations and check sensitivity to the cutoff.
-- The main comparison includes rentals of at least one second.
select
    member_casual,
    percentile_cont(0.5) within group (order by trip_duration)
        filter (where trip_duration >= interval '1 second') as median_ge_1s,
    percentile_cont(0.5) within group (order by trip_duration)
        filter (where trip_duration > interval '1 minute') as median_gt_1min,
    percentile_cont(0.5) within group (order by trip_duration)
        filter (where trip_duration > interval '5 minutes') as median_gt_5min
from cyclistic.trip_durations
group by member_casual
order by member_casual;
-- Median casual trips were roughly 3 minutes longer than member trips at all three cutoffs.

-- 5. Check the short-duration counts and the range above one minute.
SELECT
    member_casual,
    count(*) as total_records,
    count(*) filter (
        where trip_duration <= interval '1 minute'
    ) as up_to_1_min,
    count(*) filter(
        where trip_duration > interval '1 minute'
          and trip_duration <= interval '2 minutes'
    ) as over_1_to_2_min,
    count(*) filter (
        where trip_duration > interval '2 minutes'
          and trip_duration <= interval '5 minutes'
    ) as over_2_to_5_min
from cyclistic.trip_durations
group by member_casual
order by member_casual;
-- 161,324 trips lasted one minute or less.
-- The noise should be studied in a different report.


-- 6. Trip-duration bands for trips lasting at least one second
with counters as (
	select
		td.member_casual,
		--counters for intervals
		count(*) filter(
		where td.trip_duration < interval '1 hour'
	) as less_1,
		count(*) filter(
		where td.trip_duration >= interval '1 hour' and td.trip_duration < interval '2 hours'
	) as between_1_and_2,
		count(*) filter(
		where td.trip_duration >= interval '2 hour' and td.trip_duration < interval '3 hours' 
	) as between_2_and_3,
	count(*) filter(
		where td.trip_duration >= interval '3 hour' and td.trip_duration < interval '5 hours' 
	) as between_3_and_5,
	count(*) filter(
		where td.trip_duration >= interval '5 hours' and td.trip_duration <= interval '24 hours' 
	) as between_5_and_24,
	count(*) filter(
		where td.trip_duration > interval '24 hours' 
	) as more_than_24,
	count(*) as total_trips
	from cyclistic.trip_durations td
	where td.trip_duration >= interval '1 second'
	group by td.member_casual
),
counters_pct as (
	select
		*,
		round(less_1 * 100.0 / total_trips,2) as less_1_pct,
		round(between_1_and_2 * 100.0 / total_trips,2) as between_1_and_2_pct,
		round(between_2_and_3 * 100.0 / total_trips,2) as between_2_and_3_pct,
		round(between_3_and_5 * 100.0 / total_trips,2) as between_3_and_5_pct,
		round(between_5_and_24 * 100.0 / total_trips,2) as between_5_and_24_pct,
		round(more_than_24 * 100.0/ total_trips,2) as more_than_24_pct
	from counters
)
select 
	member_casual,
	total_trips,
	less_1,
	less_1_pct,
	between_1_and_2,
	between_1_and_2_pct,
	between_2_and_3,
	between_2_and_3_pct,
	between_3_and_5,
	between_3_and_5_pct,
	between_5_and_24,
	between_5_and_24_pct,
	more_than_24,
	more_than_24_pct
from counters_pct;
-- Trips lasting at least one hour accounted for 4.72% of casual trips
-- and 0.69% of member trips. The largest gap among these bands was
-- in the 1–2 hour band: 3.54% for casual riders vs. 0.47% for members.


-- 7. Rideable type preference by rider group.
with type_counts as (
	select
		member_casual,
		rideable_type,
		count(*) as trip_count
	from cyclistic.clean_trips
	group by 1, 2
),
group_totals as (
	select
		member_casual,
		rideable_type,
		trip_count,
		sum(trip_count) over (partition by member_casual) as group_trip_count
	from type_counts
)
select
	member_casual,
	rideable_type,
	trip_count,
	group_trip_count,
	round(100.0 * trip_count / group_trip_count, 2) as pct_of_group
from group_totals
order by member_casual, rideable_type;

-- 8. Trip duration by bike type and rider group.
-- Same noise cutoff as section 4: exclude durations under 1 second.
-- median_duration_minutes converts the interval to decimal minutes directly,
-- so the chart script (scripts/make_charts.py) can read it with no manual step.
select
	member_casual,
	rideable_type,
	count(*) as total_trips,
	percentile_cont(0.5) within group (order by trip_duration) as median_duration,
	round(extract(epoch from percentile_cont(0.5) within group (order by trip_duration)) / 60.0, 2)
		as median_duration_minutes,
	round(100.0 * count(*) filter (where trip_duration >= interval '1 hour') / count(*), 2) as pct_1h_plus
from cyclistic.trip_durations
where trip_duration >= interval '1 second'
group by member_casual, rideable_type
order by member_casual, rideable_type;


-- 9. Weekend share within each casual bike type.
-- Distinguishes a bike-type observation from the overall casual/member split.
-- This query counts trips (not distinct individual users).
with counts as (
    select
        rideable_type,
        count(*) as trip_count,
        count(*) filter (
            where extract(isodow from started_at)::integer in (6, 7)
        ) as weekend_trip_count
    from cyclistic.clean_trips
    where member_casual = 'casual'
    group by rideable_type
)
select
    rideable_type,
    trip_count,
    weekend_trip_count,
    round(100.0 * weekend_trip_count / trip_count, 2) as weekend_pct
from counts
order by rideable_type;
-- Previously audited: classic_bike 41.44%, electric_bike 36.06%.
