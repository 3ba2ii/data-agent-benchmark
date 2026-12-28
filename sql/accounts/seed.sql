-- Helpers __rnd(n, salt) -> r1..r8 in [0,1) (SHA-256 based, identical to the SQL Server version) and
-- __i(x) = floor(x)::int (T-SQL CAST(float AS int) truncation) are created by the seeder.
-- User formulas (salt 'dev') are mirrored in onboarding/memberships seeds: keep them in sync.
INSERT INTO public.regions (region_id, region_name) VALUES
 (1,'North America'),(2,'Latin America'),(3,'Western Europe'),(4,'Northern Europe'),
 (5,'Middle East'),(6,'South Asia'),(7,'East Asia'),(8,'Oceania');

INSERT INTO public.cities (city_id, region_id, city_name, city_code, launch_date, product_mix, base_fare_usd, is_suspended) VALUES
 (1,1,'New York','NYC','2011-05-03','Both',3.00,false),
 (2,1,'San Francisco','SFO','2010-06-01','Both',2.80,false),
 (3,1,'Chicago','CHI','2011-09-22','Both',2.20,false),
 (4,1,'Toronto','TOR','2012-03-15','Both',2.50,false),
 (5,2,'Mexico City','MEX','2013-08-05','Both',1.10,false),
 (6,2,'Sao Paulo','SAO','2014-06-10','Both',1.00,false),
 (7,2,'Bogota','BOG','2014-10-23','Rides',0.90,true),
 (8,3,'London','LON','2012-07-13','Both',2.90,false),
 (9,3,'Paris','PAR','2011-12-05','Both',2.60,false),
 (10,3,'Amsterdam','AMS','2012-03-06','Rides',2.70,false),
 (11,3,'Madrid','MAD','2014-09-18','Both',2.10,false),
 (12,3,'Berlin','BER','2014-04-01','Eats',2.40,false),
 (13,4,'Stockholm','STO','2013-10-25','Both',3.10,false),
 (14,5,'Dubai','DXB','2013-09-16','Both',2.00,false),
 (15,5,'Riyadh','RUH','2014-05-12','Rides',1.80,true),
 (16,6,'Bengaluru','BLR','2013-09-30','Both',0.40,false),
 (17,6,'Delhi','DEL','2013-11-20','Both',0.35,false),
 (18,7,'Tokyo','TYO','2014-03-05','Eats',3.50,false),
 (19,7,'Seoul','SEL','2014-08-01','Rides',2.30,false),
 (20,7,'Hong Kong','HKG','2014-07-23','Both',2.60,false),
 (21,8,'Sydney','SYD','2012-11-07','Both',2.70,false),
 (22,8,'Melbourne','MEL','2013-06-12','Both',2.50,false),
 (23,8,'Auckland','AKL','2014-07-03','Rides',2.40,true),
 (24,7,'Singapore','SGP','2013-02-27','Both',2.20,false);
--GO
INSERT INTO public.business_accounts (biz_id, biz_name, industry, segment, country_code, created_at)
SELECT g.n,
       concat((ARRAY['Contoso','Fabrikam','Northwind','Adventure Works','Tailspin','Wingtip','Litware','Proseware','Woodgrove',
                     'Alpine Ski','Fourth Coffee','Lamna','Relecloud','Trey Research','VanArsdel'])[1 + __i(r.r1 * 15)],
              ' ',
              (ARRAY['Health','Bank','Schools','Logistics','Retail','Energy','Labs','Group','Partners','Systems'])[1 + __i(r.r2 * 10)],
              ' #', g.n),
       (ARRAY['Healthcare','Financial Services','Education','Manufacturing','Retail','Public Sector','Technology','Energy'])[1 + __i(r.r3 * 8)],
       (ARRAY['Enterprise','SMB','Education','Government','Healthcare'])[1 + __i(power(r.r4, 1.4) * 5)],
       (ARRAY['US','GB','DE','JP','FR','CA','AU','IN','NL','BR','SE','MX'])[1 + __i(power(r.r5, 1.5) * 12)],
       timestamp '2018-01-01' + __i(r.r6 * 2500) * interval '1 day'
FROM generate_series(1, 20000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'org') r;
--GO
WITH perm(k, city_id) AS (
    VALUES (0,8),(1,13),(2,5),(3,11),(4,7),(5,12),(6,3),(7,17),(8,15),(9,10),(10,2),(11,22),
           (12,18),(13,6),(14,1),(15,9),(16,14),(17,21),(18,4),(19,16),(20,19),(21,23),(22,24),(23,20)
), src AS (
    SELECT g.n,
           __i(power(r.r1, 1.6) * 24) AS k,
           timestamp '2025-01-01' + __i(r.r2 * 546 * 1440) * interval '1 minute' AS signed_up_at,
           r.r3, r.r4, r.r5, r.r6, r.r7
    FROM generate_series(1, 1000000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'dev') r
)
INSERT INTO public.users (user_id, user_ref, home_city_id, biz_id, signed_up_at, app_version, status, signup_platform, last_seen_at)
SELECT s.n,
       'U' || lpad(s.n::text, 8, '0'),
       p.city_id,
       CASE WHEN s.r3 < 0.15 THEN NULL ELSE 1 + __i(power((s.r3 - 0.15) / 0.85, 2.2) * 20000) END,
       s.signed_up_at,
       (ARRAY['6.201.10','6.205.3','6.210.7','6.214.10','6.219.2','6.223.5'])[1 + __i(power(s.r4, 0.8) * 6)],
       CASE WHEN s.r5 < 0.86 THEN 'Active' WHEN s.r5 < 0.95 THEN 'Dormant' WHEN s.r5 < 0.98 THEN 'Suspended' ELSE 'Deleted' END,
       CASE WHEN s.r6 < 0.40 THEN 'iOS' WHEN s.r6 < 0.70 THEN 'Android' WHEN s.r6 < 0.92 THEN 'Web' ELSE 'Partner' END,
       CASE WHEN s.r7 < 0.03 THEN NULL
            ELSE s.signed_up_at + __i(s.r7 * (extract(epoch FROM timestamp '2026-06-30' - s.signed_up_at) / 60)) * interval '1 minute' END
FROM src s JOIN perm p ON p.k = s.k;
--GO
INSERT INTO legacy.users_v1 (uid, ref, cty, biz, created, state)
SELECT u.user_id, u.user_ref, c.city_code, u.biz_id, u.signed_up_at - interval '400 days', 'ACTIVE'
FROM public.users u JOIN public.cities c ON c.city_id = u.home_city_id
WHERE u.user_id % 17 = 0;
--GO
CREATE UNIQUE INDEX ux_users_ref ON public.users(user_ref);
CREATE INDEX ix_users_city ON public.users(home_city_id);
CREATE INDEX ix_users_biz ON public.users(biz_id);
