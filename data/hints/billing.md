### Hints: billing
**Use these tables:**
- `sales.orders`: B2B order headers (2025-01-01 .. 2026-06-30) with account, rep, currency, channel, status.
- `sales.order_lines`: order lines (qty, unit price in order currency, discount); the source for revenue.
- `crm.accounts`: customer accounts as a hierarchy (company -> subsidiary -> site).
- `cat.products` / `cat.price_list`: catalog (rides, add-ons, memberships, services) and effective-dated list prices per currency.
- `fx.daily_rates`: USD value of one unit of EUR/GBP/JPY per business day.
- `sales.reps`: account managers and their management chain; `sales.fulfillments`: voucher delivery per order.

**Avoid / caveats:**
- `archive.orders_2024`: previous order system (2024 only, header totals, no lines/rep); not comparable with `sales.*`.
- `rpt.v_monthly_revenue`: gross qty*price summed across mixed currencies, no discounts, includes cancelled orders - do not use.
- `rpt.revenue_snapshot_2025q4`, `fx.monthly_avg_rates`, `sales.quotes`, `sales.order_status_history`, `sales.rep_quota`, `crm.contacts`, `crm.account_notes`, `crm.account_merge_log`, `cat.bundles`, `cat.product_images`, `etl_load_log`: unmaintained side/cache tables, not reconciled with orders.

**Codes and values:**
- `orders.status`: `Placed` (booked, not yet fulfilled), `Fulfilled`, `Cancelled`, `Refunded`.
- `orders.channel`: `Direct`, `Reseller`, `Online`. `orders.currency`: `USD`, `EUR`, `GBP`, `JPY` (set by account country).
- `products.product_type`: `Ride`, `AddOn`, `Membership`, `Service`. Ride SKUs = city code + tier (`STD`, `CMF`, `XL`, `BLK`), e.g. `NYC-XL`; `is_active` = 0 for discontinued products.
- `discount_pct`: percent, 10.00 = 10 % (values 0, 5, 10, 15, 20).
- `accounts.segment`: `Enterprise`, `SMB`, `Education`, `Government`, `Healthcare`.
- `reps.title`: `VP`, `Director`, `Account Manager`; `reps.region`: `NA`, `EMEA`, `APAC`, `LATAM`.
- `fulfillments.channel`: `Email`, `API`, `Portal`, `Print & Mail`, `SFTP`; `activated_on` NULL = never activated.

**Conventions:**
- Net line amount = `qty * unit_price * (1 - discount_pct / 100)`, in the order currency. `Cancelled` orders were never fulfilled; `Refunded` orders were fulfilled and later refunded.
- USD conversion: multiply by `fx.daily_rates.usd_per_unit` for the order currency on `order_date`; no rows for weekends/holidays - use the latest earlier `rate_date`. USD orders have no FX rows (rate 1).
- `price_list`: `valid_from` inclusive, `valid_to` exclusive, NULL = current.
- `crm.accounts.is_deleted` = 1 is a soft delete (orders may still reference them). Roll up via `parent_account_id` (up to 3 levels); only top-level accounts have `org_ref`.
- Rep hierarchy via `reps.manager_rep_id` (Account Manager -> Director -> VP). One fulfillment row per Fulfilled/Refunded order.

**Links to other sources:**
- `crm.accounts.org_ref` -> accounts `business_accounts.biz_id`: 'BIZ-' + 6-digit zero-padded id (`BIZ-000123` = 123).
- `cat.products.city_code` -> accounts `cities.city_code` (e.g. `NYC`).
