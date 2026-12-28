-- Helpers __rnd(n, salt) -> r1..r8 in [0,1) and __i(x) = floor(x)::int are created by the seeder.
-- Order formulas (salt 'shop_ord') are mirrored in the logistics seed (shop shipments): keep them in sync.
INSERT INTO public.categories (category_id, parent_category_id, category_name, slug) VALUES
 (1,NULL,'Electronics','electronics'),(2,NULL,'Home & Kitchen','home-kitchen'),(3,NULL,'Fashion','fashion'),
 (4,NULL,'Sports & Outdoors','sports-outdoors'),(5,NULL,'Beauty','beauty'),(6,NULL,'Toys & Games','toys-games'),
 (7,NULL,'Books','books'),(8,NULL,'Grocery','grocery');
INSERT INTO public.categories (category_id, parent_category_id, category_name, slug) VALUES
 (9,1,'Smartphones','smartphones'),(10,1,'Laptops','laptops'),(11,1,'Headphones','headphones'),(12,1,'Cameras','cameras'),(13,1,'Smart Home','smart-home'),
 (14,2,'Cookware','cookware'),(15,2,'Furniture','furniture'),(16,2,'Bedding','bedding'),(17,2,'Lighting','lighting'),(18,2,'Storage','storage'),
 (19,3,'Menswear','menswear'),(20,3,'Womenswear','womenswear'),(21,3,'Shoes','shoes'),(22,3,'Bags','bags'),(23,3,'Watches','watches'),
 (24,4,'Fitness','fitness'),(25,4,'Camping','camping'),(26,4,'Cycling','cycling'),(27,4,'Running','running'),(28,4,'Team Sports','team-sports'),
 (29,5,'Skincare','skincare'),(30,5,'Makeup','makeup'),(31,5,'Haircare','haircare'),(32,5,'Fragrance','fragrance'),(33,5,'Grooming','grooming'),
 (34,6,'Board Games','board-games'),(35,6,'Puzzles','puzzles'),(36,6,'Building Sets','building-sets'),(37,6,'Dolls','dolls'),(38,6,'Outdoor Toys','outdoor-toys'),
 (39,7,'Fiction','fiction'),(40,7,'Non-Fiction','non-fiction'),(41,7,'Kids Books','kids-books'),(42,7,'Comics','comics'),(43,7,'Textbooks','textbooks'),
 (44,8,'Coffee','coffee'),(45,8,'Snacks','snacks'),(46,8,'Beverages','beverages'),(47,8,'Pantry','pantry'),(48,8,'Organic','organic');

INSERT INTO public.brands (brand_id, brand_name, country_code) VALUES
 (1,'Lumora','US'),(2,'Kestrel','US'),(3,'Nordvik','SE'),(4,'Aurelia','IT'),(5,'Bramblewood','GB'),
 (6,'Cobaltix','US'),(7,'Driftline','AU'),(8,'Embercraft','US'),(9,'Fennwick','GB'),(10,'Glimmer & Co','FR'),
 (11,'Halcyon','US'),(12,'Ironvale','DE'),(13,'Juniper Lane','US'),(14,'Korvo','JP'),(15,'Larkspur','GB'),
 (16,'Mistral','FR'),(17,'Nimbus','US'),(18,'Oakhaven','CA'),(19,'Pellucid','NL'),(20,'Quillon','US'),
 (21,'Rivermark','US'),(22,'Saltmarsh','GB'),(23,'Tidewell','AU'),(24,'Umbra','IT'),(25,'Veridian','DE'),
 (26,'Willowby','GB'),(27,'Xenith','JP'),(28,'Yarrow','NL'),(29,'Zephyrine','FR'),(30,'Amberly','US'),
 (31,'Boreal','SE'),(32,'Cindertop','US'),(33,'Dunmore','GB'),(34,'Everpine','CA'),(35,'Foxglove','GB'),
 (36,'Granitea','DE'),(37,'Hollowell','US'),(38,'Indigo Fjord','NO'),(39,'Jasperline','US'),(40,'Kintsu','JP');

INSERT INTO public.warehouses (warehouse_id, warehouse_code, city, country_code, is_active) VALUES
 (1,'WH-NJ1','Newark','US',true),(2,'WH-TX1','Dallas','US',true),(3,'WH-CA1','Ontario','US',true),(4,'WH-IL1','Joliet','US',true),
 (5,'WH-GA1','Atlanta','US',true),(6,'WH-WA1','Kent','US',true),(7,'WH-UK1','Daventry','GB',true),(8,'WH-DE1','Leipzig','DE',true),
 (9,'WH-NL1','Venlo','NL',true),(10,'WH-FR1','Lyon','FR',true),(11,'WH-CA2','Mississauga','CA',true),(12,'WH-PA1','Allentown','US',false);
--GO
INSERT INTO public.coupons (coupon_id, coupon_code, discount_pct, campaign, valid_from, valid_to)
SELECT g.n,
       (ARRAY['SPRING','SUMMER','WELCOME','VIP','FLASH','HOLIDAY','BACK2SCHOOL','LOYAL','APP','FREESHIP'])[1 + (g.n - 1) % 10]
           || (5 * (1 + (g.n - 1) / 10))::text,
       5 * (1 + (g.n - 1) / 10),
       (ARRAY['Spring sale','Summer sale','New customer welcome','VIP appreciation','Flash sale',
              'Holiday season','Back to school','Loyalty reward','App install','Free shipping week'])[1 + (g.n - 1) % 10]
           || ' ' || (2025 + g.n % 2)::text,
       date '2025-01-01' + (g.n * 37) % 480,
       date '2025-01-01' + (60 + (g.n * 37) % 480)
FROM generate_series(1, 30) AS g(n);

INSERT INTO public.fx_rates (currency_code, rate_month, usd_per_unit)
SELECT c.code, (date '2025-01-01' + make_interval(months => g.n - 1))::date,
       CASE c.code WHEN 'USD' THEN 1.0
                   WHEN 'EUR' THEN 1.0450 + (g.n % 6) * 0.0110
                   ELSE 1.2400 + (g.n % 5) * 0.0130 END
FROM generate_series(1, 18) AS g(n) CROSS JOIN (VALUES ('USD'), ('EUR'), ('GBP')) c(code);
--GO
WITH src AS (
    SELECT g.n, r.r1, r.r5, r.r6, r.r7, r.r8, q.r1 AS q1, q.r2 AS q2,
           9 + __i(power(r.r2, 1.3) * 40) AS category_id,
           1 + __i(power(r.r3, 1.5) * 40) AS brand_id,
           (__i(power(r.r4, 2.5) * 150000) + 499)::numeric / 100 AS list_price
    FROM generate_series(1, 20000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'shop_prd') r CROSS JOIN LATERAL __rnd(g.n, 'shop_prd2') q
)
INSERT INTO public.products (product_id, sku, product_name, category_id, brand_id, list_price_usd, attrs, is_discontinued, created_at)
SELECT s.n,
       'SKU-' || lpad(s.n::text, 6, '0'),
       (ARRAY['Classic','Premium','Essential','Pro','Eco','Ultra','Compact','Deluxe','Smart','Urban'])[1 + __i(s.r1 * 10)]
           || ' ' || c.category_name || ' ' || s.n::text,
       s.category_id,
       s.brand_id,
       s.list_price,
       ('{"color":"' || (ARRAY['Black','White','Silver','Blue','Red','Green','Grey','Beige'])[1 + __i(s.r5 * 8)]
           || '","weight_g":' || (50 + __i(power(s.r6, 2) * 9000))::text
           || ',"warranty_months":' || ((ARRAY[0, 6, 12, 24])[1 + __i(s.r7 * 4)])::text
           || CASE WHEN s.r8 < 0.22 THEN ',"eco_certified":true' WHEN s.r8 < 0.30 THEN ',"eco_certified":false' ELSE '' END
           || '}')::jsonb,
       s.q1 < 0.05,
       timestamp '2023-06-01' + __i(s.q2 * 900 * 1440) * interval '1 minute'
FROM src s JOIN public.categories c ON c.category_id = s.category_id;
--GO
WITH src AS (
    SELECT g.n, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8, (r.r7 * 2147483648)::bigint % 65536 AS lo7,
           timestamp '2023-01-01' + __i(((g.n - 1)::float8 / 300000 * 0.97 + r.r1 * 0.03) * 1276 * 1440) * interval '1 minute' AS created_at
    FROM generate_series(1, 300000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'shop_cust') r
)
INSERT INTO public.customers (customer_id, email, full_name, country_code, loyalty_user_ref, loyalty_tier,
                              marketing_opt_in, is_test_account, created_at, deleted_at)
SELECT s.n,
       'c' || s.n::text || '@shopmail.example',
       (ARRAY['Olivia','Liam','Emma','Noah','Ava','Lucas','Mia','Ethan','Sofia','Mateo','Isla','Leo'])[1 + __i(s.r2 * 12)]
           || ' ' ||
       (ARRAY['Smith','Garcia','Muller','Rossi','Martin','Kowalski','Brown','Nguyen','Silva','Jensen','Novak','Okafor'])[1 + __i(s.r3 * 12)],
       (ARRAY['US','GB','DE','FR','CA','NL','ES','AU'])[1 + __i(power(s.r4, 1.4) * 8)],
       CASE WHEN s.r5 < 0.40 THEN 'U' || lpad((s.n::bigint * 7919 % 1000000 + 1)::text, 8, '0') END,
       CASE WHEN s.r5 < 0.40 THEN CASE WHEN s.r6 < 0.62 THEN 'Silver' WHEN s.r6 < 0.90 THEN 'Gold' ELSE 'Platinum' END END,
       s.r7 < 0.55,
       s.lo7 < 786,
       s.created_at,
       CASE WHEN s.r8 < 0.02 AND s.created_at < '2026-01-01' THEN s.created_at + (1 + __i(s.r8 * 7500)) * interval '1 day' END
FROM src s;
--GO
WITH src AS (
    SELECT g.n, r.r1, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8,
           timestamp '2025-01-01' + __i(r.r2 * 546 * 1440) * interval '1 minute' AS order_ts
    FROM generate_series(1, 1000000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'shop_ord') r
)
INSERT INTO public.orders (order_id, customer_id, order_ts, status, channel, coupon_id, currency_code, shipping_fee, line_count)
SELECT s.n,
       1 + __i(power(s.r1, 1.3) * 300000),
       s.order_ts,
       CASE WHEN s.r3 < 0.08 THEN 'Cancelled' WHEN s.order_ts >= '2026-06-28' THEN 'Processing'
            WHEN s.order_ts >= '2026-06-21' THEN 'Shipped' ELSE 'Delivered' END,
       (ARRAY['Web','iOS','Android','Marketplace'])[1 + __i(power(s.r4, 1.25) * 4)],
       CASE WHEN s.r5 < 0.18 THEN 1 + __i(power(s.r5 / 0.18, 1.8) * 30) END,
       CASE WHEN s.r6 < 0.68 THEN 'USD' WHEN s.r6 < 0.88 THEN 'EUR' ELSE 'GBP' END,
       CASE WHEN s.r8 < 0.45 THEN 0 ELSE (__i(s.r8 * 1000) + 199)::numeric / 100 END,
       CASE WHEN s.r7 < 0.35 THEN 1 WHEN s.r7 < 0.75 THEN 2 WHEN s.r7 < 0.93 THEN 3 ELSE 4 END
FROM src s;
--GO
-- One 'shop_item' hash per order: line l uses r<l> (full value -> product, low 16 bits -> quantity) and
-- r<4+l> as a 31-bit integer split into fields for a possible return of that line.
INSERT INTO public.order_items (order_item_id, order_id, line_no, product_id, quantity, unit_price, discount_amount)
SELECT row_number() OVER (ORDER BY o.order_id, l.n), o.order_id, l.n, p.product_id, x.qty, x.price,
       COALESCE(round(x.qty * x.price * c.discount_pct / 100.0, 2), 0)
FROM public.orders o
JOIN generate_series(1, 4) AS l(n) ON l.n <= o.line_count
CROSS JOIN LATERAL __rnd(o.order_id, 'shop_item') r
CROSS JOIN LATERAL (SELECT (ARRAY[r.r1, r.r2, r.r3, r.r4])[l.n] AS v) v
JOIN public.products p ON p.product_id = 1 + __i(power(v.v, 2.2) * 20000)
CROSS JOIN LATERAL (SELECT 1 + __i(power(((v.v * 2147483648)::bigint % 65536)::float8 / 65536, 4) * 5) AS qty,
                           round(p.list_price_usd * CASE o.currency_code WHEN 'EUR' THEN 0.92 WHEN 'GBP' THEN 0.79 ELSE 1.00 END, 2) AS price) x
LEFT JOIN public.coupons c ON c.coupon_id = o.coupon_id;
--GO
INSERT INTO public.returns (return_id, order_item_id, requested_at, reason_code, status, refund_amount, refund_currency, refunded_at)
SELECT row_number() OVER (ORDER BY oi.order_item_id), oi.order_item_id, x.requested_at,
       CASE WHEN y.lo % 100 < 34 THEN 'DAMAGED' WHEN y.lo % 100 < 58 THEN 'NOT_AS_DESCRIBED' WHEN y.lo % 100 < 76 THEN 'WRONG_ITEM'
            WHEN y.lo % 100 < 90 THEN 'CHANGED_MIND' ELSE 'LATE_DELIVERY' END,
       x.st,
       CASE WHEN x.st = 'Refunded' THEN oi.quantity * oi.unit_price - oi.discount_amount END,
       CASE WHEN x.st = 'Refunded' THEN o.currency_code END,
       CASE WHEN x.st = 'Refunded' THEN x.requested_at + ((y.lo / 10000) % 6 * 1440 + (y.lo % 97) * 13) * interval '1 minute' END
FROM public.order_items oi
JOIN public.orders o ON o.order_id = oi.order_id
CROSS JOIN LATERAL __rnd(oi.order_id, 'shop_item') r
CROSS JOIN LATERAL (SELECT ((ARRAY[r.r5, r.r6, r.r7, r.r8])[oi.line_no] * 2147483648)::bigint AS y) y0
CROSS JOIN LATERAL (SELECT y0.y / 65536 AS hi, y0.y % 65536 AS lo) y
CROSS JOIN LATERAL (SELECT o.order_ts + ((3 + y.hi % 25) * 1440 + (y.hi / 25 % 46) * 31) * interval '1 minute' AS requested_at,
                           CASE WHEN y.lo / 100 % 100 < 62 THEN 'Refunded' WHEN y.lo / 100 % 100 < 80 THEN 'Approved'
                                WHEN y.lo / 100 % 100 < 92 THEN 'Rejected' ELSE 'Requested' END AS st) x
WHERE o.status = 'Delivered' AND y.hi < 1147 AND x.requested_at < '2026-07-01';
--GO
-- One 'shop_invp' hash per (warehouse, product): r1 = stocked there; month m uses r<2+m> split into
-- high 15 bits (on hand) and low 16 bits (reserved).
INSERT INTO public.inventory_snapshots (snapshot_date, warehouse_id, product_id, qty_on_hand, qty_reserved)
SELECT (date '2026-01-01' + make_interval(months => (g.n - 1) / 48000))::date,
       ((g.n - 1) / 4000) % 12 + 1,
       (g.n - 1) % 4000 + 1,
       __i(power((y.y / 65536)::float8 / 32768, 1.8) * 900
           * (ARRAY[1.35, 1.10, 0.95, 0.85, 1.20, 0.70, 0.60, 1.00, 0.75, 0.90, 0.55, 0.80])[((g.n - 1) / 4000) % 12 + 1]),
       (y.y % 65536 % 40)::int
FROM generate_series(1, 288000) AS g(n)
CROSS JOIN LATERAL __rnd((g.n - 1) % 48000 + 1, 'shop_invp') p
CROSS JOIN LATERAL (SELECT ((ARRAY[p.r2, p.r3, p.r4, p.r5, p.r6, p.r7])[(g.n - 1) / 48000 + 1] * 2147483648)::bigint AS y) y
WHERE p.r1 < 0.6
  AND NOT (((g.n - 1) / 4000) % 12 + 1 = 12 AND (g.n - 1) / 48000 >= 2);
--GO

INSERT INTO public.product_sales_cache (product_id, units_sold, gross_revenue_usd, last_refreshed)
SELECT oi.product_id, SUM(oi.quantity), SUM(oi.quantity * oi.unit_price), timestamp '2025-09-30 02:00:00'
FROM public.order_items oi JOIN public.orders o ON o.order_id = oi.order_id
WHERE o.order_ts < '2025-10-01' AND o.status <> 'Cancelled'
GROUP BY oi.product_id;

INSERT INTO archive.orders_migrated (ord_no, cust, ord_dt, stat_cd, chan, migrated)
SELECT o.order_id, o.customer_id, o.order_ts, left(o.status, 1), o.channel, timestamp '2025-07-15 03:00:00'
FROM public.orders o
WHERE o.order_ts < '2025-07-01' AND o.order_id % 7 <> 0;
--GO
CREATE INDEX ix_shop_orders_customer ON public.orders(customer_id);
CREATE INDEX ix_shop_orders_ts ON public.orders(order_ts);
CREATE INDEX ix_shop_order_items_order ON public.order_items(order_id);
CREATE INDEX ix_shop_order_items_product ON public.order_items(product_id);
CREATE INDEX ix_shop_customers_loyalty ON public.customers(loyalty_user_ref);
CREATE INDEX ix_shop_returns_item ON public.returns(order_item_id);
CREATE INDEX ix_shop_products_category ON public.products(category_id);
