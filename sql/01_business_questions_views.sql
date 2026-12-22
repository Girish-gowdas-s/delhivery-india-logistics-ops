-- ============================================================
-- Delhivery India Logistics Ops — BigQuery Analytical Layer
-- Project:  delhivery-logistics-ops21
-- Dataset:  logistics_ops
-- Base:     fact_od_trips (26,223 OD legs | 2018-09-12 to 2018-10-03)
-- ============================================================

-- ------------------------------------------------------------
-- Query #0: Warehouse Reconciliation & Data Quality Audit
-- ------------------------------------------------------------
SELECT
  COUNT(*) AS total_od_rows,
  COUNT(DISTINCT trip_uuid) AS unique_trips,
  COUNT(DISTINCT CONCAT(
    trip_uuid, '|', source_center, '|', destination_center, '|',
    CAST(od_start_time AS STRING), '|', CAST(od_end_time AS STRING)
  )) AS unique_5col_keys,
  MIN(DATE(trip_creation_time)) AS min_trip_date,
  MAX(DATE(trip_creation_time)) AS max_trip_date,
  COUNTIF(osrm_time_min <= 0 OR osrm_time_min IS NULL) AS bad_osrm_time_rows,
  COUNTIF(is_dwell_anomaly = 1) AS negative_dwell_rows,
  ROUND(AVG(is_dwell_anomaly) * 100, 2) AS negative_dwell_pct,
  ROUND(AVG(is_delayed) * 100, 2) AS delayed_leg_pct
FROM `delhivery-logistics-ops21.logistics_ops.fact_od_trips`;

-- ------------------------------------------------------------
-- Business Question 1: FTL vs. Carting Efficiency
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW `delhivery-logistics-ops21.logistics_ops.vw_q1_route_type_efficiency` AS
SELECT
  route_type,
  COUNT(*) AS od_legs,
  ROUND(SAFE_DIVIDE(COUNT(*), SUM(COUNT(*)) OVER()) * 100, 2) AS leg_share_pct,
  ROUND(AVG(actual_distance_km), 2) AS avg_actual_dist_km,
  ROUND(APPROX_QUANTILES(actual_distance_km, 100)[SAFE_OFFSET(50)], 2) AS median_actual_dist_km,
  ROUND(AVG(actual_time_min), 2) AS avg_actual_time_min,
  ROUND(AVG(osrm_time_min), 2) AS avg_osrm_time_min,
  ROUND(AVG(time_delay_min), 2) AS avg_delay_min,
  ROUND(APPROX_QUANTILES(time_delay_min, 100)[SAFE_OFFSET(50)], 2) AS median_delay_min,
  ROUND(APPROX_QUANTILES(time_delay_min, 100)[SAFE_OFFSET(90)], 2) AS p90_delay_min,
  ROUND(AVG(is_delayed) * 100, 2) AS delayed_pct,
  ROUND(AVG(distance_variance_km), 2) AS avg_dist_variance_km,
  ROUND(AVG(avg_speed_kmph), 2) AS avg_speed_kmph,
  ROUND(AVG(IF(is_dwell_anomaly = 0, dwell_time_min, NULL)), 2) AS avg_clean_dwell_min
FROM `delhivery-logistics-ops21.logistics_ops.fact_od_trips`
GROUP BY route_type;

-- ------------------------------------------------------------
-- Business Question 2: Worst Indian Freight Corridors
-- Note: Use interstate_pct = 100 vs. 0 to separate trunk vs. intra-state loops.
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW `delhivery-logistics-ops21.logistics_ops.vw_q2_worst_corridors` AS
WITH corridor_union AS (
  SELECT
    'State' AS corridor_level,
    state_corridor AS corridor,
    is_interstate,
    actual_distance_km,
    time_delay_min,
    osrm_time_error_pct,
    is_delayed,
    route_type
  FROM `delhivery-logistics-ops21.logistics_ops.fact_od_trips`

  UNION ALL

  SELECT
    'City' AS corridor_level,
    city_corridor AS corridor,
    is_interstate,
    actual_distance_km,
    time_delay_min,
    osrm_time_error_pct,
    is_delayed,
    route_type
  FROM `delhivery-logistics-ops21.logistics_ops.fact_od_trips`
)
SELECT
  corridor_level,
  corridor,
  COUNT(*) AS od_legs,
  ROUND(AVG(is_interstate) * 100, 1) AS interstate_pct,
  ROUND(AVG(actual_distance_km), 1) AS avg_dist_km,
  ROUND(AVG(time_delay_min), 1) AS avg_delay_min,
  ROUND(APPROX_QUANTILES(time_delay_min, 100)[SAFE_OFFSET(50)], 1) AS median_delay_min,
  ROUND(APPROX_QUANTILES(time_delay_min, 100)[SAFE_OFFSET(90)], 1) AS p90_delay_min,
  ROUND(AVG(osrm_time_error_pct), 1) AS avg_osrm_error_pct,
  ROUND(AVG(is_delayed) * 100, 1) AS delayed_pct,
  ROUND(SUM(IF(time_delay_min > 0, time_delay_min, 0)) / 60.0, 1) AS total_excess_delay_hrs
FROM corridor_union
GROUP BY corridor_level, corridor
HAVING COUNT(*) >= 30;

-- ------------------------------------------------------------
-- Business Question 3: Hub Congestion & Dwell Bottlenecks
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW `delhivery-logistics-ops21.logistics_ops.vw_q3_hub_dwell_bottlenecks` AS
WITH hub_legs AS (
  SELECT
    'Origin' AS hub_role,
    source_center AS hub_code,
    source_name AS hub_name,
    source_city AS city,
    source_state AS state,
    start_scan_to_end_scan,
    actual_time_min,
    dwell_time_min,
    is_dwell_anomaly
  FROM `delhivery-logistics-ops21.logistics_ops.fact_od_trips`

  UNION ALL

  SELECT
    'Destination' AS hub_role,
    destination_center AS hub_code,
    destination_name AS hub_name,
    dest_city AS city,
    dest_state AS state,
    start_scan_to_end_scan,
    actual_time_min,
    dwell_time_min,
    is_dwell_anomaly
  FROM `delhivery-logistics-ops21.logistics_ops.fact_od_trips`
)
SELECT
  hub_role,
  hub_code,
  ANY_VALUE(hub_name) AS hub_name,
  ANY_VALUE(city) AS city,
  ANY_VALUE(state) AS state,
  COUNT(*) AS total_legs,
  COUNTIF(is_dwell_anomaly = 0) AS valid_dwell_legs,
  COUNTIF(is_dwell_anomaly = 1) AS anomaly_legs,
  ROUND(AVG(IF(is_dwell_anomaly = 0, dwell_time_min, NULL)), 1) AS avg_dwell_min,
  ROUND(APPROX_QUANTILES(IF(is_dwell_anomaly = 0, dwell_time_min, NULL), 100)[SAFE_OFFSET(50)], 1) AS median_dwell_min,
  ROUND(APPROX_QUANTILES(IF(is_dwell_anomaly = 0, dwell_time_min, NULL), 100)[SAFE_OFFSET(90)], 1) AS p90_dwell_min,
  ROUND(
    SAFE_DIVIDE(
      SUM(IF(is_dwell_anomaly = 0, dwell_time_min, 0)),
      SUM(IF(is_dwell_anomaly = 0, start_scan_to_end_scan, 0))
    ) * 100,
    1
  ) AS dwell_share_of_window_pct
FROM hub_legs
GROUP BY hub_role, hub_code
HAVING COUNTIF(is_dwell_anomaly = 0) >= 30;

-- ------------------------------------------------------------
-- Business Question 4: OSRM Routing Engine Accuracy by Distance Bucket
-- Note: Error percentages use osrm_time_min as the baseline denominator.
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW `delhivery-logistics-ops21.logistics_ops.vw_q4_osrm_accuracy_by_bucket` AS
SELECT
  distance_bucket,
  distance_bucket_sort,
  route_type,
  COUNT(*) AS od_legs,
  ROUND(AVG(actual_distance_km), 1) AS avg_actual_dist_km,
  ROUND(AVG(osrm_distance_km), 1) AS avg_osrm_dist_km,
  ROUND(AVG(distance_variance_km), 1) AS avg_dist_bias_km,
  ROUND(AVG(ABS(distance_variance_km)), 1) AS mae_dist_km,
  ROUND(AVG(time_delay_min), 1) AS avg_time_bias_min,
  ROUND(AVG(ABS(time_delay_min)), 1) AS mae_time_min,
  ROUND(SAFE_DIVIDE(SUM(ABS(time_delay_min)), SUM(osrm_time_min)) * 100, 1) AS wape_vs_osrm_pct,
  ROUND(AVG(ABS(osrm_time_error_pct)), 1) AS mape_vs_osrm_pct,
  ROUND(AVG(is_delayed) * 100, 1) AS underpredict_rate_pct
FROM `delhivery-logistics-ops21.logistics_ops.fact_od_trips`
WHERE distance_bucket IS NOT NULL
GROUP BY distance_bucket, distance_bucket_sort, route_type
ORDER BY distance_bucket_sort, route_type;

-- ------------------------------------------------------------
-- Business Question 5: Dispatch Timing & Peak-Load Delays
-- Note: Normalized by active_days_in_sample (snapshot has 4 Wednesdays vs. 3 of other days).
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW `delhivery-logistics-ops21.logistics_ops.vw_q5_dispatch_peak_load` AS
SELECT
  dispatch_day_num,
  dispatch_day_of_week,
  dispatch_hour,
  route_type,
  COUNT(*) AS od_legs,
  COUNT(DISTINCT DATE(trip_creation_time)) AS active_days_in_sample,
  ROUND(SAFE_DIVIDE(COUNT(*), COUNT(DISTINCT DATE(trip_creation_time))), 1) AS avg_legs_per_day,
  ROUND(AVG(actual_distance_km), 1) AS avg_dist_km,
  ROUND(AVG(time_delay_min), 1) AS avg_delay_min,
  ROUND(APPROX_QUANTILES(time_delay_min, 100)[SAFE_OFFSET(50)], 1) AS median_delay_min,
  ROUND(APPROX_QUANTILES(time_delay_min, 100)[SAFE_OFFSET(90)], 1) AS p90_delay_min,
  ROUND(AVG(is_delayed) * 100, 1) AS osrm_underpredict_pct,
  ROUND(AVG(IF(is_dwell_anomaly = 0, dwell_time_min, NULL)), 1) AS avg_clean_dwell_min
FROM `delhivery-logistics-ops21.logistics_ops.fact_od_trips`
GROUP BY dispatch_day_num, dispatch_day_of_week, dispatch_hour, route_type
ORDER BY dispatch_day_num, dispatch_hour, route_type;
