### Hints: memberships
**Use these tables:**
- `mem.plans`: membership plans; term in `term_months`, perks/limits in `perks_json`.
- `mem.memberships`: one row per user membership period (`start_date`..`end_date`, both inclusive).
- `mem.membership_attrs`: optional properties per membership as name/value rows (EAV).
- `mem.claims`: membership protection claims with status and payout.
- `mem.claim_reviews`: review job per Approved/Paid claim (at most one per claim), with compensation items in `items_json`.

**Avoid / caveats:**
- `mem.claims_staging`: raw intake staging with unmapped codes; not deduplicated - use `mem.claims`.
- `mem.compensation_catalog_v1`, `mem.plan_pricing`, `mem.review_hubs`: outdated reference tables, not used by current claims/reviews.
- `mem.claim_notes`, `mem.fraud_flags`, `mem.renewal_reminders`, `etl_load_log`: auxiliary logs, not authoritative.

**Codes and values:**
- `plan_code`: `BASIC-1Y`, `PLUS-2Y`, `PLUS-3Y`, `PROTECT-2Y`, `PROTECT-3Y`, `PREMIER-3Y`, `PREMIER-4Y`, `STUDENT-3Y`.
- `perks_json`: `$.tier` (`Basic`, `Plus`, `Protect`, `Premier`, `Student`), `$.perks.cancellationProtection` / `$.perks.freeDelivery` (`true`/`false`), `$.limits.maxClaims`, `$.limits.deductibleUsd`, `$.priorityPickup` (JSON stored as text).
- `memberships.sales_channel`: `Trial` (the free Basic year), `App Store`, `Web`, `Partner`, `Corporate`.
- `membership_attrs.attr_name`: `auto_renew` (`true`/`false`), `promo_code` (`STUDENT25`, `SPRING10`, `BF2025`, `LOYALTY15`), `partner_name` (Partner channel only), `registered_email_domain`.
- `claims.claim_type`: `LateArrival`, `MissingItem`, `CancellationFee`, `Overcharge`, `DriverNoShow`, `Other`.
- `claims.status`: `Pending`, `Approved`, `Denied`, `Paid`; `payout_usd` (USD) is set only for `Paid`.
- `claim_reviews.review_hub`: `Hyderabad`, `Krakow`, `Manila`, `Mexico City`, `Cairo`; `completed_at` NULL = still in review.
- `items_json`: array of `{"item","qty","amountUsd"}`; `amountUsd` is per unit (item total = qty * amountUsd). Item prefixes: `LATE`, `ITEM`, `FEE`, `CHRG`, `NOSHOW`, `MISC`, plus `CRD` (credits) and `WAIVE` (fee waivers).

**Conventions:**
- Every user gets a free `BASIC-1Y` membership at sign-up; paid plans (membership_id > 1000000) start the day after the Basic year ends (max one per user).
- A membership is active on day D when `start_date <= D <= end_date`.
- A claim is in coverage only if `opened_on` falls inside its membership's window; out-of-window claims exist and are Denied or Pending.
- `CancellationFee` claims are covered only when the plan's `$.perks.cancellationProtection` is `true`.
- Review turnaround = `completed_at - received_at`.

**Links to other sources:**
- `memberships.user_ref` -> accounts `users.user_ref` ('U' + 8 digits).
- `memberships.account_ref` -> billing `crm.accounts.account_id`: 'A' + id, no padding (`A123` = 123); set only for business-paid memberships (never for `App Store`).
