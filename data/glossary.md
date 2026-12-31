# Business glossary

Catalog vocabulary for source discovery. These entries describe the data, not
benchmark questions or answers. Apply filters and exclusions only when requested.
Source-specific hints provide exact codes, authoritative tables and conventions.

## Marketplace users, riders and business accounts

Source `accounts`: `users`, `cities`, `regions`, `business_accounts`.
A rider or eater is a marketplace user. `user_ref` is the shared public user key;
`biz_id` links a user to a corporate business account. Home city and region are
account attributes, distinct from trip pickup zones or verification-center locations.

## Trip dispatch vocabulary

Source `trips`: `ops.trp_evt`, `ops.st_lkp`, `ops.zn`, `ops.drv`.
Legacy abbreviations: trp = trip, rdr = rider, drv = driver, zn = zone,
st = status, cty = city, fr = fare, pl = pool/shared ride, flt = fleet.
A trip request is not necessarily a completed or charged ride. Status names are
decoded through `ops.st_lkp`; `fr_amt` is a quoted fare.

## App telemetry and sampled usage

Source `app-analytics`: `evt.daily_app_usage`, `evt.api_samples`.
Foreground/background minutes describe sampled device usage; API latency and
CPU are telemetry measurements. A sampled usage panel is not the full user census.
Client-reported trip counts are not authoritative trip records.

## Releases, rollout rings and update attempts

Source `releases`: `app.releases`, `app.rollout_waves`, `app.update_attempts`.
Canary, Beta and Broad are rollout rings. An update attempt is a phone installation
event; Failed and RolledBack are distinct outcomes. Release versions and client
build strings in account/telemetry sources use different schemes.

## KYC and applicant approval

Source `onboarding`: `kyc.verifications`, `kyc.document_checks`, `kyc.batches`,
`kyc.review_queues`, `kyc.centers`, `kyc.issue_codes`.
KYC means know-your-customer identity verification. An applicant can pass checks
before approval is recorded. Applicant city comes from the review batch, not the
physical verification-center location.

## CSAT, resolution and goodwill refunds

Source `support`: `sup.tickets`, `sup.ticket_activity`, `sup.refunds`, `sup.agents`.
CSAT is a customer-satisfaction survey score; missing scores are not zero ratings.
Resolution time uses ticket open/close timestamps. Agent effort comes from activity
minutes. A goodwill refund is a courtesy credit, distinct from a confirmed issue refund.

## B2B sales, net revenue and FX

Source `billing`: `sales.orders`, `sales.order_lines`, `crm.accounts`,
`cat.products`, `cat.price_list`, `fx.daily_rates`.
B2B means business-to-business sales. Net line revenue applies quantity, price
and percentage discount in the order currency; FX means foreign-exchange conversion.
Corporate customer accounts form company/subsidiary/site hierarchies.
Prices have effective-date windows; currencies must not be summed without conversion.

## Membership coverage, JSON perks and EAV

Source `memberships`: `mem.plans`, `mem.memberships`, `mem.membership_attrs`,
`mem.claims`, `mem.claim_reviews`.
EAV means entity-attribute-value: optional properties are stored as name/value rows.
JSON perks describe plan features. Coverage is a membership date window; claim
review compensation items contain quantities and per-unit amounts.

## Warehouse facts, SCD2 and fiscal calendars

Source `analytics`: `dw.fact_trips_daily`, `dw.fact_b2b_sales`, `dw.dim_date`,
`dw.dim_user`, `dw.dim_business_account`, `dw.etl_batches`.
Facts describe measured activity; dimensions describe entities. SCD2 means slowly
changing dimension type 2, preserving effective-dated versions with surrogate keys.
Trip counts are pre-aggregated. Warehouse sales revenue is already discounted and
converted to USD. The fiscal year starts in July; ETL loaded-through dates indicate lag.

## Retail sales, returns and inventory

Source `ecommerce`: `orders`, `order_items`, `customers`, `products`, `returns`,
`inventory_snapshots`, `warehouses`, `fx_rates`.
Retail net line amounts use quantity, unit price and absolute discount amounts.
Shipping fees are on order headers. Inventory snapshots describe stock at a point
in time; available stock subtracts reserved quantities. Returns and refunds are
different workflow states. `loyalty_user_ref` links to marketplace accounts.

## Parcel delivery, SLA and tracking events

Source `logistics`: `shipments`, `tracking_events`, `evt_code_lkp`, `routes`,
`svc_lvl`, `hubs`, `carriers`.
SLA means service-level agreement; shipment promises are calendar dates.
Tracking scans describe events, not necessarily final outcomes. ECO, STD and EXP
are service levels. SHOP shipments link to ecommerce orders through `shop_order_id`.

## Banking accounts, postings and authorizations

Source `banking`: `core.cust_mstr`, `core.acct_mstr`, `core.txn_hist`,
`cards.auth_log`, `risk.frd_alrt`, `lending.loan_mstr`, `lending.rpmt_sched`,
`lending.rpmt_txn`.
Abbreviations: cust = customer, acct = account, txn = transaction, mstr = master,
hist = history, frd = fraud, alrt = alert, rpmt = repayment, ccy = currency.
Card authorizations differ from posted account transactions. Debit/credit direction
determines signed flows; installment schedules and actual payments determine delinquency.

## HR headcount, payroll and recruiting

Source `hr`: `employees`, `departments`, `compensation_history`, `payslips`,
`performance_reviews`, `recruit.applications`, `recruit.application_stage_history`.
HR means human resources. Headcount depends on hire and termination dates.
Salary is effective-dated annual compensation; payroll payslips are period payments.
Calibrated ratings are official performance ratings. `emp_no` is the shared public
employee key; recruitment stages are ordered workflow history.

## Healthcare encounters, diagnoses and adjudicated claims

Source `healthcare`: `patients`, `encounters`, `encounter_diagnoses`, `icd_codes`,
`prescriptions`, `billing.claims`.
An encounter is a visit or admission: AMB ambulatory, EMER emergency, IMP inpatient,
VR virtual. ICD codes form a diagnosis hierarchy; the principal diagnosis has
`is_primary`. Adjudication determines allowed/paid amounts, distinct from billed
amounts. `employer_emp_no` links employee patients to HR.

## Social graphs and moderation outcomes

Source `social`: `profiles`, `follows`, `posts`, `reactions`, `dm.messages`,
`moderation.reports`, `moderation.report_actions`.
Current follow edges differ from historical/unfollowed edges. A post with a parent
is a reply. Moderation outcome comes from the highest action sequence, including
appeals and reinstatement; a coarse report status may lag behind that history.

## Cross-source joins and result limits

Each source is a separate PostgreSQL database. Query sources separately and pass
shared keys such as `user_ref`, `biz_id`, `emp_no` or order IDs. Source-specific hints
describe key encodings. A truncated result is incomplete; use SQL aggregation or
chunked key transfer rather than treating the displayed rows as the entire key set.
