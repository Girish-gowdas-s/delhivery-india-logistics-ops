# \# Delhivery India Freight Operations Analytics \& Applied GenAI Briefs

# 

# End-to-end logistics analytics and structured GenAI executive-reporting project built on Delhivery freight tracking data (\*\*22-day snapshot: Sep 12 – Oct 3, 2018\*\*). The pipeline resolves checkpoint-level double-counting in Python, models business KPIs in Google BigQuery, visualizes operational bottlenecks in a 3-page Power BI dashboard, and generates schema-validated JSON ops action memos using LangChain, Pydantic, and Gemini—backed by a deterministic numeric grounding audit.

# 

# \## Architecture

# 

# ```text

# Kaggle delhivery\_data.csv (144,316 clean checkpoint rows; 551 missing-hub rows dropped)

# &#x20;       │

# &#x20;       ▼  notebooks/01\_delhivery\_etl\_aggregation.ipynb (Python / Pandas on Google Colab)

# &#x20;  Aggregate to OD-leg grain (26,223 legs | 14,787 unique trips) + KPI engineering

# &#x20;       │

# &#x20;       ▼  sql/01\_business\_questions\_views.sql (Google BigQuery Sandbox, asia-south1)

# &#x20;  fact\_od\_trips + 5 analytical views (vw\_q1 – vw\_q5, normalized for weekday sample bias)

# &#x20;       │

# &#x20;       ├──► dashboard/delhivery\_ops.pbix (Power BI Desktop — Import mode, 3 pages, 7 DAX measures)

# &#x20;       │

# &#x20;       └──► notebooks/02\_genai\_ops\_briefs.ipynb (LangChain + Pydantic + gemini-3.5-flash-lite)

# &#x20;                  │

# &#x20;                  ▼

# &#x20;            outputs/ops\_briefs.json (5 validated OpsBrief objects + numeric grounding audit)

# ```

# 

# \## Key Data Engineering Catch (Grain Resolution)

# 

# Raw rows are logged at \*\*intermediate checkpoint scan level\*\*, not trip level. Summing raw rows directly double-counts cumulative distance and transit times. Grouping on a 5-column Origin-Destination (OD) leg key (`trip\_uuid`, `source\_center`, `destination\_center`, `od\_start\_time`, `od\_end\_time`) and taking `MAX` on cumulative metrics yields \*\*26,223 clean OD legs across 14,787 unique trips\*\*.

# 

# \## Headline Findings

# 

# \* \*\*Systematic OSRM routing underprediction (not SLA breaches):\*\* \*\*98.26%\*\* of OD legs took longer than their theoretical Open Source Routing Machine (OSRM) ETA, totaling \*\*48.05K excess hours\*\* and a \*\*42.00-minute\*\* overall median gap.

# \* \*\*FTL skew vs. Carting dwell share:\*\*

# &#x20; \* \*\*FTL\*\* (`13,799` legs, `52.62%` share) is heavily right-skewed: average distance (`149.96 km`) and average gap (`158.23 min`) are \~2.7× their medians (`55.46 km` and `58.00 min`), with P90 gap hitting \*\*422 min (\~7 hrs)\*\* and average speed \*\*30.91 km/h\*\*.

# &#x20; \* \*\*Carting\*\* (`12,424` legs, `47.38%` share) averages \*\*86.30 min\*\* of non-transit dwell against \*\*90.16 min\*\* driving (\~49% of total scan window), versus \~26% on FTL (`107.82 min` dwell vs. `300.65 min` driving).

# \* \*\*Domestic state loops dominate excess delay:\*\* \*\*9 of the top 10\*\* overall state corridors by total excess hours are intra-state loops led by \*\*Maharashtra → Maharashtra (\~4.5K hrs)\*\*, \*\*Karnataka → Karnataka (\~2.5K hrs)\*\*, and \*\*Uttar Pradesh → Uttar Pradesh (\~2.2K hrs)\*\*, with \*\*Haryana → Karnataka (#6, \~1.5K hrs)\*\* as the lone interstate lane in the top 10.

# \* \*\*OSRM error scales linearly with distance:\*\* FTL Mean Absolute Error (MAE) jumps from \*\*41 min\*\* (`0-50 km`) to \*\*1,162 min (\~19.4 hrs)\*\* (`1000+ km`), yet relative error (WAPE vs. OSRM baseline) stays flat at \*\*97%–107%\*\* past `150 km`—suggesting actual Indian line-haul transit generally runs roughly \*\*2×\*\* theoretical OSRM ETA.

# \* \*\*Destination hub dwell vs. volume:\*\* Top average destination dwell hubs (`Warangal\_HunterRd\_I` \*\*477 min\*\*, `Kollam\_Central\_H\_1` \*\*378 min\*\*, `Rudrapur\_UdhamNgr\_H` \*\*325 min\*\*, `Haridwar` \*\*298 min\*\*, `Khammam\_NSTRoad\_I` \*\*298 min\*\*) are largely lower-volume nodes, whereas higher-volume hubs tend to sit around \~17%–35% dwell share.

# \* \*\*Normalized dispatch wave:\*\* Raw timestamps contain 4 Wednesdays vs. 3 of other weekdays. After dividing by `active\_days\_in\_sample`, combined dispatch peaks overnight at \*\*Fri 23:00 (130 avg legs/day)\*\*, \*\*Tue 22:00–23:00 (120–121)\*\*, \*\*Wed 22:00 (117)\*\*, and \*\*Thu 22:00–23:00 (116/114)\*\*, dipping to \*\*11–32 avg legs/day\*\* during \*\*10:00–13:00\*\*.

# 

# \## Power BI Executive Dashboard

# 

# All 6 BigQuery objects are kept \*\*intentionally disconnected\*\* in Power BI Model View to prevent accidental cross-joins into `UNION ALL` analytical views (`vw\_q2`, `vw\_q3`).

# 

# \### Page 1 — Network Overview

# !\[Network Overview Dashboard](dashboard/images/page1\_overview.png)

# 

# \### Page 2 — Corridors \& OSRM Accuracy

# !\[Corridors and OSRM Accuracy Dashboard](dashboard/images/page2\_corridors\_osrm.png)

# 

# \### Page 3 — Hub Dwell \& Peak-Load Timing

# !\[Hub Dwell and Peak-Load Timing Dashboard](dashboard/images/page3\_hubs\_timing.png)

# 

# \## Applied GenAI Executive Briefs (`LangChain` + `Pydantic`)

# 

# `notebooks/02\_genai\_ops\_briefs.ipynb` converts structured operational aggregates mirroring `vw\_q1`–`vw\_q5` into 5 schema-validated JSON memos (`outputs/ops\_briefs.json`) covering interstate corridors, intra-state loops, destination hub dwell, OSRM calibration buckets, and peak dispatch waves.

# 

# \* \*\*Model selection:\*\* Benchmarked free-tier endpoints with fast-fail timeouts; `gemini-4-hydrogen` (`504`) and `gemini-3.8-flash` (`503`) timed out or returned capacity errors during the run, while \*\*`gemini-3.5-flash-lite`\*\* generated all 5 validated Pydantic objects in \*\*1.3s–1.6s each\*\*.

# \* \*\*Anti-hallucination guardrails:\*\*

# &#x20; \* Structured output enforced via Pydantic (`OpsBrief`) using native `method="json\_schema"`.

# &#x20; \* Strict system rules separating observed metrics from operational hypotheses and banning SLA-breach framing for OSRM gaps.

# &#x20; \* \*\*Deterministic post-generation audit:\*\* Extracts every numeric token inside `cited\_metrics` and verifies verbatim presence inside the source payload (`5/5 PASS`, zero unmatched numbers in `cited\_metrics`).

# 

# \## Known Limitations \& Analytical Caveats

# 

# \* \*\*22-day historical snapshot (Sep–Oct 2018):\*\* Does not capture seasonality, festival spikes, or current road infrastructure improvements.

# \* \*\*OSRM ≠ SLA:\*\* Gaps measure actual transit vs. an open-source routing baseline, not contractual customer delivery promises.

# \* \*\*Dwell proxy:\*\* `dwell\_time\_min = start\_scan\_to\_end\_scan − actual\_time\_min` approximates non-transit staging time; separate gate-in/gate-out timestamps are unavailable in the raw dataset.

# \* \*\*No timezone offset:\*\* Raw timestamps lack explicit timezone metadata (assumed local operational time for hourly bucketing).

# \* \*\*Power BI \& Colab snapshot workflow:\*\* Due to a local Windows on ARM passkey/OAuth error when signing into BigQuery from Power BI Desktop, Import-mode tables loaded static CSV exports of the verified BigQuery views (paired with the local 26,223-row `delhivery\_od\_clean.csv`). Similarly, the Colab GenAI notebook mirrors `vw\_q1`–`vw\_q5` in Pandas on the identical clean CSV; production deployments would query BigQuery views directly.

# \* \*\*Audit scope:\*\* The automated grounding audit verifies numeric exactness inside `cited\_metrics`; narrative wording in `headline` and `likely\_operational\_drivers` still requires human review.

# \* \*\*Low-volume buckets:\*\* Shorter-mode buckets like `150-300 km` Carting carry low leg counts compared to FTL and should be read cautiously alongside volume.

# 

# \## Repository Structure

# 

# ```text

# ├── notebooks/

# │   ├── 01\_delhivery\_etl\_aggregation.ipynb   # Raw checkpoint -> clean OD-leg ETL + KPIs

# │   └── 02\_genai\_ops\_briefs.ipynb            # LangChain + Pydantic structured memo pipeline

# ├── sql/

# │   └── 01\_business\_questions\_views.sql      # BigQuery reconciliation + vw\_q1 to vw\_q5

# ├── dashboard/

# │   ├── delhivery\_ops.pbix                   # 3-page Power BI report (Import mode)

# │   └── images/                              # Static PNG previews (pages 1–3)

# ├── outputs/

# │   └── ops\_briefs.json                      # 5 validated GenAI briefs + grounding audit

# └── README.md

# ```



