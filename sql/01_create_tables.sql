--Creating a new schema in PostgreSQL for the project
--Check if exists

create schema if not exists cyclistic;

--Create table with headers from 12 csv files, previously checked for matching

create table cyclistic.raw_trips (
	ride_id text,
	rideable_type text,
	started_at text,
	ended_at text,
	start_station_name text,
	start_station_id text,
	end_station_name text,
	end_station_id text,
	start_lat text,
	start_lng text,
	end_lat text,
	end_lng text,
	member_casual text
);

select count (*) as total_rows
from cyclistic.raw_trips;

/*
 * Check for imported lines:
 *  1 -  678904
 *  2 - 1442336
 *	3 - 2232513
 * 	4 - 2947272
 *	5 - 3593311
 *	6 - 3949939
 *	7 - 4090473
 * 	8 - 4228260
 *	9 - 4429710
 * 10 - 4746747
 * 11 - 5194999
 * 12 - 5848703
*/

