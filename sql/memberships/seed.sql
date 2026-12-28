INSERT INTO mem.plans (plan_code, plan_name, term_months, perks_json) VALUES
 ('BASIC-1Y', 'Basic Membership', 12,
  '{"tier":"Basic","perks":{"cancellationProtection":false,"freeDelivery":false},"limits":{"maxClaims":1,"deductibleUsd":0},"priorityPickup":false}'),
 ('PLUS-2Y', 'Plus Membership 2 Years', 24,
  '{"tier":"Plus","perks":{"cancellationProtection":false,"freeDelivery":true},"limits":{"maxClaims":2,"deductibleUsd":0},"priorityPickup":false}'),
 ('PLUS-3Y', 'Plus Membership 3 Years', 36,
  '{"tier":"Plus","perks":{"cancellationProtection":false,"freeDelivery":true},"limits":{"maxClaims":3,"deductibleUsd":0},"priorityPickup":false}'),
 ('PROTECT-2Y', 'Ride Protect 2 Years', 24,
  '{"tier":"Protect","perks":{"cancellationProtection":true,"freeDelivery":false},"limits":{"maxClaims":2,"deductibleUsd":5},"priorityPickup":false}'),
 ('PROTECT-3Y', 'Ride Protect 3 Years', 36,
  '{"tier":"Protect","perks":{"cancellationProtection":true,"freeDelivery":false},"limits":{"maxClaims":3,"deductibleUsd":5},"priorityPickup":false}'),
 ('PREMIER-3Y', 'Premier 3 Years', 36,
  '{"tier":"Premier","perks":{"cancellationProtection":true,"freeDelivery":true},"limits":{"maxClaims":4,"deductibleUsd":0},"priorityPickup":true}'),
 ('PREMIER-4Y', 'Premier 4 Years', 48,
  '{"tier":"Premier","perks":{"cancellationProtection":true,"freeDelivery":true},"limits":{"maxClaims":5,"deductibleUsd":0},"priorityPickup":true}'),
 ('STUDENT-3Y', 'Student Membership 3 Years', 36,
  '{"tier":"Student","perks":{"cancellationProtection":true,"freeDelivery":false},"limits":{"maxClaims":2,"deductibleUsd":2},"priorityPickup":false}');
--GO
-- Basic membership for every registered user. Mirrors accounts formulas (salt 'dev') for sign-up date and
-- business account (billing account N == business account N).
WITH src AS (
    SELECT g.n,
           (timestamp '2025-01-01' + __i(r.r2 * 546 * 1440) * interval '1 minute')::date AS signed_up,
           CASE WHEN r.r3 < 0.15 THEN NULL ELSE 1 + __i(power((r.r3 - 0.15) / 0.85, 2.2) * 20000) END AS org
    FROM generate_series(1, 1000000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'dev') r
)
INSERT INTO mem.memberships (membership_id, user_ref, plan_code, start_date, end_date, sales_channel, account_ref)
SELECT s.n, 'U' || lpad(s.n::text, 8, '0'), 'BASIC-1Y', s.signed_up,
       (s.signed_up + interval '12 months')::date - 1, 'Trial',
       CASE WHEN s.org IS NULL THEN NULL ELSE 'A' || s.org END
FROM src s;
--GO
-- Paid plans starting the day after the Basic year ends (at most one per user).
WITH src AS (
    SELECT g.n, e.r1, e.r2, 1 + ((g.n - 1) * 2857) % 1000000 AS usr
    FROM generate_series(1, 350000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'ext') e
), j AS (
    SELECT s.*,
           (timestamp '2025-01-01' + __i(d.r2 * 546 * 1440) * interval '1 minute')::date AS signed_up,
           CASE WHEN d.r3 < 0.15 THEN NULL ELSE 1 + __i(power((d.r3 - 0.15) / 0.85, 2.2) * 20000) END AS org,
           (ARRAY['PLUS-2Y','PROTECT-2Y','PLUS-3Y','PROTECT-3Y','PREMIER-3Y','STUDENT-3Y','PREMIER-4Y'])[1 + __i(power(s.r1, 1.3) * 7)] AS plan_code,
           (ARRAY['App Store','Web','Partner','Corporate'])[1 + __i(s.r2 * 4)] AS channel
    FROM src s CROSS JOIN LATERAL __rnd(s.usr, 'dev') d
)
INSERT INTO mem.memberships (membership_id, user_ref, plan_code, start_date, end_date, sales_channel, account_ref)
SELECT 1000000 + j.n, 'U' || lpad(j.usr::text, 8, '0'), j.plan_code,
       (j.signed_up + interval '12 months')::date,
       ((j.signed_up + interval '12 months')::date + make_interval(months => p.term_months))::date - 1,
       j.channel,
       CASE WHEN j.org IS NULL OR j.channel = 'App Store' THEN NULL ELSE 'A' || j.org END
FROM j JOIN mem.plans p ON p.plan_code = j.plan_code;
--GO
-- EAV attributes.
INSERT INTO mem.membership_attrs (membership_id, attr_name, attr_value)
SELECT c.membership_id, a.attr_name, a.attr_value
FROM mem.memberships c
CROSS JOIN LATERAL __rnd(c.membership_id, 'attr') r
CROSS JOIN LATERAL (
    SELECT 'auto_renew', CASE WHEN r.r1 < 0.3 THEN 'true' ELSE 'false' END WHERE c.membership_id > 1000000
    UNION ALL
    SELECT 'promo_code', (ARRAY['STUDENT25','SPRING10','BF2025','LOYALTY15'])[1 + __i(power(r.r3, 1.4) * 4)]
    WHERE c.membership_id > 1000000 AND r.r2 < 0.4
    UNION ALL
    SELECT 'partner_name', (ARRAY['Contoso Bank Card','Fabrikam Airlines','Northwind Telecom','Litware Hotels'])[1 + __i(r.r4 * 4)]
    WHERE c.sales_channel = 'Partner'
    UNION ALL
    SELECT 'registered_email_domain',
           (ARRAY['contoso','fabrikam','northwind','outlook','gmail','litware','woodgrove','relecloud'])[1 + __i(r.r6 * 8)] || '.com'
    WHERE c.membership_id <= 1000000 AND r.r5 < 0.1
) a(attr_name, attr_value);
--GO
-- Claims: ~2% fall outside their membership's coverage window; claims never open after 2026-06-30.
WITH src AS (
    SELECT g.n, r.r3, r.r4, r.r5, r.r6, r.r7,
           CASE WHEN r.r1 < 0.55 THEN 1 + __i(r.r2 * 999999) ELSE 1000001 + __i(r.r2 * 349999) END AS cid
    FROM generate_series(1, 400000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'claim') r
), j AS (
    SELECT s.*, c.start_date, c.end_date,
           (p.perks_json -> 'perks' ->> 'cancellationProtection') = 'true' AS cp_covered,
           LEAST(c.end_date, date '2026-06-30') AS window_end
    FROM src s JOIN mem.memberships c ON c.membership_id = s.cid JOIN mem.plans p ON p.plan_code = c.plan_code
    WHERE c.start_date <= date '2026-06-30'
), o AS (
    SELECT j.*,
           CASE WHEN j.r3 < 0.01 THEN j.start_date - (1 + __i(j.r4 * 60))
                WHEN j.r3 < 0.02 AND j.end_date < date '2026-05-01' THEN j.end_date + 1 + __i(j.r4 * 55)
                ELSE j.start_date + __i(j.r4 * (j.window_end - j.start_date)) END AS opened_on,
           (ARRAY['LateArrival','MissingItem','CancellationFee','Overcharge','DriverNoShow','Other'])[1 + __i(power(j.r5, 1.3) * 6)] AS claim_type
    FROM j
), st AS (
    SELECT o.*,
           CASE WHEN o.opened_on < o.start_date OR o.opened_on > o.end_date
                    THEN CASE WHEN o.r6 < 0.9 THEN 'Denied' ELSE 'Pending' END
                WHEN o.claim_type = 'CancellationFee' AND NOT o.cp_covered
                    THEN CASE WHEN o.r6 < 0.85 THEN 'Denied' ELSE 'Paid' END
                WHEN o.r6 < 0.10 THEN 'Pending'
                WHEN o.r6 < 0.20 THEN 'Denied'
                WHEN o.r6 < 0.50 THEN 'Approved'
                ELSE 'Paid' END AS status
    FROM o
)
INSERT INTO mem.claims (claim_id, membership_id, opened_on, claim_type, status, payout_usd)
SELECT row_number() OVER (ORDER BY st.n), st.cid, st.opened_on, st.claim_type, st.status,
       CASE WHEN st.status = 'Paid' THEN CAST(4 + power(st.r7, 1.5) * 86 AS numeric(10,2)) END
FROM st;
--GO
-- Reviews for approved / paid claims, with the compensation items as a JSON array.
WITH src AS (
    SELECT c.claim_id, c.claim_type, c.opened_on, r.r1, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8
    FROM mem.claims c CROSS JOIN LATERAL __rnd(c.claim_id, 'job') r
    WHERE c.status IN ('Approved', 'Paid') AND r.r8 < 0.9
), p AS (
    SELECT s.*,
           s.opened_on::timestamp + __i((1 + s.r2 * 4) * 1440) * interval '1 minute' AS received_at,
           CASE s.claim_type WHEN 'LateArrival' THEN 'LATE' WHEN 'MissingItem' THEN 'ITEM' WHEN 'CancellationFee' THEN 'FEE'
                             WHEN 'Overcharge' THEN 'CHRG' WHEN 'DriverNoShow' THEN 'NOSHOW' ELSE 'MISC' END AS prefix,
           1 + __i(s.r3 * 6) AS idx,
           1 + __i(s.r5 * 6) AS idx2
    FROM src s
), items AS (
    SELECT p.*,
           concat('{"item":"', p.prefix, '-0', p.idx, '","qty":1,"amountUsd":',
                  CAST(CASE p.prefix WHEN 'LATE' THEN 8.50 + p.idx * 0.75 WHEN 'ITEM' THEN 21 + p.idx * 3.5 WHEN 'FEE' THEN 21 + p.idx * 3.5
                                     WHEN 'CHRG' THEN 42 + p.idx * 4 WHEN 'NOSHOW' THEN 6.50 + p.idx * 0.95
                                     ELSE 12 + p.idx * 3 END AS numeric(10,2)), '}') AS item1,
           CASE WHEN p.r4 < 0.35 THEN concat(',{"item":"CRD-0', p.idx2, '","qty":', 1 + __i(p.r6 * 2),
                                             ',"amountUsd":', CAST(1.25 + p.idx2 * 0.2 AS numeric(10,2)), '}') ELSE '' END AS item2,
           CASE WHEN p.claim_type = 'CancellationFee' AND p.r7 < 0.5
                THEN concat(',{"item":"WAIVE-0', p.idx2, '","qty":1,"amountUsd":', CAST(4.5 + p.idx2 * 0.5 AS numeric(10,2)), '}') ELSE '' END AS item3
    FROM p
)
INSERT INTO mem.claim_reviews (review_id, claim_id, review_hub, received_at, completed_at, items_json)
SELECT row_number() OVER (ORDER BY items.claim_id), items.claim_id,
       (ARRAY['Hyderabad','Krakow','Manila','Mexico City','Cairo'])[1 + __i(power(items.r1, 1.2) * 5)],
       items.received_at,
       CASE WHEN items.received_at + interval '12 days' > timestamp '2026-06-30' AND items.r6 < 0.5 THEN NULL
            ELSE items.received_at + __i((1 + items.r6 * 11) * 1440) * interval '1 minute' END,
       concat('[', items.item1, items.item2, items.item3, ']')::jsonb
FROM items;
--GO
CREATE INDEX ix_memberships_user ON mem.memberships(user_ref);
CREATE INDEX ix_claims_membership ON mem.claims(membership_id);
CREATE INDEX ix_reviews_claim ON mem.claim_reviews(claim_id);
CREATE INDEX ix_attrs_name ON mem.membership_attrs(attr_name, attr_value);
