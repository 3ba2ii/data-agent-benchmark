INSERT INTO ops.st_lkp (st_cd, st_hex, st_nm) VALUES
 (159,'0x9F','COMPLETED'),
 (307,'0x133','RIDER_CANCELLED'),
 (209,'0xD1','DRIVER_CANCELLED'),
 (26,'0x1A','NO_DRIVER_FOUND'),
 (80,'0x50','PAYMENT_DECLINED'),
 (59,'0x3B','RIDER_NO_SHOW'),
 (126,'0x7E','DRIVER_NO_SHOW'),
 (239,'0xEF','SAFETY_INCIDENT'),
 (313,'0x139','FRAUD_BLOCKED'),
 (30,'0x1E','ROUTE_DEVIATION'),
 (278,'0x116','APP_TIMEOUT'),
 (292,'0x124','VEHICLE_BREAKDOWN');
--GO
INSERT INTO ops.drv (drv_id, drv_nm, plt_no, flt)
SELECT g.n,
       concat((ARRAY['Ahmed','Maria','John','Wei','Fatima','Carlos','Priya','Omar','Sofia','Kenji','Lena','Diego','Aisha','Ivan',
                     'Grace','Mateo','Yuki','Hassan','Chloe','Arjun','Nadia','Lucas','Mei','Tariq','Elena','Kofi','Sara','Noah',
                     'Leila','Ravi'])[1 + (g.n - 1) % 30],
              ' ', chr(65 + v.v % 26), '.'),
       concat(chr(65 + (g.n - 1) % 26), chr(65 + ((g.n - 1) / 26) % 26), '-', 1000 + v.v * 37),
       (ARRAY['Independent','Metro Fleet','CityCab Partners','GreenRide Co','Independent','Prime Chauffeurs'])[1 + (g.n - 1) % 6]
FROM generate_series(1, 1500) AS g(n) CROSS JOIN LATERAL (SELECT (g.n - 1) / 30 AS v) v;
--GO
INSERT INTO ops.zn (zn_id, zn_nm, cty_id, srg_tier, zn_st, ops_team, opened_utc)
SELECT g.n,
       concat((ARRAY['NYC','SFO','CHI','TOR','MEX','SAO','BOG','LON','PAR','AMS','MAD','BER','STO','DXB','RUH','BLR','DEL','TYO',
                     'SEL','HKG','SYD','MEL','AKL','SGP'])[1 + __i(r.r1 * 24)],
              '-', (ARRAY['Downtown','Airport','University','Harbor','Midtown','Suburbs'])[1 + __i(r.r2 * 6)], '-', g.n),
       1 + __i(r.r1 * 24),
       1 + __i(r.r4 * 4),
       CASE WHEN r.r6 < 0.35 THEN 'Open' WHEN r.r6 < 0.60 THEN 'Restricted' WHEN r.r6 < 0.90 THEN 'Surge' ELSE 'Closed' END,
       (ARRAY['Mobility Ops NA','Mobility Ops LATAM','Mobility Ops EMEA','Mobility Ops APAC','Airport Programs','Safety Ops',
              'Marketplace Pricing','City Launch'])[1 + __i(r.r3 * 8)],
       timestamp '2024-07-01' + __i(r.r5 * 730 * 1440) * interval '1 minute'
FROM generate_series(1, 20000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'bkt') r;
--GO
-- ~70 % of trips complete; the rest spread (skewed) over the other statuses.
WITH src AS (
    SELECT g.n, r.r1, r.r3, r.r4, r.r5, r.r6, r.r7,
           1 + __i(power(r.r2, 3.0) * 19999) AS zn,
           1 + __i(power(r.r8, 1.3) * 1499) AS drv,
           CASE WHEN r.r7 < 0.70 THEN 159
                ELSE (ARRAY[307, 209, 26, 80, 59, 126, 239, 313, 30, 278, 292])[1 + __i(power((r.r7 - 0.70) / 0.30, 1.5) * 11)] END AS st
    FROM generate_series(1, 2500000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'crash') r
)
INSERT INTO ops.trp_evt (trp_id, rdr_ref, trp_utc, zn_id, st_cd, drv_id, app_ver, fr_amt, is_pl)
SELECT s.n,
       'U' || lpad((1 + __i(power(s.r1, 1.8) * 999999))::text, 8, '0'),
       timestamp '2025-01-01' + __i(s.r3 * 546 * 1440) * interval '1 minute',
       s.zn, s.st,
       CASE WHEN s.st = 26 THEN NULL ELSE s.drv END,
       (ARRAY['6.201.10','6.205.3','6.210.7','6.214.10','6.219.2','6.223.5'])[1 + __i(power(s.r4, 0.8) * 6)],
       CAST(4 + power(s.r5, 2) * 76 AS numeric(10,2)),
       s.r6 < 0.2
FROM src s;
--GO
INSERT INTO stg.trp_evt_import (import_row_id, load_batch_id, rdr_ref, trp_utc, zn_id, st_cd, raw_len)
SELECT g.n, 1 + g.n / 500,
       'U' || lpad((1 + __i(r.r1 * 999999))::text, 8, '0'),
       timestamp '2026-03-01' + __i(r.r2 * 120 * 1440) * interval '1 minute',
       CASE WHEN r.r3 < 0.2 THEN NULL ELSE 1 + __i(r.r4 * 19999) END,
       CASE WHEN r.r3 < 0.2 THEN NULL ELSE 159 END,
       200 + __i(r.r5 * 64000)
FROM generate_series(1, 20000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'stg') r;
--GO
CREATE INDEX ix_trp_rdr ON ops.trp_evt(rdr_ref);
CREATE INDEX ix_trp_zn ON ops.trp_evt(zn_id);
CREATE INDEX ix_trp_utc ON ops.trp_evt(trp_utc);
