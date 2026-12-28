CREATE SCHEMA legacy;
CREATE SCHEMA recruit;
-- 3-level org tree: division (level 1) > group (level 2) > team (level 3).
CREATE TABLE public.departments (
    dept_id        int           NOT NULL CONSTRAINT pk_departments PRIMARY KEY,
    dept_code      varchar(10)   NOT NULL,
    dept_name      varchar(100) NOT NULL,
    parent_dept_id int           NULL CONSTRAINT fk_departments_parent REFERENCES public.departments(dept_id),
    level_no       smallint       NOT NULL,
    cost_center    varchar(12)   NOT NULL,
    is_active      boolean           NOT NULL
);
CREATE TABLE public.job_grades (
    grade_code     varchar(4)    NOT NULL CONSTRAINT pk_job_grades PRIMARY KEY,
    grade_name     varchar(60)  NOT NULL,
    track          varchar(12)   NOT NULL,   -- Individual / Management / Executive
    band_min_usd   numeric(12,2) NOT NULL,
    band_max_usd   numeric(12,2) NOT NULL
);
CREATE TABLE public.fx_rates (
    currency_code  char(3)       NOT NULL CONSTRAINT pk_fx_rates PRIMARY KEY,
    units_per_usd  numeric(12,4) NOT NULL,   -- local currency units for 1 USD
    rate_date      date          NOT NULL
);
CREATE TABLE public.employees (
    employee_id      int           NOT NULL CONSTRAINT pk_employees PRIMARY KEY,
    emp_no           varchar(8)    NOT NULL,   -- public employee number, e.g. E000042
    first_name       varchar(40)  NOT NULL,
    last_name        varchar(40)  NOT NULL,
    work_email       varchar(120)  NOT NULL,
    dept_id          int           NOT NULL CONSTRAINT fk_employees_dept REFERENCES public.departments(dept_id),
    manager_id       int           NULL CONSTRAINT fk_employees_manager REFERENCES public.employees(employee_id),
    grade_code       varchar(4)    NOT NULL CONSTRAINT fk_employees_grade REFERENCES public.job_grades(grade_code),
    work_country     char(2)       NOT NULL,
    hire_date        date          NOT NULL,
    termination_date date          NULL,
    termination_type varchar(12)   NULL,      -- Voluntary / Involuntary / Retirement
    employment_status varchar(12)  NOT NULL,  -- Active / On Leave / Terminated
    user_ref         varchar(12)   NULL       -- the employee's marketplace rider account (U00000042)
);
-- Effective-dated base pay; effective_to is NULL for the current row. Amounts are annual, in local currency.
CREATE TABLE public.compensation_history (
    comp_id        int           NOT NULL CONSTRAINT pk_compensation_history PRIMARY KEY,
    employee_id    int           NOT NULL CONSTRAINT fk_comp_employee REFERENCES public.employees(employee_id),
    effective_from date          NOT NULL,
    effective_to   date          NULL,
    base_salary    numeric(14,2) NOT NULL,
    currency_code  char(3)       NOT NULL CONSTRAINT fk_comp_currency REFERENCES public.fx_rates(currency_code),
    change_reason  varchar(20)   NOT NULL     -- New Hire / Annual Review / Promotion / Market Adjustment
);
-- Biweekly payroll; voided slips were reissued and must not be counted.
CREATE TABLE public.payslips (
    payslip_id     int           NOT NULL CONSTRAINT pk_payslips PRIMARY KEY,
    employee_id    int           NOT NULL CONSTRAINT fk_payslips_employee REFERENCES public.employees(employee_id),
    period_start   date          NOT NULL,
    period_end     date          NOT NULL,
    pay_date       date          NOT NULL,
    currency_code  char(3)       NOT NULL,
    gross_pay      numeric(14,2) NOT NULL,
    bonus_pay      numeric(14,2) NOT NULL,
    tax_withheld   numeric(14,2) NOT NULL,
    net_pay        numeric(14,2) NOT NULL,
    slip_status    varchar(8)    NOT NULL     -- Paid / Voided
);
CREATE TABLE public.time_off_requests (
    request_id     int           NOT NULL CONSTRAINT pk_time_off_requests PRIMARY KEY,
    employee_id    int           NOT NULL CONSTRAINT fk_timeoff_employee REFERENCES public.employees(employee_id),
    leave_type     varchar(12)   NOT NULL,
    start_date     date          NOT NULL,
    end_date       date          NOT NULL,
    days_requested numeric(5,1)  NOT NULL,
    status         varchar(10)   NOT NULL,    -- Approved / Pending / Rejected / Cancelled
    requested_at   timestamp(0)  NOT NULL
);
CREATE TABLE public.review_cycles (
    cycle_id        int          NOT NULL CONSTRAINT pk_review_cycles PRIMARY KEY,
    cycle_name      varchar(10)  NOT NULL,
    period_start    date         NOT NULL,
    period_end      date         NOT NULL,
    calibration_due date         NOT NULL,
    is_closed       boolean          NOT NULL
);
-- Ratings 1..5. calibrated_rating is the final (official) rating after calibration; NULL until calibrated.
-- review_details is JSON: {"goals_total":n,"goals_met":n,"promotion_nominated":bool,"competencies":{...}}
CREATE TABLE public.performance_reviews (
    review_id         int           NOT NULL CONSTRAINT pk_performance_reviews PRIMARY KEY,
    cycle_id          int           NOT NULL CONSTRAINT fk_reviews_cycle REFERENCES public.review_cycles(cycle_id),
    employee_id       int           NOT NULL CONSTRAINT fk_reviews_employee REFERENCES public.employees(employee_id),
    reviewer_id       int           NOT NULL CONSTRAINT fk_reviews_reviewer REFERENCES public.employees(employee_id),
    self_rating       smallint       NULL,
    manager_rating    smallint       NOT NULL,
    calibrated_rating smallint       NULL,
    submitted_at      timestamp(0)  NOT NULL,
    review_details    jsonb NOT NULL
);
CREATE TABLE recruit.requisitions (
    req_id            int          NOT NULL CONSTRAINT pk_requisitions PRIMARY KEY,
    req_code          varchar(12)  NOT NULL,
    dept_id           int          NOT NULL CONSTRAINT fk_reqs_dept REFERENCES public.departments(dept_id),
    grade_code        varchar(4)   NOT NULL CONSTRAINT fk_reqs_grade REFERENCES public.job_grades(grade_code),
    hiring_manager_id int          NOT NULL CONSTRAINT fk_reqs_manager REFERENCES public.employees(employee_id),
    opened_date       date         NOT NULL,
    req_status        varchar(10)  NOT NULL,  -- Open / Filled / Cancelled / On Hold
    headcount         smallint      NOT NULL
);
CREATE TABLE recruit.candidates (
    candidate_id   int           NOT NULL CONSTRAINT pk_candidates PRIMARY KEY,
    full_name      varchar(90)  NOT NULL,
    email          varchar(120)  NOT NULL,
    source_channel varchar(12)   NOT NULL,
    created_at     timestamp(0)  NOT NULL
);
CREATE TABLE recruit.applications (
    application_id int           NOT NULL CONSTRAINT pk_applications PRIMARY KEY,
    req_id         int           NOT NULL CONSTRAINT fk_apps_req REFERENCES recruit.requisitions(req_id),
    candidate_id   int           NOT NULL CONSTRAINT fk_apps_candidate REFERENCES recruit.candidates(candidate_id),
    applied_at     timestamp(0)  NOT NULL
);
-- One row per stage the application entered: Applied, Screen, Interview, Offer, Hired, Rejected, Withdrawn.
CREATE TABLE recruit.application_stage_history (
    application_id int           NOT NULL CONSTRAINT fk_stage_app REFERENCES recruit.applications(application_id),
    stage_seq      smallint       NOT NULL,
    stage          varchar(10)   NOT NULL,
    entered_at     timestamp(0)  NOT NULL,
    CONSTRAINT pk_application_stage_history PRIMARY KEY (application_id, stage_seq)
);
-- Decoy: headcount cache written by an old BI job; last refreshed 2025-03-31.
CREATE TABLE public.headcount_snapshot (
    dept_id       int          NOT NULL CONSTRAINT pk_headcount_snapshot PRIMARY KEY,
    snapshot_date date         NOT NULL,
    headcount     int          NOT NULL,
    open_reqs     int          NOT NULL
);
-- Decoy: pre-2024 HRIS extract (salary in USD, old department codes).
CREATE TABLE legacy.emp_master (
    empno   varchar(8)    NOT NULL CONSTRAINT pk_emp_master PRIMARY KEY,
    deptcd  varchar(10)   NOT NULL,
    mgr     varchar(8)    NULL,
    sal     numeric(12,2) NOT NULL,
    curr    char(3)       NOT NULL,
    stat    char(1)       NOT NULL,
    hiredt  date          NOT NULL
);
