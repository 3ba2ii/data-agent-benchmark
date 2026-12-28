### Hints: analytics
**Use these tables:**
- `dw.fact_trips_daily`: trip counts per day x user version x trip status (from trips, UTC date).
- `dw.fact_b2b_sales`: one row per B2B order line with `units`, `net_revenue_usd` (from billing).
- `dw.dim_date`: calendar + fiscal attributes, key `date_key` = yyyymmdd int (2024-07-01 .. 2026-12-31).
- `dw.dim_user`, `dw.dim_business_account`: SCD2 dimensions; `dw.dim_city`: cities with region; `dw.dim_trip_status`: trip outcome names.
- `dw.etl_batches`: what each source was loaded through.

**Avoid / caveats:**
- Data lags the operational systems: all facts and `dim_user` stop at `etl_batches.loaded_through` (2026-03-31). For later dates, or exact operational detail, query trips / billing / accounts directly.
- `mart.agg_monthly_revenue`, `mart.agg_trips_by_city`, `mart.kpi_dashboard_cache`: stale dashboard caches, not refreshed by the ETL.
- `dw.dim_geography`, `dw.dim_channel`, `dw.fact_support_case_snapshot`: not loaded by the current ETL, not linked to facts. `etl_load_log`: audit only.

**Codes and values:**
- `dim_trip_status.status_name`: `COMPLETED`, `RIDER_CANCELLED`, `DRIVER_CANCELLED`, `NO_DRIVER_FOUND`, `RIDER_NO_SHOW`, `DRIVER_NO_SHOW`, `PAYMENT_DECLINED`, `FRAUD_BLOCKED`, `APP_TIMEOUT`, `VEHICLE_BREAKDOWN`, `ROUTE_DEVIATION`, `SAFETY_INCIDENT`; `status_hex` = source hex code as text (`0x9F` = COMPLETED).
- `fact_b2b_sales.product_type`: `Ride`, `AddOn`, `Membership`, `Service`; `city_sk` is set only for `Ride` lines.
- `dim_business_account.segment`: `Enterprise`, `SMB`, `Education`, `Government`, `Healthcare`.
- `dim_user.status`: `Active`, `Dormant`, `Suspended`, `Deleted`.
- `dim_city.region_name`: `North America`, `Latin America`, `Western Europe`, `Northern Europe`, `Middle East`, `South Asia`, `East Asia`, `Oceania`; `product_mix`: `Rides`, `Eats`, `Both`.

**Conventions:**
- Fiscal year starts 1 July: FY2026 = Jul 2025 - Jun 2026 (`fiscal_year`, `fiscal_quarter`, `fiscal_month`).
- SCD2: `valid_from` inclusive, `valid_to` exclusive (NULL = open), `is_current` = 1 for the latest version. Facts point to the version valid on the fact date (point-in-time); for "as of today" attributes join via `biz_bk`/`user_ref` to the `is_current` row.
- Surrogate key -1 = Unknown member (e.g. rider not in the user snapshot).
- `net_revenue_usd` is already discounted and FX-converted to USD; just SUM it. Rows cover all non-cancelled orders (Refunded and not-yet-fulfilled orders are included; no status column).
- Sales are attributed to the top-level customer account (subsidiary/site orders roll up to the parent company).
- `fact_trips_daily.trip_count` is pre-aggregated - SUM it, do not COUNT rows.

**Links to other sources:**
- `dim_business_account.biz_bk`, `dim_user.biz_bk` -> accounts `business_accounts.biz_id`; `dim_user.user_ref` -> accounts `users.user_ref` ('U' + 8 digits).
- `dim_city.city_bk` -> accounts `cities.city_id` (1..24); `dim_city.city_code` = billing `cat.products.city_code`.
- `fact_b2b_sales.source_order_id`, `source_line_no` -> billing `sales.order_lines.order_id`, `line_no`.
