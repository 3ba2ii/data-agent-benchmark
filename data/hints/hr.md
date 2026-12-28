### Hints: hr
**Use these tables:**
- `employees` - every employee ever hired (incl. terminated): dept, manager, grade, country, status.
- `departments` - org tree; `job_grades` - grades, tracks and USD pay bands; `fx_rates` - currency conversion.
- `compensation_history` - effective-dated annual base salary; `payslips` - biweekly payroll.
- `time_off_requests`; `review_cycles` (e.g. `2025-H2`) + `performance_reviews` (ratings 1-5).
- `recruit.requisitions`, `recruit.candidates`, `recruit.applications`, `recruit.application_stage_history` - hiring funnel.

**Avoid / caveats:**
- `headcount_snapshot` - old BI cache frozen at 2025-03-31; compute headcount from `employees`.
- `legacy.emp_master`, `legacy.hris_import_2022` - pre-2024 HRIS extracts (partial, USD salaries, old dept codes).
- `report_cache_attrition`, `payroll_export_batches`, `employee_audit`, `etl_load_log` - caches/logs, not authoritative.

**Codes and values:**
- `employment_status`: `Active`, `On Leave`, `Terminated`. `termination_type`: `Voluntary`, `Involuntary`, `Retirement` (NULL unless terminated).
- `grade_code`: `IC1`-`IC6` (track `Individual`), `M1`-`M4` (`Management`), `E1`, `E2` (`Executive`).
- `work_country`: `US`, `GB`, `DE`, `IN`, `CA`, `MX`; pay currency follows country (`USD`, `GBP`, `EUR`, `INR`, `CAD`, `MXN`).
- `change_reason`: `New Hire`, `Annual Review`, `Promotion`.
- `slip_status`: `Paid`, `Voided`. `leave_type`: `Vacation`, `Sick`, `Personal`, `Parental`, `Bereavement`, `Unpaid`; time-off `status`: `Approved`, `Pending`, `Rejected`, `Cancelled`.
- `req_status`: `Open`, `Filled`, `Cancelled`, `On Hold`. `source_channel`: `LinkedIn`, `Job Board`, `Career Site`, `Referral`, `Agency`.
- `stage`: `Applied`, `Screen`, `Interview`, `Offer`, `Hired`, `Rejected`, `Withdrawn`.

**Conventions:**
- Headcount on date D: `hire_date <= D AND (termination_date IS NULL OR termination_date > D)`. `On Leave` employees are still employed.
- Salaries are annual, in local `currency_code`. USD = amount / `fx_rates.units_per_usd` (one rate per currency, as of 2026-06-30). `job_grades` bands are USD.
- Current salary: `compensation_history` row with `effective_to` IS NULL; salary on a date: `effective_from <= D AND (effective_to IS NULL OR effective_to >= D)`.
- Payroll: a `Voided` slip was reissued as a new `Paid` row for the same period, so counting both double-counts pay. `net_pay` = `gross_pay` + `bonus_pay` - `tax_withheld` (gross excludes bonus). `pay_date` = `period_end` + 6 days (reissues 3 days later).
- `days_requested` can be 0.5; only `Approved` requests are taken leave.
- Official rating = `calibrated_rating` (NULL while the cycle is open, `is_closed` = 0); `self_rating` may be NULL. `review_details` JSON: `goals_total`, `goals_met`, `promotion_nominated`, `competencies`.
- Org: `level_no` 1 division > 2 group > 3 team via `parent_dept_id`; roll employees up through the tree. Reporting line via `manager_id` (CEO has NULL).
- Funnel: one stage row per step reached; current/final stage = highest `stage_seq`.

**Links to other sources:**
- `employees.emp_no` = 'E' + 6 digits (= zero-padded `employee_id`) is the public key other sources use.
- `employees.user_ref` -> accounts `users.user_ref` ('U' + 8 digits; NULL for most employees).
