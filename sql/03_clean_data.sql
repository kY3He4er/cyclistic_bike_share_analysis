-- Create a table for further analysis with ride IDs, bike types,
-- start and end timestamps, and rider categories.

create table cyclistic.clean_trips as
select distinct
	rt.ride_id,
	rt.rideable_type,
	rt.started_at::timestamp as started_at,
	rt.ended_at::timestamp as ended_at,
	rt.member_casual
from cyclistic.raw_trips rt
where rt.started_at::timestamp >= timestamp '2025-06-01'
	and rt.started_at::timestamp < timestamp '2026-06-01';

select
	count(*) as total_rows,
	count(distinct ct.ride_id) as unique_ride_ids
from cyclistic.clean_trips ct;

-- Verified: 5,848,463 rows and 5,848,463 unique ride IDs.
-- Handle daylight saving time when analyzing trip durations.