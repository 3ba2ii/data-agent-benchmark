### Hints: releases
**Use these tables:**
- `app.releases` - one row per app release: platform, version, pilot city, release date, ring, pulled flag.
- `app.rollout_waves` - staged rollout plan per release (4 waves).
- `app.update_attempts` - every attempt by a user's phone to install a release: time, outcome, error code, duration.

**Avoid / caveats:**
- `app.update_attempts_archive_2024` - old archive with a different id space and coding; not consistent with `app.releases`. Use `app.update_attempts`.
- `app.release_notes`, `app.signing_requests`, `app.beta_groups`, `app.beta_group_members`, `app.build_artifacts`, `app.release_approvals`, `app.compat_matrix`, `app.kill_switch_history`, `etl_load_log` - auxiliary process tables, not the release/rollout/update record.

**Codes and values:**
- `platform`: Rider-iOS, Rider-Android, Driver-iOS, Driver-Android, Eats-iOS, Eats-Android, Web.
- `version` = 'major.minor.build' text; major by app: Rider 6, Driver 4, Eats 8, Web 2 (e.g. '6.3.123'). Compare numerically by part, not as strings.
- `release_ring`: Canary, Beta, Broad. `is_pulled` 1 = release was pulled after shipping.
- `rollout_waves.wave_number` 1-4 with `target_pct` 1, 10, 50, 100 (cumulative % of eligible users); waves start a week apart from `released_on`.
- `update_attempts.outcome`: Succeeded, Failed, RolledBack, Pending.
- `error_code` (only on Failed and RolledBack): E_STORE_TIMEOUT, E_DISK_FULL, E_SIGNATURE, E_NETWORK, E_OS_UNSUPPORTED, E_MIGRATION.
- `duration_sec` = install duration in seconds.

**Conventions:**
- Failure rates: RolledBack is a separate outcome from Failed (installed, then reverted); Pending attempts have not finished - decide explicitly whether to include them in the denominator.
- Attempts continue for up to ~120 days after `released_on`, so `attempted_at` can be later than other sources' data.
- A release belongs to exactly one platform; group by `platform` (or its app prefix) for per-app views.

**Links to other sources:**
- `update_attempts.user_ref` -> accounts `users.user_ref` ('U' + 8 digits).
- `releases.pilot_city_id` -> accounts `cities.city_id` (1..24).
- `releases.version` is not the client `app_version` string stored in accounts/trips/app-analytics (e.g. '6.223.5'); they do not join.
