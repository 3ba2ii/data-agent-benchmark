-- Account formulas for accounts 1..20000 mirror accounts business_accounts (salt 'org'): account N == business account N.
INSERT INTO crm.accounts (account_id, account_name, org_ref, parent_account_id, country_code, segment, created_on, is_deleted)
SELECT g.n,
       concat((ARRAY['Contoso','Fabrikam','Northwind','Adventure Works','Tailspin','Wingtip','Litware','Proseware','Woodgrove',
                     'Alpine Ski','Fourth Coffee','Lamna','Relecloud','Trey Research','VanArsdel'])[1 + __i(r.r1 * 15)],
              ' ',
              (ARRAY['Health','Bank','Schools','Logistics','Retail','Energy','Labs','Group','Partners','Systems'])[1 + __i(r.r2 * 10)],
              ' #', g.n),
       'BIZ-' || lpad(g.n::text, 6, '0'),
       NULL,
       (ARRAY['US','GB','DE','JP','FR','CA','AU','IN','NL','BR','SE','MX'])[1 + __i(power(r.r5, 1.5) * 12)],
       (ARRAY['Enterprise','SMB','Education','Government','Healthcare'])[1 + __i(power(r.r4, 1.4) * 5)],
       date '2019-01-01' + __i(a.r2 * 2000),
       a.r1 < 0.02
FROM generate_series(1, 20000) AS g(n)
CROSS JOIN LATERAL __rnd(g.n, 'org') r
CROSS JOIN LATERAL __rnd(g.n, 'acct') a;
--GO
-- Subsidiaries / departments (level 2) of the first 2000 accounts, skewed so low account ids have many.
INSERT INTO crm.accounts (account_id, account_name, org_ref, parent_account_id, country_code, segment, created_on, is_deleted)
SELECT g.n,
       concat(p.account_name, ' / ', (ARRAY['North','South','East','West','Retail','Services'])[1 + __i(a.r2 * 6)], ' ', g.n),
       NULL, p.account_id, p.country_code, p.segment,
       p.created_on + __i(a.r3 * 600),
       a.r4 < 0.02
FROM generate_series(20001, 23000) AS g(n)
CROSS JOIN LATERAL __rnd(g.n, 'acct') a
JOIN crm.accounts p ON p.account_id = 1 + __i(power(a.r1, 2) * 2000);
--GO
-- Level 3 (sites) under the first 1000 subsidiaries.
INSERT INTO crm.accounts (account_id, account_name, org_ref, parent_account_id, country_code, segment, created_on, is_deleted)
SELECT g.n,
       concat(p.account_name, ' / Site ', g.n),
       NULL, p.account_id, p.country_code, p.segment,
       p.created_on + __i(a.r3 * 300),
       a.r4 < 0.02
FROM generate_series(23001, 24000) AS g(n)
CROSS JOIN LATERAL __rnd(g.n, 'acct') a
JOIN crm.accounts p ON p.account_id = 20001 + __i(a.r1 * 1000);
--GO
-- Sales org: 5 VPs, 25 Directors, 270 Account Managers.
INSERT INTO sales.reps (rep_id, rep_name, title, region, manager_rep_id)
SELECT g.n,
       concat((ARRAY['Alex','Sam','Priya','Wei','Maria','Omar','Yuki','Lena','Carlos','Aisha','Jonas','Fatima'])[1 + g.n % 12],
              ' ',
              (ARRAY['Kim','Patel','Garcia','Chen','Smith','Haddad','Sato','Novak','Silva','Okafor','Berg','Rossi','Nguyen',
                     'Fischer','Cohen','Ivanova','Dubois','Andersen','Kowalski','Mensah','Tanaka','Lopez','Ahmed','Costa','Murphy'])[1 + (g.n / 12) % 25]),
       CASE WHEN g.n <= 5 THEN 'VP' WHEN g.n <= 30 THEN 'Director' ELSE 'Account Manager' END,
       (ARRAY['NA','EMEA','APAC','LATAM'])[1 + g.n % 4],
       CASE WHEN g.n <= 5 THEN NULL WHEN g.n <= 30 THEN 1 + (g.n - 6) % 5 ELSE 6 + __i(r.r1 * 25) END
FROM generate_series(1, 300) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'rep') r;
--GO
CREATE TEMP TABLE product_base (product_id int PRIMARY KEY, base_usd numeric(12,2) NOT NULL);

WITH c(city_id, city_code, city_name) AS (
    VALUES (1,'NYC','New York'),(2,'SFO','San Francisco'),(3,'CHI','Chicago'),(4,'TOR','Toronto'),
           (5,'MEX','Mexico City'),(6,'SAO','Sao Paulo'),(7,'BOG','Bogota'),(8,'LON','London'),
           (9,'PAR','Paris'),(10,'AMS','Amsterdam'),(11,'MAD','Madrid'),(12,'BER','Berlin'),
           (13,'STO','Stockholm'),(14,'DXB','Dubai'),(15,'RUH','Riyadh'),(16,'BLR','Bengaluru'),
           (17,'DEL','Delhi'),(18,'TYO','Tokyo'),(19,'SEL','Seoul'),(20,'HKG','Hong Kong'),
           (21,'SYD','Sydney'),(22,'MEL','Melbourne'),(23,'AKL','Auckland'),(24,'SGP','Singapore')
), s(v, code, name) AS (
    VALUES (1,'STD','Standard'),(2,'CMF','Comfort'),(3,'XL','XL'),(4,'BLK','Black')
)
INSERT INTO cat.products (product_id, sku, product_name, product_type, city_code, is_active)
SELECT (c.city_id - 1) * 4 + s.v, c.city_code || '-' || s.code, concat(s.name, ' ride credit - ', c.city_name),
       'Ride', c.city_code, c.city_id NOT IN (7, 15, 23)
FROM c CROSS JOIN s;

WITH c(city_id, base_usd) AS (
    VALUES (1,40),(2,42),(3,35),(4,33),(5,15),(6,14),(7,12),(8,38),(9,36),(10,34),(11,28),(12,30),
           (13,37),(14,25),(15,22),(16,8),(17,7),(18,45),(19,30),(20,32),(21,36),(22,33),(23,31),(24,29)
)
INSERT INTO product_base (product_id, base_usd)
SELECT p.product_id, c.base_usd + (ARRAY[0, 6, 14, 30])[(p.product_id - 1) % 4 + 1]
FROM cat.products p JOIN c ON c.city_id = (p.product_id - 1) / 4 + 1;

INSERT INTO cat.products (product_id, sku, product_name, product_type, city_code, is_active)
SELECT 96 + g.n,
       concat('ADD-', (ARRAY['AIR','PET','SEAT','WAIT','GREEN','PRIO','MEAL','LUNCH','SHUTTLE','NIGHT','LUGG','ACCESS'])[1 + (g.n - 1) % 12],
              '-', 1 + (g.n - 1) / 12),
       concat((ARRAY['Airport Pickup Pack','Pet Friendly Add-on','Child Seat Add-on','Wait Time Bundle','Green Ride Upgrade',
                     'Priority Pickup','Meal Credit','Team Lunch Credit','Event Shuttle Credit','Late Night Safety Pack',
                     'Luggage Assist','Accessible Ride Add-on'])[1 + (g.n - 1) % 12],
              ' (', (ARRAY['Basic','Plus','Pro','Team','Enterprise'])[1 + (g.n - 1) / 12], ')'),
       'AddOn', NULL, true
FROM generate_series(1, 60) AS g(n);

INSERT INTO product_base (product_id, base_usd)
SELECT 96 + g.n, (ARRAY[15.00, 9.00, 12.00, 20.00, 5.00, 8.00, 25.00, 120.00, 300.00, 18.00, 10.00, 14.00])[1 + (g.n - 1) % 12]
FROM generate_series(1, 60) AS g(n);

INSERT INTO cat.products (product_id, sku, product_name, product_type, city_code, is_active) VALUES
  (157,'MEM-PLUS-2Y','Plus Membership - 2 years','Membership',NULL,true),
  (158,'MEM-PLUS-3Y','Plus Membership - 3 years','Membership',NULL,true),
  (159,'MEM-PROTECT-2Y','Ride Protect - 2 years','Membership',NULL,true),
  (160,'MEM-PROTECT-3Y','Ride Protect - 3 years','Membership',NULL,true),
  (161,'MEM-PREMIER-3Y','Premier - 3 years','Membership',NULL,true),
  (162,'MEM-PREMIER-4Y','Premier - 4 years','Membership',NULL,true),
  (163,'MEM-STUDENT-3Y','Student Membership - 3 years','Membership',NULL,true),
  (164,'SVC-SETUP','Program Setup','Service',NULL,true),
  (165,'SVC-POLICY','Travel Policy Configuration','Service',NULL,true),
  (166,'SVC-INVOICE','Invoice Consolidation','Service',NULL,true),
  (167,'SVC-API','API Integration','Service',NULL,true),
  (168,'SVC-ONBOARD','Employee Onboarding','Service',NULL,true),
  (169,'SVC-QBR','Quarterly Business Review','Service',NULL,true);

INSERT INTO product_base (product_id, base_usd) VALUES
 (157,149),(158,199),(159,179),(160,249),(161,299),(162,379),(163,129),(164,45),(165,60),(166,25),(167,12),(168,30),(169,150);

-- Price list: 4 currencies x 3 effective-dated periods per product.
INSERT INTO cat.price_list (price_id, product_id, currency, list_price, valid_from, valid_to)
SELECT row_number() OVER (ORDER BY b.product_id, c.cur, per.p),
       b.product_id, c.cur,
       round(b.base_usd
             * CASE per.p WHEN 1 THEN 1.00 ELSE CASE WHEN p.product_type = 'Ride' THEN CASE per.p WHEN 2 THEN 1.04 ELSE 1.08 END ELSE 1.05 END END
             * c.mult, c.digits),
       per.valid_from, per.valid_to
FROM product_base b
JOIN cat.products p ON p.product_id = b.product_id
CROSS JOIN (VALUES ('USD', 1.0, 2), ('EUR', 0.93, 2), ('GBP', 0.80, 2), ('JPY', 150.0, -1)) c(cur, mult, digits)
CROSS JOIN (VALUES (1, date '2025-01-01', date '2025-09-01'),
                   (2, date '2025-09-01', date '2026-02-01'),
                   (3, date '2026-02-01', NULL::date)) per(p, valid_from, valid_to);

DROP TABLE product_base;
--GO
-- FX: business days only (no weekends / 1 Jan / 25 Dec). No USD rows: USD orders need no conversion.
INSERT INTO fx.daily_rates (rate_date, currency, usd_per_unit)
SELECT d.d, c.cur,
       CAST(CASE c.cur
              WHEN 'EUR' THEN 1.08 + 0.05 * sin(g.n / 37.0) + (r.r1 - 0.5) * 0.01
              WHEN 'GBP' THEN 1.26 + 0.04 * sin(g.n / 53.0) + (r.r2 - 0.5) * 0.01
              ELSE 0.0066 + 0.0003 * sin(g.n / 29.0) + (r.r3 - 0.5) * 0.00005 END AS numeric(18,8))
FROM generate_series(1, 562) AS g(n)
CROSS JOIN LATERAL (SELECT date '2024-12-16' + (g.n - 1) AS d) d
CROSS JOIN LATERAL __rnd(g.n, 'fx') r
CROSS JOIN (VALUES ('EUR'), ('GBP'), ('JPY')) c(cur)
WHERE (d.d - date '1900-01-01') % 7 < 5
  AND d.d NOT IN (date '2025-01-01', date '2025-12-25', date '2026-01-01');
--GO
WITH src AS (
    SELECT g.n, r.r2, r.r3, r.r4, r.r5,
           1 + __i(power(r.r1, 2.5) * 23999) AS acct,
           date '2025-01-01' + __i(r.r2 * 546) AS od
    FROM generate_series(1, 600000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'ord') r
)
INSERT INTO sales.orders (order_id, account_id, rep_id, order_date, currency, channel, status)
SELECT s.n, s.acct, 31 + __i(power(s.r3, 1.2) * 270), s.od,
       CASE a.country_code WHEN 'GB' THEN 'GBP' WHEN 'JP' THEN 'JPY' WHEN 'DE' THEN 'EUR' WHEN 'FR' THEN 'EUR' WHEN 'NL' THEN 'EUR' ELSE 'USD' END,
       CASE WHEN s.r4 < 0.40 THEN 'Direct' WHEN s.r4 < 0.75 THEN 'Reseller' ELSE 'Online' END,
       CASE WHEN s.od >= date '2026-06-15' THEN 'Placed' WHEN s.r5 < 0.06 THEN 'Cancelled' WHEN s.r5 < 0.10 THEN 'Refunded' ELSE 'Fulfilled' END
FROM src s JOIN crm.accounts a ON a.account_id = s.acct;
--GO
WITH src AS (
    SELECT g.n, 1 + (g.n - 1) / 3 AS o, 1 + (g.n - 1) % 3 AS ln, r.r1, r.r2, r.r3, r.r4
    FROM generate_series(1, 1800000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'line') r
), k AS (
    SELECT s.*, kk.r1 AS rk FROM src s CROSS JOIN LATERAL __rnd(s.o, 'nlines') kk
), p AS (
    SELECT k.*,
           CASE WHEN k.r1 < 0.60 THEN 1 + __i(power(k.r2, 1.3) * 96)
                WHEN k.r1 < 0.90 THEN 97 + __i(k.r2 * 60)
                WHEN k.r1 < 0.97 THEN 157 + __i(k.r2 * 7)
                ELSE 164 + __i(k.r2 * 6) END AS product_id
    FROM k WHERE k.ln <= 1 + __i(power(k.rk, 1.5) * 3)
)
INSERT INTO sales.order_lines (order_id, line_no, product_id, qty, unit_price, discount_pct)
SELECT p.o, p.ln, p.product_id,
       CASE WHEN p.product_id <= 96 THEN 1 + __i(power(p.r3, 3) * 60) ELSE 1 + __i(power(p.r3, 2) * 100) END,
       pl.list_price,
       (ARRAY[0, 0, 5, 10, 15, 20])[1 + __i(p.r4 * 6)]
FROM p
JOIN sales.orders o ON o.order_id = p.o
JOIN cat.price_list pl ON pl.product_id = p.product_id AND pl.currency = o.currency
                      AND o.order_date >= pl.valid_from AND (pl.valid_to IS NULL OR o.order_date < pl.valid_to);
--GO
INSERT INTO sales.fulfillments (fulfillment_id, order_id, channel, issued_on, activated_on)
SELECT row_number() OVER (ORDER BY o.order_id), o.order_id, c.channel,
       o.order_date + c.base + __i(r.r2 * c.spread),
       CASE WHEN r.r3 < 0.03 THEN NULL ELSE o.order_date + c.base + __i(r.r2 * c.spread) + 1 + __i(r.r4 * 5) END
FROM sales.orders o
CROSS JOIN LATERAL __rnd(o.order_id, 'ship') r
CROSS JOIN LATERAL (SELECT (ARRAY['Email','API','Portal','Print & Mail','SFTP'])[1 + __i(r.r1 * 5)] AS channel,
                           (ARRAY[2, 1, 3, 5, 2])[1 + __i(r.r1 * 5)] AS base,
                           (ARRAY[5, 5, 6, 9, 4])[1 + __i(r.r1 * 5)] AS spread) c
WHERE o.status IN ('Fulfilled', 'Refunded');
--GO
INSERT INTO archive.orders_2024 (order_id, account_id, order_date, currency, total_amount, status)
SELECT g.n, 1 + __i(power(r.r1, 2.5) * 19999),
       date '2024-01-01' + __i(r.r2 * 365),
       (ARRAY['USD','EUR','GBP','JPY'])[1 + __i(r.r3 * 4)],
       CAST(200 + power(r.r4, 2) * 250000 AS numeric(14,2)),
       CASE WHEN r.r5 < 0.07 THEN 'Cancelled' ELSE 'Fulfilled' END
FROM generate_series(1, 80000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'arch') r;
--GO
CREATE INDEX ix_orders_account ON sales.orders(account_id);
CREATE INDEX ix_orders_date ON sales.orders(order_date) INCLUDE (currency, status, account_id, rep_id);
CREATE INDEX ix_accounts_parent ON crm.accounts(parent_account_id);
CREATE INDEX ix_fulfillments_order ON sales.fulfillments(order_id);
--GO
-- Decoy report view: gross amount in mixed currencies, no discounts, includes cancelled orders.
CREATE VIEW rpt.v_monthly_revenue AS
SELECT make_date(extract(year FROM o.order_date)::int, extract(month FROM o.order_date)::int, 1) AS month_start,
       SUM(l.qty * l.unit_price) AS revenue
FROM sales.orders o JOIN sales.order_lines l ON l.order_id = o.order_id
GROUP BY 1;
