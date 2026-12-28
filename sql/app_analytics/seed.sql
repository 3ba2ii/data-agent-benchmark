-- 100k sampled users (every 10th user) x 20 consecutive days each.
WITH src AS (
    SELECT g.n, 1 + ((g.n - 1) / 20) * 10 AS usr, (g.n - 1) % 20 AS day_idx, r.r1, r.r2, r.r3, r.r4, r.r5
    FROM generate_series(1, 2000000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'tlm') r
)
INSERT INTO evt.daily_app_usage (user_ref, usage_date, foreground_minutes, background_minutes, avg_cpu_pct, client_reported_trips, app_version)
SELECT 'U' || lpad(s.usr::text, 8, '0'),
       date '2025-01-01' + __i(o.r1 * 520) + s.day_idx,
       5 + __i(s.r1 * 180),
       __i(s.r2 * 600),
       CAST(3 + power(s.r3, 2) * 85 AS numeric(5,2)),
       __i(power(s.r4, 9) * 4),
       concat('6.', 200 + __i(o.r2 * 24), '.', __i(s.r5 * 12))
FROM src s CROSS JOIN LATERAL __rnd(s.usr, 'tlmoff') o;
--GO
WITH src AS (
    SELECT g.n, r.r1, r.r2, r.r3, r.r4, r.r5, r.r6
    FROM generate_series(1, 1500000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'bat') r
), cap AS (
    SELECT s.*, (ARRAY[46500, 47700, 52500, 58000])[1 + __i(s.r3 * 4)] AS budget, __i(s.r4 * 900) AS payload
    FROM src s
)
INSERT INTO evt.api_samples (sample_id, user_ref, sampled_at, endpoint, payload_kb, latency_ms, cpu_pct)
SELECT c.n,
       'U' || lpad((1 + __i(power(c.r1, 1.2) * 999999))::text, 8, '0'),
       timestamp '2025-01-01' + __i(c.r2 * 546 * 1440) * interval '1 minute',
       (ARRAY['/v1/estimates','/v1/requests','/v1/eats/menu','/v1/payments/authorize'])[1 + __i(c.r3 * 4)],
       c.payload,
       __i(c.budget * (1.0 - c.payload / 900.0 * 0.25 - c.r5 * 0.05) / 100),
       CAST(22 + c.r6 * 21 AS numeric(4,1))
FROM cap c;
--GO
CREATE INDEX ix_api_user ON evt.api_samples(user_ref);
CREATE INDEX ix_usage_date ON evt.daily_app_usage(usage_date);
