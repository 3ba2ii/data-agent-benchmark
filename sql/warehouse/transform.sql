-- Runs after the seeder's ETL has COPY-streamed operational data into stg.* (snapshot through 2026-03-31).
INSERT INTO dw.dim_city (city_sk, city_bk, city_name, city_code, region_name, product_mix)
SELECT 100 + city_id * 7, city_id, city_name, city_code, region_name, product_mix FROM stg.cities;

INSERT INTO dw.dim_trip_status (status_sk, status_hex, status_name)
SELECT row_number() OVER (ORDER BY st_hex COLLATE "C"), st_hex, st_nm FROM stg.statuses;
--GO
-- dim_business_account (SCD2): ~15% of business accounts changed segment once between 2025-01-15 and 2026-02-18.
WITH o AS (
    SELECT s.*, r.r1, date '2025-01-15' + __i(r.r3 * 400) AS change_on
    FROM stg.biz s CROSS JOIN LATERAL __rnd(s.biz_id, 'orgscd') r
), v AS (
    SELECT biz_id, biz_name, segment, country_code, date '2024-07-01' AS valid_from, NULL::date AS valid_to, true AS is_current
    FROM o WHERE r1 >= 0.15
    UNION ALL
    SELECT biz_id, biz_name,
           CASE segment WHEN 'Education' THEN 'SMB' WHEN 'SMB' THEN 'Enterprise' WHEN 'Enterprise' THEN 'Government'
                        WHEN 'Government' THEN 'Education' ELSE 'Enterprise' END,
           country_code, date '2024-07-01', change_on, false
    FROM o WHERE r1 < 0.15
    UNION ALL
    SELECT biz_id, biz_name, segment, country_code, change_on, NULL, true
    FROM o WHERE r1 < 0.15
)
INSERT INTO dw.dim_business_account (biz_sk, biz_bk, biz_name, segment, country_code, valid_from, valid_to, is_current)
SELECT 5000 + row_number() OVER (ORDER BY biz_id, valid_from), biz_id, biz_name, segment, country_code, valid_from, valid_to, is_current
FROM v;

INSERT INTO dw.dim_business_account (biz_sk, biz_bk, biz_name, segment, country_code, valid_from, valid_to, is_current)
VALUES (-1, -1, 'Unknown', 'Unknown', '--', date '1900-01-01', NULL, true);
CREATE INDEX ix_dim_biz_bk ON dw.dim_business_account(biz_bk, valid_from);
--GO
-- dim_user (SCD2): users whose current status is not Active were Active until a change date.
WITH d AS (
    SELECT s.*, r.r1 FROM stg.users s CROSS JOIN LATERAL __rnd(s.user_id, 'devscd') r
), c AS (
    SELECT d.*, d.signed_up_on + 1 + __i(d.r1 * GREATEST((date '2026-03-31' - d.signed_up_on) - 1, 0)) AS change_on
    FROM d
), v AS (
    SELECT user_ref, home_city_id, biz_id, status, signed_up_on AS valid_from, NULL::date AS valid_to, true AS is_current
    FROM c WHERE status = 'Active'
    UNION ALL
    SELECT user_ref, home_city_id, biz_id, 'Active', signed_up_on, change_on, false FROM c WHERE status <> 'Active'
    UNION ALL
    SELECT user_ref, home_city_id, biz_id, status, change_on, NULL, true FROM c WHERE status <> 'Active'
)
INSERT INTO dw.dim_user (user_sk, user_ref, city_sk, biz_bk, status, valid_from, valid_to, is_current)
SELECT row_number() OVER (ORDER BY user_ref COLLATE "C", valid_from), user_ref, 100 + home_city_id * 7, biz_id, status,
       valid_from, valid_to, is_current
FROM v;

INSERT INTO dw.dim_user (user_sk, user_ref, city_sk, biz_bk, status, valid_from, valid_to, is_current)
VALUES (-1, 'UNKNOWN', NULL, NULL, 'Unknown', date '1900-01-01', NULL, true);
CREATE INDEX ix_dim_user_ref ON dw.dim_user(user_ref, valid_from) INCLUDE (valid_to);
ANALYZE dw.dim_user;
--GO
-- Trip facts: user version valid on the trip date, else the user's first version, else Unknown (-1).
INSERT INTO dw.fact_trips_daily (date_key, user_sk, status_sk, trip_count)
SELECT to_char(t.dt, 'YYYYMMDD')::int, COALESCE(v.user_sk, -1), b.status_sk, SUM(t.cnt)
FROM stg.trips t
JOIN stg.statuses ss ON ss.st_cd = t.st_cd
JOIN dw.dim_trip_status b ON b.status_hex = ss.st_hex
LEFT JOIN LATERAL (
    SELECT d.user_sk FROM dw.dim_user d
    WHERE d.user_ref = t.rdr_ref
    ORDER BY CASE WHEN t.dt >= d.valid_from AND (d.valid_to IS NULL OR t.dt < d.valid_to) THEN 0 ELSE 1 END, d.valid_from
    LIMIT 1
) v ON true
GROUP BY 1, 2, 3;
--GO
-- B2B sales facts: business-account version valid on the order date (point-in-time), else first version, else Unknown.
INSERT INTO dw.fact_b2b_sales (sales_line_sk, date_key, biz_sk, city_sk, product_sku, product_type, units, net_revenue_usd, source_order_id, source_line_no)
SELECT row_number() OVER (ORDER BY s.order_id, s.line_no), to_char(s.order_date, 'YYYYMMDD')::int,
       COALESCE(o.biz_sk, -1), c.city_sk, s.sku, s.product_type, s.qty, s.net_usd, s.order_id, s.line_no
FROM stg.sales s
LEFT JOIN dw.dim_city c ON c.city_code = s.city_code
LEFT JOIN LATERAL (
    SELECT d.biz_sk FROM dw.dim_business_account d
    WHERE d.biz_bk = s.biz_id
    ORDER BY CASE WHEN s.order_date >= d.valid_from AND (d.valid_to IS NULL OR s.order_date < d.valid_to) THEN 0 ELSE 1 END, d.valid_from
    LIMIT 1
) o ON true;
--GO
INSERT INTO dw.etl_batches (batch_id, source_system, loaded_through, loaded_at, rows_loaded)
SELECT 1, 'Accounts', date '2026-03-31', timestamp '2026-04-01 02:14:00', (SELECT COUNT(*) FROM stg.users) + (SELECT COUNT(*) FROM stg.biz)
UNION ALL SELECT 2, 'Trips', date '2026-03-31', timestamp '2026-04-01 02:31:00', (SELECT COUNT(*) FROM stg.trips)
UNION ALL SELECT 3, 'Billing', date '2026-03-31', timestamp '2026-04-01 02:47:00', (SELECT COUNT(*) FROM stg.sales);
--GO
CREATE INDEX ix_fact_sales_date ON dw.fact_b2b_sales(date_key) INCLUDE (biz_sk, city_sk, net_revenue_usd, units);
CREATE INDEX ix_fact_trips_user ON dw.fact_trips_daily(user_sk);
DROP TABLE stg.users, stg.biz, stg.cities, stg.statuses, stg.trips, stg.sales;
