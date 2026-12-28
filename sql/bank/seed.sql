-- Helpers __rnd(n, salt) -> r1..r8 in [0,1) (identical to the SQL Server version) and __i(x) = floor(x)::int
-- (T-SQL CAST(float AS int) truncation) are created by the seeder.
-- Formulas are mirrored 1:1 in DbAgentBench/sql/Bank/seed.sql: keep them in sync.
-- Generator CTEs are MATERIALIZED so the inlined __rnd hash is not re-evaluated for every column reference.
INSERT INTO core.ccy_lkp (ccy_cd, ccy_nm, dec_plcs) VALUES
 ('USD','US Dollar',2),('EUR','Euro',2),('GBP','Pound Sterling',2),('CAD','Canadian Dollar',2),
 ('CHF','Swiss Franc',2),('JPY','Japanese Yen',0),('MXN','Mexican Peso',2);

INSERT INTO core.prod_lkp (prod_cd, prod_nm, prod_cls) VALUES
 ('CHK1','Everyday Checking','CASA'),('CHK2','Premier Checking','CASA'),('SAV1','Basic Savings','SAV'),
 ('SAV2','High-Yield Savings','SAV'),('MMA1','Money Market Account','SAV'),('FCYA','Foreign Currency Account','FCY'),
 ('BCHK','Business Checking','CASA'),('BSAV','Business Savings','SAV');

INSERT INTO core.txn_cd_lkp (txn_cd, txn_desc, txn_cat, dflt_dr_cr) VALUES
 ('OPN','Account opening deposit','DEP','C'),('BFW','Balance brought forward (platform migration)','SYS','C'),
 ('CLS','Account closure settlement','SYS','D'),('P01','Card purchase (POS)','PMT','D'),
 ('A01','ATM cash withdrawal','WDL','D'),('X11','Incoming transfer','XFR','C'),('X01','Outgoing transfer','XFR','D'),
 ('B01','Bill payment','PMT','D'),('D01','Cash deposit','DEP','C'),('S01','Salary / payroll credit','DEP','C'),
 ('F01','Monthly maintenance fee','FEE','D'),('F02','Overdraft fee','FEE','D'),('F03','ATM network fee','FEE','D'),
 ('F04','Foreign transaction fee','FEE','D'),('F09','Fee refund','FRF','C'),('I01','Credit interest','INT','C'),
 ('C01','Cheque deposit','DEP','C');

INSERT INTO cards.resp_cd_lkp (resp_cd, resp_desc) VALUES
 ('00','Approved'),('05','Do not honor'),('14','Invalid card number'),('51','Insufficient funds'),
 ('59','Suspected fraud'),('61','Exceeds withdrawal amount limit');

INSERT INTO cards.mcc_lkp (mcc, mcc_desc, mcc_grp) VALUES
 ('5411','Grocery Stores, Supermarkets','Grocery'),('5812','Eating Places, Restaurants','Dining'),
 ('5541','Service Stations','Fuel'),('5999','Miscellaneous and Specialty Retail','Retail'),
 ('5814','Fast Food Restaurants','Dining'),('4121','Taxicabs and Rideshare','Transport'),
 ('5912','Drug Stores and Pharmacies','Health'),('4111','Commuter Transport','Transport'),
 ('5311','Department Stores','Retail'),('5732','Electronics Stores','Retail'),
 ('4900','Utilities - Electric, Gas, Water','Bills'),('4814','Telecommunication Services','Bills'),
 ('5942','Book Stores','Retail'),('7832','Motion Picture Theaters','Entertainment'),
 ('5651','Family Clothing Stores','Retail'),('4511','Airlines','Travel'),
 ('7011','Hotels and Lodging','Travel'),('7512','Car Rental Agencies','Travel'),
 ('5813','Bars, Taverns, Nightclubs','Dining'),('8062','Hospitals','Health'),
 ('6011','ATM Cash Disbursement','Cash'),('5967','Direct Marketing - Inbound Teleservices','High Risk'),
 ('7995','Betting and Casino Gambling','Gambling'),('6051','Quasi Cash - Crypto and Money Orders','High Risk');
--GO
INSERT INTO core.fx_rt_hist (ccy_cd, eff_dt, usd_rt)
SELECT c.ccy,
       CASE WHEN g.n = 1 THEN date '2024-12-01'
            ELSE (date '2024-12-01' + make_interval(months => g.n - 1))::date + __i(r.r1 * 9) END,
       CASE WHEN c.ccy = 'USD' THEN 1.0 ELSE __i(c.bm * (1 + (r.r2 - 0.5) * 0.06)) / 1000000.0 END
FROM (VALUES (1,'USD',1000000),(2,'EUR',1080000),(3,'GBP',1270000),(4,'CAD',730000),
             (5,'CHF',1120000),(6,'JPY',6700),(7,'MXN',55000)) c(i, ccy, bm)
CROSS JOIN generate_series(1, 19) AS g(n)
CROSS JOIN LATERAL __rnd(c.i * 100 + g.n, 'bnk_fx') r;
--GO
INSERT INTO core.brnch_mstr (brnch_id, brnch_cd, brnch_nm, brnch_typ, parnt_brnch_id, opn_dt, cls_dt) VALUES
 (1,'RGN01','Northeast Region','RGN',NULL,'1990-01-01',NULL),(2,'RGN02','Southeast Region','RGN',NULL,'1990-01-01',NULL),
 (3,'RGN03','Midwest Region','RGN',NULL,'1991-07-01',NULL),(4,'RGN04','Southwest Region','RGN',NULL,'1993-01-01',NULL),
 (5,'RGN05','West Region','RGN',NULL,'1994-04-01',NULL),
 (6,'DST06','Boston District','DST',1,'1990-03-01',NULL),(7,'DST07','New York District','DST',1,'1990-03-01',NULL),
 (8,'DST08','Philadelphia District','DST',1,'1991-02-01',NULL),(9,'DST09','Hartford District','DST',1,'1992-05-01',NULL),
 (10,'DST10','Atlanta District','DST',2,'1990-06-01',NULL),(11,'DST11','Miami District','DST',2,'1991-09-01',NULL),
 (12,'DST12','Charlotte District','DST',2,'1993-01-01',NULL),(13,'DST13','Nashville District','DST',2,'1995-03-01',NULL),
 (14,'DST14','Chicago District','DST',3,'1991-07-01',NULL),(15,'DST15','Detroit District','DST',3,'1992-01-01',NULL),
 (16,'DST16','Minneapolis District','DST',3,'1994-08-01',NULL),(17,'DST17','St. Louis District','DST',3,'1996-02-01',NULL),
 (18,'DST18','Dallas District','DST',4,'1993-01-01',NULL),(19,'DST19','Houston District','DST',4,'1993-06-01',NULL),
 (20,'DST20','Phoenix District','DST',4,'1997-04-01',NULL),(21,'DST21','Denver District','DST',4,'1998-09-01',NULL),
 (22,'DST22','Los Angeles District','DST',5,'1994-04-01',NULL),(23,'DST23','San Francisco District','DST',5,'1994-10-01',NULL),
 (24,'DST24','Seattle District','DST',5,'1996-05-01',NULL),(25,'DST25','Portland District','DST',5,'1999-01-01',NULL);
--GO
INSERT INTO core.brnch_mstr (brnch_id, brnch_cd, brnch_nm, brnch_typ, parnt_brnch_id, opn_dt, cls_dt)
SELECT g.n + 25,
       'BR' || lpad(g.n::text, 3, '0'),
       concat(d.city, ' ', (ARRAY['Main Street','Market Square','Riverside','Downtown','Airport','University','Harbor',
              'Midtown','Northgate','Westfield','Eastside','Lakeview'])[1 + __i(r.r2 * 12)]),
       'BRN', d.dst_id,
       date '1995-01-01' + __i(r.r3 * 9000),
       CASE WHEN r.r4 < 0.06 THEN date '2025-01-01' + __i(r.r5 * 540) END
FROM generate_series(1, 125) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'bnk_brn') r
JOIN (VALUES (6,'Boston'),(7,'New York'),(8,'Philadelphia'),(9,'Hartford'),(10,'Atlanta'),(11,'Miami'),
             (12,'Charlotte'),(13,'Nashville'),(14,'Chicago'),(15,'Detroit'),(16,'Minneapolis'),(17,'St. Louis'),
             (18,'Dallas'),(19,'Houston'),(20,'Phoenix'),(21,'Denver'),(22,'Los Angeles'),(23,'San Francisco'),
             (24,'Seattle'),(25,'Portland')) d(dst_id, city) ON d.dst_id = 6 + __i(r.r1 * 20);
--GO
INSERT INTO core.cust_mstr (cust_no, cust_typ_cd, cust_nm, brth_dt, home_brnch_id, kyc_rsk_cd, onbrd_dt, del_flg, lst_upd_ts)
SELECT g.n,
       CASE WHEN r.r1 < 0.06 THEN 'C' ELSE 'I' END,
       CASE WHEN r.r1 < 0.06
            THEN concat((ARRAY['APEX','SUMMIT','HARBOR','PIONEER','KEYSTONE','EVERGREEN','LIBERTY','GRANITE','BEACON','CEDAR',
                               'NORTHSTAR','REDWOOD'])[1 + __i(r.r2 * 12)], ' ',
                        (ARRAY['HOLDINGS','INDUSTRIES','PARTNERS','LOGISTICS','FOODS','DENTAL','BUILDERS','MEDIA'])[1 + __i(r.r3 * 8)])
            ELSE concat((ARRAY['SMITH','JOHNSON','WILLIAMS','BROWN','JONES','GARCIA','MILLER','DAVIS','RODRIGUEZ','MARTINEZ',
                               'HERNANDEZ','LOPEZ','GONZALEZ','WILSON','ANDERSON','THOMAS','TAYLOR','MOORE','JACKSON','MARTIN'])[1 + __i(r.r3 * 20)], ', ',
                        (ARRAY['JAMES','MARY','ROBERT','PATRICIA','JOHN','JENNIFER','MICHAEL','LINDA','DAVID','ELIZABETH',
                               'WILLIAM','BARBARA','RICHARD','SUSAN','JOSEPH','JESSICA','THOMAS','SARAH','DANIEL','KAREN'])[1 + __i(r.r2 * 20)]) END,
       CASE WHEN r.r1 < 0.06 THEN NULL ELSE date '1946-01-01' + __i(r.r4 * 20000) END,
       26 + __i(power(r.r5, 1.3) * 125),
       CASE WHEN r.r6 < 0.80 THEN 'L' WHEN r.r6 < 0.955 THEN 'M' ELSE 'H' END,
       date '2010-01-01' + __i(power(r.r7, 0.6) * 6024),
       CASE WHEN r.r8 < 0.03 THEN 'Y' ELSE 'N' END,
       timestamp '2024-12-01' + __i(r.r2 * 760000) * interval '1 minute'
FROM generate_series(1, 150000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'bnk_cust') r;
--GO
WITH c AS (
    SELECT cust_no, cust_nm, ROW_NUMBER() OVER (ORDER BY cust_no) AS rn
    FROM core.cust_mstr WHERE cust_typ_cd = 'C'
)
INSERT INTO core.corp_prfl (cust_no, biz_id, lgl_nm, rgstrn_no, rm_cd, annl_rev_band)
SELECT c.cust_no,
       CASE WHEN r.r1 < 0.25 THEN NULL ELSE (c.rn * 7919) % 20000 + 1 END,
       concat(c.cust_nm, ' ', (ARRAY['LLC','INC','CORP'])[1 + __i(r.r5 * 3)]),
       'EIN' || lpad(__i(r.r2 * 999999999)::text, 9, '0'),
       'RM' || lpad((1 + __i(power(r.r3, 1.5) * 60))::text, 3, '0'),
       (ARRAY['<1M','1-5M','5-25M','25-100M','100M+'])[1 + __i(power(r.r4, 1.3) * 5)]
FROM c CROSS JOIN LATERAL __rnd(c.cust_no, 'bnk_corp') r;
--GO
WITH s AS (
    SELECT c.cust_no, c.cust_typ_cd, r.r1, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7,
           timestamp '2024-12-01' + __i(r.r7 * 760000) * interval '1 minute' AS ts
    FROM core.cust_mstr c CROSS JOIN LATERAL __rnd(c.cust_no, 'bnk_xattr') r
)
INSERT INTO core.cust_xattr (cust_no, attr_cd, attr_val, upd_ts)
SELECT cust_no, 'MKT_UREF', 'U' || lpad(((cust_no * 7919) % 1000000 + 1)::text, 8, '0'), ts
FROM s WHERE cust_typ_cd = 'I' AND r1 < 0.35
UNION ALL
SELECT cust_no, 'PREF_LANG', (ARRAY['EN','ES','ZH','FR','VI'])[1 + __i(power(r3, 2) * 5)], ts
FROM s WHERE r2 < 0.6
UNION ALL
SELECT cust_no, 'EMAIL_OPTIN', CASE WHEN r5 < 0.62 THEN 'Y' ELSE 'N' END, ts
FROM s WHERE r4 < 0.8
UNION ALL
SELECT cust_no, 'SEGMENT', CASE WHEN r6 < 0.85 THEN 'MASS' WHEN r6 < 0.97 THEN 'AFFLUENT' ELSE 'PRIVATE' END, ts
FROM s WHERE cust_typ_cd = 'I';
--GO
WITH src AS MATERIALIZED (
    SELECT g.n AS acct_id, c.cust_no, c.cust_typ_cd, c.home_brnch_id, c.onbrd_dt, c.del_flg,
           r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8
    FROM generate_series(1, 220000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'bnk_acct') r
    JOIN core.cust_mstr c ON c.cust_no = 1 + __i(r.r1 * 150000)
), p AS (
    SELECT s.*,
           CASE WHEN s.cust_typ_cd = 'C' THEN (ARRAY['BCHK','BSAV','FCYA'])[1 + __i(s.r2 * 3)]
                ELSE (ARRAY['CHK1','SAV1','CHK2','SAV2','MMA1','FCYA'])[1 + __i(power(s.r2, 1.2) * 6)] END AS prod_cd,
           s.onbrd_dt + __i(s.r5 * (date '2026-06-30' - s.onbrd_dt)) AS opn_dt,
           CASE WHEN s.del_flg = 'Y' OR s.r6 < 0.07 THEN 'C' WHEN s.r6 < 0.10 THEN 'D' WHEN s.r6 < 0.115 THEN 'F' ELSE 'A' END AS stat
    FROM src s
)
INSERT INTO core.acct_mstr (acct_id, acct_no, cust_no, prod_cd, ccy_cd, brnch_id, opn_dt, cls_dt, acct_stat_cd, od_lmt)
SELECT p.acct_id,
       '40' || lpad((p.acct_id * 37)::text, 10, '0'),
       p.cust_no, p.prod_cd,
       CASE WHEN p.prod_cd = 'FCYA' THEN (ARRAY['EUR','GBP','CAD','JPY','MXN','CHF'])[1 + __i(power(p.r3, 1.5) * 6)]
            WHEN p.cust_typ_cd = 'C' AND p.r3 < 0.15 THEN 'EUR' ELSE 'USD' END,
       CASE WHEN p.r4 < 0.7 THEN p.home_brnch_id ELSE 26 + __i((p.r4 - 0.7) / 0.3 * 125) END,
       p.opn_dt,
       CASE WHEN p.stat = 'C' THEN x.s + __i(p.r7 * (date '2026-06-30' - x.s)) END,
       p.stat,
       CASE WHEN p.prod_cd IN ('CHK1', 'CHK2', 'BCHK') THEN (ARRAY[0, 500, 1000, 2500])[1 + __i(p.r8 * 4)] ELSE 0 END
FROM p CROSS JOIN LATERAL (SELECT CASE WHEN p.opn_dt > date '2025-01-01' THEN p.opn_dt ELSE date '2025-01-01' END AS s) x;
--GO
CREATE TABLE public.__txn_stg (
    src_key   bigint        NOT NULL,
    acct_id   int           NOT NULL,
    txn_cd    varchar(4)    NOT NULL,
    dr_cr_ind char(1)       NOT NULL,
    txn_amt   numeric(14,2) NOT NULL,
    val_dt    date          NOT NULL,
    post_ts   timestamp(0)  NOT NULL,
    chnl_cd   varchar(4)    NOT NULL
);
--GO
-- Regular account activity (amounts generated in USD terms, then scaled to the account currency).
WITH a AS (
    SELECT acct_id, ccy_cd,
           CASE WHEN prod_cd IN ('SAV1', 'SAV2', 'MMA1', 'BSAV') THEN 1 ELSE 0 END AS is_sav,
           CASE WHEN opn_dt > date '2025-01-01' THEN opn_dt ELSE date '2025-01-01' END AS s,
           COALESCE(cls_dt, date '2026-07-01') AS e
    FROM core.acct_mstr
), src AS MATERIALIZED (
    SELECT g.n, a.acct_id, a.ccy_cd,
           a.s + __i(r.r2 * (a.e - a.s)) AS d,
           r.r3,
           CASE WHEN a.is_sav = 1 THEN 0.42 + r.r4 * 0.58 ELSE r.r4 END AS u,
           r.r5, r.r6
    FROM generate_series(1, 1950000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'bnk_txn') r
    JOIN a ON a.acct_id = 1 + __i(power(r.r1, 1.15) * 220000)
), t AS (
    SELECT s.*,
           CASE WHEN s.u < 0.30 THEN 'P01' WHEN s.u < 0.42 THEN 'A01' WHEN s.u < 0.53 THEN 'X11' WHEN s.u < 0.66 THEN 'X01'
                WHEN s.u < 0.76 THEN 'B01' WHEN s.u < 0.83 THEN 'D01' WHEN s.u < 0.90 THEN 'S01'
                WHEN s.u < 0.945 THEN CASE WHEN s.r5 < 0.45 THEN 'F01' WHEN s.r5 < 0.70 THEN 'F02' WHEN s.r5 < 0.92 THEN 'F03' ELSE 'F04' END
                WHEN s.u < 0.96 THEN 'F09' WHEN s.u < 0.985 THEN 'I01' ELSE 'C01' END AS cd
    FROM src s
), b AS (
    SELECT t.*,
           CASE t.cd WHEN 'P01' THEN 3 + power(t.r5, 2.5) * 400
                     WHEN 'A01' THEN (20 * (1 + __i(power(t.r5, 1.5) * 25)))::float8
                     WHEN 'X11' THEN 50 + power(t.r5, 2) * 5000
                     WHEN 'X01' THEN 10 + power(t.r5, 2) * 2500
                     WHEN 'B01' THEN 20 + power(t.r5, 2) * 600
                     WHEN 'D01' THEN 20 + power(t.r5, 2) * 2500
                     WHEN 'S01' THEN 1200 + t.r5 * 5000
                     WHEN 'F01' THEN (5 + 5 * __i(t.r6 * 3))::float8
                     WHEN 'F02' THEN 35::float8
                     WHEN 'F03' THEN 3.5::float8
                     WHEN 'F04' THEN 1 + t.r6 * 20
                     WHEN 'F09' THEN (5 + 5 * __i(t.r6 * 7))::float8
                     WHEN 'I01' THEN 0.05 + power(t.r5, 3) * 150
                     ELSE 50 + power(t.r5, 2) * 4000 END AS x
    FROM t
)
INSERT INTO public.__txn_stg (src_key, acct_id, txn_cd, dr_cr_ind, txn_amt, val_dt, post_ts, chnl_cd)
SELECT b.n, b.acct_id, b.cd,
       CASE WHEN b.cd IN ('X11', 'D01', 'S01', 'F09', 'I01', 'C01') THEN 'C' ELSE 'D' END,
       CASE b.ccy_cd WHEN 'JPY' THEN __i(b.x * 150) * 100 WHEN 'MXN' THEN __i(b.x * 1800)
                     WHEN 'CAD' THEN __i(b.x * 135) WHEN 'EUR' THEN __i(b.x * 90)
                     WHEN 'CHF' THEN __i(b.x * 90) WHEN 'GBP' THEN __i(b.x * 80)
                     ELSE __i(b.x * 100) END / 100.0,
       b.d,
       b.d + __i(b.r3 * 1440) * interval '1 minute',
       CASE WHEN b.cd = 'P01' THEN 'POS' WHEN b.cd = 'A01' THEN 'ATM'
            WHEN b.cd IN ('X11', 'X01') THEN (ARRAY['MOB','WEB','BRN'])[1 + __i(b.r6 * 3)]
            WHEN b.cd = 'B01' THEN CASE WHEN b.r6 < 0.6 THEN 'MOB' ELSE 'WEB' END
            WHEN b.cd = 'D01' THEN CASE WHEN b.r6 < 0.5 THEN 'BRN' ELSE 'ATM' END
            WHEN b.cd = 'C01' THEN 'BRN' ELSE 'SYS' END
FROM b;
--GO
-- Opening deposit (accounts opened in the window) or migrated balance brought forward on 2025-01-01.
WITH s AS MATERIALIZED (
    SELECT a.acct_id, a.ccy_cd,
           CASE WHEN a.opn_dt < date '2025-01-01' THEN 1 ELSE 0 END AS is_bfw,
           CASE WHEN a.opn_dt < date '2025-01-01' THEN date '2025-01-01' ELSE a.opn_dt END AS d,
           CASE WHEN a.opn_dt < date '2025-01-01' THEN 25 + power(r.r1, 3) * 60000 ELSE 25 + power(r.r1, 2) * 5000 END AS x,
           r.r2
    FROM core.acct_mstr a CROSS JOIN LATERAL __rnd(a.acct_id, 'bnk_open') r
)
INSERT INTO public.__txn_stg (src_key, acct_id, txn_cd, dr_cr_ind, txn_amt, val_dt, post_ts, chnl_cd)
SELECT 3000000 + s.acct_id, s.acct_id, CASE WHEN s.is_bfw = 1 THEN 'BFW' ELSE 'OPN' END, 'C',
       CASE s.ccy_cd WHEN 'JPY' THEN __i(s.x * 150) * 100 WHEN 'MXN' THEN __i(s.x * 1800)
                     WHEN 'CAD' THEN __i(s.x * 135) WHEN 'EUR' THEN __i(s.x * 90)
                     WHEN 'CHF' THEN __i(s.x * 90) WHEN 'GBP' THEN __i(s.x * 80)
                     ELSE __i(s.x * 100) END / 100.0,
       s.d,
       CASE WHEN s.is_bfw = 1 THEN s.d + __i(s.r2 * 60) * interval '1 minute'
            ELSE s.d + (540 + __i(s.r2 * 480)) * interval '1 minute' END,
       CASE WHEN s.is_bfw = 1 THEN 'SYS' ELSE 'BRN' END
FROM s;
--GO
-- Closed accounts: the remaining balance is settled on the closing date.
INSERT INTO public.__txn_stg (src_key, acct_id, txn_cd, dr_cr_ind, txn_amt, val_dt, post_ts, chnl_cd)
SELECT 4000000 + a.acct_id, a.acct_id, 'CLS', CASE WHEN b.bal > 0 THEN 'D' ELSE 'C' END, abs(b.bal), a.cls_dt,
       a.cls_dt + interval '1439 minutes', 'BRN'
FROM core.acct_mstr a
JOIN (SELECT acct_id, SUM(CASE WHEN dr_cr_ind = 'C' THEN txn_amt ELSE -txn_amt END) AS bal
      FROM public.__txn_stg GROUP BY acct_id) b ON b.acct_id = a.acct_id
WHERE a.cls_dt IS NOT NULL AND b.bal <> 0;
--GO
INSERT INTO core.txn_hist (txn_id, acct_id, txn_cd, dr_cr_ind, txn_amt, val_dt, post_ts, chnl_cd)
SELECT ROW_NUMBER() OVER (ORDER BY post_ts, src_key), acct_id, txn_cd, dr_cr_ind, txn_amt, val_dt, post_ts, chnl_cd
FROM public.__txn_stg;
--GO
DROP TABLE public.__txn_stg;
--GO
INSERT INTO core.acct_bal_snap (acct_id, snap_dt, ccy_cd, ldgr_bal, avl_bal)
SELECT a.acct_id, date '2026-03-31', a.ccy_cd, b.bal, b.bal + a.od_lmt
FROM core.acct_mstr a
JOIN (SELECT acct_id, SUM(CASE WHEN dr_cr_ind = 'C' THEN txn_amt ELSE -txn_amt END) AS bal
      FROM core.txn_hist WHERE val_dt <= date '2026-03-31' GROUP BY acct_id) b ON b.acct_id = a.acct_id
WHERE a.opn_dt <= date '2026-03-31' AND (a.cls_dt IS NULL OR a.cls_dt > date '2026-03-31');
--GO
WITH ch AS MATERIALIZED (
    SELECT a.acct_id, a.cls_dt, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7,
           COALESCE(a.cls_dt, date '2026-06-30') AS lim,
           CASE WHEN a.opn_dt >= date '2023-01-01' THEN a.opn_dt + __i(r.r1 * 4)
                ELSE date '2023-01-01' + __i(r.r1 * 900) END AS iss0
    FROM core.acct_mstr a CROSS JOIN LATERAL __rnd(a.acct_id, 'bnk_card') r
    WHERE a.prod_cd IN ('CHK1', 'CHK2', 'BCHK') AND r.r8 < 0.92
), c1 AS (
    SELECT ch.*, CASE WHEN ch.iss0 > ch.lim THEN ch.lim ELSE ch.iss0 END AS iss FROM ch
), c2 AS (
    SELECT c1.*,
           CASE WHEN c1.iss > date '2025-01-01' THEN c1.iss ELSE date '2025-01-01' END AS s,
           CASE WHEN c1.cls_dt IS NULL AND c1.r2 < 0.07 AND c1.iss < date '2026-05-01' THEN 1 ELSE 0 END AS lost
    FROM c1
), c3 AS (
    SELECT c2.*, c2.s + __i(c2.r3 * (c2.lim - c2.s)) AS evt_dt FROM c2
), cl AS (
    SELECT acct_id, 1 AS seq, CASE WHEN r6 < 0.68 THEN 'VISA' ELSE 'MC' END AS ntwrk, __i(r7 * 10000) AS last4, iss,
           CASE WHEN lost = 1 THEN 'LST' WHEN cls_dt IS NOT NULL THEN 'CLS' WHEN r4 < 0.02 THEN 'BLK' ELSE 'ACT' END AS stat,
           CASE WHEN lost = 1 THEN evt_dt WHEN cls_dt IS NOT NULL THEN cls_dt WHEN r4 < 0.02 THEN evt_dt END AS blk_dt
    FROM c3
    UNION ALL
    SELECT acct_id, 2, CASE WHEN r6 < 0.68 THEN 'VISA' ELSE 'MC' END, __i(r5 * 10000),
           CASE WHEN evt_dt + 3 > lim THEN lim ELSE evt_dt + 3 END, 'ACT', NULL
    FROM c3 WHERE lost = 1
)
INSERT INTO cards.card_mstr (card_id, acct_id, pan_msk, ntwrk, iss_dt, exp_dt, card_stat_cd, blk_dt)
SELECT ROW_NUMBER() OVER (ORDER BY acct_id, seq), acct_id,
       concat(CASE WHEN ntwrk = 'VISA' THEN '4' ELSE '5' END, '***********', lpad(last4::text, 4, '0')),
       ntwrk, iss, (iss + make_interval(months => 48))::date, stat, blk_dt
FROM cl;
--GO
-- Card authorizations. Per-MCC parameters: typical ticket (USD), decline / foreign / e-commerce rates in per mille.
WITH cc AS (
    SELECT COUNT(*) AS c FROM cards.card_mstr
), m AS (
    SELECT * FROM (VALUES
        (1,'5411','Grocery',120,35,30,50),(2,'5812','Bistro',70,30,80,30),(3,'5541','Fuel',60,40,40,0),
        (4,'5999','Store',150,50,80,450),(5,'5814','Burger',25,30,50,100),(6,'4121','Rides',35,45,100,900),
        (7,'5912','Pharmacy',45,30,30,100),(8,'4111','Transit',15,30,50,300),(9,'5311','Department Store',180,50,60,350),
        (10,'5732','Electronics',400,80,70,550),(11,'4900','Utilities',140,60,0,800),(12,'4814','Telecom',90,60,0,850),
        (13,'5942','Books',35,30,50,600),(14,'7832','Cinema',30,30,60,400),(15,'5651','Apparel',110,50,80,500),
        (16,'4511','Airways',650,90,400,850),(17,'7011','Hotels',380,80,550,550),(18,'7512','Car Rental',300,90,450,600),
        (19,'5813','Tavern',55,40,100,0),(20,'8062','Hospital',350,50,20,200),(21,'6011','ATM',200,100,120,0),
        (22,'5967','Direct',80,200,200,950),(23,'7995','Casino',150,310,300,700),(24,'6051','Crypto',500,260,350,950)
    ) v(k, mcc, word, base, pdecl, pfor, pecom)
), src AS MATERIALIZED (
    SELECT g.n, cd.card_id,
           CASE WHEN cd.iss_dt > date '2025-01-01' THEN cd.iss_dt ELSE date '2025-01-01' END AS s,
           COALESCE(cd.blk_dt, date '2026-07-01') AS e,
           r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8
    FROM generate_series(1, 950000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'bnk_auth') r
    CROSS JOIN cc
    JOIN cards.card_mstr cd ON cd.card_id = 1 + __i(power(r.r1, 1.3) * cc.c)
), x AS (
    SELECT src.n, src.card_id,
           src.s + __i(src.r2 * (src.e - src.s) * 1440) * interval '1 minute' AS ts,
           m.mcc, m.word, m.base, m.pdecl, m.pecom,
           CASE WHEN src.r5 * 1000 < m.pfor THEN 1 + __i(src.r6 * 8) ELSE 0 END AS fc,
           src.r4, src.r7, src.r8,
           src.r2 * 4096 - floor(src.r2 * 4096) AS f2, src.r7 * 4096 - floor(src.r7 * 4096) AS f7
    FROM src JOIN m ON m.k = 1 + __i(power(src.r3, 1.6) * 24)
), y AS (
    SELECT x.*,
           CASE WHEN x.fc = 0 THEN 'USD' ELSE (ARRAY['GBP','EUR','EUR','MXN','CAD','JPY','CHF','EUR'])[x.fc] END AS ccy,
           CASE WHEN x.r4 * 1000 < x.pecom THEN 'ECOM' WHEN x.r4 < 0.6 THEN 'CTLS' WHEN x.r4 < 0.88 THEN 'CHIP'
                WHEN x.r4 < 0.97 THEN 'MAG' ELSE 'MANUAL' END AS entry_md,
           1 + x.base * power(x.r7, 1.7) * 2 AS amt
    FROM x
)
INSERT INTO cards.auth_log (auth_id, card_id, auth_ts, mcc, merch_nm, merch_cntry, auth_amt, auth_ccy, entry_md, resp_cd)
SELECT y.n, y.card_id, y.ts, y.mcc,
       concat((ARRAY['Blue','Metro','Sunrise','Golden','Urban','Prime','Corner','Royal','Pacific','Green','Liberty','Summit'])[1 + __i(y.f7 * 12)],
              ' ', y.word),
       CASE WHEN y.fc = 0 THEN 'US' ELSE (ARRAY['GB','FR','DE','MX','CA','JP','CH','ES'])[y.fc] END,
       CASE y.ccy WHEN 'JPY' THEN __i(y.amt * 150) * 100 WHEN 'MXN' THEN __i(y.amt * 1800)
                  WHEN 'CAD' THEN __i(y.amt * 135) WHEN 'EUR' THEN __i(y.amt * 90)
                  WHEN 'CHF' THEN __i(y.amt * 90) WHEN 'GBP' THEN __i(y.amt * 80)
                  ELSE __i(y.amt * 100) END / 100.0,
       y.ccy, y.entry_md,
       CASE WHEN y.r8 * 1000 >= y.pdecl + CASE WHEN y.entry_md = 'ECOM' THEN 30 ELSE 0 END + CASE WHEN y.fc > 0 THEN 40 ELSE 0 END THEN '00'
            WHEN y.f2 < 0.45 THEN '51' WHEN y.f2 < 0.65 THEN '05' WHEN y.f2 < 0.80 THEN '61' WHEN y.f2 < 0.93 THEN '59' ELSE '14' END
FROM y;
--GO
WITH s AS MATERIALIZED (
    SELECT l.auth_id, l.card_id, l.auth_ts, l.resp_cd, a.r2, a.r3, a.r4, a.r5, a.r6, a.r7,
           b.r1 AS b1, b.r2 AS b2, b.r3 AS b3, b.r4 AS b4, b.r5 AS b5, b.r6 AS b6, b.r7 AS b7, b.r8 AS b8
    FROM cards.auth_log l
    CROSS JOIN LATERAL __rnd(l.auth_id::int, 'bnk_auth') f
    CROSS JOIN LATERAL __rnd(l.auth_id::int, 'bnk_alrt') a
    CROSS JOIN LATERAL __rnd(l.auth_id::int, 'bnk_alrt2') b
    -- Alerting probability per authorization uses spare bits of the authorization's own random draw (r5).
    WHERE (f.r5 * 4096 - floor(f.r5 * 4096)) * 1000 < 12 + CASE WHEN l.resp_cd = '59' THEN 600 ELSE 0 END + CASE WHEN l.merch_cntry <> 'US' THEN 30 ELSE 0 END
                         + CASE WHEN l.entry_md = 'ECOM' THEN 15 ELSE 0 END + CASE WHEN l.mcc IN ('7995', '6051', '5967') THEN 50 ELSE 0 END
), t AS (
    SELECT s.*, __i(power(s.r3, 1.4) * 8) AS i1,
           CASE WHEN s.r4 < 0.6 THEN 1 ELSE 0 END AS h2, CASE WHEN s.r6 < 0.25 THEN 1 ELSE 0 END AS h3,
           20 + __i(s.b1 * 50) AS w1, 10 + __i(s.b2 * 40) AS w2, 10 + __i(s.b3 * 30) AS w3,
           s.auth_ts + (1 + __i(s.r2 * 15)) * interval '1 minute' AS crt
    FROM s
), u AS (
    SELECT t.*, (t.i1 + 1 + __i(t.r5 * 3)) % 8 AS i2, (t.i1 + 4 + __i(t.r7 * 4)) % 8 AS i3,
           t.crt + (5 + __i(power(t.b8, 2) * 7200)) * interval '1 minute' AS rslv,
           CASE t.i1 WHEN 7 THEN 550 WHEN 1 THEN 350 WHEN 2 THEN 250 ELSE 120 END + CASE WHEN t.resp_cd = '59' THEN 150 ELSE 0 END AS pc
    FROM t
), v AS (
    SELECT u.*,
           CASE WHEN (u.crt >= timestamp '2026-06-16' AND u.b4 < 0.75) OR u.b6 < 0.012
                     OR u.rslv > timestamp '2026-06-30 23:59:00' THEN 'OPEN'
                WHEN u.b5 * 1000 < u.pc THEN 'CONFIRMED'
                WHEN u.b5 * 1000 < u.pc + (1000 - u.pc) * 3 / 4 THEN 'FALSE_POS' ELSE 'DISMISSED' END AS stat
    FROM u
)
INSERT INTO risk.frd_alrt (alrt_id, auth_id, card_id, crt_ts, rsk_scr, rule_hits, alrt_stat, analyst_cd, rslv_ts)
SELECT ROW_NUMBER() OVER (ORDER BY v.auth_id), v.auth_id, v.card_id, v.crt,
       v.w1 + v.h2 * v.w2 + v.h3 * v.w3,
       concat('[{"rule":"', (ARRAY['VELOCITY_1H','GEO_MISMATCH','HIGH_RISK_MCC','NEW_DEVICE','AMOUNT_SPIKE',
                                   'CARD_NOT_PRESENT','NIGHT_TIME','BLACKLIST_MERCH'])[v.i1 + 1], '","w":', v.w1, '}',
              CASE WHEN v.h2 = 1 THEN concat(',{"rule":"', (ARRAY['VELOCITY_1H','GEO_MISMATCH','HIGH_RISK_MCC','NEW_DEVICE',
                                   'AMOUNT_SPIKE','CARD_NOT_PRESENT','NIGHT_TIME','BLACKLIST_MERCH'])[v.i2 + 1], '","w":', v.w2, '}') ELSE '' END,
              CASE WHEN v.h3 = 1 THEN concat(',{"rule":"', (ARRAY['VELOCITY_1H','GEO_MISMATCH','HIGH_RISK_MCC','NEW_DEVICE',
                                   'AMOUNT_SPIKE','CARD_NOT_PRESENT','NIGHT_TIME','BLACKLIST_MERCH'])[v.i3 + 1], '","w":', v.w3, '}') ELSE '' END,
              ']')::jsonb,
       v.stat,
       CASE WHEN v.stat <> 'OPEN' OR v.b7 < 0.4 THEN 'AN' || lpad((1 + __i(power(v.b7, 1.3) * 40))::text, 2, '0') END,
       CASE WHEN v.stat <> 'OPEN' THEN v.rslv END
FROM v;
--GO
WITH src AS MATERIALIZED (
    SELECT g.n AS loan_id, c.cust_no, c.cust_typ_cd, c.home_brnch_id, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8
    FROM generate_series(1, 22000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'bnk_loan') r
    JOIN core.cust_mstr c ON c.cust_no = 1 + __i(r.r1 * 150000)
), t AS (
    SELECT src.*,
           CASE WHEN src.cust_typ_cd = 'C' THEN 'SME'
                ELSE (ARRAY['PERS','AUTO','MTG','HELOC'])[1 + __i(power(src.r2, 1.3) * 4)] END AS typ,
           date '2023-07-01' + __i(src.r6 * 1050) AS orig
    FROM src
), p AS (
    SELECT t.*,
           __i(CASE t.typ WHEN 'PERS' THEN 2000 + power(t.r3, 2) * 38000 WHEN 'AUTO' THEN 8000 + power(t.r3, 1.5) * 62000
                          WHEN 'MTG' THEN 120000 + power(t.r3, 1.5) * 900000 WHEN 'HELOC' THEN 20000 + power(t.r3, 2) * 180000
                          ELSE 25000 + power(t.r3, 2) * 975000 END / 100) * 100 AS prin,
           CASE t.typ WHEN 'PERS' THEN (ARRAY[12, 24, 36, 48, 60])[1 + __i(t.r4 * 5)]
                      WHEN 'AUTO' THEN (ARRAY[36, 48, 60, 72])[1 + __i(t.r4 * 4)]
                      WHEN 'MTG' THEN (ARRAY[180, 360])[1 + __i(t.r4 * 2)]
                      WHEN 'HELOC' THEN (ARRAY[120, 180])[1 + __i(t.r4 * 2)]
                      ELSE (ARRAY[24, 36, 60, 84])[1 + __i(t.r4 * 4)] END AS term,
           __i(CASE t.typ WHEN 'PERS' THEN 850 + t.r5 * 1000 WHEN 'AUTO' THEN 450 + t.r5 * 600 WHEN 'MTG' THEN 550 + t.r5 * 200
                          WHEN 'HELOC' THEN 750 + t.r5 * 300 ELSE 650 + t.r5 * 600 END) AS rate_bp,
           (2026 - extract(year FROM t.orig)::int) * 12 + 6 - extract(month FROM t.orig)::int AS kmax
    FROM t
), q AS (
    SELECT p.*, p.rate_bp::float8 / 120000 AS mi FROM p
)
INSERT INTO lending.loan_mstr (loan_id, loan_no, cust_no, loan_typ, brnch_id, prin_amt, int_rt, term_mth, orig_dt,
                               inst_amt, loan_stat_cd, dlq_bkt_cd, dlq_asof_dt)
SELECT q.loan_id, 'LN' || lpad((q.loan_id * 13 + 100000)::text, 8, '0'), q.cust_no, q.typ, q.home_brnch_id,
       q.prin, q.rate_bp / 10000.0, q.term, q.orig,
       __i(q.prin::float8 * q.mi / (1 - power(1 + q.mi, -q.term)) * 100) / 100.0,
       CASE WHEN q.r7 >= 0.94 AND q.typ <> 'MTG'
                 AND (q.orig + make_interval(months => 1 + __i(q.r8 * q.kmax)))::date < date '2025-12-01' THEN 'CHGOFF'
            WHEN q.r7 < 0.82 AND q.term + 3 <= q.kmax THEN 'CLSD' ELSE 'ACTV' END,
       NULL, NULL
FROM q;
--GO
INSERT INTO lending.rpmt_sched (loan_id, inst_no, due_dt, due_amt)
SELECT l.loan_id, g.n, (l.orig_dt + make_interval(months => g.n))::date, l.inst_amt
FROM lending.loan_mstr l CROSS JOIN LATERAL generate_series(1, l.term_mth) AS g(n)
WHERE (l.orig_dt + make_interval(months => g.n))::date <= date '2027-06-30';
--GO
-- Payments: 82 % of loans pay on time, 12 % sometimes pay late or short, 6 % stop paying at some installment.
WITH s AS MATERIALIZED (
    SELECT sc.loan_id, sc.inst_no, sc.due_dt, sc.due_amt, c.r7 AS cls_r,
           1 + __i(c.r8 * ((2026 - extract(year FROM l.orig_dt)::int) * 12 + 6 - extract(month FROM l.orig_dt)::int)) AS stop_inst,
           p.r1, p.r2, p.r3, p.r4, p.r5
    FROM lending.rpmt_sched sc
    JOIN lending.loan_mstr l ON l.loan_id = sc.loan_id
    CROSS JOIN LATERAL __rnd(sc.loan_id, 'bnk_loan') c
    CROSS JOIN LATERAL __rnd(sc.loan_id * 1000 + sc.inst_no, 'bnk_pmt') p
    WHERE sc.due_dt <= date '2026-06-30'
), t AS (
    SELECT s.*,
           s.due_dt + CASE WHEN s.cls_r < 0.82 THEN __i(s.r1 * 6) - 3
                           WHEN s.r2 < 0.3 THEN 10 + __i(s.r1 * 60) ELSE __i(s.r1 * 3) END AS pd
    FROM s
    WHERE NOT (s.cls_r >= 0.94 AND s.inst_no >= s.stop_inst)
), parts AS (
    SELECT loan_id, inst_no, pd AS pmt_dt, 1 AS part,
           CASE WHEN r3 < 0.04 THEN trunc(due_amt * 60)::int / 100.0
                WHEN cls_r >= 0.82 AND r5 < 0.02 THEN trunc(due_amt * 50)::int / 100.0 ELSE due_amt END AS amt
    FROM t WHERE pd <= date '2026-06-30'
    UNION ALL
    SELECT loan_id, inst_no, pd + 10 + __i(r4 * 20), 2, due_amt - trunc(due_amt * 60)::int / 100.0
    FROM t WHERE r3 < 0.04 AND pd <= date '2026-06-30'
                 AND pd + 10 + __i(r4 * 20) <= date '2026-06-30'
)
INSERT INTO lending.rpmt_txn (pmt_id, loan_id, inst_no, pmt_dt, pmt_amt)
SELECT ROW_NUMBER() OVER (ORDER BY pmt_dt, loan_id, inst_no, part), loan_id, inst_no, pmt_dt, amt
FROM parts;
--GO
-- Month-end delinquency batch (last run for 2026-03-31).
WITH paid AS (
    SELECT loan_id, inst_no, SUM(pmt_amt) AS amt
    FROM lending.rpmt_txn WHERE pmt_dt <= date '2026-03-31' GROUP BY loan_id, inst_no
), od AS (
    SELECT sc.loan_id, MIN(sc.due_dt) AS first_due
    FROM lending.rpmt_sched sc LEFT JOIN paid p ON p.loan_id = sc.loan_id AND p.inst_no = sc.inst_no
    WHERE sc.due_dt < date '2026-03-31' AND COALESCE(p.amt, 0) < sc.due_amt
    GROUP BY sc.loan_id
), b AS (
    SELECT l.loan_id,
           CASE WHEN l.loan_stat_cd = 'CHGOFF' THEN 'CO' WHEN od.first_due IS NULL THEN 'CUR'
                WHEN date '2026-03-31' - od.first_due < 30 THEN '1-29'
                WHEN date '2026-03-31' - od.first_due < 60 THEN '30-59'
                WHEN date '2026-03-31' - od.first_due < 90 THEN '60-89' ELSE '90+' END AS bkt
    FROM lending.loan_mstr l LEFT JOIN od ON od.loan_id = l.loan_id
    WHERE l.orig_dt <= date '2026-03-31'
)
UPDATE lending.loan_mstr l SET dlq_bkt_cd = b.bkt, dlq_asof_dt = date '2026-03-31'
FROM b WHERE b.loan_id = l.loan_id;
--GO
CREATE UNIQUE INDEX ux_acct_no ON core.acct_mstr(acct_no);
CREATE INDEX ix_acct_cust ON core.acct_mstr(cust_no);
CREATE INDEX ix_acct_brnch ON core.acct_mstr(brnch_id);
CREATE INDEX ix_txn_acct ON core.txn_hist(acct_id, val_dt);
CREATE INDEX ix_txn_val_dt ON core.txn_hist(val_dt);
CREATE INDEX ix_xattr_attr ON core.cust_xattr(attr_cd, attr_val);
CREATE INDEX ix_corp_biz ON core.corp_prfl(biz_id);
CREATE INDEX ix_card_acct ON cards.card_mstr(acct_id);
CREATE INDEX ix_auth_card ON cards.auth_log(card_id);
CREATE INDEX ix_auth_ts ON cards.auth_log(auth_ts);
CREATE INDEX ix_alrt_card ON risk.frd_alrt(card_id);
CREATE INDEX ix_alrt_auth ON risk.frd_alrt(auth_id);
CREATE INDEX ix_loan_cust ON lending.loan_mstr(cust_no);
CREATE INDEX ix_sched_due ON lending.rpmt_sched(due_dt);
CREATE INDEX ix_pmt_inst ON lending.rpmt_txn(loan_id, inst_no);
