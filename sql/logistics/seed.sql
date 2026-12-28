-- Helpers __rnd(n, salt) -> r1..r8 in [0,1) and __i(x) = floor(x)::int are created by the seeder.
-- SHOP shipments re-derive Shop order timestamps/statuses from the Shop seed (salt 'shop_ord'): keep them in sync.
INSERT INTO public.hubs (hub_id, hub_code, hub_name, city, state_code, hub_type, parent_hub_id, opened_on) VALUES
 (1,'ATL','Atlanta Gateway','Atlanta','GA','Gateway',NULL,'2016-03-01'),
 (2,'ORD','Chicago Gateway','Chicago','IL','Gateway',NULL,'2015-09-14'),
 (3,'DFW','Dallas Gateway','Dallas','TX','Gateway',NULL,'2016-06-20'),
 (4,'LAX','Los Angeles Gateway','Los Angeles','CA','Gateway',NULL,'2015-04-07'),
 (5,'EWR','Newark Gateway','Newark','NJ','Gateway',NULL,'2015-01-12'),
 (6,'SEA','Seattle Gateway','Seattle','WA','Gateway',NULL,'2017-02-27');
INSERT INTO public.hubs (hub_id, hub_code, hub_name, city, state_code, hub_type, parent_hub_id, opened_on) VALUES
 (7,'BOS','Boston Delivery Hub','Bosto','MA','Delivery',5,'2017-05-02'),
 (8,'PHL','Philadelphia Delivery Hub','Philadelphia','PA','Delivery',5,'2017-08-15'),
 (9,'MIA','Miami Delivery Hub','Miami','FL','Delivery',1,'2018-01-22'),
 (10,'MCO','Orlando Delivery Hub','Orlando','FL','Delivery',1,'2018-04-09'),
 (11,'CLT','Charlotte Delivery Hub','Charlotte','NC','Delivery',1,'2018-07-30'),
 (12,'BNA','Nashville Delivery Hub','Nashville','T','Delivery',1,'2019-02-11'),
 (13,'DTW','Detroit Delivery Hub','Detroit','MI','Delivery',2,'2017-10-03'),
 (14,'MSP','Minneapolis Delivery Hub','Minneapolis','M','Delivery',2,'2018-03-19'),
 (15,'STL','St. Louis Delivery Hub','St. Louis','MO','Delivery',2,'2019-06-24'),
 (16,'MCI','Kansas City Delivery Hub','Kansas City','MO','Delivery',2,'2019-09-09'),
 (17,'DE','Denver Delivery Hub','Denver','CO','Delivery',3,'2018-05-14'),
 (18,'PHX','Phoenix Delivery Hub','Phoenix','AZ','Delivery',4,'2017-11-20'),
 (19,'LAS','Las Vegas Delivery Hub','Las Vegas','NV','Delivery',4,'2019-01-07'),
 (20,'SA','San Diego Delivery Hub','San Diego','CA','Delivery',4,'2018-02-26'),
 (21,'SJC','San Jose Delivery Hub','San Jose','CA','Delivery',4,'2018-10-15'),
 (22,'SMF','Sacramento Delivery Hub','Sacramento','CA','Delivery',4,'2020-03-02'),
 (23,'PDX','Portland Delivery Hub','Portland','OR','Delivery',6,'2018-06-18'),
 (24,'SLC','Salt Lake City Delivery Hub','Salt Lake City','UT','Delivery',6,'2019-11-04'),
 (25,'AUS','Austin Delivery Hub','Austi','TX','Delivery',3,'2018-09-10'),
 (26,'HOU','Houston Delivery Hub','Housto','TX','Delivery',3,'2017-07-24'),
 (27,'SAT','San Antonio Delivery Hub','San Antonio','TX','Delivery',3,'2020-01-13'),
 (28,'CMH','Columbus Delivery Hub','Columbus','OH','Delivery',2,'2020-05-18'),
 (29,'PIT','Pittsburgh Delivery Hub','Pittsburgh','PA','Delivery',5,'2019-04-29'),
 (30,'BWI','Baltimore Delivery Hub','Baltimore','MD','Delivery',5,'2018-12-03');

INSERT INTO public.carriers (carrier_id, carrier_name, scac_code, is_active, contract_tier) VALUES
 (1,'SwiftShip','SWSP',true,'Gold'),(2,'Parcelia','PRCL',true,'Silver'),(3,'BlueArrow Freight','BLAR',true,'Gold'),
 (4,'Northstar Express','NSTX',true,'Bronze'),(5,'RapidRoute','RPRT',true,'Silver'),(6,'Meridian Parcel','MRDP',true,'Bronze'),
 (7,'Coastal Couriers','CSTC',true,'Silver'),(8,'TrueNorth Logistics','TNLG',false,'Bronze');

INSERT INTO public.svc_lvl (svc_cd, svc_desc, prom_adj_d, actv_flg) VALUES
 ('ECO','Economy ground',2,'Y'),('STD','Standard',0,'Y'),('EXP','Express',-1,'Y'),('NXD','Next day (retired 2024)',-9,'N');

INSERT INTO public.evt_code_lkp (evt_cd, evt_desc, is_terminal, is_exc) VALUES
 ('PU','Picked up from shipper',false,false),('AH','Arrived at destination hub',false,false),('EX','Delivery exception (damaged, address issue, held)',false,true),
 ('OFD','Out for delivery',false,false),('DL','Delivered',true,false),('RTS','Returned to sender',true,true),('DH','Departed hub',false,false);
--GO
INSERT INTO public.routes (route_id, origin_hub_id, dest_hub_id, carrier_id, transit_days, cost_per_kg, effective_from, effective_to)
SELECT g.n, 1 + l.lane % 6, 7 + l.lane / 6,
       1 + __i(power(r.r1, 1.4) * 8),
       1 + __i(r.r2 * 5),
       CASE WHEN l.v = 0 THEN c.base ELSE c.base + c.inc END,
       CASE WHEN l.v = 0 THEN date '2024-07-01' ELSE date '2025-10-01' END,
       CASE WHEN l.v = 0 THEN date '2025-09-30' END
FROM generate_series(1, 288) AS g(n)
CROSS JOIN LATERAL (SELECT (g.n - 1) % 144 AS lane, (g.n - 1) / 144 AS v) l
CROSS JOIN LATERAL __rnd(l.lane + 1, 'lgx_lane') r
CROSS JOIN LATERAL (SELECT (__i(r.r3 * 300) + 80)::numeric / 100 AS base,
                           (__i(r.r4 * 40) + 5)::numeric / 100 AS inc) c;

INSERT INTO legacy.rate_card_2024 (lane_cd, carr_cd, rate_kg, eff_dt)
SELECT o.hub_code || '-' || d.hub_code, c.scac_code, rt.cost_per_kg - 0.15, date '2024-01-01'
FROM public.routes rt
JOIN public.hubs o ON o.hub_id = rt.origin_hub_id
JOIN public.hubs d ON d.hub_id = rt.dest_hub_id
JOIN public.carriers c ON c.carrier_id = rt.carrier_id
WHERE rt.effective_to IS NOT NULL;
--GO
WITH ord AS (
    -- Shop order attributes (same formulas as the shop seed); spare low 16 bits of r7/r8 drive network shipping.
    SELECT g.n AS order_id, r.r3, (r.r7 * 2147483648)::bigint % 65536 AS lo7, (r.r8 * 2147483648)::bigint % 65536 AS lo8,
           timestamp '2025-01-01' + __i(r.r2 * 546 * 1440) * interval '1 minute' AS order_ts
    FROM generate_series(1, 1000000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'shop_ord') r
), base AS (
    SELECT 'SHOP' AS shipper_type, o.order_id AS src_key, o.order_id AS shop_order_id,
           o.order_ts + (120 + o.lo7 * 2700 / 65536) * interval '1 minute' AS created_at
    FROM ord o
    WHERE o.r3 >= 0.08 AND o.order_ts < '2026-06-28' AND o.lo8 < 44564
    UNION ALL
    SELECT 'B2B', g.n, NULL, timestamp '2025-01-01' + __i(r.r1 * 546 * 1440) * interval '1 minute'
    FROM generate_series(1, 116000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'lgx_b2b') r
), numbered AS (
    SELECT (row_number() OVER (ORDER BY b.created_at, b.shipper_type, b.src_key))::int AS shipment_id, b.*
    FROM base b
), attr AS (
    SELECT nb.shipment_id, nb.shipper_type, nb.shop_order_id, nb.created_at, a.r4, a.r5, a.r6,
           1 + __i(power(a.r1, 1.2) * 6) AS origin_hub_id,
           7 + __i(power(a.r2, 1.5) * 24) AS dest_hub_id,
           CASE WHEN a.r3 < 0.20 THEN 'ECO' WHEN a.r3 < 0.80 THEN 'STD' ELSE 'EXP' END AS svc_cd
    FROM numbered nb CROSS JOIN LATERAL __rnd(nb.shipment_id, 'lgx_ship') a
), planned AS (
    SELECT t.*, rt.carrier_id, x.promise_days,
           t.created_at::date + x.promise_days AS promised_by,
           t.created_at + __i(x.promise_days * 1440 * (0.5 + t.r5 * 0.6
               + (ARRAY[0.00, 0.08, -0.05, 0.15, 0.03, 0.10, -0.02, 0.20])[rt.carrier_id])) * interval '1 minute' AS eta
    FROM attr t
    JOIN public.routes rt ON rt.origin_hub_id = t.origin_hub_id AND rt.dest_hub_id = t.dest_hub_id AND rt.effective_to IS NOT NULL
    JOIN public.svc_lvl s ON s.svc_cd = t.svc_cd
    CROSS JOIN LATERAL (SELECT CASE WHEN rt.transit_days + s.prom_adj_d < 1 THEN 1 ELSE rt.transit_days + s.prom_adj_d END AS promise_days) x
)
INSERT INTO public.shipments (shipment_id, tracking_no, shipper_type, shop_order_id, carrier_id, origin_hub_id, dest_hub_id,
                              svc_cd, weight_kg, created_at, promised_by, delivered_at, status)
SELECT p.shipment_id,
       'LX' || lpad(p.shipment_id::text, 9, '0'),
       p.shipper_type, p.shop_order_id, p.carrier_id, p.origin_hub_id, p.dest_hub_id, p.svc_cd,
       (__i(power(p.r4, 2) * 3000) + 10)::numeric / 100,
       p.created_at, p.promised_by,
       CASE WHEN p.r6 >= 0.02 AND p.eta < '2026-07-01' THEN p.eta END,
       CASE WHEN p.r6 < 0.02 THEN 'Exception' WHEN p.eta < '2026-07-01' THEN 'Delivered' ELSE 'In Transit' END
FROM planned p;
--GO
INSERT INTO public.tracking_events (event_id, shipment_id, evt_cd, event_ts, hub_id)
SELECT row_number() OVER (ORDER BY s.shipment_id, e.seq), s.shipment_id, e.evt_cd, e.event_ts, e.hub_id
FROM public.shipments s
CROSS JOIN LATERAL __rnd(s.shipment_id, 'lgx_ship') r
CROSS JOIN LATERAL (SELECT CASE WHEN s.delivered_at IS NOT NULL THEN (extract(epoch FROM s.delivered_at - s.created_at) / 60)::int
                                ELSE (s.promised_by - s.created_at::date) * 1440 END AS tm) t
CROSS JOIN LATERAL (VALUES
    (1, 'PU', s.created_at, s.origin_hub_id, 1),
    (2, 'AH', s.created_at + (t.tm * 35 / 100) * interval '1 minute', s.dest_hub_id, 1),
    (3, 'EX', s.created_at + (t.tm * 35 / 100 + 180) * interval '1 minute', s.dest_hub_id,
        CASE WHEN s.status = 'Exception' OR r.r7 < 0.06 THEN 1 ELSE 0 END),
    (4, 'OFD', s.delivered_at - interval '240 minutes', s.dest_hub_id, CASE WHEN s.delivered_at IS NOT NULL AND r.r8 < 0.20 THEN 1 ELSE 0 END),
    (5, 'DL', s.delivered_at, s.dest_hub_id, CASE WHEN s.delivered_at IS NOT NULL THEN 1 ELSE 0 END)
) e(seq, evt_cd, event_ts, hub_id, keep)
WHERE e.keep = 1 AND e.event_ts < '2026-07-01';
--GO
INSERT INTO public.sla_breach_cache (shipment_id, carrier_id, promised_by, delivered_at, breach_hours, computed_at)
SELECT s.shipment_id, s.carrier_id, s.promised_by, s.delivered_at,
       (extract(epoch FROM s.delivered_at - s.promised_by::timestamp) / 60)::int / 60, timestamp '2025-12-01 04:00:00'
FROM public.shipments s
WHERE s.delivered_at IS NOT NULL AND s.created_at < '2025-11-15'
  AND s.delivered_at > s.promised_by::timestamp;
--GO
CREATE INDEX ix_lgx_shipments_order ON public.shipments(shop_order_id);
CREATE INDEX ix_lgx_shipments_created ON public.shipments(created_at);
CREATE INDEX ix_lgx_events_shipment ON public.tracking_events(shipment_id, event_ts);
CREATE INDEX ix_lgx_events_code ON public.tracking_events(evt_cd);