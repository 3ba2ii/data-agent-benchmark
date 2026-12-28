-- Helpers __rnd(n, salt) -> r1..r8 in [0,1) and __i(x) = floor(x)::int are created by the seeder.
-- __rnd is wrapped in (SELECT * FROM __rnd(..) OFFSET 0): an inlined __rnd would recompute sha256 for every column reference.
-- Minute offsets are relative to 2025-01-01; 786240 = 2026-07-01 00:00.
-- Profile popularity rank k maps to profile_id 1 + (k * 223 + 91) % 500000 (132287 = 223^-1 mod 500000).
-- Profiles 400001..500000 sign up during the data window: created at minute (id - 400000) * 7848 / 1000.
INSERT INTO public.reaction_types (reaction_type_id, reaction_name) VALUES
 (1,'Like'),(2,'Love'),(3,'Haha'),(4,'Wow'),(5,'Sad'),(6,'Angry');

INSERT INTO moderation.report_reasons (reason_code, reason_name, severity) VALUES
 ('SPAM','Spam or scam',1),('HARASS','Harassment or bullying',3),('MISINFO','False information',2),
 ('HATE','Hate speech',4),('NUDITY','Nudity or sexual content',3),('IMPERS','Impersonation',2),
 ('VIOL','Violence or threats',4),('IP','Intellectual property',2),('SELFH','Self-harm',5);
--GO
INSERT INTO moderation.moderators (moderator_id, full_name, team, hired_on, is_contractor)
SELECT g.n,
       concat((ARRAY['Aisha','Bruno','Chen','Dana','Elif','Farah','Gustavo','Hana','Ivan','Jonas',
                     'Kemal','Lucia','Mateo','Nadia','Omar','Priya','Quinn','Rosa','Sven','Tariq',
                     'Uma','Viktor','Wen','Ximena','Yusuf','Zara','Andrei','Beatriz','Callum','Divya',
                     'Emeka','Freya','Goran','Hiro','Ines','Jamal','Kaito','Leila','Marek','Noor'])[g.n],
              ' ',
              (ARRAY['Okafor','Lindqvist','Moreau','Tanaka','Silva','Kowalski','Haddad',
                     'Novak','Fischer','Rossi','Nakamura','Adeyemi','Petrov','Garcia','Kim','Jensen',
                     'Dubois','Sato','Ibrahim','Costa','Larsen','Mehta','Schmidt','Ortiz','Yilmaz','Park',
                     'Reyes','Volkov','Banerjee','Nguyen','Hughes','Alvarez','Berg','Chowdhury','Dimitrov',
                     'Eriksen','Fontaine','Gupta','Horvat','Ito'])[1 + (g.n * 13) % 40]),
       (ARRAY['T&S Americas','T&S EMEA','T&S APAC','Escalations'])[1 + g.n % 4],
       date '2021-01-01' + __i(r.r1 * 1400),
       r.r2 < 0.3
FROM generate_series(1, 40) AS g(n) CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_modr') OFFSET 0) r;
--GO
WITH src AS (
    SELECT g.n, r.r1, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8,
           ((g.n + 499908)::bigint * 132287 % 500000)::int AS pop_rank,
           CASE WHEN g.n > 400000 THEN (g.n - 400000) * 7848 / 1000 ELSE 0 END AS cmin
    FROM generate_series(1, 500000) AS g(n)
    CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_prof') OFFSET 0) r
), typed AS (
    SELECT s.*,
           CASE WHEN s.pop_rank < 300 THEN CASE WHEN s.r2 < 0.6 THEN 'Creator' ELSE 'Brand' END
                WHEN s.pop_rank < 5000 THEN CASE WHEN s.r2 < 0.5 THEN 'Creator' WHEN s.r2 < 0.75 THEN 'Brand' ELSE 'Personal' END
                WHEN s.r2 < 0.88 THEN 'Personal' WHEN s.r2 < 0.97 THEN 'Creator' ELSE 'Brand' END AS account_type,
           CASE WHEN s.pop_rank < 50 OR s.r4 < 0.91 THEN 'Active' WHEN s.r4 < 0.94 THEN 'Suspended'
                WHEN s.r4 < 0.955 THEN 'Banned' ELSE 'Deleted' END AS status
    FROM src s
)
INSERT INTO public.profiles (profile_id, handle, display_name, user_ref, account_type, is_verified, status, country_code, created_at, deleted_at)
SELECT t.n,
       concat((ARRAY['sunny','quiet','urban','wild','lucky','misty','bold','cosmic','retro','swift','golden','pixel'])[1 + __i(t.r8 * 12)],
              '_',
              (ARRAY['fox','owl','wave','pine','river','comet','tiger','maple','falcon','ember','lotus','otter'])[1 + (t.n / 7) % 12],
              t.n),
       concat((ARRAY['Alex','Maria','James','Sofia','Liam','Aiko','Noah','Fatima',
                     'Lucas','Mei','Ethan','Amara','Diego','Ingrid','Ravi','Chloe'])[1 + (t.n * 7) % 16],
              ' ',
              (ARRAY['Smith','Garcia','Kumar','Chen','Muller','Silva','Brown','Khan',
                     'Rossi','Sato','Jones','Lopez','Ali','Kim','Martin','Okoro'])[1 + (t.n / 3) % 16]),
       CASE WHEN t.r1 < 0.60 THEN 'U' || lpad((1 + t.n::bigint * 387413 % 1000000)::text, 8, '0') END,
       t.account_type,
       CASE WHEN t.pop_rank < 300 THEN t.r3 < 0.9
            WHEN t.pop_rank < 5000 THEN t.r3 < 0.35
            WHEN t.account_type <> 'Personal' THEN t.r3 < 0.08
            ELSE t.r3 < 0.006 END,
       t.status,
       (ARRAY['US','IN','BR','GB','ID','MX','DE','JP','FR','NG'])[1 + __i(power(t.r7, 1.3) * 10)],
       CASE WHEN t.n <= 400000 THEN timestamp '2018-01-01' + __i(t.r5 * 3682080) * interval '1 minute'
            ELSE timestamp '2025-01-01' + t.cmin * interval '1 minute' END,
       CASE WHEN t.status = 'Deleted'
            THEN timestamp '2025-01-01' + (t.cmin + __i(t.r6 * (784800 - t.cmin))) * interval '1 minute' END
FROM typed t;
--GO
-- Two candidate edges per hash: (r1..r4) and (r5..r8); frac(x * 4096) supplies the extra draws.
WITH cand AS (
    SELECT 2 * g.n - 1 + v.j AS n,
           1 + __i(v.a * 500000) AS follower_id,
           1 + (__i(power(v.b, 3.0) * 500000) * 223 + 91) % 500000 AS followee_id,
           v.c, v.d,
           v.a * 4096 - floor(v.a * 4096) AS fa, v.b * 4096 - floor(v.b * 4096) AS fb,
           v.c * 4096 - floor(v.c * 4096) AS fc, v.d * 4096 - floor(v.d * 4096) AS fd
    FROM generate_series(1, 850000) AS g(n) CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_fol') OFFSET 0) r
    CROSS JOIN LATERAL (VALUES (0, r.r1, r.r2, r.r3, r.r4), (1, r.r5, r.r6, r.r7, r.r8)) v(j, a, b, c, d)
), c2 AS (
    SELECT c.*,
           CASE WHEN c.follower_id > 400000 THEN (c.follower_id - 400000) * 7848 / 1000 ELSE 0 END AS c_f,
           CASE WHEN c.followee_id > 400000 THEN (c.followee_id - 400000) * 7848 / 1000 ELSE 0 END AS c_e
    FROM cand c
    WHERE c.follower_id <> c.followee_id
), c3 AS (
    SELECT c2.*, CASE WHEN c2.c_f > c2.c_e THEN c2.c_f ELSE c2.c_e END AS c_max FROM c2
), c4 AS (
    SELECT c3.*, c3.c_max + __i(c3.c * (784800 - c3.c_max)) AS fm,
           c3.c_max + __i(c3.c * (784800 - c3.c_max)) + 1 + __i(power(c3.fb, 2.0) * 20160) AS rm
    FROM c3
), edges AS (
    -- src 0 = original edge, src 1 = follow-back (30 % of edges)
    SELECT c4.n, v.src,
           CASE WHEN v.src = 0 THEN c4.follower_id ELSE c4.followee_id END AS follower_id,
           CASE WHEN v.src = 0 THEN c4.followee_id ELSE c4.follower_id END AS followee_id,
           CASE WHEN v.src = 0 THEN c4.fm ELSE c4.rm END AS fm,
           CASE WHEN v.src = 0 AND c4.d < 0.12 THEN c4.fm + 1 + __i(c4.fd * 260000)
                WHEN v.src = 1 AND c4.fc < 0.06 THEN c4.rm + 1 + __i(c4.fd * 200000) END AS um
    FROM c4 CROSS JOIN (VALUES (0), (1)) v(src)
    WHERE v.src = 0 OR c4.fa < 0.30
), ranked AS (
    SELECT e.*, row_number() OVER (PARTITION BY e.follower_id, e.followee_id ORDER BY e.fm, e.src, e.n) AS rn
    FROM edges e
    WHERE e.fm < 786240
)
INSERT INTO public.follows (follower_id, followee_id, followed_at, unfollowed_at)
SELECT follower_id, followee_id,
       timestamp '2025-01-01' + fm * interval '1 minute',
       CASE WHEN um < 786240 THEN timestamp '2025-01-01' + um * interval '1 minute' END
FROM ranked
WHERE rn = 1;
--GO
WITH src AS (
    SELECT g.n, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, r.r8,
           -- low-order bits of a draw (frac(r * 4096)) give a second, independent uniform value
           r.r6 * 4096 - floor(r.r6 * 4096) AS q1, r.r5 * 4096 - floor(r.r5 * 4096) AS q2, r.r2 * 4096 - floor(r.r2 * 4096) AS q3,
           r.r3 * 4096 - floor(r.r3 * 4096) AS q4, r.r4 * 4096 - floor(r.r4 * 4096) AS q5,
           1 + (__i(power(r.r1, 2.2) * 500000) * 4093 + 17) % 500000 AS a0,
           g.n * 785 / 1000 AS pm
    FROM generate_series(1, 1000000) AS g(n) CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_post') OFFSET 0) r
), tg AS (
    SELECT s.*,
           (ARRAY['travel','food','fitness','music','tech','fashion','gaming','art','nature','books','movies','pets'])[1 + __i(power(s.r7, 1.8) * 12)] AS tag_a,
           (ARRAY['weekend','tbt','mood','goals','throwback','photooftheday','motivation','summer','coffee','nofilter','monday','vibes'])[1 + __i(power(s.r8, 1.5) * 12)] AS tag_b,
           (ARRAY['ai','crypto','startup','marketing','design','health','science','football','nba','f1'])[1 + __i(s.q5 * 10)] AS tag_c,
           CASE WHEN s.q3 < 0.55 THEN 'en' WHEN s.q3 < 0.70 THEN 'es' WHEN s.q3 < 0.80 THEN 'pt' WHEN s.q3 < 0.86 THEN 'fr'
                WHEN s.q3 < 0.91 THEN 'de' WHEN s.q3 < 0.95 THEN 'ja' WHEN s.q3 < 0.98 THEN 'hi' ELSE 'ar' END AS lang,
           CASE WHEN s.q4 < 0.45 THEN 'ios' WHEN s.q4 < 0.85 THEN 'android' ELSE 'web' END AS client
    FROM src s
)
INSERT INTO public.posts (post_id, author_id, parent_post_id, created_at, char_count, meta, deleted_at)
SELECT t.n,
       CASE WHEN t.a0 > 400000 AND (t.a0 - 400000) * 7848 > t.n * 785 THEN t.a0 - 400000 ELSE t.a0 END,
       CASE WHEN t.n > 5000 AND t.n % 5000 <> 0 AND t.r2 < 0.45
            THEN CASE WHEN t.r4 < 0.12 THEN t.n - t.n % 5000 ELSE t.n - 1 - __i(power(t.r3, 2.0) * 300) END END,
       timestamp '2025-01-01' + t.pm * interval '1 minute',
       1 + __i(power(t.q1, 1.5) * 279),
       concat('{"lang":"', t.lang, '","client":"', t.client, '","hashtags":[',
              CASE WHEN t.r6 < 0.55 THEN ''
                   WHEN t.r6 < 0.80 THEN concat('"', t.tag_a, '"')
                   WHEN t.r6 < 0.93 THEN concat('"', t.tag_a, '","', t.tag_b, '"')
                   ELSE concat('"', t.tag_a, '","', t.tag_b, '","', t.tag_c, '"') END,
              ']}')::jsonb,
       CASE WHEN t.r5 < 0.04
            THEN timestamp '2025-01-01' + (t.pm + 1 + __i(power(t.q2, 3.0) * (786238 - t.pm))) * interval '1 minute' END
FROM tg t;
--GO
-- Two reactions per hash: (r1..r4) and (r5..r8); frac(x * 4096) supplies the extra draws.
WITH src AS (
    SELECT 2 * g.n - 1 + v.j AS n,
           CASE WHEN v.b < 0.25 THEN 5000 * (1 + (__i(power(v.c, 2.5) * 200) * 77 + 13) % 200)
                ELSE 1 + __i(v.a * 1000000) END AS post_id,
           1 + __i((v.b * 4096 - floor(v.b * 4096)) * 500000) AS profile_id,
           1 + __i(power(v.d, 2.0) * 6) AS reaction_type_id,
           v.d * 4096 - floor(v.d * 4096) AS fd
    FROM generate_series(1, 450000) AS g(n) CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_rx') OFFSET 0) r
    CROSS JOIN LATERAL (VALUES (0, r.r1, r.r2, r.r3, r.r4), (1, r.r5, r.r6, r.r7, r.r8)) v(j, a, b, c, d)
)
INSERT INTO public.reactions (reaction_id, post_id, profile_id, reaction_type_id, reacted_at)
SELECT s.n, s.post_id, s.profile_id, s.reaction_type_id,
       timestamp '2025-01-01'
       + (s.post_id * 785 / 1000 + __i(power(s.fd, 4.0) * CASE WHEN s.post_id > 998000 THEN 60 ELSE 2880 END)) * interval '1 minute'
FROM src s;
--GO
-- Settings reuse the profile draws (salt soc_prof): s_i = frac(r_i * 4096); update times are an integer scramble of the id.
WITH s AS (
    SELECT g.n,
           r.r1 * 4096 - floor(r.r1 * 4096) AS s1, r.r2 * 4096 - floor(r.r2 * 4096) AS s2,
           r.r3 * 4096 - floor(r.r3 * 4096) AS s3, r.r4 * 4096 - floor(r.r4 * 4096) AS s4,
           r.r5 * 4096 - floor(r.r5 * 4096) AS s5, r.r6 * 4096 - floor(r.r6 * 4096) AS s6,
           r.r7 * 4096 - floor(r.r7 * 4096) AS s7, r.r8 * 4096 - floor(r.r8 * 4096) AS s8
    FROM generate_series(1, 500000) AS g(n) CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_prof') OFFSET 0) r
)
INSERT INTO public.profile_settings (profile_id, setting_key, setting_value, updated_at)
SELECT s.n, v.setting_key, v.setting_value,
       timestamp '2025-01-01' + ((s.n::bigint * 7919 + v.k) % 784800)::int * interval '1 minute'
FROM s CROSS JOIN LATERAL (VALUES
    ('privacy', s.s1 < 0.25, CASE WHEN s.s2 < 0.72 THEN 'private' ELSE 'public' END, 0),
    ('dm_policy', s.s3 < 0.18,
     CASE WHEN s.s4 < 0.3 THEN 'everyone' WHEN s.s4 < 0.8 THEN 'followers' ELSE 'nobody' END, 196201),
    ('language', s.s5 < 0.12,
     (ARRAY['en','es','pt','fr','de','ja','hi','ar'])[1 + __i(s.s6 * 8)], 392402),
    ('two_factor', s.s7 < 0.10, CASE WHEN s.s8 < 0.8 THEN 'enabled' ELSE 'disabled' END, 588603)
) v(setting_key, inc, setting_value, k)
WHERE v.inc;
--GO
WITH s AS (
    SELECT g.n, 1 + __i(r.r1 * 500000) AS a, 1 + __i(r.r2 * 500000) AS b0, r.r3
    FROM generate_series(1, 80000) AS g(n) CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_conv') OFFSET 0) r
), s2 AS (
    SELECT n, a, CASE WHEN b0 = a THEN a % 500000 + 1 ELSE b0 END AS b, r3 FROM s
), s3 AS (
    SELECT s2.*, CASE WHEN a > b THEN a ELSE b END AS mx FROM s2
), s4 AS (
    SELECT s3.*, CASE WHEN mx > 400000 THEN (mx - 400000) * 7848 / 1000 ELSE 0 END AS cmax FROM s3
)
INSERT INTO dm.conversations (conversation_id, profile_a_id, profile_b_id, started_at)
SELECT n, a, b, timestamp '2025-01-01' + (cmax + __i(r3 * (784800 - cmax))) * interval '1 minute'
FROM s4;
--GO
WITH s AS (
    SELECT g.n, 1 + __i(power(r.r1, 1.3) * 80000) AS conv, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7
    FROM generate_series(1, 300000) AS g(n) CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_msg') OFFSET 0) r
), j AS (
    SELECT s.*, c.profile_a_id, c.profile_b_id,
           (extract(epoch FROM c.started_at - timestamp '2025-01-01') / 60)::int AS sm0
    FROM s JOIN dm.conversations c ON c.conversation_id = s.conv
), k AS (
    SELECT j.*, j.sm0 + __i(power(j.r3, 2.0) * (786239 - j.sm0)) AS sm,
           j.sm0 + __i(power(j.r3, 2.0) * (786239 - j.sm0)) + 1 + __i(power(j.r5, 3.0) * 4320) AS rdm
    FROM j
)
INSERT INTO dm.messages (message_id, conversation_id, sender_id, sent_at, read_at, char_count, is_deleted)
SELECT n, conv,
       CASE WHEN r2 < 0.55 THEN profile_a_id ELSE profile_b_id END,
       timestamp '2025-01-01' + sm * interval '1 minute',
       CASE WHEN r4 < 0.82 AND rdm <= 786239 THEN timestamp '2025-01-01' + rdm * interval '1 minute' END,
       1 + __i(power(r7, 2.0) * 499),
       r6 < 0.03
FROM k;
--GO
WITH b AS (
    SELECT g.n, r.r1, r.r2, r.r3, r.r4, r.r5, r.r6
    FROM generate_series(1, 60000) AS g(n) CROSS JOIN LATERAL (SELECT * FROM __rnd(g.n, 'soc_rep') OFFSET 0) r
), t AS (
    SELECT b.*,
           CASE WHEN r2 < 0.70 THEN 'post' WHEN r2 < 0.90 THEN 'profile' ELSE 'message' END AS target_type,
           CASE WHEN r2 < 0.70 THEN 1 + __i(r3 * 975000)
                WHEN r2 < 0.90 THEN 1 + (__i(power(r3, 2.0) * 500000) * 223 + 91) % 500000
                ELSE 1 + __i(r3 * 300000) END AS target_id
    FROM b
), tm AS (
    SELECT t.*,
           CASE WHEN target_type = 'post' THEN target_id * 785 / 1000 + __i(r5 * (768000 - target_id * 785 / 1000))
                ELSE __i(r5 * 768000) END AS rm
    FROM t
)
INSERT INTO moderation.reports (report_id, reporter_id, target_type, target_id, reason_code, reported_at, priority, status)
SELECT tm.n, 1 + __i(tm.r1 * 500000), tm.target_type, tm.target_id,
       (ARRAY['SPAM','HARASS','MISINFO','HATE','NUDITY','IMPERS','VIOL','IP','SELFH'])[1 + __i(power(tm.r4, 1.6) * 9)],
       timestamp '2025-01-01' + tm.rm * interval '1 minute',
       1 + __i(tm.r6 * 3),
       CASE WHEN q.r1 >= 0.97 THEN 'Open' WHEN q.r3 < 0.42 THEN 'Actioned' WHEN q.r3 < 0.84 THEN 'Closed - No Violation' ELSE 'Escalated' END
FROM tm CROSS JOIN LATERAL (SELECT * FROM __rnd(tm.n, 'soc_rep2') OFFSET 0) q;
--GO
WITH b AS (
    SELECT rp.report_id AS n, (extract(epoch FROM rp.reported_at - timestamp '2025-01-01') / 60)::int AS rm,
           q.r1 AS q1, q.r2 AS q2, q.r3 AS q3, q.r4 AS q4, q.r5 AS q5, q.r6 AS q6, q.r7 AS q7, q.r8 AS q8,
           m.r1 AS m1, m.r2 AS m2, m.r3 AS m3, m.r4 AS m4, m.r5 AS m5, m.r6 AS m6
    FROM moderation.reports rp
    CROSS JOIN LATERAL (SELECT * FROM __rnd(rp.report_id, 'soc_rep2') OFFSET 0) q
    CROSS JOIN LATERAL (SELECT * FROM __rnd(rp.report_id, 'soc_rep3') OFFSET 0) m
), st AS (
    SELECT b.*,
           q1 < 0.97 AS triaged,
           rm + 5 + __i(power(q2, 2.0) * 2880) AS t2,
           rm + 5 + __i(power(q2, 2.0) * 2880) + 10 + __i(power(q4, 2.0) * 4320) AS t3,
           CASE WHEN q3 < 0.42 THEN 'Removed' WHEN q3 < 0.84 THEN 'Dismissed' ELSE 'Escalated' END AS d3,
           CASE WHEN q5 < 0.5 THEN 'Removed' WHEN q5 < 0.8 THEN 'Account Suspended' ELSE 'Dismissed' END AS e4
    FROM b
), st2 AS (
    SELECT st.*, t3 + 30 + __i(q6 * 4320) AS t4,
           CASE WHEN d3 = 'Removed' THEN 3 WHEN d3 = 'Escalated' AND e4 = 'Removed' THEN 4 END AS rem_seq
    FROM st
), st3 AS (
    SELECT st2.*,
           (triaged AND rem_seq IS NOT NULL AND q7 < 0.18) AS appealed,
           CASE WHEN rem_seq = 3 THEN t3 ELSE t4 END + 60 + __i(q8 * 2880) AS t5
    FROM st2
)
INSERT INTO moderation.report_actions (report_id, action_seq, action, acted_at, moderator_id)
SELECT s.n, v.seq, v.action, timestamp '2025-01-01' + v.tm * interval '1 minute',
       CASE WHEN v.mx IS NOT NULL THEN 1 + (__i(power(v.mx, 1.7) * 40) * 17 + 5) % 40 END
FROM st3 s CROSS JOIN LATERAL (VALUES
    (1, 'Received', s.rm, NULL::float8, true),
    (2, 'Triaged', s.t2, s.m1, s.triaged),
    (3, s.d3, s.t3, s.m2, s.triaged),
    (4, s.e4, s.t4, s.m3, s.triaged AND s.d3 = 'Escalated'),
    (s.rem_seq + 1, 'Appealed', s.t5, NULL::float8, s.appealed),
    (s.rem_seq + 2, CASE WHEN s.m5 < 0.40 THEN 'Reinstated' ELSE 'Appeal Denied' END, s.t5 + 60 + __i(s.m6 * 2880), s.m4, s.appealed)
) v(seq, action, tm, mx, inc)
WHERE v.inc;
--GO
-- Profile-page counters: last full refresh ran on New Year's night and counts every edge ever created.
INSERT INTO public.profile_stats_cache (profile_id, follower_count, following_count, post_count, refreshed_at)
SELECT f.followee_id, f.cnt, COALESCE(g.cnt, 0), COALESCE(p.cnt, 0),
       timestamp '2026-01-01 01:30:00' + (f.followee_id % 5400) * interval '1 second'
FROM (SELECT followee_id, COUNT(*) AS cnt FROM public.follows WHERE followed_at < '2026-01-01' GROUP BY followee_id HAVING COUNT(*) >= 5) f
LEFT JOIN (SELECT follower_id, COUNT(*) AS cnt FROM public.follows WHERE followed_at < '2026-01-01' GROUP BY follower_id) g
       ON g.follower_id = f.followee_id
LEFT JOIN (SELECT author_id, COUNT(*) AS cnt FROM public.posts WHERE created_at < '2026-01-01' GROUP BY author_id) p
       ON p.author_id = f.followee_id;
--GO
-- Trending widget feed: computed from the raw post stream (deleted posts included), loaded up to 2026-06-27.
INSERT INTO public.hashtag_trends (trend_date, hashtag, mentions)
SELECT p.created_at::date, h.value, COUNT(*)
FROM public.posts p CROSS JOIN LATERAL jsonb_array_elements_text(p.meta -> 'hashtags') AS h(value)
WHERE p.created_at < '2026-06-28'
GROUP BY p.created_at::date, h.value;
--GO
CREATE UNIQUE INDEX ux_profiles_handle ON public.profiles(handle);
CREATE UNIQUE INDEX ux_profiles_user_ref ON public.profiles(user_ref) WHERE user_ref IS NOT NULL;
CREATE INDEX ix_follows_followee ON public.follows(followee_id) INCLUDE (unfollowed_at);
CREATE INDEX ix_posts_author ON public.posts(author_id);
CREATE INDEX ix_posts_parent ON public.posts(parent_post_id);
CREATE INDEX ix_posts_created ON public.posts(created_at);
CREATE INDEX ix_reactions_post ON public.reactions(post_id);
CREATE INDEX ix_reactions_profile ON public.reactions(profile_id);
CREATE INDEX ix_messages_conversation ON dm.messages(conversation_id);
CREATE INDEX ix_messages_sent ON dm.messages(sent_at);
CREATE INDEX ix_reports_target ON moderation.reports(target_type, target_id);
CREATE INDEX ix_report_actions_moderator ON moderation.report_actions(moderator_id);
--GO
-- Foreign keys (declared after the bulk load; see schema.sql).
ALTER TABLE public.follows ADD CONSTRAINT fk_follows_follower FOREIGN KEY (follower_id) REFERENCES public.profiles(profile_id);
ALTER TABLE public.follows ADD CONSTRAINT fk_follows_followee FOREIGN KEY (followee_id) REFERENCES public.profiles(profile_id);
ALTER TABLE public.posts ADD CONSTRAINT fk_posts_author FOREIGN KEY (author_id) REFERENCES public.profiles(profile_id);
ALTER TABLE public.posts ADD CONSTRAINT fk_posts_parent FOREIGN KEY (parent_post_id) REFERENCES public.posts(post_id);
ALTER TABLE public.reactions ADD CONSTRAINT fk_reactions_post FOREIGN KEY (post_id) REFERENCES public.posts(post_id);
ALTER TABLE public.reactions ADD CONSTRAINT fk_reactions_profile FOREIGN KEY (profile_id) REFERENCES public.profiles(profile_id);
ALTER TABLE public.reactions ADD CONSTRAINT fk_reactions_type FOREIGN KEY (reaction_type_id) REFERENCES public.reaction_types(reaction_type_id);
ALTER TABLE public.profile_settings ADD CONSTRAINT fk_profile_settings_profile FOREIGN KEY (profile_id) REFERENCES public.profiles(profile_id);
ALTER TABLE dm.conversations ADD CONSTRAINT fk_conversations_a FOREIGN KEY (profile_a_id) REFERENCES public.profiles(profile_id);
ALTER TABLE dm.conversations ADD CONSTRAINT fk_conversations_b FOREIGN KEY (profile_b_id) REFERENCES public.profiles(profile_id);
ALTER TABLE dm.messages ADD CONSTRAINT fk_messages_conversation FOREIGN KEY (conversation_id) REFERENCES dm.conversations(conversation_id);
ALTER TABLE dm.messages ADD CONSTRAINT fk_messages_sender FOREIGN KEY (sender_id) REFERENCES public.profiles(profile_id);
ALTER TABLE moderation.reports ADD CONSTRAINT fk_reports_reporter FOREIGN KEY (reporter_id) REFERENCES public.profiles(profile_id);
ALTER TABLE moderation.reports ADD CONSTRAINT fk_reports_reason FOREIGN KEY (reason_code) REFERENCES moderation.report_reasons(reason_code);
ALTER TABLE moderation.report_actions ADD CONSTRAINT fk_report_actions_report FOREIGN KEY (report_id) REFERENCES moderation.reports(report_id);
ALTER TABLE moderation.report_actions ADD CONSTRAINT fk_report_actions_moderator FOREIGN KEY (moderator_id) REFERENCES moderation.moderators(moderator_id);
