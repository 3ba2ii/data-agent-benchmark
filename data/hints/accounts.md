### Hints: accounts
**Use these tables:**
- `users` - system of record for marketplace users (riders/eaters): home city, business account, status, sign-up and last-seen times.
- `cities` - the 24 operating cities (`city_id` 1..24) with `city_code`, launch date, product mix, base fare, suspension flag.
- `regions` - 8 regions; `cities.region_id` rolls cities up to regions.
- `business_accounts` - corporate customers whose employees ride/order on a business profile.

**Avoid / caveats:**
- `legacy.users_v1` - stale ~6% snapshot from the v1 user service; `created` is not the real sign-up time and `state` is always 'ACTIVE'. Use `users`.
- `users_bak_20250301`, `report_cache_user_counts` - old backup / precomputed cache, not maintained; values do not match `users`.
- `legacy.cities_map`, `legacy.biz_import_2023`, `user_tags`, `user_notes`, `user_groups`, `user_group_members`, `biz_contacts`, `invite_tokens`, `audit_changes`, `etl_load_log` - auxiliary/import/log tables, not authoritative for user, city or business facts.

**Codes and values:**
- `users.status`: Active, Dormant, Suspended, Deleted.
- `users.signup_platform`: iOS, Android, Web, Partner.
- `users.app_version`: last app version seen on the client, e.g. '6.223.5' (text; do not compare versions as strings).
- `cities.product_mix`: Rides, Eats, Both. `cities.is_suspended` 1 = city currently suspended. `base_fare_usd` in USD.
- `regions.region_name`: North America, Latin America, Western Europe, Northern Europe, Middle East, South Asia, East Asia, Oceania.
- `business_accounts.segment`: Enterprise, SMB, Education, Government, Healthcare.
- `business_accounts.industry`: Healthcare, Financial Services, Education, Manufacturing, Retail, Public Sector, Technology, Energy.
- `business_accounts.country_code`: ISO-2 (US, GB, DE, JP, FR, CA, AU, IN, NL, BR, SE, MX).

**Conventions:**
- `users.biz_id` NULL = personal (consumer) user; non-NULL = user belongs to that business account.
- `last_seen_at` NULL = never seen after sign-up. Deleted users are kept as rows (soft delete via `status`).
- `user_id` is the internal key; `user_ref` ('U' + 8 zero-padded digits of `user_id`, e.g. U00000042) is the public id used by other systems.

**Links to other sources:**
- `users.user_ref` is referenced as `user_ref` in app-analytics, releases, onboarding, support, memberships and as `rdr_ref` in trips `ops.trp_evt`.
- `cities.city_id` is referenced by trips `ops.zn.cty_id`, releases `app.releases.pilot_city_id`, onboarding `kyc.batches.city_id`, analytics `dw.dim_city.city_bk`.
- `business_accounts.biz_id` -> billing `crm.accounts.org_ref` = 'BIZ-' + 6-digit zero-padded biz_id (e.g. BIZ-000123); analytics `dw.dim_business_account.biz_bk`.
