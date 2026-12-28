INSERT INTO sup.case_categories (category_id, category_name, parent_category) VALUES
 (1,'Overcharged / fare dispute','Payments'),(2,'Refund status','Payments'),(3,'Driver behavior','Safety'),
 (4,'Lost item','Rides'),(5,'Driver did not arrive','Rides'),(6,'Promo code not applied','Payments'),
 (7,'Payment method declined','Payments'),(8,'Order missing items','Eats'),(9,'Late delivery','Eats'),
 (10,'Wrong order delivered','Eats'),(11,'Account locked','Account'),(12,'Cannot log in','Account'),
 (13,'App crashes','App'),(14,'Pickup location wrong','App'),(15,'Cancellation fee','Payments'),
 (16,'Safety incident','Safety'),(17,'Vehicle cleanliness','Rides'),(18,'Business profile setup','Account'),
 (19,'Receipt / invoice request','Payments'),(20,'Food quality','Eats'),(21,'Route detour','Rides'),
 (22,'Accessibility request','Rides'),(23,'Membership billing','Payments'),(24,'Delivery address issue','Eats'),
 (25,'Driver rating dispute','Rides'),(26,'Data privacy request','Account'),(27,'Phone number change','Account'),
 (28,'Restaurant closed','Eats'),(29,'Fraud report','Safety'),(30,'Other','Account');

INSERT INTO sup.agents (agent_id, agent_name, team, site)
SELECT g.n,
       concat((ARRAY['Alex','Sam','Priya','Wei','Maria','Omar','Yuki','Lena','Carlos','Aisha','Jonas','Fatima'])[1 + __i(r.r1 * 12)],
              ' ', (ARRAY['Kim','Patel','Garcia','Chen','Smith','Haddad','Sato','Novak','Silva','Okafor','Berg','Rossi'])[1 + __i(r.r2 * 12)],
              ' ', g.n),
       (ARRAY['Tier1-Riders','Tier1-Eats','Tier2-Payments','Tier2-Safety','Escalations'])[1 + __i(r.r3 * 5)],
       (ARRAY['Manila','Bangalore','Krakow','Bogota'])[1 + __i(r.r4 * 4)]
FROM generate_series(1, 600) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'agent') r;
--GO
WITH src AS (
    SELECT g.n, r.r1, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8,
           timestamp '2025-01-01' + __i(r.r2 * 546 * 1440) * interval '1 minute' AS opened_at,
           CASE WHEN r.r6 < 0.08 THEN 'Open' WHEN r.r6 < 0.12 THEN 'Escalated' WHEN r.r6 < 0.55 THEN 'Resolved' ELSE 'Closed' END AS st
    FROM generate_series(1, 800000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'tkt') r
)
INSERT INTO sup.tickets (ticket_id, user_ref, opened_at, closed_at, channel, category_id, priority, state, csat, agent_id)
SELECT s.n,
       'U' || lpad((1 + __i(power(s.r1, 1.4) * 999999))::text, 8, '0'),
       s.opened_at,
       CASE WHEN s.st IN ('Resolved', 'Closed') THEN s.opened_at + __i((0.05 + power(s.r7, 2) * 20) * 1440) * interval '1 minute' END,
       (ARRAY['In-app','Chat','Email','Phone'])[1 + __i(power(s.r3, 1.2) * 4)],
       1 + __i(power(s.r4, 1.8) * 30),
       1 + __i(power(s.r5, 0.7) * 4),
       s.st,
       CASE WHEN s.st IN ('Resolved', 'Closed') AND s.r8 < 0.6 THEN 1 + __i(power(s.r8 / 0.6, 0.6) * 5) END,
       1 + __i(s.r7 * 600) % 600
FROM src s;
--GO
WITH src AS (
    SELECT g.n, r.r2, r.r3, r.r4, 1 + __i(r.r1 * 799999) AS tid
    FROM generate_series(1, 2000000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'act') r
)
INSERT INTO sup.ticket_activity (activity_id, ticket_id, activity_at, activity_type, minutes_spent)
SELECT s.n, s.tid,
       t.opened_at + __i(s.r2 * 14 * 1440) * interval '1 minute',
       (ARRAY['Note','MessageOut','Call','MessageIn','StatusChange','Escalation'])[1 + __i(power(s.r3, 1.3) * 6)],
       1 + __i(power(s.r4, 2) * 90)
FROM src s JOIN sup.tickets t ON t.ticket_id = s.tid;
--GO
WITH src AS (
    SELECT g.n, r.r2, r.r3, r.r4, r.r5, 1 + __i(r.r1 * 799999) AS tid
    FROM generate_series(1, 120000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'rma') r
)
INSERT INTO sup.refunds (refund_id, ticket_id, user_ref, refunded_at, reason_code, is_goodwill, amount_usd)
SELECT s.n, s.tid, t.user_ref,
       t.opened_at + __i((1 + s.r2 * 10) * 1440) * interval '1 minute',
       (ARRAY['FARE_DISPUTE','MISSING_ITEM','LATE_DELIVERY','CANCELLATION_FEE','ROUTE_DETOUR','DUPLICATE_CHARGE','OTHER'])[1 + __i(power(s.r3, 1.5) * 7)],
       s.r4 < 0.35,
       CAST(2 + power(s.r5, 1.5) * 148 AS numeric(10,2))
FROM src s JOIN sup.tickets t ON t.ticket_id = s.tid;
--GO
CREATE INDEX ix_tickets_user ON sup.tickets(user_ref);
CREATE INDEX ix_activity_ticket ON sup.ticket_activity(ticket_id);
