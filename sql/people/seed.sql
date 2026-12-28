-- Helpers __rnd(n, salt) -> r1..r8 in [0,1) and __i(x) = floor(x)::int are created by the seeder.
-- Contract: employees.emp_no = 'E' + 6-digit employee_id (1..50,000); ~40 % carry a marketplace user_ref.
INSERT INTO public.departments (dept_id, dept_code, dept_name, parent_dept_id, level_no, cost_center, is_active) VALUES
 (1,'D001','Engineering',NULL,1,'CC1007',true),
 (2,'D002','Operations',NULL,1,'CC1014',true),
 (3,'D003','Sales & Marketing',NULL,1,'CC1021',true),
 (4,'D004','Finance',NULL,1,'CC1028',true),
 (5,'D005','People & Culture',NULL,1,'CC1035',true),
 (6,'D006','Customer Support',NULL,1,'CC1042',true);
INSERT INTO public.departments (dept_id, dept_code, dept_name, parent_dept_id, level_no, cost_center, is_active)
SELECT v.id, 'D' || lpad(v.id::text, 3, '0'), v.nm, v.parent, 2, concat('CC', 1000 + v.id * 7), true
FROM (VALUES
 (7,'Platform Engineering',1),(8,'Mobile Apps',1),(9,'Data & AI',1),(10,'Security',1),(11,'Infrastructure',1),
 (12,'Fleet Operations',2),(13,'Marketplace Ops',2),(14,'Safety',2),(15,'Logistics Planning',2),(16,'Procurement',2),
 (17,'Enterprise Sales',3),(18,'SMB Sales',3),(19,'Brand Marketing',3),(20,'Growth Marketing',3),(21,'Partnerships',3),
 (22,'Accounting',4),(23,'FP&A',4),(24,'Treasury',4),(25,'Tax',4),(26,'Internal Audit',4),
 (27,'Talent Acquisition',5),(28,'HR Business Partners',5),(29,'Total Rewards',5),(30,'Learning',5),(31,'People Analytics',5),
 (32,'Rider Support',6),(33,'Driver Support',6),(34,'Eats Support',6),(35,'Escalations',6),(36,'Support Quality',6)
) v(id, nm, parent);
INSERT INTO public.departments (dept_id, dept_code, dept_name, parent_dept_id, level_no, cost_center, is_active)
SELECT 36 + g2.n, 'D' || lpad((36 + g2.n)::text, 3, '0'),
       concat(g.dept_name, ' - ', (ARRAY['Alpha','Bravo','Charlie','Delta','Echo'])[1 + (g2.n - 1) % 5]),
       g.dept_id, 3, concat('CC', 1000 + (36 + g2.n) * 7), true
FROM generate_series(1, 150) AS g2(n) JOIN public.departments g ON g.dept_id = 7 + (g2.n - 1) / 5;

INSERT INTO public.job_grades (grade_code, grade_name, track, band_min_usd, band_max_usd) VALUES
 ('IC1','Associate','Individual',45000,70000),('IC2','Professional','Individual',58000,88000),
 ('IC3','Senior Professional','Individual',75000,112000),('IC4','Lead','Individual',95000,145000),
 ('IC5','Principal','Individual',120000,180000),('IC6','Distinguished','Individual',150000,230000),
 ('M1','Manager','Management',105000,165000),('M2','Senior Manager','Management',130000,200000),
 ('M3','Director','Management',165000,250000),('M4','Senior Director','Management',205000,310000),
 ('E1','Vice President','Executive',270000,420000),('E2','Chief Executive','Executive',380000,600000);

INSERT INTO public.fx_rates (currency_code, units_per_usd, rate_date) VALUES
 ('USD',1.0000,'2026-06-30'),('GBP',0.7900,'2026-06-30'),('EUR',0.9200,'2026-06-30'),
 ('INR',83.5000,'2026-06-30'),('CAD',1.3600,'2026-06-30'),('MXN',17.2000,'2026-06-30');
--GO
-- Leadership tree: 1 = CEO, 2..7 division heads, 8..37 group heads, 38..187 team leads, 188..2000 line managers.
WITH src AS (
    SELECT g.n, r.r1, r.r2, r.r3, r.r4, s.r1 AS s1, s.r2 AS s2, s.r3 AS s3,
           37 + __i(power(r.r1, 1.2) * 150) AS team
    FROM generate_series(1, 2000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'hrm_emp') r CROSS JOIN LATERAL __rnd(g.n, 'hrm_name') s
), x AS (
    SELECT src.*,
           (ARRAY['James','Maria','Wei','Aisha','Carlos','Priya','John','Fatima','Lucas','Emma',
                  'Ravi','Sofia','Ahmed','Olivia','Kenji','Chloe','Daniel','Ana','Omar','Grace'])[1 + __i(s1 * 20)] AS fn,
           (ARRAY['Smith','Garcia','Chen','Khan','Silva','Patel','Johnson','Mueller','Brown','Kumar',
                  'Lopez','Nguyen','Wilson','Ali','Martin','Rossi','Tanaka','Dubois','Novak','Okafor'])[1 + __i(s2 * 20)] AS ln
    FROM src
)
INSERT INTO public.employees (employee_id, emp_no, first_name, last_name, work_email, dept_id, manager_id, grade_code, work_country,
                              hire_date, termination_date, termination_type, employment_status, user_ref)
SELECT n, 'E' || lpad(n::text, 6, '0'), fn, ln,
       lower(concat(fn, '.', ln, '.', n, '@people.example')),
       CASE WHEN n = 1 THEN 1 WHEN n <= 187 THEN n - 1 ELSE team END,
       CASE WHEN n = 1 THEN NULL WHEN n <= 7 THEN 1 WHEN n <= 37 THEN (n - 8) / 5 + 2 WHEN n <= 187 THEN (n - 38) / 5 + 8 ELSE team + 1 END,
       CASE WHEN n = 1 THEN 'E2' WHEN n <= 7 THEN 'E1' WHEN n <= 37 THEN 'M4' WHEN n <= 187 THEN 'M3' WHEN r2 < 0.6 THEN 'M1' ELSE 'M2' END,
       (ARRAY['US','GB','DE','IN','CA','MX'])[1 + __i(power(r3, 1.6) * 6)],
       date '2010-01-01' + __i(r4 * 3650),
       NULL, NULL, 'Active',
       CASE WHEN s3 < 0.40 THEN 'U' || lpad(((n * 7919) % 1000000 + 1)::text, 8, '0') END
FROM x;
--GO
-- Individual contributors report to a line manager (188..2000) and sit in the manager's team.
WITH src AS (
    SELECT g.n, r.r2, r.r3, r.r5, r.r6, r.r7, r.r8, s.r1 AS s1, s.r2 AS s2, s.r3 AS s3,
           188 + __i(power(r.r1, 1.4) * 1813) AS mgr,
           date '2010-01-01' + __i(power(r.r4, 0.55) * 6024) AS hire
    FROM generate_series(2001, 50000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'hrm_emp') r CROSS JOIN LATERAL __rnd(g.n, 'hrm_name') s
), x AS (
    SELECT src.*,
           (ARRAY['James','Maria','Wei','Aisha','Carlos','Priya','John','Fatima','Lucas','Emma',
                  'Ravi','Sofia','Ahmed','Olivia','Kenji','Chloe','Daniel','Ana','Omar','Grace'])[1 + __i(s1 * 20)] AS fn,
           (ARRAY['Smith','Garcia','Chen','Khan','Silva','Patel','Johnson','Mueller','Brown','Kumar',
                  'Lopez','Nguyen','Wilson','Ali','Martin','Rossi','Tanaka','Dubois','Novak','Okafor'])[1 + __i(s2 * 20)] AS ln,
           CASE WHEN r5 < 0.22 THEN hire + 1 + __i(r6 * (date '2026-06-29' - hire)) END AS term
    FROM src
)
INSERT INTO public.employees (employee_id, emp_no, first_name, last_name, work_email, dept_id, manager_id, grade_code, work_country,
                              hire_date, termination_date, termination_type, employment_status, user_ref)
SELECT x.n, 'E' || lpad(x.n::text, 6, '0'), x.fn, x.ln,
       lower(concat(x.fn, '.', x.ln, '.', x.n, '@people.example')),
       m.dept_id, x.mgr,
       (ARRAY['IC1','IC2','IC3','IC4','IC5','IC6'])[1 + __i(power(x.r2, 1.15) * 6)],
       (ARRAY['US','GB','DE','IN','CA','MX'])[1 + __i(power(x.r3, 1.6) * 6)],
       x.hire, x.term,
       CASE WHEN x.term IS NULL THEN NULL WHEN x.r7 < 0.70 THEN 'Voluntary' WHEN x.r7 < 0.93 THEN 'Involuntary' ELSE 'Retirement' END,
       CASE WHEN x.term IS NOT NULL THEN 'Terminated' WHEN x.r8 < 0.035 THEN 'On Leave' ELSE 'Active' END,
       CASE WHEN x.s3 < 0.40 THEN 'U' || lpad(((x.n * 7919) % 1000000 + 1)::text, 8, '0') END
FROM x JOIN public.employees m ON m.employee_id = x.mgr;
--GO
-- Effective-dated base salary: hire row, April annual reviews, an October 2025 promotion round.
WITH emp AS (
    SELECT e.employee_id, e.hire_date, e.termination_date, e.grade_code,
           CASE e.work_country WHEN 'US' THEN 'USD' WHEN 'GB' THEN 'GBP' WHEN 'DE' THEN 'EUR' WHEN 'IN' THEN 'INR' WHEN 'CA' THEN 'CAD' ELSE 'MXN' END AS cur,
           CASE e.grade_code WHEN 'IC1' THEN 55000 WHEN 'IC2' THEN 70000 WHEN 'IC3' THEN 90000 WHEN 'IC4' THEN 115000
                WHEN 'IC5' THEN 145000 WHEN 'IC6' THEN 180000 WHEN 'M1' THEN 130000 WHEN 'M2' THEN 160000
                WHEN 'M3' THEN 200000 WHEN 'M4' THEN 250000 WHEN 'E1' THEN 330000 ELSE 450000 END
           * CASE e.work_country WHEN 'US' THEN 1.0 WHEN 'GB' THEN 0.6715 WHEN 'DE' THEN 0.736 WHEN 'IN' THEN 25.05
                  WHEN 'CA' THEN 1.156 ELSE 6.02 END
           * (0.9 + 0.2 * r.r1) AS base,
           CASE WHEN r.r2 < 0.09 AND e.grade_code NOT IN ('E1', 'E2') THEN 1 ELSE 0 END AS promo,
           CASE WHEN e.hire_date >= '2026-04-01' THEN 4 WHEN e.hire_date >= '2025-04-01' THEN 3
                WHEN e.hire_date >= '2024-04-01' THEN 2 WHEN e.hire_date >= '2023-04-01' THEN 1 ELSE 0 END AS hidx
    FROM public.employees e CROSS JOIN LATERAL __rnd(e.employee_id, 'hrm_comp') r
), ev(k, eff, idx, reason) AS (
    VALUES (2, date '2023-04-01', 1, 'Annual Review'), (3, date '2024-04-01', 2, 'Annual Review'),
           (4, date '2025-04-01', 3, 'Annual Review'), (5, date '2025-10-01', 3, 'Promotion'),
           (6, date '2026-04-01', 4, 'Annual Review')
), rowsrc AS (
    SELECT e.employee_id, e.hire_date AS eff, e.cur,
           e.base * power(1.045::float8, e.hidx) AS amt, 'New Hire' AS reason
    FROM emp e
    UNION ALL
    SELECT e.employee_id, v.eff, e.cur,
           e.base * power(1.045::float8, v.idx)
                  * CASE WHEN v.k = 5 OR (v.k = 6 AND e.promo = 1 AND e.hire_date < '2025-10-01') THEN 1.12 ELSE 1.0 END
                  * (0.985 + 0.03 * q.r2),
           v.reason
    FROM emp e CROSS JOIN ev v CROSS JOIN LATERAL __rnd(e.employee_id * 8 + v.k, 'hrm_comp_row') q
    WHERE v.eff > e.hire_date AND (e.termination_date IS NULL OR v.eff < e.termination_date)
      AND ((v.k = 5 AND e.promo = 1) OR (v.k <> 5 AND q.r1 < 0.88))
)
INSERT INTO public.compensation_history (comp_id, employee_id, effective_from, effective_to, base_salary, currency_code, change_reason)
SELECT ROW_NUMBER() OVER (ORDER BY employee_id, eff), employee_id, eff,
       LEAD(eff) OVER (PARTITION BY employee_id ORDER BY eff) - 1,
       __i(amt), cur, reason
FROM rowsrc;
--GO
-- Biweekly payroll (39 periods ending 2025-01-10 .. 2026-06-26), paid 6 days after period end.
WITH per AS (
    SELECT g.n - 1 AS p, date '2025-01-10' + 14 * (g.n - 1) AS period_end
    FROM generate_series(1, 39) AS g(n)
), src AS (
    SELECT e.employee_id, p.p, p.period_end, c.currency_code, e.work_country, r.r1, r.r2, r.r3, r.r4,
           c.base_salary::bigint * 100 / 26 AS gross
    FROM public.employees e
    JOIN per p ON e.hire_date <= p.period_end AND (e.termination_date IS NULL OR e.termination_date >= p.period_end - 13)
    JOIN public.compensation_history c ON c.employee_id = e.employee_id AND c.effective_from <= p.period_end
                                      AND (c.effective_to IS NULL OR c.effective_to >= p.period_end)
    CROSS JOIN LATERAL __rnd(e.employee_id * 64 + p.p, 'hrm_pay') r
), calc AS (
    SELECT src.*,
           CASE WHEN r1 < 0.03 THEN floor(gross * (0.5 + 2 * r2))::bigint ELSE 0 END AS bonus,
           CASE work_country WHEN 'US' THEN 24 WHEN 'GB' THEN 28 WHEN 'DE' THEN 33 WHEN 'IN' THEN 18 WHEN 'CA' THEN 26 ELSE 21 END
           + __i(r3 * 6) AS pct
    FROM src
)
INSERT INTO public.payslips (payslip_id, employee_id, period_start, period_end, pay_date, currency_code,
                             gross_pay, bonus_pay, tax_withheld, net_pay, slip_status)
SELECT ROW_NUMBER() OVER (ORDER BY p, employee_id), employee_id, period_end - 13, period_end, period_end + 6,
       currency_code, gross * 0.01, bonus * 0.01, ((gross + bonus) * pct / 100) * 0.01,
       (gross + bonus - (gross + bonus) * pct / 100) * 0.01,
       CASE WHEN r4 < 0.008 THEN 'Voided' ELSE 'Paid' END
FROM calc;
--GO
-- Voided slips were reissued three days later.
INSERT INTO public.payslips (payslip_id, employee_id, period_start, period_end, pay_date, currency_code,
                             gross_pay, bonus_pay, tax_withheld, net_pay, slip_status)
SELECT 2000000 + ROW_NUMBER() OVER (ORDER BY payslip_id), employee_id, period_start, period_end, pay_date + 3,
       currency_code, gross_pay, bonus_pay, tax_withheld, net_pay, 'Paid'
FROM public.payslips WHERE slip_status = 'Voided';
--GO
WITH src AS (
    SELECT g.n, r.r2, r.r5, r.r6, r.r7,
           1 + __i(r.r1 * 50000) AS employee_id,
           date '2025-01-01' + __i(r.r3 * 540) AS start_date,
           CASE WHEN r.r2 < 0.55 THEN 'Vacation' WHEN r.r2 < 0.80 THEN 'Sick' WHEN r.r2 < 0.88 THEN 'Personal'
                WHEN r.r2 < 0.93 THEN 'Parental' WHEN r.r2 < 0.96 THEN 'Bereavement' ELSE 'Unpaid' END AS leave_type,
           CASE WHEN r.r2 >= 0.88 AND r.r2 < 0.93 THEN 20 + __i(r.r4 * 60) ELSE 1 + __i(power(r.r4, 2.5) * 10) END AS d
    FROM generate_series(1, 330000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'hrm_pto') r
)
INSERT INTO public.time_off_requests (request_id, employee_id, leave_type, start_date, end_date, days_requested, status, requested_at)
SELECT s.n, s.employee_id, s.leave_type, s.start_date, s.start_date + (s.d - 1),
       CASE WHEN s.leave_type = 'Sick' AND s.d = 1 AND s.r5 < 0.3 THEN 0.5 ELSE s.d END,
       CASE WHEN s.r6 < 0.78 THEN 'Approved' WHEN s.r6 < 0.86 THEN 'Cancelled' WHEN s.r6 < 0.93 THEN 'Rejected' ELSE 'Pending' END,
       s.start_date::timestamp - __i(s.r7 * 30 * 1440) * interval '1 minute'
FROM src s JOIN public.employees e ON e.employee_id = s.employee_id
WHERE s.start_date >= e.hire_date AND (e.termination_date IS NULL OR s.start_date <= e.termination_date);
--GO
INSERT INTO public.review_cycles (cycle_id, cycle_name, period_start, period_end, calibration_due, is_closed) VALUES
 (1,'2024-H2','2024-07-01','2024-12-31','2025-01-31',true),
 (2,'2025-H1','2025-01-01','2025-06-30','2025-07-31',true),
 (3,'2025-H2','2025-07-01','2025-12-31','2026-01-31',true),
 (4,'2026-H1','2026-01-01','2026-06-30','2026-07-31',false);
--GO
WITH src AS (
    SELECT c.cycle_id, c.period_end, e.employee_id, e.manager_id, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7,
           s.r1 AS s1, s.r2 AS s2, s.r3 AS s3, s.r4 AS s4, s.r5 AS s5,
           1 + __i(power(r.r1, 0.75) * 5) AS mr,
           3 + __i(r.r6 * 5) AS gt
    FROM public.review_cycles c
    JOIN public.employees e ON e.hire_date <= c.period_end - 90
                           AND (e.termination_date IS NULL OR e.termination_date > c.period_end) AND e.manager_id IS NOT NULL
    CROSS JOIN LATERAL __rnd(e.employee_id * 8 + c.cycle_id, 'hrm_rev') r
    CROSS JOIN LATERAL __rnd(e.employee_id * 8 + c.cycle_id, 'hrm_rev2') s
    WHERE r.r7 >= CASE WHEN c.cycle_id = 4 THEN 0.40 ELSE 0.04 END
)
INSERT INTO public.performance_reviews (review_id, cycle_id, employee_id, reviewer_id, self_rating, manager_rating,
                                        calibrated_rating, submitted_at, review_details)
SELECT ROW_NUMBER() OVER (ORDER BY cycle_id, employee_id), cycle_id, employee_id, manager_id,
       CASE WHEN r2 < 0.10 THEN NULL WHEN r3 < 0.5 AND mr < 5 THEN mr + 1 ELSE mr END,
       mr,
       CASE WHEN cycle_id = 4 THEN NULL WHEN r4 < 0.18 AND mr > 1 THEN mr - 1 WHEN r4 > 0.93 AND mr < 5 THEN mr + 1 ELSE mr END,
       (period_end + 1)::timestamp + __i(r5 * 20 * 1440) * interval '1 minute',
       concat('{"goals_total":', gt, ',"goals_met":', __i((gt + 1) * s1),
              ',"promotion_nominated":', CASE WHEN s5 < CASE mr WHEN 5 THEN 0.35 WHEN 4 THEN 0.12 ELSE 0.02 END THEN 'true' ELSE 'false' END,
              ',"competencies":{"delivery":', 1 + __i(s2 * 5), ',"collaboration":', 1 + __i(s3 * 5),
              ',"growth":', 1 + __i(s4 * 5), '}}')::jsonb
FROM src;
--GO
INSERT INTO recruit.requisitions (req_id, req_code, dept_id, grade_code, hiring_manager_id, opened_date, req_status, headcount)
SELECT g.n, 'REQ-' || lpad(g.n::text, 5, '0'),
       37 + __i(power(r.r1, 1.3) * 150),
       CASE WHEN r.r3 < 0.08 THEN 'M1' ELSE (ARRAY['IC1','IC2','IC3','IC4','IC5','IC6'])[1 + __i(r.r2 * 6)] END,
       38 + __i(power(r.r1, 1.3) * 150),
       date '2025-01-01' + __i(r.r4 * 480),
       CASE WHEN r.r5 < 0.55 THEN 'Filled' WHEN r.r5 < 0.70 THEN 'Cancelled' WHEN r.r5 < 0.78 THEN 'On Hold' ELSE 'Open' END,
       1 + __i(power(r.r6, 4) * 4)
FROM generate_series(1, 2500) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'hrm_req') r;

INSERT INTO recruit.candidates (candidate_id, full_name, email, source_channel, created_at)
SELECT g.n,
       concat((ARRAY['James','Maria','Wei','Aisha','Carlos','Priya','John','Fatima','Lucas','Emma',
                     'Ravi','Sofia','Ahmed','Olivia','Kenji','Chloe','Daniel','Ana','Omar','Grace'])[1 + __i(r.r1 * 20)], ' ',
              (ARRAY['Smith','Garcia','Chen','Khan','Silva','Patel','Johnson','Mueller','Brown','Kumar',
                     'Lopez','Nguyen','Wilson','Ali','Martin','Rossi','Tanaka','Dubois','Novak','Okafor'])[1 + __i(r.r2 * 20)]),
       concat('cand', g.n, '@mail.example'),
       CASE WHEN r.r3 < 0.30 THEN 'LinkedIn' WHEN r.r3 < 0.50 THEN 'Job Board' WHEN r.r3 < 0.68 THEN 'Career Site'
            WHEN r.r3 < 0.85 THEN 'Referral' ELSE 'Agency' END,
       timestamp '2024-11-01' + __i(r.r4 * 600 * 1440) * interval '1 minute'
FROM generate_series(1, 120000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'hrm_cand') r;
--GO
INSERT INTO recruit.applications (application_id, req_id, candidate_id, applied_at)
SELECT g.n, q.req_id, 1 + __i(r.r2 * 120000),
       q.opened_date::timestamp + __i(r.r3 * 60 * 1440) * interval '1 minute'
FROM generate_series(1, 250000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'hrm_app') r
JOIN recruit.requisitions q ON q.req_id = 1 + __i(power(r.r1, 1.5) * 2500);
--GO
WITH a AS (
    SELECT ap.application_id, ap.applied_at, r.r5,
           1 + CASE WHEN x.p < 0.50 THEN 1 ELSE 0 END + CASE WHEN x.p < 0.22 THEN 1 ELSE 0 END
             + CASE WHEN x.p < 0.08 THEN 1 ELSE 0 END + CASE WHEN x.p < 0.05 AND q.req_status = 'Filled' THEN 1 ELSE 0 END AS reached
    FROM recruit.applications ap
    JOIN recruit.requisitions q ON q.req_id = ap.req_id
    JOIN recruit.candidates c ON c.candidate_id = ap.candidate_id
    CROSS JOIN LATERAL __rnd(ap.application_id, 'hrm_app') r
    CROSS JOIN LATERAL (SELECT r.r4 * CASE c.source_channel WHEN 'Referral' THEN 0.55 WHEN 'Agency' THEN 0.8 WHEN 'Job Board' THEN 1.25 ELSE 1.0 END AS p) x
), st AS (
    SELECT a.application_id, k.n AS k,
           CASE WHEN k.n <= a.reached THEN (ARRAY['Applied','Screen','Interview','Offer','Hired'])[k.n]
                WHEN a.r5 < 0.75 THEN 'Rejected' ELSE 'Withdrawn' END AS stage,
           a.applied_at + (CASE WHEN k.n = 1 THEN 0 ELSE (k.n - 1) * 7 * 1440 + __i(t.r1 * 6 * 1440) END) * interval '1 minute' AS entered_at
    FROM a JOIN generate_series(1, 6) AS k(n) ON k.n <= a.reached + CASE WHEN a.reached < 5 AND a.r5 < 0.85 THEN 1 ELSE 0 END
    CROSS JOIN LATERAL __rnd(a.application_id * 8 + k.n, 'hrm_stg') t
)
INSERT INTO recruit.application_stage_history (application_id, stage_seq, stage, entered_at)
SELECT application_id, k, stage, entered_at FROM st WHERE entered_at < '2026-07-01';
--GO
INSERT INTO public.headcount_snapshot (dept_id, snapshot_date, headcount, open_reqs)
SELECT d.dept_id, '2025-03-31',
       (SELECT COUNT(*) FROM public.employees e WHERE e.dept_id = d.dept_id AND e.hire_date <= '2025-03-31'
                                                 AND (e.termination_date IS NULL OR e.termination_date > '2025-03-31')),
       (SELECT COUNT(*) FROM recruit.requisitions q WHERE q.dept_id = d.dept_id AND q.opened_date <= '2025-03-31')
FROM public.departments d;

INSERT INTO legacy.emp_master (empno, deptcd, mgr, sal, curr, stat, hiredt)
SELECT e.emp_no, concat('OLD-', e.dept_id), m.emp_no,
       (c.base_salary::bigint * 1000000 / (f.units_per_usd * 10000)::bigint) * 0.01,
       'USD', CASE WHEN e.termination_date IS NULL OR e.termination_date > '2023-12-31' THEN 'A' ELSE 'T' END, e.hire_date
FROM public.employees e
LEFT JOIN public.employees m ON m.employee_id = e.manager_id
JOIN public.compensation_history c ON c.employee_id = e.employee_id AND c.effective_from <= '2023-12-31'
                                  AND (c.effective_to IS NULL OR c.effective_to >= '2023-12-31')
JOIN public.fx_rates f ON f.currency_code = c.currency_code
WHERE e.employee_id % 3 = 0 AND e.hire_date < '2023-12-31';
--GO
CREATE UNIQUE INDEX ux_employees_emp_no ON public.employees(emp_no);
CREATE INDEX ix_employees_manager ON public.employees(manager_id);
CREATE INDEX ix_employees_dept ON public.employees(dept_id);
CREATE INDEX ix_employees_user_ref ON public.employees(user_ref);
CREATE INDEX ix_comp_employee ON public.compensation_history(employee_id, effective_from);
CREATE INDEX ix_payslips_employee ON public.payslips(employee_id, period_end);
CREATE INDEX ix_payslips_pay_date ON public.payslips(pay_date);
CREATE INDEX ix_timeoff_employee ON public.time_off_requests(employee_id);
CREATE INDEX ix_reviews_employee ON public.performance_reviews(employee_id, cycle_id);
CREATE INDEX ix_apps_req ON recruit.applications(req_id);
CREATE INDEX ix_apps_candidate ON recruit.applications(candidate_id);
