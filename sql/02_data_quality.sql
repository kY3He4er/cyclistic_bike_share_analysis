-- Cyclistic data quality audit
-- Source: cyclistic.raw_trips
-- Findings in the comments refer to the audited import.

-- 1. Missing values and categories

-- Count missing or blank ride IDs.
select
	count(*) as total_rows,
	count(*) filter (where rt.ride_id is null or trim(rt.ride_id) = '') as missing
from cyclistic.raw_trips rt ;

-- Count missing or blank start and end timestamps.
select
	count(*) as total_rows,
	count(*) filter(
		where nullif(trim(rt.started_at),'') is null
		)as missing_started_at,
	count(*) filter(where rt.ended_at is null or trim(rt.ended_at) = '') as missing_ended_at
from cyclistic.raw_trips rt;

-- List rows with a missing or blank value in any of the five analysis fields.
select
	rt.ride_id ,
	rt.rideable_type ,
	rt.started_at ,
	rt.ended_at ,
	rt.member_casual
from cyclistic.raw_trips rt
where nullif(trim(rt.ride_id), '') is null
   or nullif(trim(rt.rideable_type), '') is null
   or nullif(trim(rt.started_at), '') is null
   or nullif(trim(rt.ended_at), '') is null
   or nullif(trim(rt.member_casual), '') is null;
-- The audit found no rows with missing values in these fields.

-- List rows with member_casual values outside 'member' and 'casual'.
select
	rt.ride_id,
	rt.member_casual ,
	count(*) over() as misspelling
from cyclistic.raw_trips rt
where rt.member_casual not in ('member', 'casual');
-- The audit found no unexpected member_casual values.


-- 2. Duplicate ride IDs

-- List repeated ride IDs and their occurrence counts.
select
	rt.ride_id,
	count(*) as occurrences
from cyclistic.raw_trips rt
group by rt.ride_id
having count(rt.ride_id) > 1;

-- Count repeated ride IDs.
with repeated_ids as (
	select
		rt.ride_id ,
		count(*) as occurrences
	from cyclistic.raw_trips rt
	group by ride_id
	having count(rt.ride_id) > 1
)
select
	count(*)
from repeated_ids;
-- The audit found 35 repeated ride IDs, each appearing twice.

-- Compare the total and distinct full-row counts across all repeated ride IDs.
with repeated_ids as (
	select rt.ride_id
	from cyclistic.raw_trips rt
	group by ride_id
	having count(rt.ride_id)>1
),

check_match as (
	select rt.*
	from repeated_ids ri
	left join cyclistic.raw_trips rt on rt.ride_id = ri.ride_id
),

distinct_match as (
	select distinct
		cm.*
	from check_match cm
)

select
	count(*) as total_repeted,
	(select count(*) from distinct_match) as distinct_rows
from check_match;
-- The audit found 70 rows and 35 distinct full rows. Each repeated ID had
-- two identical rows.


-- 3. Timestamp input and period coverage

-- Preview 10 raw timestamp pairs.
select
	rt.started_at,
	rt.ended_at
from cyclistic.raw_trips rt
limit 10;

-- Validate timestamp input as timestamp without time zone.
select
	count(*) as total_rows,
	count(*) filter(
		where not pg_input_is_valid(rt.started_at, 'timestamp without time zone')
		)as invalid_started_at,
	count(*) filter(
		where not pg_input_is_valid(rt.ended_at, 'timestamp without time zone')
		) as invalid_ended_at
from cyclistic.raw_trips rt;
-- The audit found zero invalid start or end timestamps among 5,848,703 rows.

-- Count trips by start month and check coverage from June 2025 through May 2026.
select
	date_trunc('month', rt.started_at::timestamp) as month_started,
	count(*) as total_rows
from cyclistic.raw_trips rt
group by month_started
order by month_started ;

-- Find the earliest and latest May 2025 starts and count May trips ending
-- on or after June 1, 2025.
select
    min(started_at::timestamp) as first_start,
    max(started_at::timestamp) as last_start,
    count(*) filter (
        where ended_at::timestamp >= timestamp '2025-06-01'
    ) as ended_in_june_or_later
from cyclistic.raw_trips
where started_at::timestamp >= timestamp '2025-05-01'
  and started_at::timestamp <  timestamp '2025-06-01';
-- The audit counted 205 May starts with an end timestamp on or after June 1, 2025.


-- 4. Zero and negative trip durations

-- List nonpositive local durations and count negative and zero durations separately.
with trip_duration as (
	select
		ride_id,
		started_at,
		ended_at,
		ended_at::timestamp - started_at::timestamp as ride_duration
	from cyclistic.raw_trips
)
select
	*,
	count(*) filter(where ride_duration < interval '0 seconds')
		over() as negative_duration_rows,
	count(*) filter(where ride_duration = interval '0 seconds')
		over() as zero_duration_rows
from trip_duration as td
where td.ride_duration <= interval '0 seconds'
order by td.ride_duration;
-- The audit found 29 rows with negative local durations.

-- Show timestamps alongside durations adjusted by one hour for the presumed
-- fall clock change. Joining by ride_id can multiply rows for repeated IDs.
with trip_duration as (
	select
		ride_id,
		ended_at::timestamp - started_at::timestamp as ride_duration
	from cyclistic.raw_trips
)
select
	rt.ride_id ,
	rt.started_at,
	rt.ended_at,
	td.ride_duration + interval '1 hour' as elapsed_duration
from cyclistic.raw_trips rt
join trip_duration td on td.ride_id = rt.ride_id
where td.ride_duration < interval '0 seconds'
order by rt.ride_id;
-- The negative local durations in this audit occurred on November 2, 2025.


-- 5. Daylight saving time transitions

-- Summarize trips that could overlap the repeated hour on November 2, 2025.
-- Add one hour when the trip spans the full repeated hour or has a negative
-- local duration. Leave elapsed_duration NULL for the remaining candidates.
with trip_times as (
	select
		ride_id,
		started_at::timestamp as started_local,
		ended_at::timestamp as ended_local
	from cyclistic.raw_trips rt
),
prev_audit as (
	select
		ride_id ,
		started_local,
		ended_local ,
		ended_local - started_local as local_duration,
		case

			when started_local < timestamp '2025-11-02 01:00:00'
				and ended_local >= timestamp '2025-11-02 02:00:00'
			then ended_local - started_local + interval '1 hour'

			when ended_local < started_local
			then ended_local - started_local + interval '1 hour'

			else null
		end as elapsed_duration,
		count(*) over() as total_winter_change_trips

	from trip_times
	where started_local < timestamp '2025-11-02 02:00:00'
		and ended_local >= timestamp '2025-11-02 01:00:00'
	order by started_local, ride_id
)
select
	count (*) as candidate_rows,
	count(elapsed_duration) as resolved_rows,
	count(*) filter (where elapsed_duration is null) as ambiguous_rows
from prev_audit;
-- The audit found 520 candidate rows. The query adjusted 72 (resolved_rows)
-- and left 448 with ambiguous elapsed durations.

-- Compare local and elapsed durations for trips spanning the spring clock change
-- on March 8, 2026, assuming America/Chicago local time.
with march_trips as (
	select
		rt.ride_id ,
		rt.started_at::timestamp as started_local,
		rt.ended_at::timestamp as ended_local
	from cyclistic.raw_trips rt
)
select
	mt.ride_id,
	mt.started_local,
	mt.ended_local,
	mt.ended_local - mt.started_local as local_duration,
	(mt.ended_local at time zone 'America/Chicago')
    - (mt.started_local at time zone 'America/Chicago') as elapsed_duration,
	count(*) over() as total_march_tzc
from march_trips as mt
where started_local < timestamp '2026-03-08 02:00:00'
	and ended_local >= timestamp '2026-03-08 03:00:00'
order by started_local;
-- The audit found 40 trips crossing the transition. Their elapsed durations
-- were one hour shorter than the recorded local-timestamp differences.

/*
 * no misspelling found
 * ready for analytic stage
 */


