INSERT INTO kyc.centers (center_id, center_name, city, country_code) VALUES
 (1, 'Hyderabad Trust Center', 'Hyderabad', 'IN'),
 (2, 'Manila Review Hub', 'Manila', 'PH'),
 (3, 'Krakow Verification Center', 'Krakow', 'PL'),
 (4, 'Cairo Review Hub', 'Cairo', 'EG'),
 (5, 'Mexico City Trust Center', 'Mexico City', 'MX'),
 (6, 'Sao Paulo Review Hub', 'Sao Paulo', 'BR');

INSERT INTO kyc.review_queues (queue_id, center_id, queue_code)
SELECT g.n, 1 + (g.n - 1) / 8,
       concat((ARRAY['HYD','MNL','KRK','CAI','MEX','SAO'])[1 + (g.n - 1) / 8], '-Q', 1 + (g.n - 1) % 8)
FROM generate_series(1, 48) AS g(n);

INSERT INTO kyc.issue_codes (issue_code, description, category)
SELECT 'K' || lpad(g.n::text, 3, '0'),
       concat((ARRAY['Blurry ID photo','Selfie does not match ID','Address could not be verified','Possible sanctions match',
                     'Phone number reused','Card verification failed','Duplicate account suspected','Expired document'])[1 + (g.n - 1) % 8],
              ' (variant ', 1 + (g.n - 1) / 8, ')'),
       (ARRAY['Document','Biometric','Address','Compliance','Phone','Payment','Duplicate','Expiry'])[1 + (g.n - 1) % 8]
FROM generate_series(1, 80) AS g(n);
--GO
INSERT INTO kyc.batches (batch_id, queue_id, city_id, batch_start, planned_reviews)
SELECT g.n, 1 + __i(r.r1 * 48), 1 + (g.n - 1) / 800, date '2024-09-01' + __i(r.r2 * 640), 50 + __i(r.r3 * 50)
FROM generate_series(1, 19200) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'lot') r;
--GO
-- Mirrors accounts user formulas (salt 'dev') so verification N belongs to user N (same home city, verified before sign-up).
WITH perm(k, city_id) AS (
    VALUES (0,8),(1,13),(2,5),(3,11),(4,7),(5,12),(6,3),(7,17),(8,15),(9,10),(10,2),(11,22),
           (12,18),(13,6),(14,1),(15,9),(16,14),(17,21),(18,4),(19,16),(20,19),(21,23),(22,24),(23,20)
), src AS (
    SELECT g.n,
           __i(power(r.r1, 1.6) * 24) AS k,
           timestamp '2025-01-01' + __i(r.r2 * 546 * 1440) * interval '1 minute' AS signed_up_at,
           u.r1 AS u1, u.r2 AS u2, u.r3 AS u3, u.r4 AS u4
    FROM generate_series(1, 1050000) AS g(n)
    CROSS JOIN LATERAL __rnd(g.n, 'dev') r
    CROSS JOIN LATERAL __rnd(g.n, 'unit') u
), b AS (
    SELECT s.n, p.city_id, s.u1, s.u3, s.u4,
           CASE WHEN s.n <= 1000000
                THEN s.signed_up_at - __i((3 + s.u2 * 87) * 1440) * interval '1 minute'
                ELSE timestamp '2026-03-01' + __i(s.u2 * 120 * 1440) * interval '1 minute' END AS submitted_at
    FROM src s JOIN perm p ON p.k = s.k
)
INSERT INTO kyc.verifications (verification_id, user_ref, batch_id, submitted_at, result, approved_at)
SELECT b.n,
       'U' || lpad(b.n::text, 8, '0'),
       (b.city_id - 1) * 800 + 1 + __i(b.u1 * 800),
       b.submitted_at,
       CASE WHEN b.n <= 1000000 OR b.u3 >= 0.04 THEN 'P' ELSE 'F' END,
       CASE WHEN b.n <= 1000000 THEN b.submitted_at + __i((1 + b.u4 * 2) * 1440) * interval '1 minute' END
FROM b;
--GO
WITH src AS (
    SELECT g.n, r.r2, r.r3, r.r4, r.r5, r.r6, 1 + __i(r.r1 * 1049999) AS ver
    FROM generate_series(1, 1500000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'qc') r
), j AS (
    SELECT s.*, v.submitted_at, 0.04 + 0.12 * power(lr.r1, 8) AS pissue
    FROM src s
    JOIN kyc.verifications v ON v.verification_id = s.ver
    JOIN kyc.batches b ON b.batch_id = v.batch_id
    CROSS JOIN LATERAL __rnd(b.queue_id, 'line') lr
)
INSERT INTO kyc.document_checks (check_id, verification_id, checked_at, check_type, issue_code, severity)
SELECT j.n, j.ver,
       j.submitted_at + __i(j.r2 * 2 * 1440) * interval '1 minute',
       (ARRAY['ID-OCR','Selfie-Match','Address','Sanctions','Phone-OTP','Payment-Card'])[1 + __i(j.r6 * 6)],
       CASE WHEN j.r3 < j.pissue THEN 'K' || lpad((1 + __i(power(j.r4, 2) * 79))::text, 3, '0') END,
       CASE WHEN j.r3 < j.pissue THEN 1 + __i(j.r5 * 3) END
FROM j;
--GO
CREATE UNIQUE INDEX ux_verifications_user ON kyc.verifications(user_ref);
CREATE INDEX ix_verifications_batch ON kyc.verifications(batch_id);
CREATE INDEX ix_checks_verification ON kyc.document_checks(verification_id);
