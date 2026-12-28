### Hints: trips
Legacy dispatch platform: tables and columns keep cryptic short names (`trp` = trip, `zn` = zone, `drv` = driver, `st` = status, `rdr` = rider, `cty` = city, `fr` = fare, `pl` = pool, `flt` = fleet).

**Use these tables:**
- `ops.trp_evt` - one row per trip request: rider, time (UTC), pickup zone, status, driver, app version, fare, pool flag.
- `ops.st_lkp` - trip status lookup (`st_cd` -> `st_nm`).
- `ops.zn` - pickup zones: name, city, surge tier, zone status, owning ops team.
- `ops.drv` - drivers: name, licence plate (`plt_no`), fleet partner (`flt`).

**Avoid / caveats:**
- `stg.trp_evt_import` - partial staging copy from the ingestion pipeline (only a recent slice, NULL zone/status rows). Not authoritative; use `ops.trp_evt`.
- `ops.trp_daily_agg` - stale aggregate cache; its codes do not match `ops.st_lkp`.
- `stg.drv_import`, `stg.zn_import`, `ops.zn_hist`, `ops.zn_lnk`, `ops.trp_cmt`, `ops.gps_trc`, `ops.drv_blk`, `ops.dsp_cfg`, `ops.map_srv`, `etl_load_log` - staging/config/log tables, not the trip record.

**Codes and values:**
- `st_cd` is a decimal code; `st_hex` is the same code in hex as used by the old dispatch UI. Always join to `ops.st_lkp`:
  26 NO_DRIVER_FOUND, 30 ROUTE_DEVIATION, 59 RIDER_NO_SHOW, 80 PAYMENT_DECLINED, 126 DRIVER_NO_SHOW, 159 COMPLETED,
  209 DRIVER_CANCELLED, 239 SAFETY_INCIDENT, 278 APP_TIMEOUT, 292 VEHICLE_BREAKDOWN, 307 RIDER_CANCELLED, 313 FRAUD_BLOCKED.
- `zn.zn_st`: Open, Restricted, Surge, Closed. `zn.srg_tier`: 1-4.
- `zn.ops_team`: Mobility Ops NA, Mobility Ops LATAM, Mobility Ops EMEA, Mobility Ops APAC, Airport Programs, Safety Ops, Marketplace Pricing, City Launch.
- `drv.flt`: Independent, Metro Fleet, CityCab Partners, GreenRide Co, Prime Chauffeurs.
- `fr_amt` = quoted fare in USD. `is_pl` 1 = shared (pool) ride. `app_ver` = rider app version string, e.g. '6.223.5'.
- `zn_nm` format: '<city_code>-<area>-<zn_id>', e.g. 'SFO-Downtown-1'.

**Conventions:**
- Every request is a row regardless of outcome; only `st_cd = 159` (COMPLETED) is a completed trip. `fr_amt` is the quoted fare and is filled for every status; only completed trips were actually charged.
- `drv_id` is NULL when no driver was assigned (NO_DRIVER_FOUND).
- All `*_utc` columns are UTC.

**Links to other sources:**
- `trp_evt.rdr_ref` -> accounts `users.user_ref` ('U' + 8 digits).
- `zn.cty_id` -> accounts `cities.city_id` (1..24); city/region names live in accounts.
