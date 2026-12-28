### Hints: app-analytics
**Use these tables:**
- `evt.daily_app_usage` - one row per (sampled user, day): foreground/background minutes, average CPU %, client-reported trips, app version.
- `evt.api_samples` - individual API call samples from the mobile apps: endpoint, payload size, latency, CPU %.

**Avoid / caveats:**
- `evt.daily_app_usage` is a sampled panel, not a census: roughly 1 in 10 users, each contributing one window of 20 consecutive days. Do not use it to count active users or total usage across the whole user base.
- `client_reported_trips` is self-reported by the app SDK and sampled - not authoritative. For trip counts use trips `ops.trp_evt`.
- `evt.daily_app_usage_bak`, `evt.weekly_rollup_cache` - stale backup / precomputed cache; values are not consistent with the live tables.
- `evt.push_notifications`, `evt.client_crash_reports`, `evt.screen_views`, `evt.feature_flag_catalog`, `evt.sdk_versions`, `evt.ingest_watermarks`, `etl_load_log`, `schema_version` - auxiliary/pipeline tables, not part of the usage or latency record.

**Codes and values:**
- `api_samples.endpoint`: '/v1/estimates', '/v1/requests', '/v1/eats/menu', '/v1/payments/authorize'.
- `latency_ms` in milliseconds; `payload_kb` in kilobytes; `cpu_pct` / `avg_cpu_pct` in percent (0-100).
- `foreground_minutes`, `background_minutes` = minutes per user per day.
- `daily_app_usage.app_version` like '6.214.7' (major.minor.patch as text: '6.200.10' sorts before '6.200.2' as a string - split the parts to compare versions).

**Conventions:**
- `usage_date` is a calendar date; `sampled_at` is a timestamp - truncate to date when grouping by day.
- Averages of latency/CPU should be computed from raw `api_samples` rows, not by averaging daily or weekly aggregates.

**Links to other sources:**
- `user_ref` -> accounts `users.user_ref` ('U' + 8 digits). Use accounts for home city, business account, status, sign-up platform.
- `app_version` here is the client build string; it is not the same version scheme as releases `app.releases.version`.
