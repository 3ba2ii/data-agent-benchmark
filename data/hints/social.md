### Hints: social
**Use these tables:**
- `profiles` - every account (incl. suspended/banned/deleted); `profile_settings` - sparse key/value settings.
- `follows` - follow graph with full history (unfollowed edges are kept).
- `posts` - posts and replies; hashtags/lang/client live in the `meta` JSON. `reactions` (+ `reaction_types`).
- `dm.conversations` (two participants) and `dm.messages`.
- `moderation.reports` (+ `report_reasons`), `moderation.report_actions` (workflow history), `moderation.moderators`.

**Avoid / caveats:**
- `profile_stats_cache` - counters refreshed once on 2026-01-01, count unfollowed edges too, and only cover profiles with 5+ followers. Compute from `follows`/`posts`.
- `hashtag_trends` - widget feed built from the raw stream (includes deleted posts), loaded only up to 2026-06-27.
- `follows_bak_20250601`, `legacy.friend_requests_v0`, `feed_rank_cache`, `etl_load_log`, `*_stage` - backups, caches, staging, logs.
- `moderation.reports.status` is a coarse sync from the old case tool: escalations stay `Escalated` and appeals/reinstatements are not reflected. Use the latest `report_actions` row for the outcome.

**Codes and values:**
- `account_type`: `Personal`, `Creator`, `Brand`. `status`: `Active`, `Suspended`, `Banned`, `Deleted` (`deleted_at` set).
- `country_code`: ISO-2 (`US`, `IN`, `BR`, `GB`, `ID`, `MX`, `DE`, `JP`, `FR`, `NG`).
- `setting_key` / values: `privacy` (`public`/`private`), `dm_policy` (`everyone`/`followers`/`nobody`), `language` (`en`, `es`, ...), `two_factor` (`enabled`/`disabled`).
- `reaction_name`: `Like`, `Love`, `Haha`, `Wow`, `Sad`, `Angry`.
- `meta` JSON: `{"lang":"en","client":"ios","hashtags":["travel","weekend"]}`; `client`: `ios`, `android`, `web`; hashtags lowercase without '#'.
- Report `target_type`: `post`, `profile`, `message` (`target_id` -> `posts.post_id` / `profiles.profile_id` / `dm.messages.message_id`).
- `reason_code`: `SPAM`, `HARASS`, `MISINFO`, `HATE`, `NUDITY`, `IMPERS`, `VIOL`, `IP`, `SELFH` (`severity` 1-5). Report `status`: `Open`, `Actioned`, `Closed - No Violation`, `Escalated`.
- `action`: `Received`, `Triaged`, `Removed`, `Dismissed`, `Escalated`, `Account Suspended`, `Appealed`, `Reinstated`, `Appeal Denied` (`moderator_id` NULL for `Received`/`Appealed`).

**Conventions:**
- Current follow = `unfollowed_at IS NULL`; follower count at time T: `followed_at <= T AND (unfollowed_at IS NULL OR unfollowed_at > T)`.
- Missing setting key = default: `privacy` = public, `dm_policy` = everyone.
- Posts: `parent_post_id` NULL = top-level post, else a reply. Soft-deleted posts have `deleted_at` set (rows are kept); reactions on deleted posts still exist.
- A profile can react to the same post more than once - use `COUNT(DISTINCT profile_id)` for unique reactors.
- Messages: `is_deleted` = 1 is a deleted message; `read_at` NULL = unread; recipient = the other conversation participant.
- Report actions are ordered by `action_seq`; final outcome = highest `action_seq`.

**Links to other sources:**
- `profiles.user_ref` -> accounts `users.user_ref` ('U' + 8 digits; unique, NULL when not linked).
