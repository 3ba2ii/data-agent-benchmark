### Hints: logistics
**Use these tables:**
- `shipments` - one row per parcel (online-store and B2B), with carrier, lane, service level, promise date and delivery time.
- `tracking_events` - scan history per shipment (`evt_cd`, `event_ts`, `hub_id`); decode with `evt_code_lkp`.
- `hubs` - network nodes (gateways and delivery hubs); `carriers` - carrier master.
- `routes` - effective-dated lane rate card (origin gateway -> delivery hub, carrier, `transit_days`, `cost_per_kg`).
- `svc_lvl` - service levels and their promise adjustment.

**Avoid / caveats:**
- `sla_breach_cache` - old BI job output, last run 2025-12-01 (covers only shipments created before mid-Nov 2025) and it measures breach against midnight of `promised_by`, so same-day deliveries are wrongly counted as late.
- `report_cache_carrier_kpis`, `etl_load_log` - report/ETL noise, not tied to real shipments.
- `legacy.rate_card_2024`, `legacy.shipments_2024` - imports from the previous TMS; not current and not keyed like live data.
- `driver_assignments`, `vehicle_fleet`, `pickup_requests`, `scanner_devices`, `address_validation_log`, `customs_declarations` - side tables not linked to `shipments`.

**Codes and values:**
- `shipments.status`: `In Transit`, `Delivered`, `Exception` (Exception = undeliverable, `delivered_at` NULL).
- `shipper_type`: `SHOP` (online-store order) / `B2B`. `hub_type`: `Gateway` / `Delivery`.
- `svc_cd`: `ECO` economy (+2 days), `STD` standard (+0), `EXP` express (-1), `NXD` next day - retired (`actv_flg` = 'N', unused).
- `evt_cd`: `PU` picked up, `DH` departed hub, `AH` arrived at destination hub, `EX` delivery exception, `OFD` out for delivery, `DL` delivered, `RTS` returned to sender. `DH`/`RTS` are defined but not used in the data.
- `carriers.contract_tier`: `Gold`, `Silver`, `Bronze`. `scac_code` is a 4-letter carrier code (e.g. `SWSP`).
- `tracking_no` = 'LX' + 9 digits. `cost_per_kg` is USD; weights in kg.

**Conventions:**
- On time = delivered on or before the `promised_by` calendar date: `CAST(delivered_at AS date) <= promised_by`. Late = later date; undelivered rows have no outcome yet.
- Promise days = lane `transit_days` + `svc_lvl.prom_adj_d`, minimum 1; `promised_by` is already stored.
- `routes` has two versions per lane: `effective_from`/`effective_to` (NULL = current rate). Price a shipment with the row valid on its `created_at` date (match origin, dest and carrier).
- Hub hierarchy: delivery hubs have `parent_hub_id` = their gateway; gateways have NULL.
- An `EX` event does not mean the shipment failed - many recover and are later `Delivered`. Use `shipments.status` for final outcome.
- `carriers.is_active` = 0 (TrueNorth Logistics) still has historical shipments.

**Links to other sources:**
- `shipments.shop_order_id` -> ecommerce `orders.order_id` (integer, only for `shipper_type` = 'SHOP'; at most one shipment per order).
