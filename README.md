# Delhivery India Freight Operations Analytics

Analysis of Delhivery freight tracking data (Sep 12 to Oct 3, 2018; 22-day snapshot). The project fixes checkpoint-level double-counting in Python, builds KPI views in BigQuery, visualizes bottlenecks in Power BI, and generates structured JSON ops memos with LangChain, Pydantic, and Gemini.

## Pipeline

```text
Kaggle delhivery_data.csv (144,316 clean checkpoint rows; 551 missing-hub rows dropped)
  -> notebooks/01_delhivery_etl_aggregation.ipynb (Colab / Pandas)
     Aggregated to OD-leg grain (26,223 legs | 14,787 unique trips) + KPI columns
  -> sql/01_business_questions_views.sql (BigQuery Sandbox, asia-south1)
     fact_od_trips + 5 views (vw_q1 to vw_q5, normalized for weekday counts)
  -> dashboard/delhivery_ops.pbix (Power BI Desktop, Import mode, 3 pages, 7 DAX measures)
  -> notebooks/02_genai_ops_briefs.ipynb (LangChain + Pydantic + gemini-3.5-flash-lite)
     outputs/ops_briefs.json (5 schema-validated memos + numeric check)
```

## Fixing the Row Grain

The raw Kaggle CSV logs intermediate checkpoint scans, not completed trips. Summing raw rows directly double-counts cumulative distance and transit time. Grouping on `(trip_uuid, source_center, destination_center, od_start_time, od_end_time)` and taking `MAX` on cumulative metrics reduces it to 26,223 clean OD legs across 14,787 unique trips.

## Key Findings

* **OSRM baseline gap:** 98.26% of OD legs took longer than their theoretical Open Source Routing Machine (OSRM) ETA, totaling 48.05K excess hours and a 42.00 min overall median gap. This measures error against an open-source routing baseline, not SLA breaches.
* **FTL vs. Carting:**

| Route Type | OD Legs | Share | Avg vs. Median Dist (km) | Avg vs. Median Gap (min) | P90 Gap (min) | Avg Speed (km/h) | Avg Dwell vs. Transit (min) |
| :--- | ---: | ---: | :--- | :--- | ---: | ---: | :--- |
| FTL | 13,799 | 52.62% | 149.96 vs. 55.46 | 158.23 vs. 58.00 | 422 | 30.91 | 107.82 vs. 300.65 (~26% dwell) |
| Carting | 12,424 | 47.38% | 28.98 vs. 23.18 | 55.92 vs. 33.00 | 113 | 24.22 | 86.30 vs. 90.16 (~49% dwell) |

* **State corridors:** 9 of the top 10 overall state lanes by excess delay hours are intra-state loops, led by Maharashtra to Maharashtra (~4.5K hrs), Karnataka to Karnataka (~2.5K hrs), and Uttar Pradesh to Uttar Pradesh (~2.2K hrs). Haryana to Karnataka (#6, ~1.5K hrs) is the only interstate lane in the top 10.
* **OSRM error vs. distance:** FTL MAE rises from 41 min (0-50 km) to 1,162 min (~19.4 hrs) on 1000+ km legs, while relative error (WAPE against OSRM ETA) stays between 97% and 107% past 150 km. Actual long-haul runs typically take roughly 2x the OSRM estimate.
* **Destination hub dwell:** The highest average destination dwell hubs are Warangal_HunterRd_I (477 min), Kollam_Central_H_1 (378 min), Rudrapur_UdhamNgr_H (325 min), Haridwar (298 min), and Khammam_NSTRoad_I (298 min). Most are lower-volume nodes; higher-volume hubs tend to sit around 17% to 35% dwell share.
* **Dispatch timing:** The raw window contains 4 Wednesdays vs. 3 of every other weekday. Dividing by active days puts the combined peak at Fri 23:00 (130 avg legs/day), Tue 22:00-23:00 (120-121), Wed 22:00 (117), and Thu 22:00-23:00 (116/114), with a trough of 11-32 avg legs/day from 10:00 to 13:00.

## Dashboard Previews

The 6 tables/views are kept intentionally disconnected in Power BI Model View so slicers do not cross-join into `UNION ALL` views (`vw_q2`, `vw_q3`).

### Page 1: Network Overview
![Network Overview Dashboard](dashboard/images/page1_overview.png)

### Page 2: Corridors & OSRM Accuracy
![Corridors and OSRM Accuracy Dashboard](dashboard/images/page2_corridors_osrm.png)

### Page 3: Hub Dwell & Peak-Load Timing
![Hub Dwell and Peak-Load Timing Dashboard](dashboard/images/page3_hubs_timing.png)

## Structured GenAI Briefs

`notebooks/02_genai_ops_briefs.ipynb` feeds aggregated metrics mirroring `vw_q1` through `vw_q5` into LangChain + Pydantic (`OpsBrief`, `method="json_schema"`) and saves 5 validated JSON objects to `outputs/ops_briefs.json`.

* **Model choice:** `gemini-4-hydrogen` (504 timeout) and `gemini-3.8-flash` (503 unavailable) failed during testing. `gemini-3.5-flash-lite` completed all 5 calls in 1.3s to 1.6s each.
* **Grounding check:** A post-generation regex script extracts every number inside `cited_metrics` and checks that it appears verbatim in the input JSON (`5/5 PASS`, zero unmatched numbers).

## Limitations

* 22-day snapshot from Sep-Oct 2018; does not capture seasonality or recent highway changes.
* OSRM gap != contractual SLA breach.
* Dwell time (`start_scan_to_end_scan - actual_time_min`) is an OD-leg proxy; separate gate-in/gate-out scans are not in the data.
* Raw timestamps do not include timezone offsets.
* Due to a Windows on ARM passkey/OAuth issue connecting Power BI Desktop to BigQuery, Import-mode tables loaded CSV exports of the verified BigQuery views alongside `delhivery_od_clean.csv`. The Colab GenAI notebook mirrors `vw_q1`-`vw_q5` in Pandas on the same clean CSV.
* The regex grounding check covers `cited_metrics` only; prose in `headline` and `likely_operational_drivers` still requires manual review.
* Low-volume mode buckets (for example `150-300 km` Carting) should be read alongside leg count.

## Repo Layout

```text
notebooks/
  01_delhivery_etl_aggregation.ipynb   Raw scan -> OD-leg ETL and KPIs
  02_genai_ops_briefs.ipynb            LangChain + Pydantic memo generator
sql/
  01_business_questions_views.sql      BigQuery reconciliation and vw_q1-vw_q5
dashboard/
  delhivery_ops.pbix                   3-page Power BI report (Import mode)
  images/                              PNG previews (pages 1-3)
outputs/
  ops_briefs.json                      5 validated memos + audit summary
README.md
```
