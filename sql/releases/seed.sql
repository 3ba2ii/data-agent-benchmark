INSERT INTO app.releases (release_id, platform, version, pilot_city_id, released_on, release_ring, is_pulled)
SELECT g.n,
       (ARRAY['Rider-iOS','Rider-Android','Driver-iOS','Driver-Android','Eats-iOS','Eats-Android','Web'])[1 + (g.n - 1) % 7],
       concat((ARRAY[6, 6, 4, 4, 8, 8, 2])[1 + (g.n - 1) % 7], '.', (g.n - 1) / 7 % 20, '.', 100 + g.n),
       1 + (g.n - 1) % 24,
       date '2024-07-01' + __i(r.r1 * 700),
       CASE WHEN r.r2 < 0.15 THEN 'Canary' WHEN r.r2 < 0.40 THEN 'Beta' ELSE 'Broad' END,
       r.r3 < 0.03
FROM generate_series(1, 600) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'rel') r;
--GO
INSERT INTO app.rollout_waves (wave_id, release_id, wave_number, start_date, target_pct)
SELECT g.n, f.release_id, w.wave, f.released_on + (w.wave - 1) * 7, (ARRAY[1, 10, 50, 100])[w.wave]
FROM generate_series(1, 2400) AS g(n)
CROSS JOIN LATERAL (SELECT 1 + (g.n - 1) / 4 AS rid, 1 + (g.n - 1) % 4 AS wave) w
JOIN app.releases f ON f.release_id = w.rid;
--GO
-- Per-release failure propensity: a handful of releases fail far more often.
WITH src AS (
    SELECT g.n, r.r2, r.r3, r.r4, r.r5, r.r6, 1 + __i(power(r.r1, 1.3) * 599) AS rid
    FROM generate_series(1, 2000000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'fwi') r
), j AS (
    SELECT s.*, f.released_on, 0.03 + 0.30 * power(q.r1, 14) AS pfail
    FROM src s
    JOIN app.releases f ON f.release_id = s.rid
    CROSS JOIN LATERAL __rnd(s.rid, 'fwq') q
)
INSERT INTO app.update_attempts (attempt_id, release_id, user_ref, attempted_at, outcome, error_code, duration_sec)
SELECT j.n, j.rid,
       'U' || lpad((1 + __i(j.r2 * 999999))::text, 8, '0'),
       j.released_on::timestamp + __i(j.r3 * 120 * 1440) * interval '1 minute',
       CASE WHEN j.r4 < j.pfail THEN 'Failed'
            WHEN j.r4 < j.pfail + 0.01 THEN 'RolledBack'
            WHEN j.r4 > 0.995 THEN 'Pending'
            ELSE 'Succeeded' END,
       CASE WHEN j.r4 < j.pfail + 0.01
            THEN (ARRAY['E_STORE_TIMEOUT','E_DISK_FULL','E_SIGNATURE','E_NETWORK','E_OS_UNSUPPORTED','E_MIGRATION'])[1 + __i(power(j.r5, 1.7) * 6)]
            END,
       5 + __i(power(j.r6, 2) * 300)
FROM j;
--GO
CREATE INDEX ix_update_release ON app.update_attempts(release_id);
CREATE INDEX ix_update_user ON app.update_attempts(user_ref);
